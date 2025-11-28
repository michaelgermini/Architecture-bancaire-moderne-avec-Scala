# 2.4. CQRS, Event Sourcing, Actor Model

## Les trois piliers de l'architecture réactive

Imaginez un instant une symphonie orchestrale où chaque section – cordes, cuivres, bois, percussions – joue sa partition indépendamment, mais s'harmonise parfaitement sous la direction du chef. CQRS, Event Sourcing et Actor Model sont ces sections musicales dans l'orchestre des systèmes bancaires modernes.

Ensemble, ils créent une architecture qui est à la fois flexible, évolutive et résiliente, permettant aux systèmes bancaires de gérer des complexités inimaginables avec les approches traditionnelles.

### CQRS : Séparation des écritures et lectures

#### Principe fondamental

```scala
// Séparation Command/Query Responsibility Segregation
sealed trait AccountCommand {
  def accountId: AccountId
}
case class OpenAccount(accountId: AccountId, owner: ClientId, currency: Currency) extends AccountCommand
case class DepositFunds(accountId: AccountId, amount: BigDecimal) extends AccountCommand
case class WithdrawFunds(accountId: AccountId, amount: BigDecimal) extends AccountCommand

sealed trait AccountQuery {
  def accountId: AccountId
}
case class GetAccountBalance(accountId: AccountId) extends AccountQuery
case class GetTransactionHistory(accountId: AccountId, from: Instant, to: Instant) extends AccountQuery
case class GetAccountDetails(accountId: AccountId) extends AccountQuery
```

#### Implémentation avec Akka

```scala
// Write Side : traitement des commandes
class AccountCommandActor(accountId: AccountId) extends PersistentActor {

  override def persistenceId: String = s"account-command-$accountId"

  private var state = AccountState.empty

  def receiveCommand: Receive = {
    case cmd: AccountCommand =>
      handleCommand(cmd) match {
        case Right(events) =>
          persistAll(events) { event =>
            state = state.applyEvent(event)
            // Publication vers le Read Side
            context.system.eventStream.publish(event)
            sender() ! CommandAccepted(cmd)
          }
        case Left(error) =>
          sender() ! CommandRejected(cmd, error)
      }
  }

  private def handleCommand(cmd: AccountCommand): Either[DomainError, List[DomainEvent]] = cmd match {
    case OpenAccount(id, owner, currency) if state.status == AccountStatus.Empty =>
      Right(List(AccountOpened(id, owner, currency)))

    case DepositFunds(id, amount) if amount > 0 =>
      Right(List(FundsDeposited(id, amount, Instant.now())))

    case WithdrawFunds(id, amount) if state.balance >= amount =>
      Right(List(FundsWithdrawn(id, amount, Instant.now())))

    case _ => Left(InvalidCommand)
  }

  def receiveRecover: Receive = {
    case event: DomainEvent => state = state.applyEvent(event)
  }
}

// Read Side : traitement des requêtes
class AccountQueryActor extends Actor {

  private var accountViews = Map[AccountId, AccountView]()

  override def preStart(): Unit = {
    // Souscription aux événements du domaine
    context.system.eventStream.subscribe(self, classOf[DomainEvent])
  }

  def receive: Receive = {
    case query: AccountQuery =>
      accountViews.get(query.accountId) match {
        case Some(view) => sender() ! queryResponse(query, view)
        case None => sender() ! AccountNotFound(query.accountId)
      }

    case event: DomainEvent =>
      // Mise à jour des vues de lecture
      val accountId = event.aggregateId
      val currentView = accountViews.getOrElse(accountId, AccountView.empty)
      val updatedView = currentView.applyEvent(event)
      accountViews = accountViews + (accountId -> updatedView)
  }

  private def queryResponse(query: AccountQuery, view: AccountView): AccountQueryResult = query match {
    case GetAccountBalance(_) => BalanceResponse(view.balance)
    case GetTransactionHistory(_, from, to) =>
      TransactionHistoryResponse(view.transactions.filter(tx => tx.timestamp >= from && tx.timestamp <= to))
    case GetAccountDetails(_) => AccountDetailsResponse(view)
  }
}
```

#### Avantages de CQRS dans la finance

