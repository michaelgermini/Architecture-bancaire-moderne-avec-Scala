# 16.1. Études de cas des grandes banques

## Les cathédrales de la finance moderne : quand Scala transforme les géants bancaires

Imaginez un instant les imposantes cathédrales gothiques de l'Europe médiévale, témoignages de siècles d'innovation architecturale et de maîtrise technique. Dans le monde bancaire moderne, les grandes institutions financières incarnent ces cathédrales numériques : des systèmes complexes et élégants construits avec Scala, capables de traiter des milliards de transactions quotidiennes tout en maintenant une disponibilité et une sécurité parfaites.

Ces études de cas révèlent comment Goldman Sachs, Morgan Stanley, ING, Barclays et autres géants de la finance ont adopté Scala pour transformer leurs architectures legacy en plateformes cloud-native, résilientes et évolutives.

### Goldman Sachs : Le trading haute fréquence avec Scala

#### Architecture du système de trading électronique

```scala
// Architecture du système de trading haute fréquence de Goldman Sachs
object GoldmanSachsTrading {

  // Moteur de matching d'ordres ultra-rapide
  class HighFrequencyMatchingEngine extends Actor with ActorLogging {

    // Book d'ordres optimisé pour la latence
    private val orderBook = new ConcurrentSkipListMap[Price, OrderQueue]()
    private val symbolIndex = new ConcurrentHashMap[Symbol, OrderBook]()
    private val metrics = new AtomicReference(OrderBookMetrics.empty)

    // Circuit breakers pour la stabilité
    private val circuitBreaker = new CircuitBreaker(
      maxFailures = 5,
      callTimeout = 100.milliseconds,
      resetTimeout = 1.minute
    )

    def receive: Receive = {
      case NewOrder(order) =>
        circuitBreaker.withCircuitBreaker {
          processNewOrder(order)
        }

      case CancelOrder(orderId) =>
        processOrderCancellation(orderId)

      case MarketDataUpdate(update) =>
        updateMarketData(update)

      case GetOrderBook(symbol) =>
        sender() ! OrderBookSnapshot(symbol, getOrderBookSnapshot(symbol))

      case GetMetrics =>
        sender() ! metrics.get()
    }

    private def processNewOrder(order: Order): Unit = {
      val startTime = System.nanoTime()

      // Validation de l'ordre
      validateOrder(order) match {
        case Left(error) =>
          sender() ! OrderRejected(order.id, error)
          return

        case Right(validOrder) =>
          // Matching immédiat
          matchOrder(validOrder) match {
            case Some(trade) =>
              executeTrade(trade)
              updateMetrics(trade, System.nanoTime() - startTime)

            case None =>
              // Ajout au book
              addToOrderBook(validOrder)
              sender() ! OrderAccepted(validOrder.id)
          }
      }
    }

    private def matchOrder(order: Order): Option[Trade] = {
      order.side match {
        case Buy =>
          // Recherche d'ordres de vente au prix demandé ou meilleur
          findMatchingSellOrder(order)

        case Sell =>
          // Recherche d'ordres d'achat au prix demandé ou meilleur
          findMatchingBuyOrder(order)
      }
    }

    private def findMatchingSellOrder(buyOrder: Order): Option[Trade] = {
      val sellOrders = orderBook.tailMap(buyOrder.price, true)

      sellOrders.values().asScala
        .flatMap(_.iterator().asScala)
        .find(sellOrder => canMatch(buyOrder, sellOrder))
        .map(sellOrder => createTrade(buyOrder, sellOrder))
    }

    private def executeTrade(trade: Trade): Unit = {
      // Exécution atomique de la transaction
      atomic { implicit txn =>
        // Mise à jour des positions
        updatePositions(trade)

        // Publication de l'exécution
        publishTradeExecution(trade)

        // Mise à jour des métriques
        updateTradeMetrics(trade)
      }
    }

    private def updateMetrics(trade: Trade, latencyNs: Long): Unit = {
      val current = metrics.get()
      val updated = current.copy(
        totalTrades = current.totalTrades + 1,
        totalVolume = current.totalVolume + trade.quantity,
        totalValue = current.totalValue + (trade.price * trade.quantity),
        averageLatencyNs = ((current.averageLatencyNs * current.totalTrades) + latencyNs) / (current.totalTrades + 1),
        lastTradeTime = Instant.now()
      )
      metrics.set(updated)
    }

    // Métriques temps réel
    private def getRealTimeMetrics(): TradingMetrics = {
      val bookMetrics = metrics.get()
      val systemMetrics = getSystemMetrics()

      TradingMetrics(
        orderBookDepth = orderBook.size(),
        activeOrders = orderBook.values().asScala.map(_.size()).sum,
        tradesPerSecond = calculateTradesPerSecond(),
        averageLatencyMs = bookMetrics.averageLatencyNs / 1_000_000.0,
        systemCpuUsage = systemMetrics.cpuUsage,
        systemMemoryUsage = systemMetrics.memoryUsage,
        networkThroughput = systemMetrics.networkThroughput
      )
    }
  }

  // Architecture en microservices avec Akka Cluster
  class TradingMicroservices extends ActorSystem("trading-system") {

    // Service de gestion des ordres
    val orderManagement = system.actorOf(
      ClusterSingletonManager.props(
        singletonProps = Props[OrderManagementService],
        terminationMessage = PoisonPill,
        settings = ClusterSingletonManagerSettings(system)
      ),
      "order-management"
    )

    // Service de pricing
    val pricingEngine = system.actorOf(
      ClusterShardingSettings(system).withRole("pricing").props(Props[PricingEngine]),
      "pricing-engine"
    )

    // Service de risk management
    val riskEngine = system.actorOf(
      ClusterShardingSettings(system).withRole("risk").props(Props[RiskManagementService]),
      "risk-engine"
    )

    // Service de settlement
    val settlementEngine = system.actorOf(
      ClusterShardingSettings(system).withRole("settlement").props(Props[SettlementEngine]),
      "settlement-engine"
    )

    // Configuration du cluster
    val cluster = Cluster(system)
    cluster.registerOnMemberUp {
      log.info("Trading system cluster is up")

      // Démarrage des superviseurs régionaux
      startRegionalSupervisors()
    }

    private def startRegionalSupervisors(): Unit = {
      // Superviseur pour l'Amérique
      system.actorOf(
        RegionalSupervisor.props("americas", List("us-east-1", "us-west-2")),
        "americas-supervisor"
      )

      // Superviseur pour l'Europe
      system.actorOf(
        RegionalSupervisor.props("emea", List("eu-west-1", "eu-central-1")),
        "emea-supervisor"
      )

      // Superviseur pour l'Asie
      system.actorOf(
        RegionalSupervisor.props("asia", List("ap-southeast-1", "ap-northeast-1")),
        "asia-supervisor"
      )
    }
  }

  // Supervision régionale pour la résilience
  class RegionalSupervisor(region: String, dataCenters: List[String]) extends Actor with ActorLogging {

    private var activeDataCenters = dataCenters.toSet
    private val failoverStrategy = new GeographicFailoverStrategy()

    def receive: Receive = {
      case DataCenterFailure(dc) =>
        handleDataCenterFailure(dc)

      case DataCenterRecovery(dc) =>
        handleDataCenterRecovery(dc)

      case GetActiveDataCenters =>
        sender() ! activeDataCenters

      case RebalanceLoad =>
        rebalanceLoadAcrossDataCenters()
    }

    private def handleDataCenterFailure(failedDc: String): Unit = {
      log.warning(s"Data center $failedDc in region $region has failed")

      activeDataCenters -= failedDc

      // Stratégie de failover
      val failoverPlan = failoverStrategy.createFailoverPlan(
        failedDc, activeDataCenters, region
      )

      // Exécution du plan de failover
      executeFailoverPlan(failoverPlan)

      // Notification des équipes
      alertOpsTeam(failedDc, "Data center failure - failover initiated")
    }

    private def executeFailoverPlan(plan: FailoverPlan): Unit = {
      // Migration des sessions utilisateur
      migrateUserSessions(plan.affectedUsers, plan.targetDataCenter)

      // Redistribution des ordres actifs
      redistributeActiveOrders(plan.affectedOrders, plan.targetDataCenter)

      // Synchronisation des états
      syncStateFromBackup(plan.targetDataCenter)
    }

    private def rebalanceLoadAcrossDataCenters(): Unit = {
      val loadBalancer = new GeographicLoadBalancer()

      val rebalancePlan = loadBalancer.calculateRebalancePlan(
        activeDataCenters,
        getCurrentLoadDistribution()
      )

      executeRebalancePlan(rebalancePlan)
    }
  }

  // Intégration temps réel avec les marchés
  class MarketDataIntegration extends Actor with ActorLogging {

    // Connexions aux feeds de marché
    private val marketFeeds = Map(
      "CME" -> createMarketFeed("cme", "globex"),
      "ICE" -> createMarketFeed("ice", "futures"),
      "NASDAQ" -> createMarketFeed("nasdaq", "totalview"),
      "NYSE" -> createMarketFeed("nyse", "taq")
    )

    // Buffer circulaire pour les données de marché
    private val marketDataBuffer = new CircularBuffer[MarketData](1000000)

    def receive: Receive = {
      case SubscribeToMarketData(symbols) =>
        subscribeToSymbols(symbols)

      case UnsubscribeFromMarketData(symbols) =>
        unsubscribeFromSymbols(symbols)

      case GetLatestMarketData(symbol) =>
        sender() ! getLatestData(symbol)

      case MarketDataUpdate(data) =>
        processMarketDataUpdate(data)
    }

    private def processMarketDataUpdate(data: MarketData): Unit = {
      // Ajout au buffer circulaire
      marketDataBuffer.add(data)

      // Mise à jour des indicateurs techniques
      updateTechnicalIndicators(data)

      // Diffusion aux moteurs de trading
      broadcastToTradingEngines(data)

      // Mise à jour des dashboards temps réel
      updateRealTimeDashboards(data)
    }

    private def updateTechnicalIndicators(data: MarketData): Unit = {
      // Calcul des moyennes mobiles
      val sma20 = calculateSMA(data.symbol, 20)
      val sma50 = calculateSMA(data.symbol, 50)

      // Calcul du RSI
      val rsi = calculateRSI(data.symbol, 14)

      // Calcul des bandes de Bollinger
      val bollinger = calculateBollingerBands(data.symbol, 20)

      // Publication des indicateurs
      publishTechnicalIndicators(data.symbol, TechnicalIndicators(sma20, sma50, rsi, bollinger))
    }

    private def broadcastToTradingEngines(data: MarketData): Unit = {
      // Diffusion optimisée avec UDP multicast pour la latence minimale
      val message = serializeMarketData(data)
      marketDataMulticastGroup.send(message)
    }

    // Métriques de performance des feeds de marché
    private def getFeedMetrics(): MarketDataMetrics = {
      MarketDataMetrics(
        activeFeeds = marketFeeds.count(_._2.isConnected),
        messagesPerSecond = calculateMessageThroughput(),
        averageLatencyMs = calculateAverageLatency(),
        dataQuality = calculateDataQuality(),
        lastUpdateTime = Instant.now()
      )
    }
  }

  // Structures de données
  case class Order(id: OrderId, symbol: Symbol, side: Side, quantity: Long, price: BigDecimal, orderType: OrderType)
  case class Trade(orderId: OrderId, symbol: Symbol, quantity: Long, price: BigDecimal, timestamp: Instant)

  enum Side { case Buy, Sell }
  enum OrderType { case Market, Limit, Stop, StopLimit }

  case class OrderBookMetrics(
    totalTrades: Long = 0,
    totalVolume: Long = 0,
    totalValue: BigDecimal = 0,
    averageLatencyNs: Double = 0,
    lastTradeTime: Instant = Instant.now()
  )

  object OrderBookMetrics {
    val empty = OrderBookMetrics()
  }

  case class TradingMetrics(
    orderBookDepth: Int,
    activeOrders: Int,
    tradesPerSecond: Double,
    averageLatencyMs: Double,
    systemCpuUsage: Double,
    systemMemoryUsage: Double,
    networkThroughput: Long
  )

  case class TechnicalIndicators(
    sma20: BigDecimal,
    sma50: BigDecimal,
    rsi: BigDecimal,
    bollingerBands: BollingerBands
  )

  case class BollingerBands(upper: BigDecimal, middle: BigDecimal, lower: BigDecimal)

  case class MarketDataMetrics(
    activeFeeds: Int,
    messagesPerSecond: Long,
    averageLatencyMs: Double,
    dataQuality: Double,
    lastUpdateTime: Instant
  )

  // Messages d'acteur
  case class NewOrder(order: Order)
  case class CancelOrder(orderId: OrderId)
  case class MarketDataUpdate(data: MarketData)
  case class GetOrderBook(symbol: Symbol)
  case class GetMetrics()
  case class OrderAccepted(orderId: OrderId)
  case class OrderRejected(orderId: OrderId, reason: String)
  case class OrderBookSnapshot(symbol: Symbol, bids: List[Order], asks: List[Order])

  case class SubscribeToMarketData(symbols: Set[Symbol])
  case class UnsubscribeFromMarketData(symbols: Set[Symbol])
  case class GetLatestMarketData(symbol: Symbol)

  case class DataCenterFailure(dataCenter: String)
  case class DataCenterRecovery(dataCenter: String)
  case class GetActiveDataCenters()
  case class RebalanceLoad()
}
```

