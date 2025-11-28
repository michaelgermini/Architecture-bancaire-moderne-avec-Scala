# 3.1. DDD appliqué à la banque

## Le langage du métier : quand le code parle business

Imaginez un instant une équipe de développement où les développeurs discutent naturellement de "virements interbancaires", "couvertures de risque" et "appréciations de crédit" avec la même aisance que les traders et banquiers. Le Domain-Driven Design (DDD) transforme cette vision en réalité : une approche où le code reflète fidèlement le langage et les concepts du métier bancaire.

Dans les systèmes financiers, le DDD n'est pas un luxe architectural mais une nécessité absolue pour maintenir la complexité métier sous contrôle et garantir que le système évolue en harmonie avec les besoins business.

### Architecture CQRS dans un système bancaire

Le pattern CQRS (Command Query Responsibility Segregation) sépare les opérations de lecture et d'écriture pour optimiser chaque côté indépendamment :

```mermaid
graph TB
    subgraph "Write Model"
        WriteAPI[Write API]
        CommandHandler[Command Handler]
        DomainModel[Domain Model]
        EventBus[Event Bus]
    end
    
    subgraph "Read Model"
        ReadAPI[Read API]
        QueryHandler[Query Handler]
        ReadDB[(Read Database<br/>Optimisé pour lectures)]
    end
    
    subgraph "Projection"
        Projection[Event Projector]
    end
    
    WriteAPI --> CommandHandler
    CommandHandler --> DomainModel
    DomainModel --> EventBus
    EventBus --> Projection
    Projection --> ReadDB
    ReadAPI --> QueryHandler
    QueryHandler --> ReadDB
```

**Avantages CQRS :**
- Optimisation indépendante des modèles de lecture/écriture
- Scalabilité horizontale
- Flexibilité dans le choix des technologies

> 💡 **Conseil** : Utilisez CQRS pour les domaines avec des besoins de lecture très différents des besoins d'écriture, comme les systèmes bancaires où les requêtes de consultation sont beaucoup plus fréquentes que les modifications.

### Bounded Contexts : Les frontières du domaine bancaire