```scala
// Optimisation des performances par séparation des préoccupations
object CQRSBenefits {

  // Write Model : optimisé pour la validation et la cohérence
  case class AccountWriteModel(
    accountId: AccountId,
    balance: BigDecimal,
    pendingOperations: List[PendingOperation],
    version: Long
  ) {
    def validateCommand(cmd: AccountCommand): Either[DomainError, List[DomainEvent]] = ???
  }

  // Read Model : optimisé pour les requêtes complexes
  case class AccountReadModel(
    accountId: AccountId,
    balance: BigDecimal,
    transactions: List[Transaction],
    monthlySummary: MonthlySummary,
    riskMetrics: RiskMetrics,
    lastUpdated: Instant
  ) {
    def calculateAverageBalance(period: Period): BigDecimal = ???
    def detectUnusualActivity(): List[UnusualActivity] = ???
  }
}
```

### Event Sourcing : l'histoire comme source de vérité

#### Principe : les événements comme source unique

```scala
// Hiérarchie des événements du domaine
sealed trait AccountEvent {
  def accountId: AccountId
  def version: Long
  def timestamp: Instant
}

case class AccountCreated(
  accountId: AccountId,
  owner: ClientId,
  currency: Currency,
  version: Long = 1,
  timestamp: Instant = Instant.now()
) extends AccountEvent

case class MoneyDeposited(
  accountId: AccountId,
  amount: BigDecimal,
  source: DepositSource,
  version: Long,
  timestamp: Instant = Instant.now()
) extends AccountEvent

case class MoneyWithdrawn(
  accountId: AccountId,
  amount: BigDecimal,
  destination: WithdrawalDestination,
  version: Long,
  timestamp: Instant = Instant.now()
) extends AccountEvent

// Store d'événements
trait EventStore[F[_]] {
  def saveEvents(aggregateId: AggregateId, events: List[DomainEvent], expectedVersion: Long): F[Unit]
  def getEvents(aggregateId: AggregateId): F[List[DomainEvent]]
  def getEventsFromVersion(aggregateId: AggregateId, fromVersion: Long): F[List[DomainEvent]]
}

// Aggregate reconstruit depuis les événements
class AccountAggregate(accountId: AccountId)(implicit eventStore: EventStore[IO]) {

  private var state: AccountState = AccountState.empty
  private var version: Long = 0

  // Reconstruction de l'état depuis l'historique
  def initialize(): IO[Unit] = {
    for {
      events <- eventStore.getEvents(accountId)
      _ <- IO {
        events.foreach { event =>
          state = state.applyEvent(event)
          version = event.version
        }
      }
    } yield ()
  }

  def handleCommand(command: AccountCommand): IO[Either[DomainError, List[AccountEvent]]] = {
    command match {
      case DepositFunds(amount, source) if amount > 0 =>
        val event = MoneyDeposited(accountId, amount, source, version + 1)
        IO(Right(List(event)))

      case WithdrawFunds(amount, dest) if state.balance >= amount =>
        val event = MoneyWithdrawn(accountId, amount, dest, version + 1)
        IO(Right(List(event)))

      case _ =>
        IO(Left(InvalidCommand))
    }
  }

  def applyEvents(events: List[AccountEvent]): IO[Unit] = {
    IO {
      events.foreach { event =>
        state = state.applyEvent(event)
        version = event.version
      }
    }
  }
}
```

#### Snapshots pour les performances

```scala
// Pattern Snapshot pour optimiser la reconstruction
case class AccountSnapshot(
  accountId: AccountId,
  state: AccountState,
  version: Long,
  timestamp: Instant
)

class SnapshotStore[F[_]] {
  def saveSnapshot(snapshot: AccountSnapshot): F[Unit]
  def getLatestSnapshot(accountId: AccountId): F[Option[AccountSnapshot]]
}

// Reconstruction optimisée avec snapshots
object AccountReconstruction {

  def reconstructAccount[F[_]: Monad](
    accountId: AccountId
  )(implicit eventStore: EventStore[F], snapshotStore: SnapshotStore[F]): F[AccountState] = {

    for {
      // Récupération du dernier snapshot
      snapshotOpt <- snapshotStore.getLatestSnapshot(accountId)

      // Récupération des événements depuis le snapshot
      events <- snapshotOpt match {
        case Some(snapshot) =>
          eventStore.getEventsFromVersion(accountId, snapshot.version + 1)
        case None =>
          eventStore.getEvents(accountId)
      }

      // Reconstruction de l'état
      initialState = snapshotOpt.map(_.state).getOrElse(AccountState.empty)
      finalState = events.foldLeft(initialState)((state, event) => state.applyEvent(event))

    } yield finalState
  }
}
```

