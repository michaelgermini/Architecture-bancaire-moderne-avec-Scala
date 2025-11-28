# 2.3. ACID, Eventual Consistency et modèles distribués

## La quadrature du cercle : cohérence et performance

Imaginez un instant que vous êtes un chef d'orchestre devant diriger deux concerts simultanément : l'un exige une précision parfaite où chaque musicien doit jouer exactement en même temps, l'autre permet une interprétation plus libre où les musiciens s'ajustent progressivement.

Dans les systèmes bancaires distribués, ACID et Eventual Consistency sont ces deux approches apparemment contradictoires. L'une garantit une cohérence parfaite mais limite la scalabilité, l'autre permet l'évolutivité massive mais accepte une cohérence éventuelle.

Scala, avec son écosystème, permet de naviguer entre ces deux mondes, choisissant la bonne approche pour chaque contexte métier.

### ACID : la cohérence transactionnelle absolue

#### Les propriétés ACID

```scala
// Représentation des propriétés ACID
sealed trait ACIDProperty
case object Atomicity extends ACIDProperty     // Tout ou rien
case object Consistency extends ACIDProperty   // État valide
case object Isolation extends ACIDProperty     // Transactions isolées
case object Durability extends ACIDProperty    // Persistance garantie

// Transaction ACID bancaire
case class ACIDTransaction(
  id: TransactionId,
  operations: List[DatabaseOperation],
  isolationLevel: IsolationLevel,
  timeout: Duration
) {

  def execute[F[_]: Sync](implicit db: Database[F]): F[TransactionResult] = {
    db.runInTransaction(this) { tx =>
      for {
        // Atomicité : toutes les opérations réussissent ou échouent ensemble
        results <- executeAllOperations(operations)

        // Consistency : l'état final est valide
        _ <- validateConsistency(results)

        // Isolation : pas d'interférence avec d'autres transactions
        _ <- ensureIsolation(tx)

        // Durability : les changements sont persistés
        _ <- ensureDurability(results)

      } yield TransactionSuccess(id, results)
    }
  }
}
```

#### Niveaux d'isolation

```scala
// Niveaux d'isolation SQL
sealed trait IsolationLevel
case object ReadUncommitted extends IsolationLevel  // Risque de dirty reads
case object ReadCommitted extends IsolationLevel    // Pas de dirty reads
case object RepeatableRead extends IsolationLevel   // Pas de non-repeatable reads
case object Serializable extends IsolationLevel     // Sérialisation complète

// Implémentation avec Doobie
object TransactionService {

  def transferFunds[F[_]: Async](
    fromAccount: AccountId,
    toAccount: AccountId,
    amount: BigDecimal,
    isolation: IsolationLevel = Serializable
  )(implicit xa: Transactor[F]): F[TransferResult] = {

    val transferTransaction = for {
      // Lecture des soldes actuels
      fromBalance <- sql"SELECT balance FROM accounts WHERE id = $fromAccount".query[BigDecimal].unique

      toBalance <- sql"SELECT balance FROM accounts WHERE id = $toAccount".query[BigDecimal].unique

      // Validation des fonds
      _ <- if (fromBalance >= amount) sql"COMMIT".update.run else sql"ROLLBACK".update.run

      // Mise à jour atomique
      _ <- sql"UPDATE accounts SET balance = balance - $amount WHERE id = $fromAccount".update.run
      _ <- sql"UPDATE accounts SET balance = balance + $amount WHERE id = $toAccount".update.run

    } yield TransferCompleted(amount)

    // Exécution avec le niveau d'isolation spécifié
    transferTransaction.transact(xa.withIsolation(isolation))
  }
}
```

### Eventual Consistency : la cohérence à terme

#### Le modèle BASE

```scala
// Propriétés BASE (Basically Available, Soft state, Eventually consistent)
sealed trait BASEProperty
case object BasicallyAvailable extends BASEProperty  // Disponibilité maximale
case object SoftState extends BASEProperty          // État pouvant changer
case object EventuallyConsistent extends BASEProperty // Cohérence à terme

// Opération éventuellement consistante
case class EventuallyConsistentOperation(
  id: OperationId,
  payload: Json,
  timestamp: Instant,
  version: Version,
  dependencies: Set[OperationId]
) {

  def applyTo(state: ApplicationState): ApplicationState = {
    // Application de l'opération à l'état local
    // La cohérence sera atteinte plus tard via la réconciliation
    state.applyOperation(this)
  }
}
```

#### Event Sourcing comme fondation

