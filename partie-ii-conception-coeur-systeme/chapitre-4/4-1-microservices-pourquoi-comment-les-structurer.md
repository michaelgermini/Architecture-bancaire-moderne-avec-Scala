# 4.1. Microservices : pourquoi et comment les structurer

## L'architecture distribuée : quand la modularité devient stratégique

Imaginez un instant une équipe de développement confrontée à un système monolithique de plusieurs millions de lignes de code : chaque modification, aussi mineure soit-elle, nécessite des tests complets, des déploiements risqués et des cycles de développement interminables. Les microservices transforment cette réalité en permettant de découper l'application en services indépendants, déployables et évolutifs.

Dans les systèmes bancaires modernes, les microservices ne sont pas un choix technologique mais une nécessité business pour maintenir l'agilité et la résilience face à la complexité croissante des réglementations et des attentes clients.

### Architecture microservices avec Akka Cluster

Voici comment les microservices bancaires sont distribués avec Akka Cluster :

```mermaid
graph TB
    subgraph "Cluster Node 1"
        Actor1[Actor Shard 1]
        Actor2[Actor Shard 2]
    end
    
    subgraph "Cluster Node 2"
        Actor3[Actor Shard 3]
        Actor4[Actor Shard 4]
    end
    
    subgraph "Cluster Node 3"
        Actor5[Actor Shard 5]
        Actor6[Actor Shard 6]
    end
    
    subgraph "Shard Coordinator"
        Coordinator[Shard Coordinator<br/>Routage des messages]
    end
    
    Coordinator --> Actor1
    Coordinator --> Actor2
    Coordinator --> Actor3
    Coordinator --> Actor4
    Coordinator --> Actor5
    Coordinator --> Actor6
```

**Formule de sharding :**
```
Shard ID = hash(Entity ID) % Nombre de shards
```

> 💡 **Conseil** : Le nombre de shards doit être un multiple du nombre de nœuds pour une distribution optimale.

### Principes fondamentaux des microservices

#### Décomposition par domaine métier