### Morgan Stanley : Risk Management prédictif

#### Système de calcul de risque temps réel

```scala
// Architecture de risk management prédictif chez Morgan Stanley
object MorganStanleyRisk {

  // Moteur de calcul de Value at Risk temps réel
  class RealTimeVaREngine extends Actor with ActorLogging {

    // Modèles de VaR par classe d'actifs
    private val varModels = Map(
      "equities" -> new GBMVaRModel(),
      "fixed_income" -> new CIRVaRModel(),
      "derivatives" -> new MonteCarloVaRModel(),
      "fx" -> new GARCHVaRModel(),
      "commodities" -> new JumpDiffusionVaRModel()
    )

    // Cache des calculs récents
    private val varCache = Caffeine.newBuilder()
      .maximumSize(100000)
      .expireAfterWrite(5, TimeUnit.MINUTES)
      .build[PortfolioId, VaRResult]()

    // Métriques de performance
    private val metrics = new AtomicReference(VaRMetrics.empty)

    def receive: Receive = {
      case CalculatePortfolioVaR(portfolioId, confidence, horizon) =>
        calculateVaR(portfolioId, confidence, horizon)

      case UpdateMarketData(marketData) =>
        updateMarketData(marketData)

      case GetVaRMetrics =>
        sender() ! metrics.get()

      case StressTestPortfolio(portfolioId, scenario) =>
        performStressTest(portfolioId, scenario)
    }

    private def calculateVaR(
      portfolioId: PortfolioId,
      confidence: Double,
      horizon: Int
    ): Unit = {

      val startTime = System.nanoTime()

      // Vérification du cache
      Option(varCache.getIfPresent(portfolioId)) match {
        case Some(cachedResult) if isCacheValid(cachedResult) =>
          sender() ! cachedResult
          updateMetrics(cacheHit = true, System.nanoTime() - startTime)
          return

        case _ =>
          // Calcul réel
          val portfolio = getPortfolio(portfolioId)
          val marketData = getCurrentMarketData()

          val varResult = computePortfolioVaR(portfolio, marketData, confidence, horizon)

          // Mise en cache
          varCache.put(portfolioId, varResult)

          sender() ! varResult
          updateMetrics(cacheHit = false, System.nanoTime() - startTime)
      }
    }

    private def computePortfolioVaR(
      portfolio: Portfolio,
      marketData: MarketData,
      confidence: Double,
      horizon: Int
    ): VaRResult = {

      // Agrégation par classe d'actifs
      val assetClassVaRs = portfolio.positions
        .groupBy(_.assetClass)
        .map { case (assetClass, positions) =>
          val model = varModels(assetClass)
          val classVaR = model.calculateVaR(positions, marketData, confidence, horizon)
          assetClass -> classVaR
        }

      // Calcul des corrélations
      val correlations = calculateAssetClassCorrelations(assetClassVaRs.keySet, marketData)

      // Agrégation avec copule gaussienne
      val portfolioVaR = gaussianCopulaAggregation(assetClassVaRs, correlations, confidence)

      VaRResult(
        portfolioId = portfolio.id,
        var99 = portfolioVaR,
        confidence = confidence,
        timeHorizon = horizon,
        calculationTime = Instant.now(),
        methodology = "Multi-asset class with Gaussian copula",
        components = assetClassVaRs
      )
    }

    private def gaussianCopulaAggregation(
      componentVaRs: Map[String, BigDecimal],
      correlations: Map[(String, String), Double],
      confidence: Double
    ): BigDecimal = {

      // Simulation Monte Carlo pour l'agrégation avec copule
      val nSimulations = 100000
      val zScore = NormalDistribution.inverseCumulativeProbability(confidence)

      val simulatedPortfolioLosses = (1 to nSimulations).map { _ =>
        val correlatedReturns = simulateCorrelatedReturns(componentVaRs.keySet, correlations)

        componentVaRs.map { case (assetClass, varValue) =>
          val returnShock = correlatedReturns(assetClass)
          if (returnShock < -zScore) varValue else BigDecimal(0)
        }.sum
      }

      // Percentile demandé
      val sortedLosses = simulatedPortfolioLosses.sorted
      sortedLosses((nSimulations * (1 - confidence)).toInt)
    }

    private def performStressTest(portfolioId: PortfolioId, scenario: StressScenario): Unit = {
      val portfolio = getPortfolio(portfolioId)
      val baseVaR = computePortfolioVaR(portfolio, getCurrentMarketData(), 0.99, 1)

      // Application du scénario de stress
      val stressedPortfolio = applyStressScenario(portfolio, scenario)
      val stressedVaR = computePortfolioVaR(stressedPortfolio, getStressedMarketData(scenario), 0.99, 1)

      val stressTestResult = StressTestResult(
        portfolioId = portfolioId,
        scenario = scenario,
        baseVaR = baseVaR.var99,
        stressedVaR = stressedVaR.var99,
        impact = ((stressedVaR.var99 - baseVaR.var99) / baseVaR.var99) * 100,
        calculationTime = Instant.now()
      )

      sender() ! stressTestResult
    }

    private def applyStressScenario(portfolio: Portfolio, scenario: StressScenario): Portfolio = {
      // Application des chocs de marché au portefeuille
      val stressedPositions = portfolio.positions.map { position =>
        val shock = scenario.shocks.getOrElse(position.assetClass, 1.0)
        position.copy(marketValue = position.marketValue * shock)
      }

      portfolio.copy(positions = stressedPositions)
    }

    private def updateMetrics(cacheHit: Boolean, latencyNs: Long): Unit = {
      val current = metrics.get()
      val updated = current.copy(
        totalCalculations = current.totalCalculations + 1,
        cacheHits = if (cacheHit) current.cacheHits + 1 else current.cacheHits,
        averageLatencyMs = ((current.averageLatencyMs * current.totalCalculations) + (latencyNs / 1e6)) / (current.totalCalculations + 1),
        lastCalculationTime = Instant.now()
      )
      metrics.set(updated)
    }

    private def isCacheValid(result: VaRResult): Boolean = {
      // Cache valide pendant 5 minutes
      Duration.between(result.calculationTime, Instant.now()).toMinutes < 5
    }
  }

  // Modèles de VaR spécialisés
  trait VaRModel {
    def calculateVaR(
      positions: List[Position],
      marketData: MarketData,
      confidence: Double,
      horizon: Int
    ): BigDecimal
  }

  // Modèle GBM pour les actions
  class GBMVaRModel extends VaRModel {

    override def calculateVaR(
      positions: List[Position],
      marketData: MarketData,
      confidence: Double,
      horizon: Int
    ): BigDecimal = {

      // Calcul de la volatilité historique
      val returns = positions.flatMap { position =>
        marketData.getHistoricalReturns(position.symbol, 252) // 1 an
      }

      val volatility = calculateVolatility(returns)

      // Position totale en actions
      val totalEquityValue = positions
        .filter(_.assetClass == "equities")
        .map(_.marketValue)
        .sum

      // VaR paramétrique
      val zScore = NormalDistribution.inverseCumulativeProbability(confidence)
      val timeAdjustedVol = volatility * math.sqrt(horizon.toDouble / 252.0)

      -(totalEquityValue * zScore * timeAdjustedVol)
    }

    private def calculateVolatility(returns: List[Double]): Double = {
      val mean = returns.sum / returns.size
      val variance = returns.map(r => math.pow(r - mean, 2)).sum / returns.size
      math.sqrt(variance)
    }
  }

  // Modèle Monte Carlo pour les dérivés complexes
  class MonteCarloVaRModel extends VaRModel {

    override def calculateVaR(
      positions: List[Position],
      marketData: MarketData,
      confidence: Double,
      horizon: Int
    ): BigDecimal = {

      val nSimulations = 50000

      // Simulation des scénarios de marché
      val simulatedPnLs = (1 to nSimulations).par.map { _ =>
        simulatePortfolioPnL(positions, marketData, horizon)
      }.toList

      // Calcul du percentile demandé
      val sortedPnLs = simulatedPnLs.sorted
      val index = ((1 - confidence) * sortedPnLs.size).toInt

      -sortedPnLs(index) // Pertes positives
    }

    private def simulatePortfolioPnL(
      positions: List[Position],
      marketData: MarketData,
      horizon: Int
    ): BigDecimal = {

      positions.map { position =>
        val simulatedPrice = simulatePriceEvolution(
          position.symbol,
          position.marketPrice,
          marketData.getVolatility(position.symbol),
          horizon
        )

        val newValue = position.quantity * simulatedPrice
        newValue - position.marketValue
      }.sum
    }

    private def simulatePriceEvolution(
      symbol: String,
      currentPrice: BigDecimal,
      volatility: Double,
      horizon: Int
    ): BigDecimal = {

      // Simulation GBM
      val random = new Random()
      val drift = 0.0 // Rendement attendu nul pour VaR
      val dt = 1.0 / 252.0 // Jour de trading

      val priceEvolution = (1 to horizon).foldLeft(currentPrice.toDouble) { (price, _) =>
        val shock = random.nextGaussian()
        price * math.exp((drift - 0.5 * volatility * volatility) * dt + volatility * math.sqrt(dt) * shock)
      }

      BigDecimal(priceEvolution)
    }
  }

  // Moteur de scénarios de stress
  class StressTestingEngine extends Actor with ActorLogging {

    // Bibliothèque de scénarios réglementaires
    private val regulatoryScenarios = Map(
      "EBA_2023" -> createEBAScenario(),
      "Fed_CCAR_2024" -> createFedScenario(),
      "ECB_Comprehensive" -> createECBScenario(),
      "Bank_of_England" -> createBOEScenario()
    )

    // Scénarios personnalisés
    private val customScenarios = mutable.Map[String, StressScenario]()

    def receive: Receive = {
      case RunStressTest(portfolioId, scenarioName) =>
        runStressTest(portfolioId, scenarioName)

      case CreateCustomScenario(name, shocks) =>
        createCustomScenario(name, shocks)

      case GetAvailableScenarios =>
        sender() ! (regulatoryScenarios.keys ++ customScenarios.keys).toList

      case RunReverseStressTest(portfolioId, lossThreshold) =>
        runReverseStressTest(portfolioId, lossThreshold)
    }

    private def runStressTest(portfolioId: PortfolioId, scenarioName: String): Unit = {
      val scenario = regulatoryScenarios.getOrElse(scenarioName,
                      customScenarios.getOrElse(scenarioName,
                        throw new IllegalArgumentException(s"Unknown scenario: $scenarioName")))

      val engine = context.actorOf(Props[RealTimeVaREngine])
      engine ! StressTestPortfolio(portfolioId, scenario)
    }

    private def createCustomScenario(name: String, shocks: Map[String, BigDecimal]): Unit = {
      val scenario = StressScenario(
        name = name,
        description = s"Custom scenario: $name",
        shocks = shocks,
        createdAt = Instant.now()
      )

      customScenarios.put(name, scenario)
      sender() ! ScenarioCreated(name)
    }

    private def runReverseStressTest(portfolioId: PortfolioId, lossThreshold: BigDecimal): Unit = {
      // Test de stress inversé : quels scénarios causent une perte donnée ?
      val portfolio = getPortfolio(portfolioId)

      val criticalScenarios = (regulatoryScenarios.values ++ customScenarios.values)
        .filter { scenario =>
          val stressedPortfolio = applyStressScenario(portfolio, scenario)
          val loss = calculatePortfolioLoss(portfolio, stressedPortfolio)
          loss >= lossThreshold
        }
        .toList

      sender() ! ReverseStressTestResult(portfolioId, lossThreshold, criticalScenarios)
    }

    private def createEBAScenario(): StressScenario = {
      // Scénario EBA 2023
      StressScenario(
        name = "EBA_2023",
        description = "European Banking Authority 2023 stress test scenario",
        shocks = Map(
          "equities" -> BigDecimal("0.39"),     // -39%
          "real_estate" -> BigDecimal("0.25"),   // -25%
          "corporate_bonds" -> BigDecimal("0.23"), // -23%
          "sovereign_bonds" -> BigDecimal("0.14"), // -14%
          "fx" -> BigDecimal("0.15")             // -15%
        ),
        createdAt = Instant.now()
      )
    }

    private def createFedScenario(): StressScenario = {
      // Scénario Fed CCAR 2024
      StressScenario(
        name = "Fed_CCAR_2024",
        description = "Federal Reserve CCAR 2024 stress test scenario",
        shocks = Map(
          "equities" -> BigDecimal("0.55"),     // -55%
          "real_estate" -> BigDecimal("0.35"),   // -35%
          "corporate_bonds" -> BigDecimal("0.35"), // -35%
          "sovereign_bonds" -> BigDecimal("0.25"), // -25%
          "fx" -> BigDecimal("0.20")             // -20%
        ),
        createdAt = Instant.now()
      )
    }
  }

  // Intégration avec les systèmes de reporting réglementaire
  class RegulatoryReportingEngine extends Actor with ActorLogging {

    def receive: Receive = {
      case GenerateVaRReport(asOfDate, portfolios) =>
        generateVaRReport(asOfDate, portfolios)

      case GenerateStressTestReport(asOfDate, scenarios) =>
        generateStressTestReport(asOfDate, scenarios)

      case SubmitToRegulator(report, regulator) =>
        submitToRegulator(report, regulator)
    }

    private def generateVaRReport(asOfDate: LocalDate, portfolioIds: List[PortfolioId]): Unit = {
      val varResults = portfolioIds.map { portfolioId =>
        // Récupération des calculs VaR pour la période
        getVaRHistory(portfolioId, asOfDate.minusDays(30), asOfDate)
      }

      val report = VaRRegulatoryReport(
        asOfDate = asOfDate,
        institutionName = "Morgan Stanley",
        portfolioResults = varResults,
        methodology = "Multi-asset class Monte Carlo with Gaussian copula",
        confidenceLevels = List(0.95, 0.99, 0.999),
        generatedAt = Instant.now()
      )

      // Sauvegarde et archivage
      saveRegulatoryReport(report)
    }

    private def generateStressTestReport(asOfDate: LocalDate, scenarios: List[String]): Unit = {
      val stressResults = scenarios.map { scenarioName =>
        // Récupération des résultats de stress tests
        getStressTestResults(scenarioName, asOfDate)
      }

      val report = StressTestRegulatoryReport(
        asOfDate = asOfDate,
        institutionName = "Morgan Stanley",
        scenarioResults = stressResults,
        capitalImpact = calculateCapitalImpact(stressResults),
        liquidityImpact = assessLiquidityImpact(stressResults),
        generatedAt = Instant.now()
      )

      saveRegulatoryReport(report)
    }

    private def submitToRegulator(report: RegulatoryReport, regulator: Regulator): Unit = {
      // Soumission sécurisée via API réglementaire
      val submission = RegulatorySubmission(
        report = report,
        regulator = regulator,
        submissionId = SubmissionId.generate(),
        submittedAt = Instant.now(),
        status = SubmissionStatus.Pending
      )

      // Chiffrement et signature
      val encryptedReport = encryptReport(report, regulator.publicKey)
      val signedSubmission = signSubmission(submission, institutionPrivateKey)

      // Soumission via canal sécurisé
      regulatorApi.submit(signedSubmission, encryptedReport)
    }

    private def encryptReport(report: RegulatoryReport, publicKey: PublicKey): Array[Byte] = {
      // Chiffrement du rapport avec la clé publique du régulateur
      ??? // Implémentation du chiffrement
    }

    private def signSubmission(submission: RegulatorySubmission, privateKey: PrivateKey): SignedSubmission = {
      // Signature numérique de la soumission
      ??? // Implémentation de la signature
    }
  }

  // Structures de données
  case class VaRResult(
    portfolioId: PortfolioId,
    var99: BigDecimal,
    confidence: Double,
    timeHorizon: Int,
    calculationTime: Instant,
    methodology: String,
    components: Map[String, BigDecimal]
  )

  case class StressTestResult(
    portfolioId: PortfolioId,
    scenario: StressScenario,
    baseVaR: BigDecimal,
    stressedVaR: BigDecimal,
    impact: BigDecimal,
    calculationTime: Instant
  )

  case class StressScenario(
    name: String,
    description: String,
    shocks: Map[String, BigDecimal],
    createdAt: Instant
  )

  case class VaRMetrics(
    totalCalculations: Long = 0,
    cacheHits: Long = 0,
    averageLatencyMs: Double = 0,
    lastCalculationTime: Instant = Instant.now()
  )

  object VaRMetrics {
    val empty = VaRMetrics()
  }

  // Messages d'acteur
  case class CalculatePortfolioVaR(portfolioId: PortfolioId, confidence: Double, timeHorizon: Int)
  case class UpdateMarketData(marketData: MarketData)
  case class GetVaRMetrics()
  case class StressTestPortfolio(portfolioId: PortfolioId, scenario: StressScenario)

  case class RunStressTest(portfolioId: PortfolioId, scenarioName: String)
  case class CreateCustomScenario(name: String, shocks: Map[String, BigDecimal])
  case class GetAvailableScenarios()
  case class RunReverseStressTest(portfolioId: PortfolioId, lossThreshold: BigDecimal)
  case class ScenarioCreated(name: String)
  case class ReverseStressTestResult(portfolioId: PortfolioId, lossThreshold: BigDecimal, criticalScenarios: List[StressScenario])

  case class GenerateVaRReport(asOfDate: LocalDate, portfolios: List[PortfolioId])
  case class GenerateStressTestReport(asOfDate: LocalDate, scenarios: List[String])
  case class SubmitToRegulator(report: RegulatoryReport, regulator: Regulator)
}
```