```scala
// Pattern Event Sourcing
sealed trait DomainEvent {
  def aggregateId: AggregateId
  def version: Long
  def timestamp: Instant
}

case class AccountOpened(
  aggregateId: AccountId,
  version: Long = 1,
  timestamp: Instant,
  owner: ClientId,
  currency: Currency
) extends DomainEvent

case class FundsDeposited(
  aggregateId: AccountId,
  version: Long,
  timestamp: Instant,
  amount: BigDecimal,
  source: DepositSource
) extends DomainEvent

case class FundsWithdrawn(
  aggregateId: AccountId,
  version: Long,
  timestamp: Instant,
  amount: BigDecimal,
  destination: WithdrawalDestination
) extends DomainEvent

// Aggregate avec Event Sourcing
class AccountAggregate(accountId: AccountId) extends PersistentActor {

  private var state = AccountState.empty

  override def persistenceId: String = s"account-$accountId"

  def receiveCommand: Receive = {
    case DepositFunds(amount, source) =>
      val event = FundsDeposited(accountId, state.version + 1, Instant.now(), amount, source)
      persist(event) { evt =>
        updateState(evt)
        sender() ! FundsDepositedAck(amount)
      }

    case WithdrawFunds(amount, destination) =>
      if (state.balance >= amount) {
        val event = FundsWithdrawn(accountId, state.version + 1, Instant.now(), amount, destination)
        persist(event) { evt =>
          updateState(evt)
          sender() ! FundsWithdrawnAck(amount)
        }
      } else {
        sender() ! InsufficientFundsError(amount, state.balance)
      }
  }

  def receiveRecover: Receive = {
    case event: DomainEvent => updateState(event)
  }

  private def updateState(event: DomainEvent): Unit = {
    state = state.applyEvent(event)
  }
}
```

### CQRS : séparation des responsabilités

#### Command Query Responsibility Segregation

```scala
// Séparation Command/Query
sealed trait AccountCommand
case class OpenAccount(owner: ClientId, currency: Currency) extends AccountCommand
case class Deposit(amount: BigDecimal) extends AccountCommand
case class Withdraw(amount: BigDecimal) extends AccountCommand

sealed trait AccountQuery
case object GetBalance extends AccountQuery
case object GetTransactionHistory extends AccountQuery
case class GetTransactions(from: Instant, to: Instant) extends AccountQuery

// Modèle de commandes (write model)
class AccountCommandProcessor extends PersistentActor {

  private var state = AccountState.empty

  def receiveCommand: Receive = {
    case cmd: AccountCommand =>
      processCommand(cmd) match {
        case Right(events) =>
          persistAll(events) { event =>
            updateState(event)
            sender() ! CommandProcessed(cmd)
          }
        case Left(error) =>
          sender() ! CommandRejected(cmd, error)
      }
  }

  private def processCommand(cmd: AccountCommand): Either[DomainError, List[DomainEvent]] = cmd match {
    case OpenAccount(owner, currency) =>
      if (state.status == AccountStatus.Closed)
        Right(List(AccountOpened(owner, currency)))
      else
        Left(AccountAlreadyExists)

    case Deposit(amount) =>
      Right(List(FundsDeposited(amount)))

    case Withdraw(amount) =>
      if (state.balance >= amount)
        Right(List(FundsWithdrawn(amount)))
      else
        Left(InsufficientFunds)
  }
}

// Modèle de requêtes (read model)
class AccountQueryProcessor extends Actor {

  private var readModel = AccountReadModel.empty

  def receive: Receive = {
    case GetBalance =>
      sender() ! BalanceResponse(readModel.balance)

    case GetTransactionHistory =>
      sender() ! TransactionHistoryResponse(readModel.transactions)

    case event: DomainEvent =>
      // Mise à jour du modèle de lecture
      readModel = readModel.applyEvent(event)
  }
}
```

### Saga Pattern : cohérence distribuée

#### Gestion des transactions distribuées