```scala
// Architecture microservices pour un système bancaire
object BankingMicroservicesArchitecture {

  // Service: Client Management Service
  object ClientManagementService {

    // API REST pour la gestion des clients
    class ClientApiController(clientService: ClientService) extends HttpController {

      @GetMapping("/clients/{id}")
      def getClient(@PathVariable id: String): IO[ResponseEntity[Client]] = {
        for {
          client <- clientService.getClient(ClientId(id))
        } yield client match {
          case Some(c) => ResponseEntity.ok(c)
          case None => ResponseEntity.notFound().build()
        }
      }

      @PostMapping("/clients")
      def createClient(@RequestBody request: CreateClientRequest): IO[ResponseEntity[Client]] = {
        for {
          client <- clientService.createClient(request)
        } yield ResponseEntity.created(s"/clients/${client.id.value}").body(client)
      }

      @PutMapping("/clients/{id}/status")
      def updateClientStatus(
        @PathVariable id: String,
        @RequestBody request: UpdateStatusRequest
      ): IO[ResponseEntity[Unit]] = {

        clientService.updateClientStatus(ClientId(id), request.newStatus, request.reason)
          .map(_ => ResponseEntity.ok().build())
          .handleErrorWith(_ => IO.pure(ResponseEntity.badRequest().build()))
      }
    }

    // Service métier
    class ClientServiceImpl(
      clientRepository: ClientRepository,
      eventPublisher: EventPublisher,
      kycService: KycService
    ) extends ClientService {

      def getClient(id: ClientId): IO[Option[Client]] = {
        clientRepository.findById(id)
      }

      def createClient(request: CreateClientRequest): IO[Client] = {
        for {
          // Validation des données
          _ <- validateCreateRequest(request)

          // Vérification KYC
          kycResult <- kycService.performKycCheck(request.personalInfo)

          // Création du client
          client = Client(
            id = ClientId.generate(),
            personalInfo = request.personalInfo,
            financialProfile = request.financialProfile,
            kycStatus = kycResult.status,
            status = ClientStatus.Pending,
            createdAt = Instant.now()
          )

          // Sauvegarde
          _ <- clientRepository.save(client)

          // Publication d'événement
          _ <- eventPublisher.publish(ClientCreated(client.id, client.personalInfo))

        } yield client
      }

      def updateClientStatus(
        id: ClientId,
        newStatus: ClientStatus,
        reason: String
      ): IO[Either[DomainError, Unit]] = {

        for {
          clientOpt <- clientRepository.findById(id)

          result <- clientOpt match {
            case Some(client) =>
              val updatedClient = client.copy(status = newStatus)
              for {
                _ <- clientRepository.save(updatedClient)
                _ <- eventPublisher.publish(ClientStatusChanged(id, client.status, newStatus, reason))
              } yield Right(())

            case None =>
              IO.pure(Left(ClientNotFound(id)))
          }

        } yield result
      }

      private def validateCreateRequest(request: CreateClientRequest): IO[Unit] = {
        if (request.personalInfo.firstName.isEmpty) {
          IO.raiseError(ValidationError("First name is required"))
        } else if (request.personalInfo.age < 18) {
          IO.raiseError(ValidationError("Client must be at least 18 years old"))
        } else {
          IO.unit
        }
      }
    }

    // Repository
    trait ClientRepository {
      def findById(id: ClientId): IO[Option[Client]]
      def save(client: Client): IO[Unit]
      def findByTaxId(taxId: String): IO[Option[Client]]
      def findClientsByStatus(status: ClientStatus): IO[List[Client]]
    }

    // Événements du domaine
    case class ClientCreated(clientId: ClientId, personalInfo: PersonalInfo)
    case class ClientStatusChanged(clientId: ClientId, oldStatus: ClientStatus, newStatus: ClientStatus, reason: String)

    // Requêtes/Commands
    case class CreateClientRequest(personalInfo: PersonalInfo, financialProfile: FinancialProfile)
    case class UpdateStatusRequest(newStatus: ClientStatus, reason: String)

    // Entités et Value Objects
    case class Client(
      id: ClientId,
      personalInfo: PersonalInfo,
      financialProfile: FinancialProfile,
      kycStatus: KycStatus,
      status: ClientStatus,
      createdAt: Instant
    )

    case class PersonalInfo(
      firstName: String,
      lastName: String,
      dateOfBirth: LocalDate,
      taxId: String
    ) {
      def age: Int = Period.between(dateOfBirth, LocalDate.now()).getYears
    }

    case class FinancialProfile(
      annualIncome: BigDecimal,
      netWorth: BigDecimal,
      riskTolerance: RiskTolerance
    )

    enum ClientStatus {
      case Pending, Active, Suspended, Closed
    }

    enum KycStatus {
      case NotStarted, InProgress, Approved, Rejected, NeedsReview
    }

    enum RiskTolerance {
      case Conservative, Moderate, Aggressive
    }

    // Erreurs
    sealed trait DomainError
    case class ClientNotFound(id: ClientId) extends DomainError
    case class ValidationError(message: String) extends DomainError

    // Interfaces
    trait ClientService {
      def getClient(id: ClientId): IO[Option[Client]]
      def createClient(request: CreateClientRequest): IO[Client]
      def updateClientStatus(id: ClientId, status: ClientStatus, reason: String): IO[Either[DomainError, Unit]]
    }

    trait KycService {
      def performKycCheck(personalInfo: PersonalInfo): IO[KycResult]
    }

    case class KycResult(status: KycStatus, score: Int, flags: List[String])
  }

  // Service: Trading Service
  object TradingService {

    // API pour les opérations de trading
    class TradingApiController(tradingService: TradingServiceTrait) extends HttpController {

      @PostMapping("/orders")
      def submitOrder(@RequestBody request: SubmitOrderRequest): IO[ResponseEntity[OrderResponse]] = {
        for {
          result <- tradingService.submitOrder(request)

          response <- result match {
            case Right(order) =>
              IO.pure(ResponseEntity.accepted().body(OrderResponse(order.id.value, "ACCEPTED")))

            case Left(error) =>
              IO.pure(ResponseEntity.badRequest().body(OrderResponse("", error.message)))
          }

        } yield response
      }

      @GetMapping("/orders/{id}")
      def getOrder(@PathVariable id: String): IO[ResponseEntity[Order]] = {
        for {
          order <- tradingService.getOrder(OrderId(id))
        } yield order match {
          case Some(o) => ResponseEntity.ok(o)
          case None => ResponseEntity.notFound().build()
        }
      }

      @GetMapping("/portfolio/{accountId}")
      def getPortfolio(@PathVariable accountId: String): IO[ResponseEntity[Portfolio]] = {
        for {
          portfolio <- tradingService.getPortfolio(TradingAccountId(accountId))
        } yield ResponseEntity.ok(portfolio)
      }
    }

    // Service métier
    class TradingServiceImpl(
      orderRepository: OrderRepository,
      portfolioRepository: PortfolioRepository,
      marketDataService: MarketDataService,
      riskService: RiskService,
      eventPublisher: EventPublisher
    ) extends TradingServiceTrait {

      def submitOrder(request: SubmitOrderRequest): IO[Either[TradingError, Order]] = {
        for {
          // Validation de l'ordre
          validation <- validateOrder(request)

          result <- validation match {
            case Left(error) =>
              IO.pure(Left(error))

            case Right(_) =>
              // Vérification des risques
              riskCheck <- riskService.checkOrderRisk(request.accountId, request)

              riskCheck match {
                case RiskAssessment.Approved =>
                  // Création de l'ordre
                  order = Order(
                    id = OrderId.generate(),
                    accountId = request.accountId,
                    instrument = request.instrument,
                    side = request.side,
                    orderType = request.orderType,
                    quantity = request.quantity,
                    price = request.price,
                    status = OrderStatus.Submitted,
                    submittedAt = Instant.now()
                  )

                  // Sauvegarde
                  for {
                    _ <- orderRepository.save(order)
                    _ <- eventPublisher.publish(OrderSubmitted(order.id, order.accountId))
                  } yield Right(order)

                case RiskAssessment.Rejected(reason) =>
                  IO.pure(Left(OrderRejected(reason)))
              }
          }

        } yield result
      }

      def getOrder(id: OrderId): IO[Option[Order]] = {
        orderRepository.findById(id)
      }

      def getPortfolio(accountId: TradingAccountId): IO[Portfolio] = {
        portfolioRepository.findByAccountId(accountId)
      }

      private def validateOrder(request: SubmitOrderRequest): IO[Either[TradingError, Unit]] = {
        if (request.quantity <= 0) {
          IO.pure(Left(InvalidQuantity(request.quantity)))
        } else if (request.price.exists(_ <= 0)) {
          IO.pure(Left(InvalidPrice(request.price.get)))
        } else {
          // Vérification que l'instrument existe
          marketDataService.getInstrument(request.instrument.symbol).map {
            case Some(_) => Right(())
            case None => Left(InstrumentNotFound(request.instrument.symbol))
          }
        }
      }
    }

    // Entités de trading
    case class Order(
      id: OrderId,
      accountId: TradingAccountId,
      instrument: Instrument,
      side: Side,
      orderType: OrderType,
      quantity: BigDecimal,
      price: Option[BigDecimal],
      status: OrderStatus,
      submittedAt: Instant,
      executedAt: Option[Instant] = None
    )

    case class Portfolio(
      accountId: TradingAccountId,
      positions: List[Position],
      cash: BigDecimal,
      totalValue: BigDecimal
    )

    case class Position(
      instrument: Instrument,
      quantity: BigDecimal,
      averagePrice: BigDecimal,
      currentPrice: BigDecimal,
      marketValue: BigDecimal,
      unrealizedPnL: BigDecimal
    )

    // Requêtes/Commands
    case class SubmitOrderRequest(
      accountId: TradingAccountId,
      instrument: Instrument,
      side: Side,
      orderType: OrderType,
      quantity: BigDecimal,
      price: Option[BigDecimal]
    )

    case class OrderResponse(orderId: String, status: String)

    // Événements
    case class OrderSubmitted(orderId: OrderId, accountId: TradingAccountId)
    case class OrderExecuted(orderId: OrderId, executionId: ExecutionId, quantity: BigDecimal, price: BigDecimal)

    // Énums
    enum OrderStatus {
      case Submitted, Validated, Executed, Cancelled, Rejected
    }

    enum OrderType {
      case Market, Limit, Stop, StopLimit
    }

    enum Side {
      case BUY, SELL
    }

    // Erreurs
    sealed trait TradingError {
      def message: String
    }

    case class InvalidQuantity(quantity: BigDecimal) extends TradingError {
      def message = s"Invalid quantity: $quantity"
    }

    case class InvalidPrice(price: BigDecimal) extends TradingError {
      def message = s"Invalid price: $price"
    }

    case class InstrumentNotFound(symbol: String) extends TradingError {
      def message = s"Instrument not found: $symbol"
    }

    case class OrderRejected(reason: String) extends TradingError {
      def message = reason
    }

    // Interfaces
    trait TradingServiceTrait {
      def submitOrder(request: SubmitOrderRequest): IO[Either[TradingError, Order]]
      def getOrder(id: OrderId): IO[Option[Order]]
      def getPortfolio(accountId: TradingAccountId): IO[Portfolio]
    }

    trait OrderRepository {
      def save(order: Order): IO[Unit]
      def findById(id: OrderId): IO[Option[Order]]
      def findByAccountId(accountId: TradingAccountId): IO[List[Order]]
    }

    trait PortfolioRepository {
      def findByAccountId(accountId: TradingAccountId): IO[Portfolio]
      def updatePosition(accountId: TradingAccountId, position: Position): IO[Unit]
    }

    trait MarketDataService {
      def getInstrument(symbol: String): IO[Option[Instrument]]
      def getPrice(symbol: String): IO[Option[BigDecimal]]
    }

    trait RiskService {
      def checkOrderRisk(accountId: TradingAccountId, order: SubmitOrderRequest): IO[RiskAssessment]
    }

    enum RiskAssessment {
      case Approved
      case Rejected(reason: String)
    }
  }

  // Service: Risk Management Service
  object RiskManagementService {

    class RiskApiController(riskService: RiskServiceTrait) extends HttpController {

      @GetMapping("/risk/{accountId}/limits")
      def getRiskLimits(@PathVariable accountId: String): IO[ResponseEntity[RiskLimits]] = {
        for {
          limits <- riskService.getRiskLimits(TradingAccountId(accountId))
        } yield ResponseEntity.ok(limits)
      }

      @PostMapping("/risk/{accountId}/check")
      def checkOrderRisk(
        @PathVariable accountId: String,
        @RequestBody order: OrderCheckRequest
      ): IO[ResponseEntity[RiskCheckResponse]] = {

        for {
          assessment <- riskService.assessOrderRisk(TradingAccountId(accountId), order)

          response = assessment match {
            case RiskAssessment.Approved =>
              RiskCheckResponse("APPROVED", None)
            case RiskAssessment.Rejected(reason) =>
              RiskCheckResponse("REJECTED", Some(reason))
          }

        } yield ResponseEntity.ok(response)
      }

      @GetMapping("/risk/stress-test/{portfolioId}")
      def runStressTest(@PathVariable portfolioId: String): IO[ResponseEntity[StressTestResult]] = {
        for {
          result <- riskService.runStressTest(PortfolioId(portfolioId))
        } yield ResponseEntity.ok(result)
      }
    }

    // Service métier
    class RiskServiceImpl(
      riskRepository: RiskRepository,
      marketDataService: MarketDataService,
      calculationEngine: RiskCalculationEngine
    ) extends RiskServiceTrait {

      def getRiskLimits(accountId: TradingAccountId): IO[RiskLimits] = {
        riskRepository.getLimits(accountId)
      }

      def assessOrderRisk(accountId: TradingAccountId, order: OrderCheckRequest): IO[RiskAssessment] = {
        for {
          limits <- getRiskLimits(accountId)
          portfolio <- riskRepository.getPortfolio(accountId)
          marketData <- marketDataService.getMarketData()

          // Calcul de l'impact de l'ordre sur les limites
          impact = calculateOrderImpact(order, portfolio, marketData)

          assessment = if (impact.varImpact > limits.dailyVaRLimit) {
            RiskAssessment.Rejected("VaR limit exceeded")
          } else if (impact.marginImpact > limits.marginLimit) {
            RiskAssessment.Rejected("Margin limit exceeded")
          } else {
            RiskAssessment.Approved
          }

        } yield assessment
      }

      def runStressTest(portfolioId: PortfolioId): IO[StressTestResult] = {
        for {
          portfolio <- riskRepository.getPortfolioById(portfolioId)
          scenarios = List("Market Crash", "Interest Rate Shock", "Currency Crisis")

          results <- scenarios.parTraverse { scenario =>
            calculationEngine.runScenario(portfolio, scenario)
          }

          worstCase = results.minBy(_.loss)

        } yield StressTestResult(
          portfolioId = portfolioId,
          scenarios = results,
          worstCaseScenario = worstCase.scenario,
          maxLoss = worstCase.loss
        )
      }

      private def calculateOrderImpact(
        order: OrderCheckRequest,
        portfolio: Portfolio,
        marketData: MarketData
      ): RiskImpact = {

        // Calcul simplifié de l'impact
        val notional = order.quantity * order.price.getOrElse(BigDecimal(100))
        val varContribution = notional * 0.02 // 2% VaR contribution
        val marginRequirement = notional * 0.10 // 10% margin

        RiskImpact(varContribution, marginRequirement)
      }
    }

    // Entités et Value Objects
    case class RiskLimits(
      dailyVaRLimit: BigDecimal,
      marginLimit: BigDecimal,
      concentrationLimit: BigDecimal
    )

    case class OrderCheckRequest(
      instrument: Instrument,
      quantity: BigDecimal,
      price: Option[BigDecimal],
      side: Side
    )

    case class RiskCheckResponse(status: String, reason: Option[String])

    case class StressTestResult(
      portfolioId: PortfolioId,
      scenarios: List[ScenarioResult],
      worstCaseScenario: String,
      maxLoss: BigDecimal
    )

    case class ScenarioResult(scenario: String, loss: BigDecimal, probability: Double)

    case class RiskImpact(varImpact: BigDecimal, marginImpact: BigDecimal)

    // Interfaces
    trait RiskServiceTrait {
      def getRiskLimits(accountId: TradingAccountId): IO[RiskLimits]
      def assessOrderRisk(accountId: TradingAccountId, order: OrderCheckRequest): IO[RiskAssessment]
      def runStressTest(portfolioId: PortfolioId): IO[StressTestResult]
    }

    trait RiskRepository {
      def getLimits(accountId: TradingAccountId): IO[RiskLimits]
      def getPortfolio(accountId: TradingAccountId): IO[Portfolio]
      def getPortfolioById(portfolioId: PortfolioId): IO[Portfolio]
    }

    trait RiskCalculationEngine {
      def runScenario(portfolio: Portfolio, scenario: String): IO[ScenarioResult]
    }
  }

  // Communication inter-services
  object InterServiceCommunication {

    // Service Discovery
    class ConsulServiceDiscovery extends ServiceDiscovery {

      private val consulClient = ConsulClient.builder().build()

      def discoverService(serviceName: String): IO[List[ServiceInstance]] = {
        IO.fromFuture(IO.delay {
          consulClient.healthServiceInstances(serviceName).getResponse
        }).map { instances =>
          instances.map(instance => ServiceInstance(
            id = instance.getService.getId,
            address = instance.getService.getAddress,
            port = instance.getService.getPort,
            status = if (instance.getChecks.forall(_.getStatus == "passing")) "UP" else "DOWN"
          ))
        }
      }

      def registerService(serviceId: String, serviceName: String, port: Int): IO[Unit] = {
        IO.delay {
          val service = ImmutableService.builder()
            .id(serviceId)
            .name(serviceName)
            .port(port)
            .build()

          consulClient.agentServiceRegister(service)
        }
      }
    }

    // Circuit Breaker
    class AkkaCircuitBreaker(serviceName: String) {

      private val circuitBreaker = CircuitBreaker(
        system = ActorSystem("circuit-breaker"),
        scheduler = system.scheduler
      )

      def call[T](operation: => Future[T]): Future[T] = {
        circuitBreaker.callWithSyncCircuitBreaker(operation)
      }

      def onSuccess(): Unit = circuitBreaker.onSuccess()
      def onFailure(): Unit = circuitBreaker.onFailure()
    }

    // API Gateway
    class BankingApiGateway(
      clientService: ClientManagementService.ClientService,
      tradingService: TradingService.TradingServiceTrait,
      riskService: RiskManagementService.RiskServiceTrait
    ) extends HttpController {

      // Routes agrégées
      @GetMapping("/api/v1/clients/{id}/portfolio")
      def getClientPortfolio(@PathVariable id: String): IO[ResponseEntity[ClientPortfolioView]] = {
        for {
          client <- clientService.getClient(ClientId(id))
          portfolio <- tradingService.getPortfolio(TradingAccountId(id))
          riskLimits <- riskService.getRiskLimits(TradingAccountId(id))

        } yield client match {
          case Some(c) =>
            val view = ClientPortfolioView(c, portfolio, riskLimits)
            ResponseEntity.ok(view)

          case None =>
            ResponseEntity.notFound().build()
        }
      }

      // Authentification et autorisation
      @Bean
      def securityFilter(): Filter = new JwtAuthenticationFilter()

      // Rate limiting
      @Bean
      def rateLimitFilter(): Filter = new RateLimitFilter(1000) // 1000 req/minute

      // Logging et monitoring
      @Bean
      def loggingFilter(): Filter = new RequestLoggingFilter()
    }

    // Event-Driven Communication
    class KafkaEventBus extends EventPublisher {

      private val producer = KafkaProducer[String, String](producerConfig)

      def publish(event: DomainEvent): IO[Unit] = {
        val record = ProducerRecord(
          topic = event.topic,
          key = event.aggregateId,
          value = serializeEvent(event)
        )

        IO.fromFuture(IO.delay(producer.send(record))).void
      }

      private def serializeEvent(event: DomainEvent): String = {
        // Sérialisation JSON
        Json.toJson(event).toString()
      }
    }

    // Saga Pattern pour les transactions distribuées
    class OrderPlacementSaga(
      tradingService: TradingService.TradingServiceTrait,
      riskService: RiskManagementService.RiskServiceTrait,
      eventPublisher: EventPublisher
    ) extends Saga {

      def execute(request: SubmitOrderRequest): IO[SagaResult] = {
        for {
          // Étape 1: Validation des risques
          riskCheck <- riskService.assessOrderRisk(request.accountId, request)

          result <- riskCheck match {
            case RiskAssessment.Approved =>
              // Étape 2: Placement de l'ordre
              orderResult <- tradingService.submitOrder(request)

              orderResult match {
                case Right(order) =>
                  // Étape 3: Publication de l'événement
                  event = OrderPlacedSagaEvent(request.accountId, order.id)
                  for {
                    _ <- eventPublisher.publish(event)
                  } yield SagaResult.Success(order.id)

                case Left(error) =>
                  // Compensation: rien à faire
                  IO.pure(SagaResult.Failure(error.message))
              }

            case RiskAssessment.Rejected(reason) =>
              IO.pure(SagaResult.Failure(reason))
          }

        } yield result
      }

      def compensate(sagaId: SagaId): IO[Unit] = {
        // Logique de compensation en cas d'échec
        IO.unit
      }
    }
  }

  // Types communs
  case class ClientId(value: String)
  case class TradingAccountId(value: String)
  case class OrderId(value: String)
  case class ExecutionId(value: String)
  case class PortfolioId(value: String)

  case class Instrument(symbol: String, name: String, instrumentType: String)

  case class ServiceInstance(id: String, address: String, port: Int, status: String)

  case class ClientPortfolioView(client: Client, portfolio: Portfolio, riskLimits: RiskLimits)

  case class OrderPlacedSagaEvent(accountId: TradingAccountId, orderId: OrderId)
  case class SagaId(value: String)

  enum SagaResult {
    case Success(orderId: OrderId)
    case Failure(reason: String)
  }

  // Interfaces communes
  trait ServiceDiscovery {
    def discoverService(serviceName: String): IO[List[ServiceInstance]]
    def registerService(serviceId: String, serviceName: String, port: Int): IO[Unit]
  }

  trait EventPublisher {
    def publish(event: DomainEvent): IO[Unit]
  }

  trait Saga {
    def execute(request: SubmitOrderRequest): IO[SagaResult]
    def compensate(sagaId: SagaId): IO[Unit]
  }

  // Traits HTTP (simplifiés)
  trait HttpController
  trait HttpMapping {
    def method: String
    def path: String
  }

  // Annotations simulées
  case class GetMapping(path: String) extends HttpMapping {
    def method = "GET"
  }

  case class PostMapping(path: String) extends HttpMapping {
    def method = "POST"
  }

  case class PutMapping(path: String) extends HttpMapping {
    def method = "PUT"
  }

  class PathVariable(val value: String)
  class RequestBody(val value: Any)

  object ResponseEntity {
    def ok[T](body: T): ResponseEntity[T] = ???
    def created[T](location: String): ResponseEntityBuilder[T] = ???
    def notFound[T](): ResponseEntityBuilder[T] = ???
    def badRequest[T](): ResponseEntityBuilder[T] = ???
  }

  trait ResponseEntity[T]
  trait ResponseEntityBuilder[T] {
    def body[T](body: T): ResponseEntity[T]
    def build[T](): ResponseEntity[T]
  }

  trait Filter
  trait Bean
}
```