### Actor Model : la concurrence sans verrouillage

#### Acteurs comme unités de calcul

```scala
// Hiérarchie des acteurs dans un système bancaire
sealed trait BankingActor
case object AccountManager extends BankingActor
case object TransactionProcessor extends BankingActor
case object RiskCalculator extends BankingActor
case object AuditLogger extends BankingActor

// Acteur principal du système bancaire
class BankingSystem extends Actor {

  // Création des acteurs enfants
  val accountManager = context.actorOf(AccountManager.props, "account-manager")
  val transactionProcessor = context.actorOf(TransactionProcessor.props, "transaction-processor")
  val riskCalculator = context.actorOf(RiskCalculator.props, "risk-calculator")
  val auditLogger = context.actorOf(AuditLogger.props, "audit-logger")

  def receive: Receive = {
    case bankingOperation: BankingOperation =>
      // Routage vers l'acteur approprié
      routeOperation(bankingOperation)
  }

  private def routeOperation(operation: BankingOperation): Unit = operation match {
    case accountOp: AccountOperation => accountManager.forward(accountOp)
    case transactionOp: TransactionOperation => transactionProcessor.forward(transactionOp)
    case riskOp: RiskOperation => riskCalculator.forward(riskOp)
    case auditOp: AuditOperation => auditLogger.forward(auditOp)
  }
}

// Acteur de gestion des comptes avec sharding
class AccountActor extends PersistentActor with ActorLogging {

  override def persistenceId: String = s"account-${self.path.name}"

  private var state = AccountState.empty

  def receiveCommand: Receive = {
    case Deposit(amount) =>
      val event = FundsDeposited(amount, Instant.now())
      persist(event) { evt =>
        state = state.applyEvent(evt)
        log.info(s"Deposited $amount to account ${self.path.name}")
        sender() ! DepositAccepted(amount)
      }

    case Withdraw(amount) if state.balance >= amount =>
      val event = FundsWithdrawn(amount, Instant.now())
      persist(event) { evt =>
        state = state.applyEvent(evt)
        log.info(s"Withdrawn $amount from account ${self.path.name}")
        sender() ! WithdrawalAccepted(amount)
      }

    case GetBalance =>
      sender() ! BalanceResponse(state.balance)
  }

  def receiveRecover: Receive = {
    case event: AccountEvent => state = state.applyEvent(event)
  }
}
```

#### Communication entre acteurs

```scala
// Pattern Tell/Ask pour la communication
object ActorCommunication {

  // Fire-and-forget (Tell)
  def submitTransfer(transfer: Transfer)(implicit system: ActorSystem): Unit = {
    val transferProcessor = system.actorOf(TransferProcessor.props)
    transferProcessor ! ProcessTransfer(transfer)
  }

  // Request-Response (Ask)
  def getAccountBalance(accountId: AccountId)(implicit system: ActorSystem): Future[BigDecimal] = {
    import system.dispatcher
    import akka.pattern.ask
    import scala.concurrent.duration._

    val accountActor = system.actorSelection(s"/user/accounts/$accountId")
    (accountActor ? GetBalance)(5.seconds).mapTo[BalanceResponse].map(_.balance)
  }

  // Pattern Saga avec acteurs
  def executeTransferSaga(transfer: Transfer)(implicit system: ActorSystem): Future[TransferResult] = {
    val sagaCoordinator = system.actorOf(TransferSagaCoordinator.props)

    (sagaCoordinator ? InitiateTransferSaga(transfer))(30.seconds)
      .mapTo[TransferResult]
  }
}
```

### L'intégration des trois patterns

#### Architecture complète CQRS + Event Sourcing + Actors

