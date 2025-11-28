# 2.1. Vue globale d'un système bancaire moderne

## L'écosystème bancaire : une symphonie complexe

Imaginez un instant que vous observez une ville moderne depuis un hélicoptère. Au sol, vous voyez des bâtiments, des voitures, des piétons – chacun suivant son propre chemin. Mais depuis les airs, vous discernez les patterns : les artères principales, les quartiers spécialisés, les flux de circulation organisés.

Un système bancaire moderne est exactement cela. Vue de près, c'est un ensemble complexe de transactions, de comptes, d'ordres. Vue globalement, c'est un écosystème organisé autour de flux de valeur, de risques et de réglementations.

### Architecture globale d'un système bancaire moderne

Voici une vue d'ensemble de l'architecture d'un système bancaire moderne avec Scala :

```mermaid
graph TB
    subgraph "Couche Présentation"
        Web[Web Application]
        Mobile[Mobile App]
        API_Client[API Clients]
    end
    
    subgraph "Couche API Gateway"
        Gateway[API Gateway<br/>Rate Limiting, Auth]
    end
    
    subgraph "Microservices"
        AccountService[Account Service]
        TransactionService[Transaction Service]
        RiskService[Risk Service]
        OrderService[Order Service]
        PaymentService[Payment Service]
    end
    
    subgraph "Messaging"
        Kafka[Kafka Cluster<br/>Event Streaming]
    end
    
    subgraph "Persistance"
        PostgreSQL[(PostgreSQL<br/>Accounts, Transactions)]
        EventStore[(Event Store<br/>Event Sourcing)]
    end
    
    subgraph "Cache"
        Redis[(Redis<br/>Cache Layer)]
    end
    
    subgraph "Monitoring"
        Prometheus[Prometheus]
        Grafana[Grafana]
    end
    
    Web --> Gateway
    Mobile --> Gateway
    API_Client --> Gateway
    
    Gateway --> AccountService
    Gateway --> TransactionService
    Gateway --> OrderService
    Gateway --> PaymentService
    
    AccountService --> PostgreSQL
    AccountService --> Redis
    AccountService --> Kafka
    
    TransactionService --> PostgreSQL
    TransactionService --> Kafka
    
    OrderService --> EventStore
    OrderService --> Kafka
    
    RiskService --> Kafka
    RiskService --> PostgreSQL
    
    Kafka --> RiskService
    
    AccountService --> Prometheus
    TransactionService --> Prometheus
    OrderService --> Prometheus
    Prometheus --> Grafana
```

> 💡 **Conseil** : Cette architecture suit le pattern microservices avec séparation claire des responsabilités. Chaque service peut être déployé et mis à l'échelle indépendamment.

### Les acteurs du système bancaire

#### Les clients et leurs besoins

```scala
// Modélisation des différents types de clients
sealed trait Client {
  def id: ClientId
  def profile: ClientProfile
}

case class RetailClient(
  id: ClientId,
  personalInfo: PersonalInfo,
  accounts: Set[AccountId],
  riskProfile: RiskProfile
) extends Client {
  val profile = ClientProfile.Retail
}

case class CorporateClient(
  id: ClientId,
  companyInfo: CompanyInfo,
  subsidiaries: Set[ClientId],
  creditRating: CreditRating
) extends Client {
  val profile = ClientProfile.Corporate
}

case class InstitutionalClient(
  id: ClientId,
  institutionType: InstitutionType,
  regulatoryStatus: RegulatoryStatus,
  tradingLimits: TradingLimits
) extends Client {
  val profile = ClientProfile.Institutional
}
```

Chaque type de client a des besoins spécifiques :
- **Retail** : Simplicité, mobilité, services quotidiens
- **Corporate** : Trésorerie, commerce international, financement
- **Institutionnel** : Trading haute fréquence, gestion d'actifs, dérivés complexes

#### Les produits et services financiers

```scala
// Hiérarchie des produits financiers
sealed trait FinancialProduct {
  def productId: ProductId
  def currency: Currency
  def riskProfile: RiskProfile
}

case class DepositAccount(
  productId: ProductId,
  currency: Currency,
  interestRate: BigDecimal,
  minimumBalance: BigDecimal
) extends FinancialProduct {
  val riskProfile = RiskProfile.Low
}

case class CreditCard(
  productId: ProductId,
  currency: Currency,
  creditLimit: BigDecimal,
  apr: BigDecimal
) extends FinancialProduct {
  val riskProfile = RiskProfile.Medium
}

case class InvestmentFund(
  productId: ProductId,
  currency: Currency,
  assetClass: AssetClass,
  managementFee: BigDecimal
) extends FinancialProduct {
  val riskProfile = RiskProfile.Variable
}
```

### L'architecture en couches d'un système bancaire

#### Couche présentation : l'interface client