```scala
// Architecture DDD pour les systèmes bancaires
object BankingDDD {

  // Bounded Context: Trading
  object TradingContext {

    // Agrégat principal: Trading Account
    case class TradingAccount(
      id: TradingAccountId,
      client: Client,
      portfolio: Portfolio,
      margin: Margin,
      status: AccountStatus
    ) {

      def executeOrder(order: Order): Either[TradingError, (TradingAccount, Trade)] = {
        for {
          // Validation des règles métier
          _ <- validateOrder(order)

          // Vérification des limites de risque
          _ <- checkRiskLimits(order)

          // Calcul du nouveau portefeuille
          updatedPortfolio <- portfolio.applyOrder(order)

          // Mise à jour de la marge
          updatedMargin <- margin.updateAfterTrade(order)

          // Création du trade
          trade = Trade.fromOrder(order, this.id)

        } yield (
          copy(portfolio = updatedPortfolio, margin = updatedMargin),
          trade
        )
      }

      def checkRiskLimits(order: Order): Either[TradingError, Unit] = {
        val potentialLoss = order.estimatePotentialLoss(portfolio)

        if (potentialLoss > margin.availableMargin) {
          Left(InsufficientMargin(potentialLoss, margin.availableMargin))
        } else if (potentialLoss > portfolio.maxDrawdown) {
          Left(MaxDrawdownExceeded(potentialLoss, portfolio.maxDrawdown))
        } else {
          Right(())
        }
      }

      private def validateOrder(order: Order): Either[TradingError, Unit] = {
        if (order.quantity <= 0) {
          Left(InvalidOrderQuantity(order.quantity))
        } else if (order.price <= 0) {
          Left(InvalidOrderPrice(order.price))
        } else if (!portfolio.hasInstrument(order.instrument)) {
          Left(InstrumentNotInPortfolio(order.instrument))
        } else {
          Right(())
        }
      }
    }

    // Value Objects du domaine Trading
    case class Order(
      id: OrderId,
      instrument: Instrument,
      side: Side,
      orderType: OrderType,
      quantity: BigDecimal,
      price: Option[BigDecimal],
      timeInForce: TimeInForce
    ) {

      def estimatePotentialLoss(portfolio: Portfolio): BigDecimal = {
        orderType match {
          case OrderType.Market =>
            // Perte potentielle basée sur le spread
            quantity * portfolio.getInstrument(instrument).currentPrice * 0.02 // 2% spread

          case OrderType.Limit =>
            // Perte potentielle basée sur le prix limite
            quantity * (portfolio.getInstrument(instrument).currentPrice - price.get)

          case OrderType.Stop =>
            // Perte potentielle basée sur le stop loss
            quantity * (price.get - portfolio.getInstrument(instrument).currentPrice)
        }
      }
    }

    case class Trade(
      id: TradeId,
      accountId: TradingAccountId,
      instrument: Instrument,
      side: Side,
      quantity: BigDecimal,
      price: BigDecimal,
      executedAt: Instant,
      commission: BigDecimal
    )

    object Trade {
      def fromOrder(order: Order, accountId: TradingAccountId): Trade = {
        val executionPrice = order.price.getOrElse(/* prix de marché */ BigDecimal(100))
        val commission = calculateCommission(order.quantity, executionPrice)

        Trade(
          id = TradeId.generate(),
          accountId = accountId,
          instrument = order.instrument,
          side = order.side,
          quantity = order.quantity,
          price = executionPrice,
          executedAt = Instant.now(),
          commission = commission
        )
      }

      private def calculateCommission(quantity: BigDecimal, price: BigDecimal): BigDecimal = {
        // Commission de 0.1% du montant
        quantity * price * 0.001
      }
    }

    // Domain Events
    sealed trait TradingEvent {
      def accountId: TradingAccountId
      def timestamp: Instant = Instant.now()
    }

    case class OrderExecuted(
      accountId: TradingAccountId,
      order: Order,
      trade: Trade
    ) extends TradingEvent

    case class MarginCallTriggered(
      accountId: TradingAccountId,
      requiredMargin: BigDecimal,
      availableMargin: BigDecimal
    ) extends TradingEvent

    case class RiskLimitBreached(
      accountId: TradingAccountId,
      breachedLimit: String,
      currentValue: BigDecimal,
      threshold: BigDecimal
    ) extends TradingEvent

    // Domain Errors
    sealed trait TradingError {
      def message: String
    }

    case class InsufficientMargin(required: BigDecimal, available: BigDecimal) extends TradingError {
      def message = s"Insufficient margin. Required: $required, Available: $available"
    }

    case class MaxDrawdownExceeded(loss: BigDecimal, limit: BigDecimal) extends TradingError {
      def message = s"Maximum drawdown exceeded. Loss: $loss, Limit: $limit"
    }

    case class InvalidOrderQuantity(quantity: BigDecimal) extends TradingError {
      def message = s"Invalid order quantity: $quantity"
    }

    case class InvalidOrderPrice(price: BigDecimal) extends TradingError {
      def message = s"Invalid order price: $price"
    }

    case class InstrumentNotInPortfolio(instrument: Instrument) extends TradingError {
      def message = s"Instrument ${instrument.symbol} not in portfolio"
    }
  }

  // Bounded Context: Risk Management
  object RiskManagementContext {

    // Agrégat: Risk Profile
    case class RiskProfile(
      id: RiskProfileId,
      clientId: ClientId,
      riskTolerance: RiskTolerance,
      varLimits: VaRLimits,
      stressTestResults: List[StressTestResult],
      lastUpdated: Instant
    ) {

      def assessTradeRisk(trade: Trade): RiskAssessment = {
        val varImpact = calculateVaRImpact(trade)
        val stressImpact = calculateStressImpact(trade)

        val overallRisk = (varImpact.severity + stressImpact.severity) / 2.0

        if (overallRisk > riskTolerance.maxRiskScore) {
          RiskAssessment.Rejected(s"Risk score $overallRisk exceeds tolerance ${riskTolerance.maxRiskScore}")
        } else {
          RiskAssessment.Approved
        }
      }

      def updateVaRLimits(newLimits: VaRLimits): RiskProfile = {
        copy(varLimits = newLimits, lastUpdated = Instant.now())
      }

      private def calculateVaRImpact(trade: Trade): RiskImpact = {
        // Calcul de l'impact sur la VaR
        val positionSize = trade.quantity * trade.price
        val varContribution = positionSize * 0.02 // 2% contribution simplifiée

        RiskImpact(
          severity = if (varContribution > varLimits.dailyVaRLimit * 0.1) 0.8 else 0.2,
          contribution = varContribution
        )
      }

      private def calculateStressImpact(trade: Trade): RiskImpact = {
        // Calcul de l'impact en scénario de stress
        val stressLoss = trade.quantity * trade.price * 0.15 // 15% loss en stress
        val stressContribution = stressLoss

        RiskImpact(
          severity = if (stressContribution > varLimits.stressTestLimit * 0.1) 0.9 else 0.3,
          contribution = stressContribution
        )
      }
    }

    case class VaRLimits(
      dailyVaRLimit: BigDecimal,
      monthlyVaRLimit: BigDecimal,
      stressTestLimit: BigDecimal
    )

    case class RiskTolerance(
      maxRiskScore: Double,
      riskHorizon: RiskHorizon,
      riskPreferences: Set[RiskPreference]
    )

    enum RiskHorizon {
      case Intraday, Daily, Weekly, Monthly
    }

    enum RiskPreference {
      case Conservative, Moderate, Aggressive
    }

    case class RiskImpact(severity: Double, contribution: BigDecimal)

    enum RiskAssessment {
      case Approved
      case Rejected(reason: String)
    }

    case class StressTestResult(
      scenario: String,
      loss: BigDecimal,
      probability: Double,
      executedAt: Instant
    )

    // Domain Events
    case class RiskProfileUpdated(
      profileId: RiskProfileId,
      changes: List[String],
      updatedBy: UserId
    )

    case class RiskLimitBreached(
      profileId: RiskProfileId,
      breachedLimit: String,
      currentValue: BigDecimal,
      threshold: BigDecimal
    )
  }

  // Bounded Context: Client Management
  object ClientManagementContext {

    // Agrégat: Client
    case class Client(
      id: ClientId,
      personalInfo: PersonalInfo,
      financialProfile: FinancialProfile,
      accounts: List[AccountRef],
      status: ClientStatus,
      onboardedAt: Instant
    ) {

      def openAccount(accountType: AccountType, initialDeposit: Money): Either[ClientError, Client] = {
        for {
          _ <- validateAccountOpening(accountType)
          _ <- validateInitialDeposit(initialDeposit, accountType)

          newAccount = AccountRef(
            id = AccountId.generate(),
            accountType = accountType,
            balance = initialDeposit
          )

        } yield copy(accounts = accounts :+ newAccount)
      }

      def updateFinancialProfile(newProfile: FinancialProfile): Client = {
        copy(financialProfile = newProfile)
      }

      def changeStatus(newStatus: ClientStatus, reason: String): Either[ClientError, Client] = {
        (status, newStatus) match {
          case (ClientStatus.Active, ClientStatus.Suspended) =>
            Right(copy(status = newStatus))
          case (ClientStatus.Suspended, ClientStatus.Active) =>
            Right(copy(status = newStatus))
          case (oldStatus, newStatus) if oldStatus == newStatus =>
            Left(InvalidStatusChange(s"Already in status $newStatus"))
          case _ =>
            Left(InvalidStatusChange(s"Cannot change from $status to $newStatus"))
        }
      }

      private def validateAccountOpening(accountType: AccountType): Either[ClientError, Unit] = {
        if (status != ClientStatus.Active) {
          Left(ClientNotActive(status))
        } else if (accounts.exists(_.accountType == accountType && accountType.maxPerClient.exists(_ <= accounts.count(_.accountType == accountType)))) {
          Left(AccountTypeLimitExceeded(accountType))
        } else {
          Right(())
        }
      }

      private def validateInitialDeposit(deposit: Money, accountType: AccountType): Either[ClientError, Unit] = {
        if (deposit < accountType.minimumDeposit) {
          Left(InsufficientInitialDeposit(deposit, accountType.minimumDeposit))
        } else {
          Right(())
        }
      }
    }

    // Value Objects
    case class PersonalInfo(
      firstName: String,
      lastName: String,
      dateOfBirth: LocalDate,
      taxId: String,
      addresses: List[Address]
    )

    case class FinancialProfile(
      annualIncome: Money,
      netWorth: Money,
      riskTolerance: RiskTolerance,
      investmentExperience: InvestmentExperience,
      employmentStatus: EmploymentStatus
    )

    case class AccountRef(
      id: AccountId,
      accountType: AccountType,
      balance: Money
    )

    enum ClientStatus {
      case Prospect, Active, Suspended, Closed
    }

    enum InvestmentExperience {
      case Beginner, Intermediate, Advanced, Expert
    }

    enum EmploymentStatus {
      case Employed, SelfEmployed, Unemployed, Retired
    }

    // Domain Events
    case class ClientOnboarded(
      clientId: ClientId,
      onboardedBy: UserId,
      initialDeposit: Money
    )

    case class AccountOpened(
      clientId: ClientId,
      accountId: AccountId,
      accountType: AccountType,
      initialDeposit: Money
    )

    case class ClientStatusChanged(
      clientId: ClientId,
      oldStatus: ClientStatus,
      newStatus: ClientStatus,
      reason: String,
      changedBy: UserId
    )

    // Domain Errors
    sealed trait ClientError {
      def message: String
    }

    case class ClientNotActive(status: ClientStatus) extends ClientError {
      def message = s"Client is not active (status: $status)"
    }

    case class AccountTypeLimitExceeded(accountType: AccountType) extends ClientError {
      def message = s"Maximum number of ${accountType.name} accounts exceeded"
    }

    case class InsufficientInitialDeposit(provided: Money, required: Money) extends ClientError {
      def message = s"Insufficient initial deposit. Provided: $provided, Required: $required"
    }

    case class InvalidStatusChange(reason: String) extends ClientError {
      def message = reason
    }
  }

  // Context Mapping: Relations entre Bounded Contexts
  object ContextMapping {

    // Anti-Corruption Layer entre Trading et Client Management
    class TradingToClientAdapter(clientService: ClientService) {

      def enrichTradeWithClientInfo(trade: TradingContext.Trade): IO[EnrichedTrade] = {
        for {
          clientInfo <- clientService.getClientInfo(trade.accountId.clientId)
          riskProfile <- clientService.getRiskProfile(trade.accountId.clientId)

        } yield EnrichedTrade(
          trade = trade,
          clientSegment = clientInfo.segment,
          riskTolerance = riskProfile.riskTolerance,
          regulatoryFlags = clientInfo.regulatoryFlags
        )
      }
    }

    // Published Language pour la communication inter-contextes
    case class EnrichedTrade(
      trade: TradingContext.Trade,
      clientSegment: ClientSegment,
      riskTolerance: RiskTolerance,
      regulatoryFlags: Set[RegulatoryFlag]
    )

    enum ClientSegment {
      case Retail, PrivateBanking, Institutional
    }

    enum RegulatoryFlag {
      case PEP, HighRisk, Sanctioned, EnhancedDueDiligence
    }

    // Open Host Service pour l'exposition des données
    class BankingOpenHostService(
      tradingService: TradingContext.TradingService,
      riskService: RiskManagementContext.RiskService,
      clientService: ClientManagementContext.ClientService
    ) {

      def getClientPortfolioView(clientId: ClientId): IO[UnifiedPortfolioView] = {
        for {
          tradingAccounts <- tradingService.getClientTradingAccounts(clientId)
          riskProfile <- riskService.getClientRiskProfile(clientId)
          clientInfo <- clientService.getClientBasicInfo(clientId)

        } yield UnifiedPortfolioView(
          client = clientInfo,
          tradingAccounts = tradingAccounts,
          riskProfile = riskProfile,
          lastUpdated = Instant.now()
        )
      }

      def executeUnifiedOrder(clientId: ClientId, order: UnifiedOrder): IO[OrderResult] = {
        // Traduction de l'ordre unifié vers les contextes appropriés
        order.orderType match {
          case UnifiedOrderType.Trading =>
            tradingService.executeOrder(clientId, order.asTradingOrder)

          case UnifiedOrderType.Investment =>
            // Routage vers le context Investment
            IO.raiseError(new NotImplementedError("Investment orders not yet implemented"))

          case UnifiedOrderType.Payment =>
            // Routage vers le context Payments
            IO.raiseError(new NotImplementedError("Payment orders not yet implemented"))
        }
      }
    }

    case class UnifiedPortfolioView(
      client: ClientBasicInfo,
      tradingAccounts: List[TradingAccountSummary],
      riskProfile: RiskProfileSummary,
      lastUpdated: Instant
    )

    case class ClientBasicInfo(id: ClientId, name: String, segment: ClientSegment)
    case class TradingAccountSummary(id: TradingAccountId, portfolioValue: Money, marginUsed: BigDecimal)
    case class RiskProfileSummary(riskTolerance: RiskTolerance, currentVaR: BigDecimal)

    case class UnifiedOrder(
      instrument: Instrument,
      side: Side,
      quantity: BigDecimal,
      orderType: UnifiedOrderType,
      price: Option[BigDecimal]
    ) {
      def asTradingOrder: TradingContext.Order = {
        TradingContext.Order(
          id = OrderId.generate(),
          instrument = instrument,
          side = side,
          orderType = TradingContext.OrderType.Limit,
          quantity = quantity,
          price = price,
          timeInForce = TimeInForce.DAY
        )
      }
    }

    enum UnifiedOrderType {
      case Trading, Investment, Payment
    }

    enum OrderResult {
      case Executed(trade: TradingContext.Trade)
      case Rejected(reason: String)
      case Pending(orderId: OrderId)
    }

    // Interfaces pour les services
    trait ClientService {
      def getClientInfo(clientId: ClientId): IO[ClientInfo]
      def getRiskProfile(clientId: ClientId): IO[RiskProfile]
    }

    case class ClientInfo(segment: ClientSegment, regulatoryFlags: Set[RegulatoryFlag])
  }

  // Infrastructure commune
  case class Money(amount: BigDecimal, currency: Currency)
  case class Currency(code: String)

  case class Instrument(symbol: String, name: String, instrumentType: InstrumentType)
  enum InstrumentType { case Stock, Bond, Option, Future, Forex }

  enum Side { case BUY, SELL }
  enum TimeInForce { case DAY, GTC, IOC, FOK }

  case class TradingAccountId(value: String)
  case class ClientId(value: String)
  case class OrderId(value: String)
  case class TradeId(value: String)
  case class RiskProfileId(value: String)
  case class UserId(value: String)
  case class AccountId(value: String)

  // Factories pour générer les IDs
  object TradingAccountId {
    def generate(): TradingAccountId = TradingAccountId(java.util.UUID.randomUUID().toString)
  }

  object OrderId {
    def generate(): OrderId = OrderId(java.util.UUID.randomUUID().toString)
  }

  object TradeId {
    def generate(): TradeId = TradeId(java.util.UUID.randomUUID().toString)
  }

  object RiskProfileId {
    def generate(): RiskProfileId = RiskProfileId(java.util.UUID.randomUUID().toString)
  }

  object AccountId {
    def generate(): AccountId = AccountId(java.util.UUID.randomUUID().toString)
  }

  // Simplifications pour les autres classes
  case class Client(id: ClientId, name: String)
  case class Portfolio(positions: List[Position] = List.empty) {
    def applyOrder(order: TradingContext.Order): Either[TradingError, Portfolio] = Right(this)
    def hasInstrument(instrument: Instrument): Boolean = true
    def getInstrument(instrument: Instrument): Position = Position(instrument, 100, BigDecimal(100))
    val maxDrawdown: BigDecimal = BigDecimal(10000)
  }
  case class Position(instrument: Instrument, quantity: BigDecimal, currentPrice: BigDecimal)
  case class Margin(availableMargin: BigDecimal = BigDecimal(10000))
  object Margin {
    def empty: Margin = Margin()
  }
  enum AccountStatus { case Active, Suspended, Closed }

  // Types simplifiés
  type TradingService = AnyRef
  type RiskService = AnyRef
  type ClientService = AnyRef
}
```