```scala
// Architecture intégrée pour un système bancaire
object BankingArchitecture {

  // 1. Command Side (Write Model)
  class AccountCommandProcessor extends PersistentActor {
    // CQRS Write Side + Event Sourcing
    def processCommand(command: AccountCommand): Either[DomainError, List[DomainEvent]] = ???
  }

  // 2. Query Side (Read Model)
  class AccountQueryProcessor extends Actor {
    // CQRS Read Side avec projections
    def handleQuery(query: AccountQuery): AccountQueryResult = ???
  }

  // 3. Aggregate Coordinator (Actor Model)
  class AccountCoordinator extends Actor {
    // Routage et coordination des acteurs
    private val commandProcessors = createShardedCommandProcessors()
    private val queryProcessors = createReplicatedQueryProcessors()

    def receive: Receive = {
      case cmd: AccountCommand =>
        // Routage vers le bon shard de commande
        val shardId = extractShardId(cmd.accountId)
        commandProcessors(shardId).forward(cmd)

      case query: AccountQuery =>
        // Routage vers le processeur de requête approprié
        queryProcessors.forward(query)
    }
  }

  // 4. Event Bus pour la cohérence
  class EventBus extends Actor {
    private var subscribers = Set[ActorRef]()

    def receive: Receive = {
      case Subscribe(subscriber) =>
        subscribers += subscriber

      case event: DomainEvent =>
        // Publication à tous les subscribers
        subscribers.foreach(_ ! event)
    }
  }
}
```

#### Avantages combinés

```scala
// Bénéfices de l'approche intégrée
object ArchitectureBenefits {

  // Évolutivité : acteurs permettent la distribution
  val scalability = "Distribution automatique des acteurs sur le cluster"

  // Résilience : Event Sourcing permet la reconstruction
  val resilience = "Récupération automatique depuis l'historique des événements"

  // Performance : CQRS optimise les lectures et écritures
  val performance = "Modèles de lecture optimisés pour les requêtes complexes"

  // Maintenabilité : séparation claire des préoccupations
  val maintainability = "Code modulaire et testable"

  // Auditabilité : historique complet et immuable
  val auditability = "Traçabilité complète de tous les changements"

  // Flexibilité : adaptation facile aux nouveaux besoins
  val flexibility = "Ajout de nouvelles projections sans modifier le write model"
}
```

### Défis et solutions

#### Cohérence éventuelle

```scala
// Gestion de la cohérence dans CQRS
class ConsistencyManager extends Actor {

  private var pendingOperations = Map[OperationId, PendingOperation]()

  def receive: Receive = {
    case OperationSubmitted(opId, expectedVersion) =>
      pendingOperations += (opId -> PendingOperation(opId, expectedVersion))

    case EventPersisted(opId, actualVersion) =>
      pendingOperations.get(opId).foreach { pending =>
        if (actualVersion == pending.expectedVersion) {
          // Cohérence atteinte
          pendingOperations -= opId
          sender() ! ConsistencyAchieved(opId)
        } else {
          // Conflit de version
          handleVersionConflict(opId, pending, actualVersion)
        }
      }
  }
}
```

#### Performance des projections

```scala
// Optimisation des projections de lecture
object ReadModelOptimization {

  // Projection asynchrone pour les métriques complexes
  def buildRiskMetricsProjection[F[_]: Async](
    eventStream: Stream[F, DomainEvent]
  ): F[Unit] = {

    eventStream
      .groupWithin(1000, 1.second)  // Micro-batch pour l'efficacité
      .mapAsync(4) { batch =>
        // Calcul parallèle des métriques
        batch.foldLeft(RiskMetrics.empty) { (metrics, event) =>
          metrics.updateWithEvent(event)
        }
      }
      .evalMap(saveRiskMetrics)
      .compile
      .drain
  }
}
```

### Conclusion : L'orchestre symphonique

CQRS, Event Sourcing et Actor Model ne sont pas des patterns isolés ; ils forment un orchestre où chaque instrument joue sa partition pour créer une harmonie architecturale.

- **CQRS** sépare les écritures des lectures, permettant l'optimisation de chaque côté
- **Event Sourcing** capture l'histoire immuable, permettant la reconstruction et l'audit
- **Actor Model** gère la concurrence sans verrouillage, permettant l'évolutivité

Ensemble, ils créent des systèmes qui sont :
- **Évolutifs** : distribution automatique sur les clusters
- **Résilients** : reconstruction depuis l'historique
- **Performants** : optimisations spécifiques à chaque usage
- **Maintenables** : séparation claire des préoccupations
- **Audivables** : traçabilité complète

Dans les chapitres suivants, nous verrons comment ces patterns s'appliquent aux moteurs critiques des systèmes bancaires : ordres, risques et règlements.