```scala
// API REST pour les applications mobiles
class BankingApi[F[_]: Async] {

  val routes: HttpRoutes[F] = HttpRoutes.of[F] {

    case GET -> Root / "clients" / clientId / "accounts" =>
      for {
        accounts <- accountService.getClientAccounts(clientId)
        response <- Ok(accounts.asJson)
      } yield response

    case POST -> Root / "transfers" =>
      for {
        transfer <- req.as[TransferRequest]
        result <- transferService.initiateTransfer(transfer)
        response <- Accepted(result.asJson)
      } yield response
  }
}
```

#### Couche métier : les règles financières

```scala
// Service métier pour les virements
object TransferService {

  def initiateTransfer[F[_]: Sync](
    request: TransferRequest
  )(implicit accounts: AccountService[F]): F[TransferResult] = {

    for {
      // Validation des comptes
      fromAccount <- accounts.getAccount(request.fromAccount)
      toAccount <- accounts.getAccount(request.toAccount)

      // Vérification des fonds
      _ <- validateSufficientFunds(fromAccount, request.amount)

      // Vérification des limites
      _ <- checkTransferLimits(request)

      // Calcul des frais
      fees = calculateFees(request)

      // Création de la transaction
      transfer = Transfer(
        id = TransferId.generate(),
        fromAccount = request.fromAccount,
        toAccount = request.toAccount,
        amount = request.amount,
        fees = fees,
        status = TransferStatus.Initiated
      )

      // Persister et retourner
      result <- transferRepository.save(transfer)

    } yield TransferInitiated(result.id)
  }
}
```

#### Couche infrastructure : la persistance et communication

```scala
// Repository avec Doobie pour PostgreSQL
class TransferRepository[F[_]: Async](xa: Transactor[F]) {

  def save(transfer: Transfer): F[Transfer] = {
    sql"""
      INSERT INTO transfers (id, from_account, to_account, amount, fees, status, created_at)
      VALUES (${transfer.id}, ${transfer.fromAccount}, ${transfer.toAccount},
              ${transfer.amount}, ${transfer.fees}, ${transfer.status}, ${transfer.createdAt})
    """.update.run.transact(xa).as(transfer)
  }

  def findById(id: TransferId): F[Option[Transfer]] = {
    sql"SELECT * FROM transfers WHERE id = $id"
      .query[Transfer]
      .option
      .transact(xa)
  }
}
```

### Les flux de données critiques

#### Le cycle de vie d'une transaction

```scala
// États d'une transaction bancaire
sealed trait TransactionStatus
case object Initiated extends TransactionStatus
case object Authorized extends TransactionStatus
case object Processed extends TransactionStatus
case object Settled extends TransactionStatus
case object Failed extends TransactionStatus

// Flux de traitement avec Akka Streams
val transactionProcessingFlow: Flow[RawTransaction, ProcessedTransaction, NotUsed] = {

  Flow[RawTransaction]
    // Validation syntaxique
    .map(validateSyntax)

    // Enrichissement des données
    .mapAsync(2)(enrichWithClientData)

    // Validation métier
    .map(validateBusinessRules)

    // Calcul des risques
    .mapAsync(4)(assessRisk)

    // Autorisation
    .mapAsync(1)(authorizeTransaction)

    // Traitement
    .mapAsync(3)(processTransaction)

    // Notification
    .mapAsync(2)(sendNotifications)
}
```

#### L'intégration temps réel

```scala
// Streaming des données de marché
class MarketDataProcessor extends Actor {

  def receive: Receive = {
    case PriceUpdate(instrument, price, timestamp) =>
      // Mise à jour du cache de prix
      priceCache.update(instrument, price)

      // Recalcul des valeurs de portefeuille affectées
      portfolioService.recalculateValuations(instrument)

      // Vérification des stops losses
      riskService.checkStopLossOrders(instrument, price)

      // Diffusion aux clients abonnés
      marketDataService.broadcastUpdate(instrument, price)

    case VolumeUpdate(instrument, volume, timestamp) =>
      // Analyse du volume pour détection de manipulation
      complianceService.analyzeVolume(instrument, volume)

      // Mise à jour des indicateurs de liquidité
      liquidityService.updateIndicators(instrument, volume)
  }
}
```

### Les contraintes réglementaires

#### Conformité et auditabilité

```scala
// Traçabilité complète des opérations
case class AuditableEvent(
  id: EventId,
  eventType: EventType,
  entityId: EntityId,
  userId: UserId,
  timestamp: Instant,
  beforeState: Option[Json],
  afterState: Option[Json],
  metadata: Map[String, String]
)

// Service d'audit immuable
trait AuditService[F[_]] {
  def recordEvent(event: AuditableEvent): F[Unit]
  def getEntityHistory(entityId: EntityId): F[List[AuditableEvent]]
  def searchEvents(criteria: AuditSearchCriteria): F[List[AuditableEvent]]
}
```

#### Protection des données (GDPR)

