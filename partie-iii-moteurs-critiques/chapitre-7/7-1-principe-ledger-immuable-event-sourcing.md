# 7.1. Principe d'un ledger immuable (Event Sourcing)

## La mémoire infaillible : quand l'histoire devient la source de vérité

Imaginez un instant une bibliothèque antique où chaque parchemin raconte fidèlement les événements passés, sans jamais pouvoir être modifié ou effacé. Cette collection immuable de récits constitue la seule source de vérité sur l'histoire. Dans les systèmes financiers, le ledger immuable joue exactement ce rôle : un registre infalsifiable des transactions qui garantit l'intégrité des échanges financiers.

Event Sourcing transforme cette vision philosophique en réalité technique, permettant de reconstruire l'état du système à partir d'une séquence immuable d'événements, offrant auditabilité complète et résilience sans égale.

### Architecture Event Sourcing

Voici comment fonctionne l'Event Sourcing dans un système bancaire :

```mermaid
graph LR
    subgraph "Command Side"
        Command[Command<br/>Deposit/Withdraw]
        Handler[Command Handler]
        Aggregate[Account Aggregate]
        EventStore[(Event Store)]
    end
    
    subgraph "Query Side"
        ReadModel[(Read Model<br/>Account View)]
        Query[Query Handler]
        API[API Endpoint]
    end
    
    subgraph "Projection"
        Projector[Event Projector]
    end
    
    Command --> Handler
    Handler --> Aggregate
    Aggregate --> EventStore
    EventStore --> Projector
    Projector --> ReadModel
    Query --> ReadModel
    API --> Query
```

**Formule de reconstruction d'état :**
```
État actuel = État initial + Σ(Événements appliqués)
```

> ✓ **Bonnes pratiques** : Utilisez des snapshots périodiques pour éviter de rejouer tous les événements à chaque fois.

### Les fondements de l'immuabilité financière

#### Pourquoi l'immuabilité est critique en finance

