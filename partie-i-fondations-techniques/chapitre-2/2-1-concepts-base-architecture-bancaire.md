# 2.1. Concepts de base pour une architecture bancaire

## Les piliers invisibles : quand les fondations font la différence

Imaginez un instant un gratte-ciel moderne s'élevant vers le ciel : sa silhouette élégante et ses étages multiples captivent l'attention, mais ce sont les fondations profondément ancrées dans le sol qui garantissent sa stabilité. Dans les systèmes bancaires, les concepts de base jouent ce rôle essentiel : invisibles mais critiques, ils forment les piliers sur lesquels repose toute l'architecture.

Comprendre ces concepts fondamentaux n'est pas seulement une question théorique, mais une nécessité pratique pour construire des systèmes qui résistent aux tempêtes financières et aux évolutions technologiques.

### L'ADN des systèmes bancaires : ACID et BASE

#### ACID : L'intégrité absolue des transactions

```scala
// Implémentation des propriétés ACID dans les systèmes bancaires Scala
object ACIDTransactions {

  // Gestionnaire de transactions ACID
  class ACIDTransactionManager(
    database: Database,
    lockManager: LockManager,
    logManager: WALManager
  ) {

    // Transaction atomique pour virement bancaire
    def transferMoney(
      fromAccount: AccountId,
      toAccount: AccountId,
      amount: BigDecimal,
      currency: Currency
    ): IO[Either[TransactionError, TransactionId]] = {

      for {
        transactionId <- IO.pure(TransactionId.generate())

        // Phase 1: Préparation (Atomicity)
        preparation <- prepareTransaction(transactionId, fromAccount, toAccount, amount, currency)

        result <- preparation match {
          case Left(error) =>
            // Rollback automatique
            rollbackTransaction(transactionId).as(Left(error))

          case Right(_) =>
            // Phase 2: Validation (Consistency)
            validation <- validateTransaction(fromAccount, toAccount, amount)

            validation match {
              case Left(error) =>
                rollbackTransaction(transactionId).as(Left(error))

              case Right(_) =>
                // Phase 3: Commit (Durability)
                commitResult <- commitTransaction(transactionId)

                commitResult match {
                  case Left(error) =>
                    // En cas d'échec du commit, rollback
                    rollbackTransaction(transactionId).as(Left(error))
                  case Right(_) =>
                    IO.pure(Right(transactionId))
                }
            }
        }

      } yield result
    }

    private def prepareTransaction(
      txId: TransactionId,
      fromAccount: AccountId,
      toAccount: AccountId,
      amount: BigDecimal,
      currency: Currency
    ): IO[Either[TransactionError, Unit]] = {

      for {
        // Acquérir les verrous (Isolation)
        lockResult <- lockManager.acquireLocks(Seq(fromAccount, toAccount))

        _ <- lockResult match {
          case Left(LockError.DeadlockDetected) =>
            // Résolution automatique des deadlocks
            lockManager.resolveDeadlock()

          case Left(error) =>
            IO.raiseError(error)

          case Right(_) =>
            // Écrire dans le WAL (Write-Ahead Log) - Durability
            logManager.writeLogEntry(TransactionLogEntry(
              transactionId = txId,
              operation = "TRANSFER_PREPARE",
              accounts = Seq(fromAccount, toAccount),
              amount = amount,
              currency = currency,
              timestamp = Instant.now()
            ))
        }

      } yield Right(())
    }

    private def validateTransaction(
      fromAccount: AccountId,
      toAccount: AccountId,
      amount: BigDecimal
    ): IO[Either[TransactionError, Unit]] = {

      for {
        fromBalance <- database.getBalance(fromAccount)
        toBalance <- database.getBalance(toAccount)

        validation = for {
          fromBal <- fromBalance
          toBal <- toBalance
        } yield {
          if (fromBal < amount) {
            Left(TransactionError.InsufficientFunds)
          } else if (toAccount == fromAccount) {
            Left(TransactionError.SameAccountTransfer)
          } else if (amount <= 0) {
            Left(TransactionError.InvalidAmount)
          } else {
            Right(())
          }
        }

        result <- validation match {
          case Some(valid) => IO.pure(valid)
          case None => IO.pure(Left(TransactionError.AccountNotFound))
        }

      } yield result
    }

    private def commitTransaction(txId: TransactionId): IO[Either[TransactionError, Unit]] = {

      // Écrire les changements définitifs
      for {
        logEntry <- logManager.getLogEntry(txId)

        commitResult <- logEntry match {
          case Some(entry) =>
            // Appliquer les changements à la base de données
            for {
              _ <- database.debitAccount(entry.accounts(0), entry.amount)
              _ <- database.creditAccount(entry.accounts(1), entry.amount)

              // Marquer comme committed dans le WAL
              _ <- logManager.markCommitted(txId)

              // Libérer les verrous
              _ <- lockManager.releaseLocks(entry.accounts)

            } yield Right(())

          case None =>
            IO.pure(Left(TransactionError.TransactionNotFound))
        }

      } yield commitResult
    }

    private def rollbackTransaction(txId: TransactionId): IO[Unit] = {

      for {
        logEntry <- logManager.getLogEntry(txId)

        _ <- logEntry match {
          case Some(entry) =>
            // Annuler les verrous
            lockManager.releaseLocks(entry.accounts) *>
            // Marquer comme rollback dans le WAL
            logManager.markRolledBack(txId)

          case None =>
            IO.unit
        }

      } yield ()
    }

    // Vérification de l'intégrité transactionnelle
    def verifyTransactionIntegrity(): IO[IntegrityCheck] = {

      for {
        activeTransactions <- logManager.getActiveTransactions()
        lockedAccounts <- lockManager.getLockedAccounts()

        // Vérifier qu'il n'y a pas de verrous orphelins
        orphanedLocks = lockedAccounts.filterNot(account =>
          activeTransactions.exists(_.accounts.contains(account))
        )

        // Vérifier que toutes les transactions actives ont des verrous
        transactionsWithoutLocks = activeTransactions.filterNot(tx =>
          tx.accounts.forall(lockedAccounts.contains)
        )

      } yield IntegrityCheck(
        orphanedLocks = orphanedLocks,
        transactionsWithoutLocks = transactionsWithoutLocks,
        isConsistent = orphanedLocks.isEmpty && transactionsWithoutLocks.isEmpty
      )
    }
  }

  // Write-Ahead Logging pour la durabilité
  class WALManager {

    private val logFile = new RandomAccessFile("transaction.wal", "rw")
    private val logEntries = mutable.Map[TransactionId, TransactionLogEntry]()

    def writeLogEntry(entry: TransactionLogEntry): IO[Unit] = {
      // Sérialisation et écriture synchrone
      val serialized = serializeLogEntry(entry)

      IO.blocking {
        logFile.seek(logFile.length()) // Append
        logFile.writeInt(serialized.length)
        logFile.write(serialized)
        logFile.getFD.sync() // Force write to disk
      } *>
      IO.delay(logEntries.put(entry.transactionId, entry))
    }

    def getLogEntry(txId: TransactionId): IO[Option[TransactionLogEntry]] = {
      IO.delay(logEntries.get(txId))
    }

    def markCommitted(txId: TransactionId): IO[Unit] = {
      IO.delay {
        logEntries.get(txId).foreach { entry =>
          val committedEntry = entry.copy(status = TransactionStatus.Committed)
          logEntries.put(txId, committedEntry)
        }
      }
    }

    def markRolledBack(txId: TransactionId): IO[Unit] = {
      IO.delay {
        logEntries.get(txId).foreach { entry =>
          val rolledBackEntry = entry.copy(status = TransactionStatus.RolledBack)
          logEntries.put(txId, rolledBackEntry)
        }
      }
    }

    def getActiveTransactions(): IO[List[TransactionLogEntry]] = {
      IO.delay {
        logEntries.values.filter(_.status == TransactionStatus.Active).toList
      }
    }

    // Récupération après crash
    def recoverFromLog(): IO[List[TransactionLogEntry]] = {
      IO.blocking {
        logFile.seek(0)
        val recoveredEntries = mutable.ListBuffer[TransactionLogEntry]()

        try {
          while (logFile.getFilePointer < logFile.length()) {
            val entryLength = logFile.readInt()
            val entryBytes = new Array[Byte](entryLength)
            logFile.readFully(entryBytes)

            val entry = deserializeLogEntry(entryBytes)
            recoveredEntries += entry
          }
        } catch {
          case _: EOFException => // Fin du fichier
        }

        recoveredEntries.toList
      }
    }

    private def serializeLogEntry(entry: TransactionLogEntry): Array[Byte] = {
      // Sérialisation binaire efficace
      val stream = new ByteArrayOutputStream()
      val out = new DataOutputStream(stream)

      out.writeUTF(entry.transactionId.value)
      out.writeUTF(entry.operation)
      out.writeInt(entry.accounts.size)
      entry.accounts.foreach(account => out.writeUTF(account.value))
      out.writeUTF(entry.amount.toString())
      out.writeUTF(entry.currency.value)
      out.writeLong(entry.timestamp.toEpochMilli())
      out.writeUTF(entry.status.toString)

      out.close()
      stream.toByteArray()
    }

    private def deserializeLogEntry(bytes: Array[Byte]): TransactionLogEntry = {
      val in = new DataInputStream(new ByteArrayInputStream(bytes))

      val txId = TransactionId(in.readUTF())
      val operation = in.readUTF()
      val numAccounts = in.readInt()
      val accounts = (0 until numAccounts).map(_ => AccountId(in.readUTF())).toSeq
      val amount = BigDecimal(in.readUTF())
      val currency = Currency(in.readUTF())
      val timestamp = Instant.ofEpochMilli(in.readLong())
      val status = TransactionStatus.valueOf(in.readUTF())

      TransactionLogEntry(txId, operation, accounts, amount, currency, timestamp, status)
    }
  }

  // Gestionnaire de verrous pour l'isolation
  class LockManager {

    private val locks = mutable.Map[AccountId, LockHolder]()
    private val waitQueue = mutable.Queue[LockRequest]()

    def acquireLocks(accounts: Seq[AccountId]): IO[Either[LockError, Unit]] = {

      // Trier les comptes pour éviter les deadlocks
      val sortedAccounts = accounts.sortBy(_.value)

      IO.delay {
        // Vérifier si tous les verrous sont disponibles
        val conflicts = sortedAccounts.filter(locks.contains)

        if (conflicts.nonEmpty) {
          // Deadlock detection simplifiée
          if (wouldCauseDeadlock(sortedAccounts, conflicts)) {
            Left(LockError.DeadlockDetected)
          } else {
            // Mettre en attente
            waitQueue.enqueue(LockRequest(sortedAccounts, Thread.currentThread()))
            Left(LockError.LocksUnavailable)
          }
        } else {
          // Acquérir tous les verrous
          sortedAccounts.foreach { account =>
            locks.put(account, LockHolder(Thread.currentThread(), Instant.now()))
          }
          Right(())
        }
      }
    }

    def releaseLocks(accounts: Seq[AccountId]): IO[Unit] = {
      IO.delay {
        accounts.foreach(locks.remove)
        // Réveiller les threads en attente
        checkWaitingRequests()
      }
    }

    def getLockedAccounts(): IO[Set[AccountId]] = {
      IO.delay(locks.keySet.toSet)
    }

    private def wouldCauseDeadlock(requested: Seq[AccountId], conflicts: Seq[AccountId]): Boolean = {
      // Détection de cycle dans le graphe d'attente (simplifiée)
      // Dans un vrai système, utiliserait un algorithme de détection de cycle
      conflicts.length > 1 // Approximation simple
    }

    private def checkWaitingRequests(): Unit = {
      // Réveiller les requêtes qui peuvent maintenant être satisfaites
      val satisfiableRequests = waitQueue.filter { request =>
        request.accounts.forall(!locks.contains(_))
      }

      satisfiableRequests.foreach { request =>
        waitQueue.dequeueFirst(_ == request)
        // Réveiller le thread (simulation)
        synchronized {
          request.thread.notify()
        }
      }
    }

    def resolveDeadlock(): IO[Unit] = {
      IO.delay {
        // Algorithme de résolution de deadlock : tuer la transaction la plus jeune
        val youngestLock = locks.values.maxBy(_.acquiredAt)
        val accountToFree = locks.find(_._2 == youngestLock).map(_._1)

        accountToFree.foreach { account =>
          locks.remove(account)
          log.info(s"Deadlock resolved by freeing lock on account $account")
        }

        checkWaitingRequests()
      }
    }
  }

  // Structures de données
  case class TransactionId(value: String)
  object TransactionId {
    def generate(): TransactionId = TransactionId(java.util.UUID.randomUUID().toString)
  }

  case class AccountId(value: String)
  case class Currency(value: String)

  enum TransactionStatus {
    case Active, Committed, RolledBack
  }

  case class TransactionLogEntry(
    transactionId: TransactionId,
    operation: String,
    accounts: Seq[AccountId],
    amount: BigDecimal,
    currency: Currency,
    timestamp: Instant,
    status: TransactionStatus = TransactionStatus.Active
  )

  enum TransactionError {
    case InsufficientFunds, SameAccountTransfer, InvalidAmount, AccountNotFound, TransactionNotFound
  }

  case class IntegrityCheck(
    orphanedLocks: Set[AccountId],
    transactionsWithoutLocks: List[TransactionLogEntry],
    isConsistent: Boolean
  )

  case class LockHolder(thread: Thread, acquiredAt: Instant)
  case class LockRequest(accounts: Seq[AccountId], thread: Thread)

  enum LockError {
    case DeadlockDetected, LocksUnavailable
  }

  // Interfaces simplifiées
  trait Database {
    def getBalance(accountId: AccountId): IO[Option[BigDecimal]]
    def debitAccount(accountId: AccountId, amount: BigDecimal): IO[Unit]
    def creditAccount(accountId: AccountId, amount: BigDecimal): IO[Unit]
  }
}
```