#### Event Storming : Modélisation collaborative du domaine

```scala
// Event Storming pour la modélisation collaborative du domaine bancaire
object BankingEventStorming {

  // Événements du domaine identifiés lors de l'Event Storming
  sealed trait DomainEvent {
    def eventId: EventId = EventId.generate()
    def timestamp: Instant = Instant.now()
    def aggregateId: String
    def version: Int = 1
  }

  // Processus: Ouverture de compte client
  object ClientOnboardingEvents {

    case class ClientProspectRegistered(
      aggregateId: String,
      prospectId: ProspectId,
      personalInfo: PersonalInfo,
      source: ClientSource
    ) extends DomainEvent

    case class ClientKycVerificationStarted(
      aggregateId: String,
      prospectId: ProspectId,
      verificationId: VerificationId
    ) extends DomainEvent

    case class ClientKycVerificationCompleted(
      aggregateId: String,
      prospectId: ProspectId,
      verificationResult: KycResult,
      riskProfile: RiskProfile
    ) extends DomainEvent

    case class ClientAccountOpened(
      aggregateId: String,
      clientId: ClientId,
      accountId: AccountId,
      accountType: AccountType,
      initialDeposit: Money
    ) extends DomainEvent

    case class ClientWelcomePackSent(
      aggregateId: String,
      clientId: ClientId,
      deliveryMethod: DeliveryMethod
    ) extends DomainEvent
  }

  // Processus: Exécution d'ordre de trading
  object TradingExecutionEvents {

    case class TradingOrderSubmitted(
      aggregateId: String,
      orderId: OrderId,
      accountId: TradingAccountId,
      instrument: Instrument,
      side: Side,
      quantity: BigDecimal,
      orderType: OrderType
    ) extends DomainEvent

    case class TradingOrderValidated(
      aggregateId: String,
      orderId: OrderId,
      validationResult: ValidationResult
    ) extends DomainEvent

    case class TradingOrderExecuted(
      aggregateId: String,
      orderId: OrderId,
      executionId: ExecutionId,
      executedQuantity: BigDecimal,
      executedPrice: BigDecimal,
      commission: BigDecimal
    ) extends DomainEvent

    case class TradingOrderPartiallyFilled(
      aggregateId: String,
      orderId: OrderId,
      filledQuantity: BigDecimal,
      remainingQuantity: BigDecimal
    ) extends DomainEvent

    case class TradingOrderCompleted(
      aggregateId: String,
      orderId: OrderId,
      finalStatus: OrderStatus
    ) extends DomainEvent

    case class TradingPositionUpdated(
      aggregateId: String,
      accountId: TradingAccountId,
      instrument: Instrument,
      newQuantity: BigDecimal,
      newAveragePrice: BigDecimal
    ) extends DomainEvent
  }

  // Processus: Gestion du risque
  object RiskManagementEvents {

    case class RiskLimitDefined(
      aggregateId: String,
      clientId: ClientId,
      limitType: RiskLimitType,
      threshold: BigDecimal,
      timeHorizon: RiskHorizon
    ) extends DomainEvent

    case class RiskLimitBreached(
      aggregateId: String,
      clientId: ClientId,
      limitType: RiskLimitType,
      currentValue: BigDecimal,
      threshold: BigDecimal,
      breachTime: Instant
    ) extends DomainEvent

    case class RiskMitigationActionTriggered(
      aggregateId: String,
      clientId: ClientId,
      actionType: MitigationAction,
      triggeredBy: RiskEvent
    ) extends DomainEvent

    case class StressTestExecuted(
      aggregateId: String,
      portfolioId: PortfolioId,
      scenarioName: String,
      testResult: StressTestResult,
      executedAt: Instant
    ) extends DomainEvent

    case class MarginCallIssued(
      aggregateId: String,
      accountId: TradingAccountId,
      requiredMargin: BigDecimal,
      availableMargin: BigDecimal,
      deadline: Instant
    ) extends DomainEvent
  }

  // Processus: Règlement et settlement
  object SettlementEvents {

    case class SettlementInstructionCreated(
      aggregateId: String,
      instructionId: SettlementInstructionId,
      tradeId: TradeId,
      settlementDate: LocalDate,
      amount: Money,
      parties: SettlementParties
    ) extends DomainEvent

    case class SettlementInstructionValidated(
      aggregateId: String,
      instructionId: SettlementInstructionId,
      validationResult: ValidationResult
    ) extends DomainEvent

    case class SettlementFundsReserved(
      aggregateId: String,
      instructionId: SettlementInstructionId,
      accountId: AccountId,
      amount: Money
    ) extends DomainEvent

    case class SettlementExecuted(
      aggregateId: String,
      instructionId: SettlementInstructionId,
      executionResult: SettlementResult,
      executedAt: Instant
    ) extends DomainEvent

    case class SettlementFailed(
      aggregateId: String,
      instructionId: SettlementInstructionId,
      failureReason: SettlementFailureReason,
      failedAt: Instant
    ) extends DomainEvent
  }

  // Politiques et règles métier (Event Handlers)
  object BusinessRules {

    // Saga pour l'ouverture de compte
    class ClientOnboardingSaga extends Saga[ClientOnboardingEvents.type] {

      def handle(event: DomainEvent): List[Command] = event match {
        case ClientOnboardingEvents.ClientProspectRegistered(id, prospectId, info, source) =>
          List(StartKycVerification(prospectId))

        case ClientOnboardingEvents.ClientKycVerificationCompleted(id, prospectId, result, riskProfile) =>
          result match {
            case KycResult.Approved =>
              List(
                OpenClientAccount(prospectId, riskProfile),
                SendComplianceApproval(prospectId)
              )
            case KycResult.Rejected(reason) =>
              List(SendRejectionNotification(prospectId, reason))
            case KycResult.NeedsReview =>
              List(EscalateToComplianceOfficer(prospectId))
          }

        case ClientOnboardingEvents.ClientAccountOpened(id, clientId, accountId, accountType, deposit) =>
          List(
            SendWelcomeEmail(clientId),
            ScheduleWelcomeCall(clientId),
            CreateInitialRiskLimits(clientId)
          )

        case _ => List.empty
      }
    }

    // Saga pour l'exécution d'ordre
    class TradingExecutionSaga extends Saga[TradingExecutionEvents.type] {

      def handle(event: DomainEvent): List[Command] = event match {
        case TradingExecutionEvents.TradingOrderSubmitted(id, orderId, accountId, instrument, side, quantity, orderType) =>
          List(
            ValidateOrder(orderId),
            CheckRiskLimits(orderId, accountId),
            ReserveLiquidity(orderId, accountId, quantity * instrument.priceEstimate)
          )

        case TradingExecutionEvents.TradingOrderValidated(id, orderId, ValidationResult.Valid) =>
          List(ExecuteOrder(orderId))

        case TradingExecutionEvents.TradingOrderValidated(id, orderId, ValidationResult.Invalid(reasons)) =>
          List(CancelOrder(orderId, reasons))

        case TradingExecutionEvents.TradingOrderExecuted(id, orderId, executionId, execQty, execPrice, commission) =>
          List(
            UpdatePortfolio(orderId, execQty, execPrice),
            CalculateCommission(orderId, commission),
            GenerateTradeConfirmation(orderId)
          )

        case _ => List.empty
      }
    }

    // Règles métier réactives
    object ReactiveBusinessRules {

      // Règle: Margin Call automatique
      val marginCallRule: EventHandler[RisKManagementEvents] = {
        case RiskManagementEvents.RiskLimitBreached(id, clientId, RiskLimitType.Margin, current, threshold, time) =>
          if (current / threshold > 1.1) { // 10% au-dessus du seuil
            List(IssueMarginCall(clientId, current - threshold, time.plusHours(24)))
          } else {
            List.empty
          }
      }

      // Règle: Escalade automatique pour les gros montants
      val largeTradeEscalationRule: EventHandler[TradingExecutionEvents] = {
        case TradingExecutionEvents.TradingOrderSubmitted(id, orderId, accountId, instrument, side, quantity, orderType) =>
          val estimatedValue = quantity * instrument.priceEstimate
          if (estimatedValue > BigDecimal(100000)) { // > 100k
            List(RequireDualApproval(orderId, "Large trade amount"))
          } else {
            List.empty
          }
      }

      // Règle: Surveillance des patterns suspects
      val suspiciousPatternRule: EventHandler[TradingExecutionEvents] = {
        case TradingExecutionEvents.TradingOrderExecuted(id, orderId, executionId, qty, price, commission) =>
          // Détection de patterns suspects (wash trading, etc.)
          if (isSuspiciousPattern(orderId)) {
            List(
              FlagForInvestigation(orderId, "Suspicious trading pattern"),
              NotifyComplianceTeam(orderId)
            )
          } else {
            List.empty
          }
      }
    }
  }

  // Ubiquitous Language - Termes métier standardisés
  object BankingUbiquitousLanguage {

    // Noms standardisés pour éviter la confusion
    type Client = Customer
    type Account = BankingAccount
    type Order = TradingOrder
    type Trade = ExecutedTrade
    type Position = PortfolioPosition
    type Instrument = FinancialInstrument
    type Settlement = TradeSettlement
    type Clearing = TradeClearing

    // Opérations métier courantes
    def `open account`(client: Client, accountType: AccountType, initialDeposit: Money): Account = ???
    def `place order`(account: Account, instrument: Instrument, order: Order): Trade = ???
    def `transfer money`(from: Account, to: Account, amount: Money): Transfer = ???
    def `calculate risk`(portfolio: Portfolio, scenario: RiskScenario): RiskMetrics = ???
    def `settle trade`(trade: Trade, settlementDate: LocalDate): Settlement = ???

    // États métier
    enum AccountState { case `account opened`, `account active`, `account suspended`, `account closed` }
    enum OrderState { case `order submitted`, `order validated`, `order executed`, `order cancelled` }
    enum TradeState { case `trade executed`, `trade settled`, `trade failed` }

    // Rôles métier
    enum BusinessRole {
      case `retail client`, `private banker`, `trader`, `risk manager`,
           `compliance officer`, `settlement officer`, `operations manager`
    }
  }

  // Architecture en oignon (Onion Architecture)
  object OnionArchitecture {

    // Couche Domaine (Domain Layer) - Règles métier pures
    object DomainLayer {

      // Entities (Agrégats)
      case class Client(id: ClientId, name: String, accounts: List[AccountId])
      case class Account(id: AccountId, balance: Money, status: AccountStatus)

      // Domain Services (Logique métier complexe)
      class TransferService {
        def transfer(from: Account, to: Account, amount: Money): Either[DomainError, TransferResult] = {
          // Logique métier pure
          ???
        }
      }

      // Value Objects
      case class Money(amount: BigDecimal, currency: Currency)
      case class TransferResult(transferId: TransferId, executedAt: Instant)

      // Domain Events
      case class TransferExecuted(from: AccountId, to: AccountId, amount: Money)
    }

    // Couche Application (Application Layer) - Cas d'usage
    object ApplicationLayer {

      // Application Services (Use Cases)
      class TransferMoneyUseCase(
        transferService: DomainLayer.TransferService,
        accountRepository: AccountRepository,
        eventPublisher: DomainEventPublisher
      ) {

        def execute(command: TransferMoneyCommand): Either[ApplicationError, TransferResult] = {
          for {
            fromAccount <- accountRepository.get(command.fromAccount)
            toAccount <- accountRepository.get(command.toAccount)

            transferResult <- transferService.transfer(fromAccount, toAccount, command.amount)

            _ = eventPublisher.publish(TransferExecuted(command.fromAccount, command.toAccount, command.amount))

          } yield transferResult
        }
      }

      case class TransferMoneyCommand(fromAccount: AccountId, toAccount: AccountId, amount: Money)
    }

    // Couche Infrastructure (Infrastructure Layer) - Adaptateurs
    object InfrastructureLayer {

      // Repository Implementation
      class PostgresAccountRepository extends AccountRepository {
        def get(id: AccountId): Either[InfrastructureError, Account] = ???
        def save(account: Account): Either[InfrastructureError, Unit] = ???
      }

      // Event Publisher Implementation
      class KafkaEventPublisher extends DomainEventPublisher {
        def publish(event: DomainEvent): Unit = ???
      }
    }

    // Interfaces (contrats entre couches)
    trait AccountRepository {
      def get(id: AccountId): Either[InfrastructureError, Account]
      def save(account: Account): Either[InfrastructureError, Unit]
    }

    trait DomainEventPublisher {
      def publish(event: DomainEvent): Unit
    }

    // Erreurs par couche
    sealed trait DomainError
    sealed trait ApplicationError
    sealed trait InfrastructureError

    case class AccountNotFound(id: AccountId) extends DomainError
    case class InsufficientFunds(balance: Money, requested: Money) extends DomainError
  }

  // Types utilitaires
  case class EventId(value: String)
  object EventId {
    def generate(): EventId = EventId(java.util.UUID.randomUUID().toString)
  }

  case class ProspectId(value: String)
  case class VerificationId(value: String)
  case class UserId(value: String)

  case class PersonalInfo(firstName: String, lastName: String, dateOfBirth: LocalDate)
  enum ClientSource { case Online, Branch, Referral }
  enum KycResult { case Approved, Rejected, NeedsReview }
  enum DeliveryMethod { case Email, Post, InBranch }

  case class ExecutionId(value: String)
  enum OrderStatus { case Pending, Executed, Cancelled }
  enum ValidationResult { case Valid; case Invalid(reasons: List[String]) }

  enum RiskLimitType { case VaR, StressTest, Margin, Concentration }
  enum RiskHorizon { case Daily, Weekly, Monthly }
  enum MitigationAction { case ReducePosition, AddMargin, SuspendTrading }

  case class SettlementInstructionId(value: String)
  case class SettlementParties(deliverer: AccountId, receiver: AccountId)
  enum SettlementResult { case Success, Failed(reason: String) }
  enum SettlementFailureReason { case InsufficientFunds, AccountFrozen, SystemError }

  case class PortfolioId(value: String)
  case class ClientId(value: String)
  case class AccountId(value: String)
  case class TradingAccountId(value: String)
  case class OrderId(value: String)
  case class TradeId(value: String)

  // Traits et classes abstraites
  trait Saga[T] {
    def handle(event: DomainEvent): List[Command]
  }

  trait Command
  trait EventHandler[T] {
    def apply(event: DomainEvent): List[Command]
  }

  // Commandes simplifiées
  case class StartKycVerification(prospectId: ProspectId) extends Command
  case class OpenClientAccount(prospectId: ProspectId, riskProfile: RiskProfile) extends Command
  case class SendComplianceApproval(prospectId: ProspectId) extends Command
  case class SendRejectionNotification(prospectId: ProspectId, reason: String) extends Command
  case class EscalateToComplianceOfficer(prospectId: ProspectId) extends Command
  case class SendWelcomeEmail(clientId: ClientId) extends Command
  case class ScheduleWelcomeCall(clientId: ClientId) extends Command
  case class CreateInitialRiskLimits(clientId: ClientId) extends Command

  case class ValidateOrder(orderId: OrderId) extends Command
  case class CheckRiskLimits(orderId: OrderId, accountId: TradingAccountId) extends Command
  case class ReserveLiquidity(orderId: OrderId, accountId: TradingAccountId, amount: BigDecimal) extends Command
  case class ExecuteOrder(orderId: OrderId) extends Command
  case class CancelOrder(orderId: OrderId, reasons: List[String]) extends Command
  case class UpdatePortfolio(orderId: OrderId, quantity: BigDecimal, price: BigDecimal) extends Command
  case class CalculateCommission(orderId: OrderId, commission: BigDecimal) extends Command
  case class GenerateTradeConfirmation(orderId: OrderId) extends Command

  case class IssueMarginCall(clientId: ClientId, shortfall: BigDecimal, deadline: Instant) extends Command
  case class RequireDualApproval(orderId: OrderId, reason: String) extends Command
  case class FlagForInvestigation(orderId: OrderId, reason: String) extends Command
  case class NotifyComplianceTeam(orderId: OrderId) extends Command

  // Simplifications pour les autres types
  case class Address(street: String, city: String, country: String)
  case class RiskProfile(tolerance: String)
  case class Money(amount: BigDecimal, currency: String)
  case class Currency(code: String)
  enum AccountType { case Checking, Savings, Investment }
  case class Instrument(symbol: String, priceEstimate: BigDecimal = 100)
  enum OrderType { case Market, Limit, Stop }
  case class Transfer(transferId: String, executedAt: Instant)
}
```

Cette implémentation complète du Domain-Driven Design appliqué à la banque démontre comment transformer la complexité métier en code expressif et maintenable. Les bounded contexts, l'ubiquitous language et l'architecture en oignon créent une séparation claire des responsabilités tout en maintenant la cohérence du domaine métier.