```scala
// Les problèmes de la mutabilité dans les systèmes financiers
object MutabilityProblems {

  // Problème 1 : Perte d'auditabilité
  class MutableAccount(var balance: BigDecimal) {
    def debit(amount: BigDecimal): Unit = {
      balance -= amount
      // L'ancienne valeur est perdue à jamais !
      // Impossible de savoir qui, quand, pourquoi
    }

    def credit(amount: BigDecimal): Unit = {
      balance += amount
      // Même problème
    }
  }

  // Problème 2 : États inconsistants
  class MutableLedger {
    private var transactions = List[Transaction]()

    def addTransaction(tx: Transaction): Unit = {
      transactions = tx :: transactions
      // Que se passe-t-il si le système plante ici ?
      // Transaction ajoutée mais pas persistée ?
      updateAccountBalances(tx)
    }

    def updateAccountBalances(tx: Transaction): Unit = {
      // Mise à jour des soldes
      // Que se passe-t-il en cas d'erreur ici ?
      // Transactions persistées mais soldes incorrects ?
    }
  }

  // Problème 3 : Concurrence et conditions de course
  class ConcurrentMutableLedger {
    private var accounts = Map[AccountId, BigDecimal]()

    def transfer(from: AccountId, to: AccountId, amount: BigDecimal): Unit = {
      // Lecture des soldes actuels
      val fromBalance = accounts.getOrElse(from, 0.0)
      val toBalance = accounts.getOrElse(to, 0.0)

      // Vérification des fonds
      if (fromBalance >= amount) {
        // Mise à jour (non atomique !)
        accounts = accounts + (from -> (fromBalance - amount))
        accounts = accounts + (to -> (toBalance + amount))

        // Entre ces deux lignes, un autre thread peut lire un état incohérent !
      }
    }
  }
}

// La solution : immuabilité et Event Sourcing
object ImmutableLedger {

  // Événements immuables
  sealed trait LedgerEvent {
    def eventId: EventId
    def aggregateId: AggregateId
    def timestamp: Instant
    def version: Long
  }

  case class AccountOpened(
    eventId: EventId,
    aggregateId: AccountId,
    owner: ClientId,
    currency: Currency,
    timestamp: Instant = Instant.now(),
    version: Long = 1
  ) extends LedgerEvent

  case class FundsDeposited(
    eventId: EventId,
    aggregateId: AccountId,
    amount: BigDecimal,
    source: DepositSource,
    timestamp: Instant = Instant.now(),
    version: Long
  ) extends LedgerEvent

  case class FundsWithdrawn(
    eventId: EventId,
    aggregateId: AccountId,
    amount: BigDecimal,
    destination: WithdrawalDestination,
    timestamp: Instant = Instant.now(),
    version: Long
  ) extends LedgerEvent

  case class TransferExecuted(
    eventId: EventId,
    aggregateId: TransferId,
    fromAccount: AccountId,
    toAccount: AccountId,
    amount: BigDecimal,
    currency: Currency,
    timestamp: Instant = Instant.now(),
    version: Long = 1
  ) extends LedgerEvent

  // État reconstitué depuis les événements
  case class AccountState(
    accountId: AccountId,
    owner: ClientId,
    currency: Currency,
    balance: BigDecimal,
    status: AccountStatus,
    openedAt: Instant,
    lastUpdated: Instant,
    version: Long
  ) {
    def applyEvent(event: LedgerEvent): AccountState = event match {
      case AccountOpened(_, _, owner, currency, timestamp, _) =>
        copy(
          owner = owner,
          currency = currency,
          openedAt = timestamp,
          lastUpdated = timestamp,
          status = AccountStatus.Active
        )

      case FundsDeposited(_, _, amount, _, timestamp, _) =>
        copy(
          balance = balance + amount,
          lastUpdated = timestamp,
          version = version + 1
        )

      case FundsWithdrawn(_, _, amount, _, timestamp, _) =>
        copy(
          balance = balance - amount,
          lastUpdated = timestamp,
          version = version + 1
        )

      case _ => this // Événements non liés à ce compte
    }
  }

  // Avantages immédiats :
  // ✓ Auditabilité complète : chaque changement est tracé
  // ✓ Rejouabilité : reconstruction parfaite de l'état
  // ✓ Immuabilité : les événements ne peuvent pas être modifiés
  // ✓ Cohérence temporelle : ordre des événements préservé
}
```

#### Architecture d'un ledger basé sur les événements