#### BASE : La cohérence éventuelle pour la scalabilité

```scala
// Modèle BASE pour les systèmes bancaires distribués
object BASEModel {

  // Gestionnaire de cohérence éventuelle
  class EventualConsistencyManager(
    cluster: DistributedCluster,
    conflictResolver: ConflictResolver
  ) {

    // Opérations avec cohérence éventuelle
    def updateAccountBalance(
      accountId: AccountId,
      amount: BigDecimal,
      operationId: OperationId
    ): IO[OperationResult] = {

      for {
        // Phase 1: Écriture locale avec version
        localResult <- writeLocal(accountId, amount, operationId)

        // Phase 2: Propagation asynchrone
        propagation <- propagateToReplicas(accountId, operationId)

        // Phase 3: Réconciliation en arrière-plan
        _ <- scheduleBackgroundReconciliation(accountId)

      } yield localResult
    }

    private def writeLocal(
      accountId: AccountId,
      amount: BigDecimal,
      operationId: OperationId
    ): IO[OperationResult] = {

      for {
        currentVersion <- getCurrentVersion(accountId)
        newVersion = currentVersion + 1

        // Créer l'opération versionnée
        operation = VersionedOperation(
          id = operationId,
          accountId = accountId,
          amount = amount,
          version = newVersion,
          timestamp = Instant.now(),
          nodeId = cluster.selfNode
        )

        // Écrire localement
        _ <- localStore.writeOperation(operation)

        // Mettre à jour l'état local
        _ <- updateLocalState(accountId, amount)

      } yield OperationResult.Success(operationId)
    }

    private def propagateToReplicas(
      accountId: AccountId,
      operationId: OperationId
    ): IO[Unit] = {

      // Propagation asynchrone aux autres nœuds
      IO.delay {
        cluster.otherNodes.foreach { node =>
          // Envoi asynchrone (fire-and-forget)
          node.tell(PropagateOperation(accountId, operationId), ActorRef.noSender)
        }
      }
    }

    private def scheduleBackgroundReconciliation(accountId: AccountId): IO[Unit] = {
      IO.delay {
        reconciliationScheduler.schedule(accountId, Duration.ofMinutes(5))
      }
    }

    // Gestion des conflits
    def handleConflictingOperations(
      accountId: AccountId,
      operations: List[VersionedOperation]
    ): IO[ResolutionResult] = {

      for {
        resolvedOperation <- conflictResolver.resolve(operations)

        // Appliquer la résolution
        _ <- applyResolution(accountId, resolvedOperation)

        // Propager la résolution
        _ <- propagateResolution(accountId, resolvedOperation)

      } yield ResolutionResult.Resolved(resolvedOperation)
    }

    // Lecture avec gestion de la cohérence
    def readAccountBalance(
      accountId: AccountId,
      consistencyLevel: ConsistencyLevel = ConsistencyLevel.Eventual
    ): IO[AccountState] = {

      consistencyLevel match {
        case ConsistencyLevel.Strong =>
          // Lecture synchrone avec quorum
          readWithQuorum(accountId)

        case ConsistencyLevel.Eventual =>
          // Lecture locale (peut être stale)
          readLocal(accountId)
      }
    }

    private def readWithQuorum(accountId: AccountId): IO[AccountState] = {
      // Lecture avec quorum pour cohérence forte
      val quorumSize = cluster.replicationFactor / 2 + 1

      for {
        responses <- gatherQuorumResponses(accountId, quorumSize)

        // Résoudre les conflits si nécessaire
        resolvedState <- resolveQuorumResponses(responses)

      } yield resolvedState
    }

    private def readLocal(accountId: AccountId): IO[AccountState] = {
      localStore.readLatestState(accountId)
    }

    private def gatherQuorumResponses(
      accountId: AccountId,
      quorumSize: Int
    ): IO[List[AccountState]] = {

      // Envoyer des requêtes de lecture à tous les nœuds
      val readRequests = cluster.allNodes.map { node =>
        (node ? ReadRequest(accountId)).mapTo[ReadResponse]
      }

      Future.sequence(readRequests).map { responses =>
        responses.collect {
          case ReadResponse(state) => state
        }.take(quorumSize)
      }
    }

    private def resolveQuorumResponses(responses: List[AccountState]): IO[AccountState] = {
      if (responses.forall(_ == responses.head)) {
        // Tous d'accord
        IO.pure(responses.head)
      } else {
        // Conflit - utiliser la version la plus récente
        IO.pure(responses.maxBy(_.lastUpdated))
      }
    }

    // Métriques de cohérence
    def getConsistencyMetrics(): IO[ConsistencyMetrics] = {
      for {
        readLatencies <- measureReadLatencies()
        writeLatencies <- measureWriteLatencies()
        conflictRate <- measureConflictRate()
        staleness <- measureDataStaleness()

      } yield ConsistencyMetrics(
        averageReadLatency = readLatencies.sum / readLatencies.size,
        averageWriteLatency = writeLatencies.sum / writeLatencies.size,
        conflictRate = conflictRate,
        averageStaleness = staleness,
        consistencyViolations = countConsistencyViolations()
      )
    }

    private def measureReadLatencies(): IO[List[Duration]] = {
      // Mesurer la latence des lectures
      IO.pure(List(Duration.ofMillis(10), Duration.ofMillis(15), Duration.ofMillis(8)))
    }

    private def measureWriteLatencies(): IO[List[Duration]] = {
      // Mesurer la latence des écritures
      IO.pure(List(Duration.ofMillis(25), Duration.ofMillis(30), Duration.ofMillis(20)))
    }

    private def measureConflictRate(): IO[Double] = {
      // Taux de conflits détectés
      IO.pure(0.02) // 2% de conflits
    }

    private def measureDataStaleness(): IO[Duration] = {
      // Durée moyenne de staleness
      IO.pure(Duration.ofSeconds(2))
    }

    private def countConsistencyViolations(): Long = {
      // Nombre de violations de cohérence détectées
      5L
    }
  }

  // Résolveur de conflits basé sur les règles métier
  class BusinessRuleConflictResolver extends ConflictResolver {

    def resolve(operations: List[VersionedOperation]): IO[VersionedOperation] = {
      // Règles de résolution pour les opérations bancaires

      operations.head.operationType match {
        case "DEBIT" | "CREDIT" =>
          // Pour les opérations monétaires : Last-Write-Wins
          IO.pure(operations.maxBy(_.timestamp))

        case "ACCOUNT_OPEN" =>
          // Pour l'ouverture de compte : première opération wins
          IO.pure(operations.minBy(_.timestamp))

        case "ACCOUNT_CLOSE" =>
          // Pour la fermeture de compte : dernière opération wins
          IO.pure(operations.maxBy(_.timestamp))

        case _ =>
          // Par défaut : opération la plus récente
          IO.pure(operations.maxBy(_.timestamp))
      }
    }
  }

  // Modèle de données pour cohérence éventuelle
  case class VersionedOperation(
    id: OperationId,
    accountId: AccountId,
    amount: BigDecimal,
    version: Long,
    timestamp: Instant,
    nodeId: NodeId,
    operationType: String = "GENERIC"
  )

  case class AccountState(
    accountId: AccountId,
    balance: BigDecimal,
    version: Long,
    lastUpdated: Instant,
    pendingOperations: List[OperationId] = List.empty
  )

  enum ConsistencyLevel {
    case Strong, Eventual
  }

  enum OperationResult {
    case Success(operationId: OperationId)
    case Failure(reason: String)
  }

  enum ResolutionResult {
    case Resolved(operation: VersionedOperation)
    case Unresolvable(conflicts: List[VersionedOperation])
  }

  case class ConsistencyMetrics(
    averageReadLatency: Duration,
    averageWriteLatency: Duration,
    conflictRate: Double,
    averageStaleness: Duration,
    consistencyViolations: Long
  )

  // Messages d'acteur
  case class PropagateOperation(accountId: AccountId, operationId: OperationId)
  case class ReadRequest(accountId: AccountId)
  case class ReadResponse(state: AccountState)

  // Types utilitaires
  case class OperationId(value: String)
  case class AccountId(value: String)
  case class NodeId(value: String)

  // Interfaces
  trait ConflictResolver {
    def resolve(operations: List[VersionedOperation]): IO[VersionedOperation]
  }

  trait DistributedCluster {
    def selfNode: NodeId
    def allNodes: List[ActorRef]
    def otherNodes: List[ActorRef]
    def replicationFactor: Int
  }
}
```