```scala
// Gestion du consentement et de l'anonymisation
case class DataSubject(
  id: DataSubjectId,
  personalData: PersonalData,
  consentGiven: Boolean,
  consentDate: Option[Instant],
  dataRetentionPolicy: RetentionPolicy
)

object DataProtectionService {

  def processDataDeletion[F[_]: Sync](
    subjectId: DataSubjectId
  )(implicit audit: AuditService[F]): F[DataDeletionResult] = {

    for {
      // Vérification du droit à l'oubli
      subject <- dataSubjectRepository.get(subjectId)
      _ <- validateDeletionRights(subject)

      // Anonymisation des données
      anonymizedData = anonymizePersonalData(subject.personalData)

      // Audit de la suppression
      _ <- audit.recordEvent(DataDeletionRequested(subjectId))

      // Suppression physique
      _ <- dataRepository.deleteSubjectData(subjectId)

      // Confirmation
      result = DataDeletionCompleted(subjectId, Instant.now())

    } yield result
  }
}
```

### Les défis opérationnels

#### Performance et scalabilité

```scala
// Architecture multi-tenant avec isolation
class TenantManager {

  private val tenantContexts = mutable.Map[TenantId, ExecutionContext]()

  def executeForTenant[A](tenantId: TenantId)(computation: => Future[A]): Future[A] = {
    val context = tenantContexts.getOrElseUpdate(
      tenantId,
      ExecutionContext.fromExecutor(
        Executors.newFixedThreadPool(tenantConfig(tenantId).threadPoolSize)
      )
    )

    Future(computation)(context)
  }
}
```

#### Résilience et continuité

```scala
// Pattern Circuit Breaker pour la résilience
class CircuitBreakerService[F[_]: Async](config: CircuitBreakerConfig) {

  def protect[A](serviceCall: F[A]): F[A] = {
    Ref.of[CircuitBreakerState](CircuitBreakerState.Closed).flatMap { stateRef =>

      stateRef.get.flatMap {
        case CircuitBreakerState.Open =>
          Async[F].raiseError(CircuitBreakerOpenException)

        case CircuitBreakerState.HalfOpen =>
          // Tester la récupération
          serviceCall.attempt.flatMap {
            case Right(result) =>
              stateRef.set(CircuitBreakerState.Closed).as(result)
            case Left(error) =>
              stateRef.set(CircuitBreakerState.Open).flatMap(_ => Async[F].raiseError(error))
          }

        case CircuitBreakerState.Closed =>
          serviceCall.attempt.flatMap {
            case Right(result) => Async[F].pure(result)
            case Left(error) =>
              recordFailure()
              if (shouldOpen()) {
                stateRef.set(CircuitBreakerState.Open).as(Async[F].raiseError(error))
              } else {
                Async[F].raiseError(error)
              }
          }
      }
    }
  }
}
```

### L'évolution vers le cloud et les microservices

#### Décomposition en services autonomes

```scala
// Service de comptes autonome
class AccountService extends Actor with ActorLogging {

  val accountShard = ClusterSharding(context.system).shardRegion("Account")

  def receive: Receive = {
    case GetAccount(accountId) =>
      // Routage vers le shard approprié
      accountShard.forward(AccountCommand.GetAccount(accountId))

    case CreateAccount(clientId, currency) =>
      val accountId = AccountId.generate()
      val account = Account(accountId, clientId, currency, Balance.zero)

      // Persister via Event Sourcing
      persist(AccountCreated(account)) { event =>
        updateState(event)
        sender() ! AccountCreatedAck(accountId)
      }
  }
}
```

#### Orchestration des services

```scala
// Saga pour les transactions distribuées
object TransferSaga {

  def executeTransfer(transferRequest: TransferRequest): ZIO[TransferEnv, TransferError, TransferResult] = {

    val saga = for {
      // Étape 1 : Réservation des fonds
      reservation <- reserveFunds(transferRequest).catchAll(rollback)

      // Étape 2 : Vérification des risques
      riskCheck <- assessTransferRisk(reservation).catchAll(rollbackReservation(reservation))

      // Étape 3 : Exécution du transfert
      transfer <- executeTransfer(reservation, riskCheck).catchAll(rollbackAll(reservation))

      // Étape 4 : Confirmation et notification
      confirmation <- confirmTransfer(transfer).catchAll(rollbackTransfer(transfer))

    } yield confirmation

    saga.provideLayer(TransferEnv.live)
  }
}
```

### Conclusion : L'harmonie dans la complexité

Un système bancaire moderne n'est pas simplement un ensemble de composants techniques ; c'est un écosystème vivant où chaque élément joue un rôle crucial dans la circulation de la valeur.

Comme une ville bien planifiée, il doit équilibrer :
- **La fonctionnalité** : Répondre aux besoins des clients
- **La sécurité** : Protéger les fonds et les données
- **La performance** : Traiter des volumes massifs
- **La conformité** : Respecter les réglementations
- **L'évolutivité** : S'adapter aux changements

Scala, avec son écosystème riche, fournit les outils pour construire ces systèmes complexes avec élégance et robustesse. Chaque paradigme – objet, fonctionnel, réactif – trouve sa place dans cette architecture globale, contribuant à créer des systèmes bancaires qui sont à la fois puissants et maintenables.

Dans les chapitres suivants, nous explorerons en détail comment chaque composant de cette architecture globale est implémenté avec Scala, créant des systèmes qui excellent dans leur complexité apparente.