```scala
// Architecture complète du ledger immuable
object ImmutableLedgerArchitecture {

  // Store d'événements
  trait EventStore[F[_]] {
    def saveEvents(aggregateId: AggregateId, events: List[LedgerEvent], expectedVersion: Long): F[Unit]
    def getEvents(aggregateId: AggregateId): F[List[LedgerEvent]]
    def getEventsFromVersion(aggregateId: AggregateId, fromVersion: Long): F[List[LedgerEvent]]
    def getAllEvents: F[List[LedgerEvent]] // Pour rejouer tout le système
  }

  // Agrégat avec Event Sourcing
  class AccountAggregate(accountId: AccountId)(implicit eventStore: EventStore[IO]) {

    private var state: AccountState = AccountState.empty(accountId)
    private var uncommittedEvents = List[LedgerEvent]()

    // Reconstitution depuis l'historique
    def initialize(): IO[Unit] = {
      for {
        events <- eventStore.getEvents(accountId)
        _ <- IO {
          state = events.foldLeft(state)((s, e) => s.applyEvent(e))
        }
      } yield ()
    }

    // Commandes métier
    def deposit(amount: BigDecimal, source: DepositSource): IO[Either[DomainError, Unit]] = {
      if (amount <= 0) {
        IO.pure(Left(InvalidAmount(amount)))
      } else {
        val event = FundsDeposited(
          eventId = EventId.generate(),
          aggregateId = accountId,
          amount = amount,
          source = source,
          version = state.version + 1
        )

        IO {
          uncommittedEvents = event :: uncommittedEvents
          state = state.applyEvent(event)
        }.as(Right(()))
      }
    }

    def withdraw(amount: BigDecimal, destination: WithdrawalDestination): IO[Either[DomainError, Unit]] = {
      if (amount <= 0) {
        IO.pure(Left(InvalidAmount(amount)))
      } else if (state.balance < amount) {
        IO.pure(Left(InsufficientFunds(amount, state.balance)))
      } else {
        val event = FundsWithdrawn(
          eventId = EventId.generate(),
          aggregateId = accountId,
          amount = amount,
          destination = destination,
          version = state.version + 1
        )

        IO {
          uncommittedEvents = event :: uncommittedEvents
          state = state.applyEvent(event)
        }.as(Right(()))
      }
    }

    // Commit des événements
    def commit(): IO[Unit] = {
      val eventsToCommit = uncommittedEvents.reverse
      for {
        _ <- eventStore.saveEvents(accountId, eventsToCommit, state.version - eventsToCommit.size)
        _ <- IO {
          uncommittedEvents = List()
        }
      } yield ()
    }

    // Lecture de l'état actuel
    def getState: AccountState = state

    // Événements non committés (pour les tests)
    def getUncommittedEvents: List[LedgerEvent] = uncommittedEvents
  }

  // Repository basé sur Event Sourcing
  class EventSourcedAccountRepository[F[_]: Async](
    eventStore: EventStore[F]
  ) extends AccountRepository[F] {

    private val cache = mutable.Map[AccountId, AccountAggregate]()

    override def getAccount(accountId: AccountId): F[Option[AccountState]] = {
      getOrCreateAggregate(accountId).map(agg => Some(agg.getState))
    }

    override def saveAccount(account: AccountState): F[Unit] = {
      // Les sauvegardes se font via les agrégats
      Async[F].unit
    }

    private def getOrCreateAggregate(accountId: AccountId): F[AccountAggregate] = {
      cache.get(accountId) match {
        case Some(aggregate) =>
          Async[F].pure(aggregate)
        case None =>
          for {
            aggregate <- Async[F].delay(new AccountAggregate(accountId))
            _ <- aggregate.initialize()
            _ <- Async[F].delay(cache.put(accountId, aggregate))
          } yield aggregate
      }
    }
  }
}
```

### Persistance des événements

#### Store d'événements distribué et résilient