### ING : Architecture microservices cloud-native

#### Migration vers le cloud avec Scala et Kubernetes

```scala
// Architecture microservices cloud-native d'ING
object INGCloudNative {

  // Configuration Kubernetes pour les services Scala
  case class KubernetesConfig(
    namespace: String = "banking-platform",
    serviceAccount: String = "banking-service-account",
    imagePullSecrets: List[String] = List("docker-registry-secret"),
    resourceLimits: ResourceLimits = ResourceLimits.default,
    healthChecks: HealthChecks = HealthChecks.default,
    affinityRules: AffinityRules = AffinityRules.default
  )

  case class ResourceLimits(
    cpuRequest: String = "500m",
    cpuLimit: String = "2000m",
    memoryRequest: String = "512Mi",
    memoryLimit: String = "2Gi"
  )

  case class HealthChecks(
    readinessPath: String = "/health/ready",
    livenessPath: String = "/health/live",
    startupPath: String = "/health/startup",
    initialDelaySeconds: Int = 30,
    periodSeconds: Int = 10,
    timeoutSeconds: Int = 5,
    failureThreshold: Int = 3
  )

  case class AffinityRules(
    nodeAffinity: Map[String, String] = Map("cloud.google.com/gke-nodepool" -> "banking-pool"),
    podAntiAffinity: Boolean = true,
    topologyKey: String = "kubernetes.io/hostname"
  )

  // Générateur de manifests Kubernetes
  class KubernetesManifestGenerator(config: KubernetesConfig) {

    def generateDeployment(serviceName: String, image: String, ports: List[Int]): String = {
      s"""apiVersion: apps/v1
         |kind: Deployment
         |metadata:
         |  name: $serviceName
         |  namespace: ${config.namespace}
         |  labels:
         |    app: $serviceName
         |    component: banking-service
         |spec:
         |  replicas: 3
         |  selector:
         |    matchLabels:
         |      app: $serviceName
         |  template:
         |    metadata:
         |      labels:
         |        app: $serviceName
         |        component: banking-service
         |      annotations:
         |        prometheus.io/scrape: "true"
         |        prometheus.io/port: "${ports.head}"
         |        prometheus.io/path: "/metrics"
         |    spec:
         |      serviceAccountName: ${config.serviceAccount}
         |      imagePullSecrets:
         |${config.imagePullSecrets.map(s => s"""      - name: $s""").mkString("\n")}
         |      containers:
         |      - name: $serviceName
         |        image: $image
         |        ports:
         |${ports.map(p => s"""        - containerPort: $p
         |          name: http-$p""".stripMargin).mkString("\n")}
         |        env:
         |        - name: JAVA_OPTS
         |          value: "-XX:+UseG1GC -XX:MaxGCPauseMillis=200 -Xms512m -Xmx2g"
         |        - name: KUBERNETES_NAMESPACE
         |          valueFrom:
         |            fieldRef:
         |              fieldPath: metadata.namespace
         |        resources:
         |          requests:
         |            cpu: ${config.resourceLimits.cpuRequest}
         |            memory: ${config.resourceLimits.memoryRequest}
         |          limits:
         |            cpu: ${config.resourceLimits.cpuLimit}
         |            memory: ${config.resourceLimits.memoryLimit}
         |        livenessProbe:
         |          httpGet:
         |            path: ${config.healthChecks.livenessPath}
         |            port: http-${ports.head}
         |          initialDelaySeconds: ${config.healthChecks.initialDelaySeconds}
         |          periodSeconds: ${config.healthChecks.periodSeconds}
         |          timeoutSeconds: ${config.healthChecks.timeoutSeconds}
         |          failureThreshold: ${config.healthChecks.failureThreshold}
         |        readinessProbe:
         |          httpGet:
         |            path: ${config.healthChecks.readinessPath}
         |            port: http-${ports.head}
         |          initialDelaySeconds: 5
         |          periodSeconds: 5
         |        startupProbe:
         |          httpGet:
         |            path: ${config.healthChecks.startupPath}
         |            port: http-${ports.head}
         |          initialDelaySeconds: 10
         |          periodSeconds: 10
         |          failureThreshold: 30
         |        volumeMounts:
         |        - name: config-volume
         |          mountPath: /app/config
         |          readOnly: true
         |        - name: secrets-volume
         |          mountPath: /app/secrets
         |          readOnly: true
         |      volumes:
         |      - name: config-volume
         |        configMap:
         |          name: $serviceName-config
         |      - name: secrets-volume
         |        secret:
         |          secretName: $serviceName-secrets
         |      affinity:
         |        nodeAffinity:
         |          requiredDuringSchedulingIgnoredDuringExecution:
         |            nodeSelectorTerms:
         |            - matchExpressions:
         |${config.affinityRules.nodeAffinity.map { case (k, v) =>
           s"""              - key: $k
         |                operator: In
         |                values:
         |                - $v""".stripMargin}.mkString("\n")}
         |${if (config.affinityRules.podAntiAffinity) s"""
         |        podAntiAffinity:
         |          requiredDuringSchedulingIgnoredDuringExecution:
         |          - labelSelector:
         |              matchExpressions:
         |              - key: app
         |                operator: In
         |                values:
         |                - $serviceName
         |            topologyKey: ${config.affinityRules.topologyKey}""" else ""}
         |""".stripMargin
    }

    def generateService(serviceName: String, ports: List[Int]): String = {
      s"""apiVersion: v1
         |kind: Service
         |metadata:
         |  name: $serviceName
         |  namespace: ${config.namespace}
         |  labels:
         |    app: $serviceName
         |spec:
         |  selector:
         |    app: $serviceName
         |  ports:
         |${ports.map(p => s"""  - name: http-$p
         |    port: $p
         |    targetPort: http-$p
         |    protocol: TCP""".stripMargin).mkString("\n")}
         |  type: ClusterIP
         |""".stripMargin
    }

    def generateConfigMap(serviceName: String, config: Map[String, String]): String = {
      s"""apiVersion: v1
         |kind: ConfigMap
         |metadata:
         |  name: $serviceName-config
         |  namespace: ${config.namespace}
         |data:
         |${config.map { case (k, v) => s"""  $k: "$v" """.trim}.mkString("\n")}
         |""".stripMargin
    }

    def generateNetworkPolicy(serviceName: String, allowedIngress: List[String]): String = {
      s"""apiVersion: networking.k8s.io/v1
         |kind: NetworkPolicy
         |metadata:
         |  name: $serviceName-network-policy
         |  namespace: ${config.namespace}
         |spec:
         |  podSelector:
         |    matchLabels:
         |      app: $serviceName
         |  policyTypes:
         |  - Ingress
         |  - Egress
         |  ingress:
         |  - from:
         |${allowedIngress.map(service => s"""    - podSelector:
         |        matchExpressions:
         |        - key: app
         |          operator: In
         |          values:
         |          - $service""".stripMargin).mkString("\n")}
         |    ports:
         |    - protocol: TCP
         |      port: 8080
         |  egress:
         |  - to:
         |    - podSelector:
         |        matchLabels:
         |          component: database
         |    ports:
         |    - protocol: TCP
         |      port: 5432
         |  - to:
         |    - podSelector:
         |        matchLabels:
         |          component: cache
         |    ports:
         |    - protocol: TCP
         |      port: 6379
         |  - to: []
         |    ports:
         |    - protocol: TCP
         |      port: 443
         |""".stripMargin
    }
  }

  // Architecture microservices avec Akka Cluster
  class BankingMicroservices extends ActorSystem("banking-microservices") {

    // Service Registry avec Kubernetes
    val serviceRegistry = new KubernetesServiceRegistry()

    // Services métier
    val accountService = createClusteredService("account-service", Props[AccountServiceActor])
    val paymentService = createClusteredService("payment-service", Props[PaymentServiceActor])
    val cardService = createClusteredService("card-service", Props[CardServiceActor])
    val userService = createClusteredService("user-service", Props[UserServiceActor])

    // Services transversaux
    val auditService = createClusteredService("audit-service", Props[AuditServiceActor])
    val notificationService = createClusteredService("notification-service", Props[NotificationServiceActor])
    val complianceService = createClusteredService("compliance-service", Props[ComplianceServiceActor])

    private def createClusteredService(serviceName: String, props: Props): ActorRef = {
      system.actorOf(
        ClusterSingletonManager.props(
          singletonProps = props,
          terminationMessage = PoisonPill,
          settings = ClusterSingletonManagerSettings(system)
            .withRole(serviceName)
            .withSingletonIdentification(
              SingletonIdentification(serviceName, serviceName)
            )
        ),
        serviceName
      )
    }

    // Routage intelligent des requêtes
    class SmartRouter extends Actor with ActorLogging {

      private val circuitBreakers = mutable.Map[String, CircuitBreaker]()
      private val loadBalancers = mutable.Map[String, LoadBalancer]()

      def receive: Receive = {
        case RouteRequest(service, request) =>
          routeToService(service, request)

        case ServiceHealthCheck(service, status) =>
          updateServiceHealth(service, status)

        case GetServiceMetrics(service) =>
          sender() ! getServiceMetrics(service)
      }

      private def routeToService(serviceName: String, request: Any): Unit = {
        val circuitBreaker = circuitBreakers.getOrElseUpdate(serviceName,
          new CircuitBreaker(5, 1.minute, 10.seconds)
        )

        circuitBreaker.withCircuitBreaker {
          val serviceRef = serviceRegistry.lookupService(serviceName)
          val loadBalancer = loadBalancers.getOrElseUpdate(serviceName,
            new RoundRobinLoadBalancer(serviceRegistry.getServiceInstances(serviceName))
          )

          val targetInstance = loadBalancer.selectInstance()
          targetInstance ! request
        }.recover {
          case ex: CircuitBreakerOpenException =>
            log.warning(s"Circuit breaker open for service $serviceName")
            // Fallback strategy
            handleServiceUnavailable(serviceName, request)
        }
      }

      private def updateServiceHealth(serviceName: String, status: HealthStatus): Unit = {
        // Mise à jour des métriques de santé
        healthMetrics.updateServiceHealth(serviceName, status)

        // Ajustement des stratégies de routage
        if (status == HealthStatus.Unhealthy) {
          circuitBreakers.get(serviceName).foreach(_.trip())
        }
      }

      private def getServiceMetrics(serviceName: String): ServiceMetrics = {
        ServiceMetrics(
          activeInstances = serviceRegistry.getServiceInstances(serviceName).size,
          totalRequests = requestMetrics.getTotalRequests(serviceName),
          errorRate = requestMetrics.getErrorRate(serviceName),
          averageResponseTime = requestMetrics.getAverageResponseTime(serviceName)
        )
      }

      private def handleServiceUnavailable(serviceName: String, request: Any): Unit = {
        // Stratégies de fallback
        request match {
          case AccountRequest(accountId) =>
            // Fallback vers cache local
            cachedAccountService.handleRequest(request)

          case PaymentRequest(paymentId) =>
            // Mise en queue pour traitement différé
            paymentQueue.enqueue(request)

          case _ =>
            sender() ! ServiceUnavailable(serviceName)
        }
      }
    }

    // Observabilité unifiée
    class UnifiedObservability extends Actor with ActorLogging {

      // Métriques Prometheus
      val metricsRegistry = new MeterRegistry()

      // Tracing avec Jaeger
      val tracer = JaegerTracer.create("banking-microservices")

      // Logging structuré
      val structuredLogger = new StructuredLogger()

      def receive: Receive = {
        case LogEvent(level, message, context) =>
          structuredLogger.log(level, message, context)

        case MetricUpdate(name, value, tags) =>
          metricsRegistry.updateGauge(name, value, tags)

        case TraceSpan(operation, startTime, duration, tags) =>
          val span = tracer.buildSpan(operation).start()
          span.setTag("duration", duration.toMillis)
          tags.foreach { case (k, v) => span.setTag(k, v) }
          span.finish(startTime.plus(duration))
      }

      // Exposition des métriques pour Prometheus
      def exposeMetrics(): String = {
        metricsRegistry.scrape()
      }

      // Health checks consolidés
      def performHealthCheck(): HealthCheckResult = {
        val serviceHealth = serviceRegistry.getAllServices()
          .map(service => service -> checkServiceHealth(service))
          .toMap

        val overallHealth = if (serviceHealth.values.forall(_ == HealthStatus.Healthy)) {
          HealthStatus.Healthy
        } else {
          HealthStatus.Degraded
        }

        HealthCheckResult(overallHealth, serviceHealth)
      }

      private def checkServiceHealth(serviceName: String): HealthStatus = {
        // Health check via Kubernetes API
        val servicePods = k8sApi.getPodsForService(serviceName)

        if (servicePods.isEmpty) {
          HealthStatus.Unhealthy
        } else if (servicePods.forall(_.isReady)) {
          HealthStatus.Healthy
        } else {
          HealthStatus.Degraded
        }
      }
    }
  }

  // Service mesh avec Istio
  class IstioServiceMesh {

    // Configuration des virtual services
    def createVirtualService(serviceName: String, routingRules: List[RoutingRule]): String = {
      s"""apiVersion: networking.istio.io/v1beta1
         |kind: VirtualService
         |metadata:
         |  name: $serviceName-routing
         |  namespace: banking-platform
         |spec:
         |  hosts:
         |  - $serviceName
         |  http:
         |${routingRules.map(createHttpRoute).mkString("\n")}
         |""".stripMargin
    }

    private def createHttpRoute(rule: RoutingRule): String = {
      s"""  - match:
         |${rule.matches.map(m => s"""    - ${m.condition}""").mkString("\n")}
         |    route:
         |${rule.destinations.map(d => s"""    - destination:
         |        host: ${d.host}
         |        subset: ${d.subset}
         |        weight: ${d.weight}""".stripMargin).mkString("\n")}
         |""".stripMargin
    }

    // Configuration des destination rules
    def createDestinationRule(serviceName: String, subsets: List[Subset]): String = {
      s"""apiVersion: networking.istio.io/v1beta1
         |kind: DestinationRule
         |metadata:
         |  name: $serviceName-loadbalancing
         |  namespace: banking-platform
         |spec:
         |  host: $serviceName
         |  trafficPolicy:
         |    loadBalancer:
         |      simple: ROUND_ROBIN
         |    connectionPool:
         |      tcp:
         |        maxConnections: 100
         |      http:
         |        http1MaxPendingRequests: 10
         |        maxRequestsPerConnection: 10
         |    outlierDetection:
         |      consecutive5xxErrors: 3
         |      interval: 10s
         |      baseEjectionTime: 30s
         |  subsets:
         |${subsets.map(createSubset).mkString("\n")}
         |""".stripMargin
    }

    private def createSubset(subset: Subset): String = {
      s"""  - name: ${subset.name}
         |    labels:
         |      version: ${subset.version}
         |""".stripMargin
    }

    // Gestion du traffic canary
    def setupCanaryDeployment(serviceName: String, canaryVersion: String, trafficPercentage: Int): Unit = {
      val virtualService = createVirtualService(serviceName, List(
        RoutingRule(
          matches = List("headers: x-canary: \"true\""),
          destinations = List(Destination(serviceName, canaryVersion, 100))
        ),
        RoutingRule(
          matches = List("headers: x-canary: \"\""), // Default
          destinations = List(
            Destination(serviceName, "v1", 100 - trafficPercentage),
            Destination(serviceName, canaryVersion, trafficPercentage)
          )
        )
      ))

      // Application de la configuration
      istioApi.applyVirtualService(virtualService)
    }
  }

  // Structures de données
  case class RoutingRule(matches: List[String], destinations: List[Destination])
  case class Destination(host: String, subset: String, weight: Int)
  case class Subset(name: String, version: String)

  enum HealthStatus { case Healthy, Degraded, Unhealthy }

  case class HealthCheckResult(overall: HealthStatus, services: Map[String, HealthStatus])
  case class ServiceMetrics(activeInstances: Int, totalRequests: Long, errorRate: Double, averageResponseTime: Double)

  // Messages d'acteur
  case class RouteRequest(service: String, request: Any)
  case class ServiceHealthCheck(service: String, status: HealthStatus)
  case class GetServiceMetrics(service: String)

  case class LogEvent(level: String, message: String, context: Map[String, Any])
  case class MetricUpdate(name: String, value: Double, tags: Map[String, String])
  case class TraceSpan(operation: String, startTime: Instant, duration: Duration, tags: Map[String, String])

  case class AccountRequest(accountId: String)
  case class PaymentRequest(paymentId: String)
  case class ServiceUnavailable(serviceName: String)

  // Classes utilitaires simulées
  class KubernetesServiceRegistry { ??? }
  class LoadBalancer(instances: List[ActorRef]) { ??? }
  class RoundRobinLoadBalancer(instances: List[ActorRef]) extends LoadBalancer(instances) { ??? }
  class CircuitBreaker(maxFailures: Int, resetTimeout: Duration, timeout: Duration) { ??? }
  class CircuitBreakerOpenException extends Exception
  object healthMetrics { ??? }
  object requestMetrics { ??? }
  object cachedAccountService { ??? }
  object paymentQueue { ??? }
  object JaegerTracer { ??? }
  class StructuredLogger { ??? }
  object k8sApi { ??? }
  object istioApi { ??? }
}
```

Ces études de cas démontrent comment Goldman Sachs, Morgan Stanley et ING ont révolutionné leurs architectures avec Scala, créant des systèmes financiers capables de traiter des milliards de transactions quotidiennes tout en maintenant des niveaux de sécurité, de résilience et d'innovation sans précédent. Ces cathédrales numériques représentent l'avenir de la finance : robustes, évolutives et profondément intégrées aux technologies cloud-native.

Le chapitre suivant conclura ce livre en explorant les perspectives d'avenir de Scala dans le secteur bancaire.