#### Communication et orchestration inter-services

```scala
// Patterns de communication avancée entre microservices
object AdvancedMicroservicesCommunication {

  // Event Sourcing pour l'état distribué
  object EventSourcingCommunication {

    // Store d'événements distribué
    class DistributedEventStore(eventStore: EventStore) {

      def save(events: List[DomainEvent]): IO[Unit] = {
        for {
          // Sauvegarde atomique des événements
          _ <- eventStore.save(events)

          // Publication asynchrone
          _ <- events.parTraverse(publishEvent)
        } yield ()
      }

      def getEvents(aggregateId: String): IO[List[DomainEvent]] = {
        eventStore.getEvents(aggregateId)
      }

      def getEventsFromVersion(aggregateId: String, fromVersion: Int): IO[List[DomainEvent]] = {
        eventStore.getEventsFromVersion(aggregateId, fromVersion)
      }

      private def publishEvent(event: DomainEvent): IO[Unit] = {
        event match {
          case e: ClientManagementService.ClientCreated =>
            publishToTopic("client-events", e)

          case e: TradingService.OrderSubmitted =>
            publishToTopic("trading-events", e)

          case e: RiskManagementService.StressTestExecuted =>
            publishToTopic("risk-events", e)

          case _ =>
            IO.unit
        }
      }

      private def publishToTopic(topic: String, event: DomainEvent): IO[Unit] = {
        val record = ProducerRecord(topic, event.aggregateId, serialize(event))
        IO.fromFuture(IO.delay(kafkaProducer.send(record))).void
      }

      private def serialize(event: DomainEvent): String = {
        // Sérialisation JSON avec type information
        Json.toJson(event).toString()
      }
    }

    // Projection pour la lecture
    class ReadModelProjection(eventStore: DistributedEventStore) {

      private val projections = mutable.Map[String, ReadModel]()

      def updateProjection(event: DomainEvent): IO[Unit] = {
        val projectionId = event.aggregateId

        for {
          currentModel <- projections.get(projectionId) match {
            case Some(model) => IO.pure(model)
            case None => rebuildProjection(projectionId)
          }

          updatedModel = applyEvent(currentModel, event)

          _ = projections.put(projectionId, updatedModel)

        } yield ()
      }

      private def rebuildProjection(aggregateId: String): IO[ReadModel] = {
        for {
          events <- eventStore.getEvents(aggregateId)
          initialModel = ReadModel.empty

          rebuiltModel = events.foldLeft(initialModel)(applyEvent)

        } yield rebuiltModel
      }

      private def applyEvent(model: ReadModel, event: DomainEvent): ReadModel = {
        event match {
          case ClientManagementService.ClientCreated(id, info) =>
            model.copy(clientInfo = Some(info))

          case TradingService.OrderSubmitted(orderId, accountId) =>
            model.copy(orders = model.orders :+ orderId)

          case TradingService.OrderExecuted(orderId, execId, qty, price) =>
            val executedOrder = ExecutedOrder(orderId, qty, price)
            model.copy(executedOrders = model.executedOrders :+ executedOrder)

          case _ => model
        }
      }
    }

    // Read Model pour les requêtes
    case class ReadModel(
      aggregateId: String,
      clientInfo: Option[PersonalInfo],
      orders: List[OrderId],
      executedOrders: List[ExecutedOrder],
      lastUpdated: Instant = Instant.now()
    )

    object ReadModel {
      val empty: ReadModel = ReadModel("", None, List.empty, List.empty)
    }

    case class ExecutedOrder(orderId: OrderId, quantity: BigDecimal, price: BigDecimal)

    // Interfaces
    trait EventStore {
      def save(events: List[DomainEvent]): IO[Unit]
      def getEvents(aggregateId: String): IO[List[DomainEvent]]
      def getEventsFromVersion(aggregateId: String, fromVersion: Int): IO[List[DomainEvent]]
    }
  }

  // CQRS : Command Query Responsibility Segregation
  object CQRSArchitecture {

    // Commands (écriture)
    sealed trait Command {
      def aggregateId: String
      def expectedVersion: Int
    }

    case class CreateClient(
      aggregateId: String,
      personalInfo: PersonalInfo,
      expectedVersion: Int = 0
    ) extends Command

    case class SubmitOrder(
      aggregateId: String,
      accountId: TradingAccountId,
      instrument: Instrument,
      side: Side,
      quantity: BigDecimal,
      expectedVersion: Int = 0
    ) extends Command

    case class UpdateRiskLimits(
      aggregateId: String,
      newLimits: RiskLimits,
      expectedVersion: Int = 0
    ) extends Command

    // Command Handler
    class CommandHandler(
      eventStore: EventStore,
      eventPublisher: EventPublisher
    ) {

      def handle(command: Command): IO[Either[CommandError, List[DomainEvent]]] = {
        command match {
          case CreateClient(id, info, expectedVersion) =>
            handleCreateClient(id, info, expectedVersion)

          case SubmitOrder(id, accountId, instrument, side, quantity, expectedVersion) =>
            handleSubmitOrder(id, accountId, instrument, side, quantity, expectedVersion)

          case UpdateRiskLimits(id, limits, expectedVersion) =>
            handleUpdateRiskLimits(id, limits, expectedVersion)
        }
      }

      private def handleCreateClient(
        id: String,
        info: PersonalInfo,
        expectedVersion: Int
      ): IO[Either[CommandError, List[DomainEvent]]] = {

        for {
          currentEvents <- eventStore.getEvents(id)

          currentVersion = currentEvents.size

          result <- if (currentVersion != expectedVersion) {
            IO.pure(Left(ConcurrencyError(expectedVersion, currentVersion)))
          } else {
            val event = ClientCreated(id, info)
            for {
              _ <- eventStore.save(List(event))
              _ <- eventPublisher.publish(event)
            } yield Right(List(event))
          }

        } yield result
      }

      private def handleSubmitOrder(
        id: String,
        accountId: TradingAccountId,
        instrument: Instrument,
        side: Side,
        quantity: BigDecimal,
        expectedVersion: Int
      ): IO[Either[CommandError, List[DomainEvent]]] = {

        // Logique similaire pour les ordres
        val event = OrderSubmitted(id, accountId)
        for {
          _ <- eventStore.save(List(event))
          _ <- eventPublisher.publish(event)
        } yield Right(List(event))
      }

      private def handleUpdateRiskLimits(
        id: String,
        limits: RiskLimits,
        expectedVersion: Int
      ): IO[Either[CommandError, List[DomainEvent]]] = {

        val event = RiskLimitsUpdated(id, limits)
        for {
          _ <- eventStore.save(List(event))
          _ <- eventPublisher.publish(event)
        } yield Right(List(event))
      }
    }

    // Queries (lecture)
    sealed trait Query[T] {
      def queryId: String = UUID.randomUUID().toString
    }

    case class GetClientDetails(clientId: String) extends Query[ClientDetails]
    case class GetPortfolioSummary(accountId: String) extends Query[PortfolioSummary]
    case class GetRiskReport(clientId: String) extends Query[RiskReport]

    // Query Handlers
    class QueryHandler(readModelRepository: ReadModelRepository) {

      def handle[T](query: Query[T]): IO[T] = query match {
        case GetClientDetails(clientId) =>
          readModelRepository.getClientDetails(clientId).asInstanceOf[IO[T]]

        case GetPortfolioSummary(accountId) =>
          readModelRepository.getPortfolioSummary(accountId).asInstanceOf[IO[T]]

        case GetRiskReport(clientId) =>
          readModelRepository.getRiskReport(clientId).asInstanceOf[IO[T]]
      }
    }

    // DTOs pour les réponses
    case class ClientDetails(
      clientId: String,
      personalInfo: PersonalInfo,
      status: ClientStatus,
      accounts: List[AccountSummary]
    )

    case class PortfolioSummary(
      accountId: String,
      totalValue: BigDecimal,
      positions: List[PositionSummary],
      cash: BigDecimal
    )

    case class RiskReport(
      clientId: String,
      riskLimits: RiskLimits,
      currentExposure: BigDecimal,
      stressTestResults: List[StressTestResult]
    )

    case class AccountSummary(accountId: String, accountType: String, balance: BigDecimal)
    case class PositionSummary(instrument: String, quantity: BigDecimal, marketValue: BigDecimal)

    // Événements supplémentaires
    case class ClientCreated(clientId: String, personalInfo: PersonalInfo)
    case class OrderSubmitted(orderId: String, accountId: TradingAccountId)
    case class RiskLimitsUpdated(clientId: String, limits: RiskLimits)

    // Erreurs
    sealed trait CommandError
    case class ConcurrencyError(expectedVersion: Int, currentVersion: Int) extends CommandError

    // Interfaces
    trait EventStore {
      def save(events: List[DomainEvent]): IO[Unit]
      def getEvents(aggregateId: String): IO[List[DomainEvent]]
    }

    trait EventPublisher {
      def publish(event: DomainEvent): IO[Unit]
    }

    trait ReadModelRepository {
      def getClientDetails(clientId: String): IO[ClientDetails]
      def getPortfolioSummary(accountId: String): IO[PortfolioSummary]
      def getRiskReport(clientId: String): IO[RiskReport]
    }
  }

  // API Composition avec GraphQL
  object GraphQLApiComposition {

    // Schema GraphQL
    val schema = """
      type Query {
        client(id: ID!): Client
        portfolio(accountId: ID!): Portfolio
        riskReport(clientId: ID!): RiskReport
      }

      type Mutation {
        createClient(input: CreateClientInput!): Client!
        submitOrder(input: SubmitOrderInput!): Order!
      }

      type Client {
        id: ID!
        personalInfo: PersonalInfo!
        accounts: [Account!]!
        portfolio: Portfolio!
        riskProfile: RiskProfile!
      }

      type PersonalInfo {
        firstName: String!
        lastName: String!
        age: Int!
      }

      type Account {
        id: ID!
        type: String!
        balance: Float!
      }

      type Portfolio {
        totalValue: Float!
        positions: [Position!]!
        cash: Float!
      }

      type Position {
        instrument: Instrument!
        quantity: Float!
        marketValue: Float!
        pnl: Float!
      }

      type Instrument {
        symbol: String!
        name: String!
        price: Float!
      }

      type RiskProfile {
        tolerance: String!
        limits: RiskLimits!
      }

      type RiskLimits {
        dailyVaR: Float!
        margin: Float!
      }

      input CreateClientInput {
        firstName: String!
        lastName: String!
        taxId: String!
      }

      input SubmitOrderInput {
        accountId: ID!
        instrument: String!
        side: String!
        quantity: Float!
        price: Float
      }
    """

    // Resolvers
    class BankingGraphQLResolver(
      clientService: ClientService,
      tradingService: TradingService,
      riskService: RiskService
    ) extends GraphQLResolver {

      // Query Resolvers
      def client(id: String): IO[Client] = {
        for {
          clientDetails <- clientService.getClientDetails(id)
          portfolio <- tradingService.getPortfolio(clientDetails.accounts.head.id)
          riskProfile <- riskService.getRiskProfile(id)
        } yield Client(
          id = clientDetails.clientId,
          personalInfo = clientDetails.personalInfo,
          accounts = clientDetails.accounts,
          portfolio = portfolio,
          riskProfile = riskProfile
        )
      }

      def portfolio(accountId: String): IO[Portfolio] = {
        tradingService.getPortfolio(accountId)
      }

      def riskReport(clientId: String): IO[RiskReport] = {
        riskService.getRiskReport(clientId)
      }

      // Mutation Resolvers
      def createClient(input: CreateClientInput): IO[Client] = {
        for {
          client <- clientService.createClient(input)
          portfolio <- tradingService.createPortfolio(client.id)
          riskProfile <- riskService.createRiskProfile(client.id)
        } yield Client(
          id = client.id,
          personalInfo = client.personalInfo,
          accounts = List(client.accounts.head),
          portfolio = portfolio,
          riskProfile = riskProfile
        )
      }

      def submitOrder(input: SubmitOrderInput): IO[Order] = {
        tradingService.submitOrder(input)
      }
    }

    // Data Loaders pour le N+1 Query Problem
    class BankingDataLoaders(
      clientService: ClientService,
      tradingService: TradingService,
      riskService: RiskService
    ) {

      val clientLoader = DataLoader.newMappedDataLoader[String, Client] { keys =>
        IO.parTraverseN(10)(keys)(clientService.getClientDetails)
          .map(_.map(c => c.clientId -> c).toMap)
      }

      val portfolioLoader = DataLoader.newMappedDataLoader[String, Portfolio] { keys =>
        IO.parTraverseN(10)(keys)(tradingService.getPortfolio)
          .map(_.map(p => p.accountId -> p).toMap)
      }

      val riskLoader = DataLoader.newMappedDataLoader[String, RiskProfile] { keys =>
        IO.parTraverseN(10)(keys)(riskService.getRiskProfile)
          .map(_.map(r => r.clientId -> r).toMap)
      }
    }

    // DTOs GraphQL
    case class Client(
      id: String,
      personalInfo: PersonalInfo,
      accounts: List[Account],
      portfolio: Portfolio,
      riskProfile: RiskProfile
    )

    case class PersonalInfo(firstName: String, lastName: String, age: Int)
    case class Account(id: String, accountType: String, balance: BigDecimal)
    case class Portfolio(totalValue: BigDecimal, positions: List[Position], cash: BigDecimal)
    case class Position(instrument: Instrument, quantity: BigDecimal, marketValue: BigDecimal, pnl: BigDecimal)
    case class Instrument(symbol: String, name: String, price: BigDecimal)
    case class RiskProfile(tolerance: String, limits: RiskLimits)
    case class RiskLimits(dailyVaR: BigDecimal, margin: BigDecimal)

    case class CreateClientInput(firstName: String, lastName: String, taxId: String)
    case class SubmitOrderInput(accountId: String, instrument: String, side: String, quantity: BigDecimal, price: Option[BigDecimal])

    // Interfaces simplifiées
    trait GraphQLResolver
    trait ClientService {
      def getClientDetails(id: String): IO[Client]
      def createClient(input: CreateClientInput): IO[Client]
    }

    trait TradingService {
      def getPortfolio(accountId: String): IO[Portfolio]
      def createPortfolio(clientId: String): IO[Portfolio]
      def submitOrder(input: SubmitOrderInput): IO[Order]
    }

    trait RiskService {
      def getRiskProfile(clientId: String): IO[RiskProfile]
      def createRiskProfile(clientId: String): IO[RiskProfile]
      def getRiskReport(clientId: String): IO[RiskReport]
    }

    case class RiskReport(clientId: String, limits: RiskLimits, exposure: BigDecimal)
    case class Order(id: String, status: String)
  }

  // Gestion des erreurs distribuées
  object DistributedErrorHandling {

    // Circuit Breaker Pattern
    class ServiceCircuitBreaker(serviceName: String) {

      private var state: CircuitBreakerState = CircuitBreakerState.Closed
      private var failureCount = 0
      private var lastFailureTime: Option[Instant] = None

      private val config = CircuitBreakerConfig(
        failureThreshold = 5,
        recoveryTimeout = Duration.ofSeconds(60),
        successThreshold = 2
      )

      def call[T](operation: => IO[T]): IO[Either[CircuitBreakerError, T]] = {
        state match {
          case CircuitBreakerState.Closed =>
            executeWithFailureHandling(operation)

          case CircuitBreakerState.Open =>
            if (shouldAttemptReset()) {
              state = CircuitBreakerState.HalfOpen
              executeWithFailureHandling(operation)
            } else {
              IO.pure(Left(CircuitBreakerOpen(serviceName)))
            }

          case CircuitBreakerState.HalfOpen =>
            executeWithFailureHandling(operation)
        }
      }

      private def executeWithFailureHandling[T](operation: IO[T]): IO[Either[CircuitBreakerError, T]] = {
        operation.map(Right(_)).handleErrorWith { error =>
          recordFailure()
          IO.pure(Left(ServiceFailure(serviceName, error.getMessage)))
        }
      }

      private def recordFailure(): Unit = {
        failureCount += 1
        lastFailureTime = Some(Instant.now())

        if (failureCount >= config.failureThreshold) {
          state = CircuitBreakerState.Open
        }
      }

      def recordSuccess(): Unit = {
        failureCount = 0
        state = CircuitBreakerState.Closed
      }

      private def shouldAttemptReset(): Boolean = {
        lastFailureTime.exists { time =>
          Duration.between(time, Instant.now()).compareTo(config.recoveryTimeout) > 0
        }
      }
    }

    // Bulkhead Pattern
    class ServiceBulkhead(maxConcurrentCalls: Int) {

      private val semaphore = new Semaphore(maxConcurrentCalls)

      def call[T](operation: => IO[T]): IO[Either[BulkheadError, T]] = {
        IO.delay(semaphore.tryAcquire()).flatMap { acquired =>
          if (acquired) {
            operation.map(Right(_)).handleErrorWith { error =>
              IO.delay(semaphore.release())
              IO.pure(Left(ServiceOverloaded(error.getMessage)))
            }.map { result =>
              semaphore.release()
              result
            }
          } else {
            IO.pure(Left(BulkheadFull))
          }
        }
      }
    }

    // Retry avec Backoff
    class RetryWithBackoff(maxAttempts: Int, initialDelay: Duration) {

      def execute[T](operation: => IO[T]): IO[Either[RetryError, T]] = {
        def attempt(currentAttempt: Int, delay: Duration): IO[Either[RetryError, T]] = {
          operation.map(Right(_)).handleErrorWith { error =>
            if (currentAttempt < maxAttempts) {
              IO.sleep(delay) *>
                attempt(currentAttempt + 1, delay.multipliedBy(2))
            } else {
              IO.pure(Left(MaxRetriesExceeded(error.getMessage, maxAttempts)))
            }
          }
        }

        attempt(1, initialDelay)
      }
    }

    // Timeout Pattern
    class ServiceTimeout(timeout: Duration) {

      def call[T](operation: IO[T]): IO[Either[TimeoutError, T]] = {
        val timeoutIO = IO.sleep(timeout) *> IO.raiseError(new TimeoutException("Service timeout"))

        IO.race(operation, timeoutIO).map {
          case Left(result) => Right(result)
          case Right(_) => Left(ServiceTimeout(timeout))
        }
      }
    }

    // États du Circuit Breaker
    enum CircuitBreakerState {
      case Closed, Open, HalfOpen
    }

    case class CircuitBreakerConfig(
      failureThreshold: Int,
      recoveryTimeout: Duration,
      successThreshold: Int
    )

    // Erreurs
    sealed trait CircuitBreakerError
    case class CircuitBreakerOpen(serviceName: String) extends CircuitBreakerError
    case class ServiceFailure(serviceName: String, reason: String) extends CircuitBreakerError

    sealed trait BulkheadError
    case object BulkheadFull extends BulkheadError
    case class ServiceOverloaded(reason: String) extends BulkheadError

    sealed trait RetryError
    case class MaxRetriesExceeded(reason: String, attempts: Int) extends RetryError

    sealed trait TimeoutError
    case class ServiceTimeout(duration: Duration) extends TimeoutError
  }

  // Types utilitaires
  case class ClientId(value: String)
  case class TradingAccountId(value: String)
  case class OrderId(value: String)

  case class Instrument(symbol: String, name: String, instrumentType: String)
  enum Side { case BUY, SELL }

  case class RiskLimits(dailyVaR: BigDecimal, margin: BigDecimal)

  // Simplifications pour les autres types
  case class PersonalInfo(firstName: String, lastName: String, age: Int)
  case class DomainEvent(aggregateId: String, topic: String = "default")
}
```

Cette architecture microservices complète démontre comment décomposer un système bancaire complexe en services indépendants, communicants et résilients. Les patterns présentés (CQRS, Event Sourcing, API Composition, gestion d'erreurs distribuée) constituent les fondations d'une architecture moderne et évolutive. Le chapitre suivant explorera les APIs REST et gRPC pour l'exposition des services.