```scala
// Implémentation du store d'événements avec Cassandra
class CassandraEventStore[F[_]: Async](
  session: CassandraSession,
  keyspace: String
)(implicit cs: ContextShift[F]) extends EventStore[F] {

  // Schéma Cassandra optimisé pour Event Sourcing
  /*
  CREATE TABLE banking_events (
    aggregate_id text,
    version bigint,
    event_id text,
    event_type text,
    event_data text,  // JSON sérialisé
    timestamp timestamp,
    PRIMARY KEY ((aggregate_id), version)
  ) WITH CLUSTERING ORDER BY (version ASC);
  */

  override def saveEvents(
    aggregateId: AggregateId,
    events: List[LedgerEvent],
    expectedVersion: Long
  ): F[Unit] = {

    val batchStatements = events.zipWithIndex.map { case (event, index) =>
      val version = expectedVersion + index + 1

      // Vérification de version pour éviter les conflits
      if (index == 0) {
        // Pour le premier événement, vérification de l'absence de version
        s"""
        INSERT INTO $keyspace.banking_events
        (aggregate_id, version, event_id, event_type, event_data, timestamp)
        VALUES (?, ?, ?, ?, ?, ?)
        IF NOT EXISTS
        """.stripMargin
      } else {
        // Pour les suivants, insertion normale
        s"""
        INSERT INTO $keyspace.banking_events
        (aggregate_id, version, event_id, event_type, event_data, timestamp)
        VALUES (?, ?, ?, ?, ?, ?)
        """.stripMargin
      }
    }

    // Exécution en batch pour l'atomicité
    val batch = BatchStatement.builder(DefaultBatchType.UNLOGGED)
    events.zipWithIndex.foreach { case (event, index) =>
      val version = expectedVersion + index + 1
      val stmt = session.prepare(batchStatements(index)).bind(
        aggregateId.value,
        version.asInstanceOf[AnyRef],
        event.eventId.value,
        event.getClass.getSimpleName,
        serializeEvent(event),
        event.timestamp.asInstanceOf[AnyRef]
      )
      batch.add(stmt)
    }

    Async[F].fromFuture(Async[F].delay(session.executeAsync(batch.build()).toCompletableFuture)).void
  }

  override def getEvents(aggregateId: AggregateId): F[List[LedgerEvent]] = {
    val query = s"SELECT event_data FROM $keyspace.banking_events WHERE aggregate_id = ? ORDER BY version ASC"

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query, aggregateId.value).toCompletableFuture)
      )
      events <- Async[F].delay {
        val iterator = resultSet.iterator()
        val events = mutable.ListBuffer[LedgerEvent]()
        while (iterator.hasNext()) {
          val row = iterator.next()
          val eventData = row.getString("event_data")
          events += deserializeEvent(eventData)
        }
        events.toList
      }
    } yield events
  }

  override def getEventsFromVersion(aggregateId: AggregateId, fromVersion: Long): F[List[LedgerEvent]] = {
    val query = s"SELECT event_data FROM $keyspace.banking_events WHERE aggregate_id = ? AND version >= ? ORDER BY version ASC"

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query, aggregateId.value, fromVersion.asInstanceOf[AnyRef]).toCompletableFuture)
      )
      events <- Async[F].delay {
        val iterator = resultSet.iterator()
        val events = mutable.ListBuffer[LedgerEvent]()
        while (iterator.hasNext()) {
          val row = iterator.next()
          val eventData = row.getString("event_data")
          events += deserializeEvent(eventData)
        }
        events.toList
      }
    } yield events
  }

  override def getAllEvents: F[List[LedgerEvent]] = {
    val query = s"SELECT event_data FROM $keyspace.banking_events LIMIT 1000000 ALLOW FILTERING"

    for {
      resultSet <- Async[F].fromFuture(
        Async[F].delay(session.executeAsync(query).toCompletableFuture)
      )
      events <- Async[F].delay {
        val iterator = resultSet.iterator()
        val events = mutable.ListBuffer[LedgerEvent]()
        while (iterator.hasNext()) {
          val row = iterator.next()
          val eventData = row.getString("event_data")
          events += deserializeEvent(eventData)
        }
        events.toList
      }
    } yield events
  }

  // Sérialisation JSON des événements
  private def serializeEvent(event: LedgerEvent): String = {
    // Utilisation de Circe pour la sérialisation typesafe
    event.asJson.noSpaces
  }

  private def deserializeEvent(json: String): LedgerEvent = {
    // Désérialisation basée sur le type
    val jsonObj = parse(json).right.get.asObject.get
    val eventType = jsonObj("event_type").get.asString.get

    eventType match {
      case "AccountOpened" => decode[AccountOpened](json).right.get
      case "FundsDeposited" => decode[FundsDeposited](json).right.get
      case "FundsWithdrawn" => decode[FundsWithdrawn](json).right.get
      case "TransferExecuted" => decode[TransferExecuted](json).right.get
      case _ => throw new IllegalArgumentException(s"Unknown event type: $eventType")
    }
  }
}
```

### Projections et vues matérialisées

#### Construction de vues à partir des événements