```scala
// Pattern Saga pour les transferts interbancaires
case class TransferSaga(
  sagaId: SagaId,
  fromBank: BankId,
  toBank: BankId,
  amount: BigDecimal,
  currency: Currency,
  steps: List[SagaStep],
  status: SagaStatus
)

sealed trait SagaStep {
  def stepId: StepId
  def operation: DistributedOperation
  def compensation: CompensationOperation
}

case class DebitStep(
  stepId: StepId,
  accountId: AccountId,
  amount: BigDecimal
) extends SagaStep {
  val operation = DebitAccount(accountId, amount)
  val compensation = CreditAccount(accountId, amount)
}

case class CreditStep(
  stepId: StepId,
  accountId: AccountId,
  amount: BigDecimal
) extends SagaStep {
  val operation = CreditAccount(accountId, amount)
  val compensation = DebitAccount(accountId, amount)
}

// Orchestrateur de saga
class SagaOrchestrator extends Actor {

  private var activeSagas = Map[SagaId, TransferSaga]()

  def receive: Receive = {
    case InitiateTransfer(transfer) =>
      val saga = createTransferSaga(transfer)
      activeSagas += (saga.sagaId -> saga)
      executeNextStep(saga)

    case StepCompleted(sagaId, stepId) =>
      activeSagas.get(sagaId).foreach { saga =>
        val updatedSaga = saga.completeStep(stepId)
        if (updatedSaga.isCompleted) {
          activeSagas -= sagaId
          sender() ! TransferCompleted(sagaId)
        } else {
          executeNextStep(updatedSaga)
        }
      }

    case StepFailed(sagaId, stepId, error) =>
      activeSagas.get(sagaId).foreach { saga =>
        // Compensation automatique
        compensateFailedSaga(saga, stepId)
        activeSagas -= sagaId
        sender() ! TransferFailed(sagaId, error)
      }
  }

  private def compensateFailedSaga(saga: TransferSaga, failedStepId: StepId): Unit = {
    // Exécuter les compensations dans l'ordre inverse
    val stepsToCompensate = saga.steps.takeWhile(_.stepId != failedStepId).reverse
    stepsToCompensate.foreach(step => executeCompensation(step))
  }
}
```

### Choix architecturaux : quand utiliser quoi

#### ACID pour les opérations critiques

```scala
// Utiliser ACID pour les transferts intra-bancaires
object CriticalOperations {

  def processCriticalTransfer[F[_]: Sync](
    transfer: BankTransfer
  )(implicit db: Database[F]): F[TransferResult] = {

    // ACID garantit la cohérence immédiate
    db.withTransaction(Serializable) {
      for {
        // Débit atomique
        _ <- debitAccount(transfer.fromAccount, transfer.amount)

        // Crédit atomique
        _ <- creditAccount(transfer.toAccount, transfer.amount)

        // Enregistrement de l'audit
        _ <- recordAuditLog(transfer)

      } yield TransferSuccess(transfer.id)
    }
  }
}
```

#### Eventual Consistency pour l'évolutivité

```scala
// Utiliser Eventual Consistency pour les données analytiques
object AnalyticsOperations {

  def updatePortfolioAnalytics[F[_]: Async](
    portfolioUpdate: PortfolioUpdate
  )(implicit eventBus: EventBus[F]): F[Unit] = {

    // Publication d'événement pour cohérence éventuelle
    eventBus.publish(PortfolioChanged(portfolioUpdate)).flatMap { _ =>

      // Mise à jour asynchrone des analytics
      // La cohérence sera atteinte via les projections
      updateRiskMetrics(portfolioUpdate) *>
      updatePerformanceMetrics(portfolioUpdate) *>
      updateComplianceReports(portfolioUpdate)
    }
  }
}
```

### Monitoring et observabilité

#### Métriques de cohérence

```scala
// Monitoring de la cohérence
case class ConsistencyMetrics(
  totalOperations: Long,
  consistentOperations: Long,
  inconsistentOperations: Long,
  averageInconsistencyWindow: Duration,
  maxInconsistencyWindow: Duration
)

class ConsistencyMonitor extends Actor {

  private var metrics = ConsistencyMetrics.empty

  def receive: Receive = {
    case OperationExecuted(operationId, consistencyLag) =>
      metrics = metrics.recordOperation(consistencyLag)

      // Alert si la fenêtre d'incohérence est trop grande
      if (consistencyLag > 30.seconds) {
        alertConsistencyIssue(operationId, consistencyLag)
      }

    case GetConsistencyMetrics =>
      sender() ! metrics
  }
}
```

### Conclusion : L'équilibre délicat

ACID et Eventual Consistency ne sont pas des ennemis ; ce sont des outils complémentaires dans la boîte à outils de l'architecte bancaire.

- **ACID** garantit la sécurité absolue pour les opérations critiques où l'incohérence serait ruineuse
- **Eventual Consistency** permet l'évolutivité massive pour les systèmes qui peuvent tolérer des fenêtres d'incohérence contrôlées

Scala, avec son écosystème Akka, permet de naviguer entre ces deux mondes :
- **Acteurs** pour la cohérence locale
- **Event Sourcing** pour la cohérence temporelle
- **CQRS** pour séparer les préoccupations
- **Saga** pour la cohérence distribuée

Le choix dépend du contexte métier : la criticité des données, les exigences de performance, les contraintes réglementaires. Mais quelle que soit l'approche choisie, Scala fournit les abstractions pour l'implémenter avec élégance et sécurité.

Dans les chapitres suivants, nous verrons comment ces principes s'appliquent aux architectures CQRS et Event Sourcing dans les systèmes bancaires modernes.