### Domain-Driven Design : Le langage du métier

```scala
// Domain-Driven Design appliqué à la banque
object DomainDrivenBanking {

  // Langage ubiquitaire du domaine bancaire
  object BankingDomainLanguage {

    // Agrégats du domaine
    case class Account(
      id: AccountId,
      owner: Client,
      balance: Money,
      status: AccountStatus,
      openedAt: Instant,
      closedAt: Option[Instant] = None
    ) {

      def debit(amount: Money): Either[DomainError, Account] = {
        if (status != AccountStatus.Active) {
          Left(AccountNotActive(id))
        } else if (balance < amount) {
          Left(InsufficientFunds(id, balance, amount))
        } else {
          Right(copy(balance = balance - amount))
        }
      }

      def credit(amount: Money): Either[DomainError, Account] = {
        if (status != AccountStatus.Active) {
          Left(AccountNotActive(id))
        } else {
          Right(copy(balance = balance + amount))
        }
      }

      def close(): Either[DomainError, Account] = {
        if (balance.amount != 0) {
          Left(AccountHasBalance(id, balance))
        } else {
          Right(copy(
            status = AccountStatus.Closed,
            closedAt = Some(Instant.now())
          ))
        }
      }
    }

    case class Client(
      id: ClientId,
      name: String,
      taxId: String,
      addresses: List[Address],
      riskProfile: RiskProfile
    )

    case class Money(amount: BigDecimal, currency: Currency) {

      def +(other: Money): Money = {
        require(currency == other.currency, "Currency mismatch")
        copy(amount = amount + other.amount)
      }

      def -(other: Money): Money = {
        require(currency == other.currency, "Currency mismatch")
        copy(amount = amount - other.amount)
      }

      def *(factor: BigDecimal): Money = {
        copy(amount = amount * factor)
      }

      def <(other: Money): Boolean = {
        require(currency == other.currency, "Currency mismatch")
        amount < other.amount
      }
    }

    // Value Objects
    case class Address(street: String, city: String, country: String, postalCode: String)
    case class Currency(code: String) {
      require(code.length == 3, "Currency code must be 3 characters")
    }

    enum AccountStatus {
      case Pending, Active, Frozen, Closed
    }

    enum RiskProfile {
      case Low, Medium, High, VeryHigh
    }

    // Domain Events
    sealed trait DomainEvent {
      def aggregateId: String
      def timestamp: Instant = Instant.now()
    }

    case class AccountOpened(
      aggregateId: String,
      clientId: ClientId,
      initialDeposit: Money
    ) extends DomainEvent

    case class MoneyDeposited(
      aggregateId: String,
      amount: Money,
      description: String
    ) extends DomainEvent

    case class MoneyWithdrawn(
      aggregateId: String,
      amount: Money,
      description: String
    ) extends DomainEvent

    case class TransferExecuted(
      aggregateId: String,
      fromAccount: AccountId,
      toAccount: AccountId,
      amount: Money,
      description: String
    ) extends DomainEvent

    case class AccountClosed(
      aggregateId: String,
      finalBalance: Money
    ) extends DomainEvent

    // Domain Errors
    sealed trait DomainError {
      def message: String
    }

    case class InsufficientFunds(accountId: AccountId, current: Money, requested: Money) extends DomainError {
      def message = s"Insufficient funds in account $accountId. Current: $current, Requested: $requested"
    }

    case class AccountNotActive(accountId: AccountId) extends DomainError {
      def message = s"Account $accountId is not active"
    }

    case class AccountHasBalance(accountId: AccountId, balance: Money) extends DomainError {
      def message = s"Cannot close account $accountId with balance $balance"
    }

    case class InvalidCurrency(currency: String) extends DomainError {
      def message = s"Invalid currency code: $currency"
    }
  }

  // Services du domaine
  object BankingDomainServices {

    import BankingDomainLanguage._

    // Service de transfert
    class TransferService(
      accountRepository: AccountRepository,
      eventPublisher: DomainEventPublisher
    ) {

      def transfer(
        fromAccountId: AccountId,
        toAccountId: AccountId,
        amount: Money,
        description: String
      ): Either[DomainError, TransferResult] = {

        for {
          fromAccount <- accountRepository.get(fromAccountId).toRight(AccountNotFound(fromAccountId))
          toAccount <- accountRepository.get(toAccountId).toRight(AccountNotFound(toAccountId))

          // Validation métier
          _ <- validateTransfer(fromAccount, toAccount, amount)

          // Exécution du transfert
          debitResult <- fromAccount.debit(amount)
          creditResult <- toAccount.credit(amount)

          // Persister les changements
          _ <- accountRepository.save(debitResult)
          _ <- accountRepository.save(creditResult)

          // Publier l'événement
          transferEvent = TransferExecuted(
            aggregateId = fromAccountId.value,
            fromAccount = fromAccountId,
            toAccount = toAccountId,
            amount = amount,
            description = description
          )
          _ <- eventPublisher.publish(transferEvent)

        } yield TransferResult(
          transferId = TransferId.generate(),
          fromAccountId = fromAccountId,
          toAccountId = toAccountId,
          amount = amount,
          executedAt = Instant.now()
        )
      }

      private def validateTransfer(
        fromAccount: Account,
        toAccount: Account,
        amount: Money
      ): Either[DomainError, Unit] = {

        if (fromAccount.currency != amount.currency) {
          Left(InvalidCurrency(amount.currency.code))
        } else if (toAccount.currency != amount.currency) {
          Left(InvalidCurrency(amount.currency.code))
        } else if (fromAccount.id == toAccount.id) {
          Left(SameAccountTransfer)
        } else {
          Right(())
        }
      }
    }

    // Service de scoring de crédit
    class CreditScoringService(
      clientRepository: ClientRepository,
      accountRepository: AccountRepository,
      scoringModel: ScoringModel
    ) {

      def calculateCreditScore(clientId: ClientId): Either[DomainError, CreditScore] = {
        for {
          client <- clientRepository.get(clientId).toRight(ClientNotFound(clientId))

          // Collecter les données pertinentes
          accounts <- accountRepository.getAccountsForClient(clientId)
          transactionHistory = getTransactionHistory(clientId)
          paymentHistory = getPaymentHistory(clientId)

          // Calculer le score
          score <- scoringModel.calculateScore(CreditScoringData(
            client = client,
            accounts = accounts,
            transactionHistory = transactionHistory,
            paymentHistory = paymentHistory
          ))

        } yield score
      }

      private def getTransactionHistory(clientId: ClientId): List[Transaction] = {
        // Récupération de l'historique des transactions
        List.empty // Implémentation simplifiée
      }

      private def getPaymentHistory(clientId: ClientId): PaymentHistory = {
        // Récupération de l'historique des paiements
        PaymentHistory.empty // Implémentation simplifiée
      }
    }

    // Factory pour les agrégats
    class AccountFactory {

      def openAccount(
        client: Client,
        initialDeposit: Money,
        accountType: AccountType
      ): Either[DomainError, Account] = {

        if (initialDeposit.amount < 0) {
          Left(InvalidInitialDeposit)
        } else {
          Right(Account(
            id = AccountId.generate(),
            owner = client,
            balance = initialDeposit,
            status = AccountStatus.Active,
            openedAt = Instant.now()
          ))
        }
      }
    }
  }

  // Architecture hexagonale (Ports & Adapters)
  object HexagonalArchitecture {

    // Ports (interfaces)
    trait AccountRepository {
      def get(id: AccountId): Option[Account]
      def save(account: Account): Unit
      def getAccountsForClient(clientId: ClientId): List[Account]
    }

    trait ClientRepository {
      def get(id: ClientId): Option[Client]
      def save(client: Client): Unit
    }

    trait DomainEventPublisher {
      def publish(event: DomainEvent): Unit
    }

    trait ScoringModel {
      def calculateScore(data: CreditScoringData): Either[DomainError, CreditScore]
    }

    // Adapters (implémentations)
    class InMemoryAccountRepository extends AccountRepository {
      private val accounts = mutable.Map[AccountId, Account]()

      def get(id: AccountId): Option[Account] = accounts.get(id)
      def save(account: Account): Unit = accounts.put(account.id, account)
      def getAccountsForClient(clientId: ClientId): List[Account] =
        accounts.values.filter(_.owner.id == clientId).toList
    }

    class EventBusDomainEventPublisher extends DomainEventPublisher {
      def publish(event: DomainEvent): Unit = {
        // Publication sur le bus d'événements
        eventBus.publish(event)
      }
    }

    // Application Services (Use Cases)
    class BankingApplicationService(
      transferService: TransferService,
      accountFactory: AccountFactory,
      accountRepository: AccountRepository
    ) {

      def executeTransfer(command: TransferCommand): Either[DomainError, TransferResult] = {
        transferService.transfer(
          command.fromAccount,
          command.toAccount,
          command.amount,
          command.description
        )
      }

      def openNewAccount(command: OpenAccountCommand): Either[DomainError, Account] = {
        for {
          client <- accountRepository.get(command.clientId)
            .toRight(ClientNotFound(command.clientId))
            .map(_.owner)

          account <- accountFactory.openAccount(
            client,
            command.initialDeposit,
            command.accountType
          )

          _ = accountRepository.save(account)
        } yield account
      }
    }

    // Commandes et requêtes (CQRS)
    case class TransferCommand(
      fromAccount: AccountId,
      toAccount: AccountId,
      amount: Money,
      description: String
    )

    case class OpenAccountCommand(
      clientId: ClientId,
      initialDeposit: Money,
      accountType: AccountType
    )

    enum AccountType {
      case Checking, Savings, Investment
    }
  }

  // Structures de données supplémentaires
  case class TransferResult(
    transferId: TransferId,
    fromAccountId: AccountId,
    toAccountId: AccountId,
    amount: Money,
    executedAt: Instant
  )

  case class CreditScore(value: Int, grade: String, calculatedAt: Instant)
  case class CreditScoringData(
    client: Client,
    accounts: List[Account],
    transactionHistory: List[Transaction],
    paymentHistory: PaymentHistory
  )

  case class PaymentHistory(onTimePayments: Int, latePayments: Int, defaults: Int)
  object PaymentHistory {
    val empty = PaymentHistory(0, 0, 0)
  }

  case class TransferId(value: String)
  object TransferId {
    def generate(): TransferId = TransferId(java.util.UUID.randomUUID().toString)
  }

  case class AccountId(value: String)
  object AccountId {
    def generate(): AccountId = AccountId(java.util.UUID.randomUUID().toString)
  }

  case class ClientId(value: String)

  case class Transaction(id: String, amount: Money, timestamp: Instant, description: String)

  // Nouveaux domain errors
  case class AccountNotFound(accountId: AccountId) extends DomainError {
    def message = s"Account $accountId not found"
  }

  case class ClientNotFound(clientId: ClientId) extends DomainError {
    def message = s"Client $clientId not found"
  }

  case object SameAccountTransfer extends DomainError {
    def message = "Cannot transfer to the same account"
  }

  case object InvalidInitialDeposit extends DomainError {
    def message = "Initial deposit must be positive"
  }

  // Objets implicites pour la syntaxe
  object Money {
    def apply(amount: BigDecimal, currency: String): Money = Money(amount, Currency(currency))

    implicit class MoneyOps(money: Money) {
      def +(other: Money): Money = money + other
      def -(other: Money): Money = money - other
      def *(factor: BigDecimal): Money = money * factor
    }
  }

  // Bus d'événements simplifié
  object eventBus {
    def publish(event: DomainEvent): Unit = {
      // Publication sur le bus d'événements
      println(s"Event published: $event")
    }
  }
}
```

Cette architecture fondée sur les concepts de base - ACID pour l'intégrité, BASE pour la scalabilité, et Domain-Driven Design pour l'expressivité métier - constitue les piliers invisibles sur lesquels reposent tous les systèmes bancaires modernes. Ces concepts, bien que fondamentaux, déterminent la capacité des systèmes à être fiables, évolutifs et maintenables dans le temps. Le chapitre suivant explorera l'application pratique de ces concepts dans les architectures microservices.