```scala
// Système de projections pour créer des vues matérialisées
object LedgerProjections {

  // Projection pour les soldes de compte
  class AccountBalanceProjection(eventStore: EventStore[IO]) {

    private val balances = mutable.Map[AccountId, BigDecimal]()

    def initialize(): IO[Unit] = {
      for {
        allEvents <- eventStore.getAllEvents
        _ <- IO {
          balances.clear()
          allEvents.foreach(processEvent)
        }
      } yield ()
    }

    def getBalance(accountId: AccountId): Option[BigDecimal] = {
      balances.get(accountId)
    }

    def getAllBalances: Map[AccountId, BigDecimal] = {
      balances.toMap
    }

    private def processEvent(event: LedgerEvent): Unit = {
      event match {
        case FundsDeposited(_, accountId, amount, _, _, _) =>
          val current = balances.getOrElse(accountId, BigDecimal(0))
          balances.put(accountId, current + amount)

        case FundsWithdrawn(_, accountId, amount, _, _, _) =>
          val current = balances.getOrElse(accountId, BigDecimal(0))
          balances.put(accountId, current - amount)

        case TransferExecuted(_, _, fromAccount, toAccount, amount, _, _, _) =>
          val fromCurrent = balances.getOrElse(fromAccount, BigDecimal(0))
          val toCurrent = balances.getOrElse(toAccount, BigDecimal(0))
          balances.put(fromAccount, fromCurrent - amount)
          balances.put(toAccount, toCurrent + amount)

        case _ => // Autres événements ignorés pour cette projection
      }
    }
  }

  // Projection pour l'historique des transactions
  class TransactionHistoryProjection(eventStore: EventStore[IO]) {

    private val histories = mutable.Map[AccountId, List[TransactionRecord]]()

    def initialize(): IO[Unit] = {
      for {
        allEvents <- eventStore.getAllEvents
        _ <- IO {
          histories.clear()
          allEvents.foreach(processEvent)
        }
      } yield ()
    }

    def getTransactionHistory(accountId: AccountId): List[TransactionRecord] = {
      histories.getOrElse(accountId, List.empty)
    }

    private def processEvent(event: LedgerEvent): Unit = {
      event match {
        case FundsDeposited(eventId, accountId, amount, source, timestamp, _) =>
          addTransaction(accountId, TransactionRecord(
            transactionId = TransactionId(eventId.value),
            accountId = accountId,
            amount = amount,
            transactionType = Deposit,
            counterparty = None,
            description = s"Dépôt depuis ${source.toString}",
            timestamp = timestamp
          ))

        case FundsWithdrawn(eventId, accountId, amount, destination, timestamp, _) =>
          addTransaction(accountId, TransactionRecord(
            transactionId = TransactionId(eventId.value),
            accountId = accountId,
            amount = -amount, // Négatif pour les débits
            transactionType = Withdrawal,
            counterparty = None,
            description = s"Retrait vers ${destination.toString}",
            timestamp = timestamp
          ))

        case TransferExecuted(eventId, transferId, fromAccount, toAccount, amount, _, timestamp, _) =>
          // Transaction de débit
          addTransaction(fromAccount, TransactionRecord(
            transactionId = transferId,
            accountId = fromAccount,
            amount = -amount,
            transactionType = Transfer,
            counterparty = Some(toAccount),
            description = s"Virement vers ${toAccount.value}",
            timestamp = timestamp
          ))

          // Transaction de crédit
          addTransaction(toAccount, TransactionRecord(
            transactionId = transferId,
            accountId = toAccount,
            amount = amount,
            transactionType = Transfer,
            counterparty = Some(fromAccount),
            description = s"Virement depuis ${fromAccount.value}",
            timestamp = timestamp
          ))

        case _ =>
      }
    }

    private def addTransaction(accountId: AccountId, record: TransactionRecord): Unit = {
      val current = histories.getOrElse(accountId, List.empty)
      histories.put(accountId, record :: current)
    }
  }

  // Projection temps réel avec Akka Streams
  class RealTimeProjection(eventStream: Source[LedgerEvent, NotUsed]) {

    private val balances = mutable.Map[AccountId, BigDecimal]()
    private val histories = mutable.Map[AccountId, List[TransactionRecord]]()

    def start(): Unit = {
      eventStream
        .runForeach { event =>
          updateProjections(event)
        }
    }

    def getBalance(accountId: AccountId): Option[BigDecimal] = {
      balances.get(accountId)
    }

    def getTransactionHistory(accountId: AccountId): List[TransactionRecord] = {
      histories.getOrElse(accountId, List.empty)
    }

    private def updateProjections(event: LedgerEvent): Unit = {
      // Mise à jour des soldes
      event match {
        case FundsDeposited(_, accountId, amount, _, _, _) =>
          val current = balances.getOrElse(accountId, BigDecimal(0))
          balances.put(accountId, current + amount)

        case FundsWithdrawn(_, accountId, amount, _, _, _) =>
          val current = balances.getOrElse(accountId, BigDecimal(0))
          balances.put(accountId, current - amount)

        case TransferExecuted(_, _, fromAccount, toAccount, amount, _, _, _) =>
          val fromCurrent = balances.getOrElse(fromAccount, BigDecimal(0))
          val toCurrent = balances.getOrElse(toAccount, BigDecimal(0))
          balances.put(fromAccount, fromCurrent - amount)
          balances.put(toAccount, toCurrent + amount)

        case _ =>
      }

      // Mise à jour des historiques
      val record = createTransactionRecord(event)
      record.foreach { r =>
        val current = histories.getOrElse(r.accountId, List.empty)
        histories.put(r.accountId, r :: current)
      }
    }

    private def createTransactionRecord(event: LedgerEvent): Option[TransactionRecord] = {
      // Logique de création des enregistrements de transaction
      event match {
        case FundsDeposited(eventId, accountId, amount, source, timestamp, _) =>
          Some(TransactionRecord(
            transactionId = TransactionId(eventId.value),
            accountId = accountId,
            amount = amount,
            transactionType = Deposit,
            counterparty = None,
            description = s"Dépôt depuis ${source.toString}",
            timestamp = timestamp
          ))

        case FundsWithdrawn(eventId, accountId, amount, destination, timestamp, _) =>
          Some(TransactionRecord(
            transactionId = TransactionId(eventId.value),
            accountId = accountId,
            amount = -amount,
            transactionType = Withdrawal,
            counterparty = None,
            description = s"Retrait vers ${destination.toString}",
            timestamp = timestamp
          ))

        case TransferExecuted(eventId, transferId, fromAccount, toAccount, amount, _, timestamp, _) =>
          Some(TransactionRecord(
            transactionId = transferId,
            accountId = fromAccount,
            amount = -amount,
            transactionType = Transfer,
            counterparty = Some(toAccount),
            description = s"Virement vers ${toAccount.value}",
            timestamp = timestamp
          ))

        case _ => None
      }
    }
  }
}
```

### Snapshots pour les performances

#### Stratégies de snapshot optimisées

```scala
// Système de snapshots pour optimiser la reconstitution
object SnapshotManagement {

  case class AccountSnapshot(
    accountId: AccountId,
    state: AccountState,
    snapshotVersion: Long,
    timestamp: Instant
  )

  // Store de snapshots
  trait SnapshotStore[F[_]] {
    def saveSnapshot(snapshot: AccountSnapshot): F[Unit]
    def getLatestSnapshot(accountId: AccountId): F[Option[AccountSnapshot]]
    def getSnapshots(accountId: AccountId): F[List[AccountSnapshot]]
  }

  // Stratégies de snapshot
  sealed trait SnapshotStrategy
  case class EventCountBased(threshold: Int) extends SnapshotStrategy
  case class TimeBased(interval: Duration) extends SnapshotStrategy
  case class Hybrid(eventThreshold: Int, timeInterval: Duration) extends SnapshotStrategy

  // Gestionnaire de snapshots intelligent
  class IntelligentSnapshotManager[F[_]: Async](
    eventStore: EventStore[F],
    snapshotStore: SnapshotStore[F],
    strategy: SnapshotStrategy
  ) {

    def shouldSnapshot(aggregateId: AggregateId, currentVersion: Long, lastSnapshotVersion: Option[Long]): F[Boolean] = {
      strategy match {
        case EventCountBased(threshold) =>
          val eventsSinceLastSnapshot = currentVersion - lastSnapshotVersion.getOrElse(0L)
          Async[F].pure(eventsSinceLastSnapshot >= threshold)

        case TimeBased(interval) =>
          for {
            latestSnapshot <- snapshotStore.getLatestSnapshot(aggregateId)
            shouldSnapshot <- Async[F].pure {
              latestSnapshot.forall { snapshot =>
                Instant.now().isAfter(snapshot.timestamp.plus(interval))
              }
            }
          } yield shouldSnapshot

        case Hybrid(eventThreshold, timeInterval) =>
          for {
            eventBased <- shouldSnapshot(aggregateId, currentVersion, lastSnapshotVersion)(EventCountBased(eventThreshold))
            timeBased <- shouldSnapshot(aggregateId, currentVersion, lastSnapshotVersion)(TimeBased(timeInterval))
          } yield eventBased || timeBased
      }
    }

    def createSnapshot(aggregateId: AggregateId, currentState: AccountState): F[AccountSnapshot] = {
      Async[F].pure {
        AccountSnapshot(
          accountId = aggregateId,
          state = currentState,
          snapshotVersion = currentState.version,
          timestamp = Instant.now()
        )
      }
    }

    def saveSnapshot(snapshot: AccountSnapshot): F[Unit] = {
      snapshotStore.saveSnapshot(snapshot)
    }
  }

  // Reconstitution optimisée avec snapshots
  class SnapshotBasedAggregateRebuilder[F[_]: Async](
    eventStore: EventStore[F],
    snapshotStore: SnapshotStore[F]
  ) {

    def rebuildAggregate(aggregateId: AggregateId): F[AccountState] = {
      for {
        latestSnapshot <- snapshotStore.getLatestSnapshot(aggregateId)

        events <- latestSnapshot match {
          case Some(snapshot) =>
            // Recharger depuis le snapshot + événements récents
            eventStore.getEventsFromVersion(aggregateId, snapshot.snapshotVersion + 1)
              .map(events => (snapshot.state, events))

          case None =>
            // Aucun snapshot, recharger depuis le début
            eventStore.getEvents(aggregateId)
              .map(events => (AccountState.empty(aggregateId), events))
        }

        finalState = events._2.foldLeft(events._1)((state, event) => state.applyEvent(event))

      } yield finalState
    }
  }

  // Nettoyage automatique des anciens snapshots
  class SnapshotCleanupManager[F[_]: Async](
    snapshotStore: SnapshotStore[F],
    retentionPolicy: RetentionPolicy
  ) {

    def cleanupOldSnapshots(): F[Unit] = {
      retentionPolicy match {
        case CountBased(maxSnapshots) =>
          cleanupByCount(maxSnapshots)

        case TimeBased(maxAge) =>
          cleanupByAge(maxAge)

        case Hybrid(maxCount, maxAge) =>
          cleanupByCount(maxCount) *> cleanupByAge(maxAge)
      }
    }

    private def cleanupByCount(maxSnapshots: Int): F[Unit] = {
      // Pour chaque agrégat, garder seulement les N snapshots les plus récents
      for {
        allSnapshots <- getAllSnapshotsGroupedByAggregate
        snapshotsToDelete = allSnapshots.flatMap { case (_, snapshots) =>
          if (snapshots.size > maxSnapshots) {
            snapshots.sortBy(_.timestamp).take(snapshots.size - maxSnapshots)
          } else {
            List.empty
          }
        }
        _ <- deleteSnapshots(snapshotsToDelete)
      } yield ()
    }

    private def cleanupByAge(maxAge: Duration): F[Unit] = {
      val cutoffDate = Instant.now().minus(maxAge)

      for {
        oldSnapshots <- getSnapshotsOlderThan(cutoffDate)
        _ <- deleteSnapshots(oldSnapshots)
      } yield ()
    }

    // Implémentation des méthodes utilitaires...
  }
}
```

### Auditabilité et conformité

#### Preuves cryptographiques des événements

```scala
// Chaînage cryptographique des événements pour l'immuabilité
object CryptographicIntegrity {

  case class HashedEvent(
    event: LedgerEvent,
    previousHash: String,
    currentHash: String,
    signature: String
  )

  class CryptographicEventStore[F[_]: Async](
    underlyingStore: EventStore[F],
    keyPair: KeyPair
  ) extends EventStore[F] {

    private var lastHash: String = "0" * 64 // Hash initial

    override def saveEvents(aggregateId: AggregateId, events: List[LedgerEvent], expectedVersion: Long): F[Unit] = {
      val hashedEvents = createHashedEvents(events)

      // Sauvegarde avec les hashes cryptographiques
      underlyingStore.saveEvents(aggregateId, hashedEvents.map(_.event), expectedVersion)

      // Mise à jour du dernier hash pour le chaînage
      if (hashedEvents.nonEmpty) {
        lastHash = hashedEvents.last.currentHash
      }

      Async[F].unit
    }

    override def getEvents(aggregateId: AggregateId): F[List[LedgerEvent]] = {
      underlyingStore.getEvents(aggregateId)
    }

    override def getEventsFromVersion(aggregateId: AggregateId, fromVersion: Long): F[List[LedgerEvent]] = {
      underlyingStore.getEventsFromVersion(aggregateId, fromVersion)
    }

    override def getAllEvents: F[List[LedgerEvent]] = {
      underlyingStore.getAllEvents
    }

    private def createHashedEvents(events: List[LedgerEvent]): List[HashedEvent] = {
      events.scanLeft(HashedEvent(null, lastHash, "", "")) { (previous, event) =>
        val eventData = serializeEvent(event)
        val combinedData = previous.currentHash + eventData
        val currentHash = sha256(combinedData)
        val signature = sign(currentHash, keyPair.getPrivate)

        HashedEvent(event, previous.currentHash, currentHash, signature)
      }.tail // Supprimer l'élément initial
    }

    private def sha256(data: String): String = {
      val digest = MessageDigest.getInstance("SHA-256")
      digest.digest(data.getBytes("UTF-8")).map("%02x".format(_)).mkString
    }

    private def sign(data: String, privateKey: PrivateKey): String = {
      val signer = Signature.getInstance("SHA256withRSA")
      signer.initSign(privateKey)
      signer.update(data.getBytes("UTF-8"))
      Base64.getEncoder.encodeToString(signer.sign())
    }
  }

  // Vérification d'intégrité
  class IntegrityVerifier {

    def verifyChainIntegrity(events: List[HashedEvent], publicKey: PublicKey): Boolean = {
      events.forall { hashedEvent =>
        // Vérification du hash
        val expectedHash = sha256(hashedEvent.previousHash + serializeEvent(hashedEvent.event))
        val hashValid = expectedHash == hashedEvent.currentHash

        // Vérification de la signature
        val signatureValid = verifySignature(hashedEvent.currentHash, hashedEvent.signature, publicKey)

        hashValid && signatureValid
      }
    }

    private def verifySignature(data: String, signature: String, publicKey: PublicKey): Boolean = {
      try {
        val verifier = Signature.getInstance("SHA256withRSA")
        verifier.initVerify(publicKey)
        verifier.update(data.getBytes("UTF-8"))
        verifier.verify(Base64.getDecoder.decode(signature))
      } catch {
        case _: Exception => false
      }
    }
  }
}
```

Cette architecture de ledger immuable avec Event Sourcing transforme les systèmes financiers en mémoires infaillibles, capables de résister aux pannes, aux fraudes et aux erreurs tout en maintenant une auditabilité complète. Le chapitre suivant explorera l'implémentation d'un ledger append-only et les stratégies de snapshot.
