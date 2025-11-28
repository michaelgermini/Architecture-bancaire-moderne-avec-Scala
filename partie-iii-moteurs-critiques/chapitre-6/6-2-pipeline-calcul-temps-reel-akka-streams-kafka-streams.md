# 6.2. Pipeline de calcul temps réel (Akka Streams / Kafka Streams)

## Le flux perpétuel : quand les données deviennent un torrent d'informations

Imaginez un instant une rivière impétueuse charriant des milliers de particules en mouvement perpétuel. Chaque goutte d'eau représente un événement de marché – une transaction, une cotation, un indicateur économique – et le courant les transporte instantanément vers leur destination. Dans les systèmes financiers modernes, ce fleuve de données doit être canalisé, filtré, transformé et analysé en temps réel pour produire des insights critiques.

Akka Streams et Kafka Streams sont les barrages et canaux qui maîtrisent ce torrent, permettant de construire des pipelines de calcul de risque qui traitent des millions d'événements par seconde tout en maintenant la précision mathématique requise par la finance.

### Pipeline de calcul de risque temps réel

Voici le flux de traitement des données pour le calcul de risque en temps réel :

```mermaid
graph LR
    subgraph "Sources"
        MarketData[Market Data]
        Transactions[Transactions]
        Positions[Positions]
    end
    
    subgraph "Kafka Topics"
        MarketTopic[market-data]
        TransactionTopic[transactions]
        PositionTopic[positions]
    end
    
    subgraph "Kafka Streams"
        Join[Join Streams]
        Calculate[Calculate Risk]
        Aggregate[Aggregate by Portfolio]
    end
    
    subgraph "Output"
        RiskMetrics[Risk Metrics]
        Alerts[Alerts]
    end
    
    MarketData --> MarketTopic
    Transactions --> TransactionTopic
    Positions --> PositionTopic
    
    MarketTopic --> Join
    TransactionTopic --> Join
    PositionTopic --> Join
    
    Join --> Calculate
    Calculate --> Aggregate
    Aggregate --> RiskMetrics
    Aggregate --> Alerts
```

**Formule de calcul VaR :**
```
VaR(α) = -Quantile(α) des rendements × Valeur du portefeuille
```

### Architecture des pipelines temps réel

#### Principes fondamentaux du streaming financier

```scala
// Définition d'un pipeline de calcul de risque temps réel
object RiskCalculationPipeline {

  // Types d'événements entrants
  sealed trait MarketEvent
  case class PriceUpdate(instrument: Instrument, price: BigDecimal, volume: BigDecimal, timestamp: Instant) extends MarketEvent
  case class TradeExecuted(buyOrder: OrderId, sellOrder: OrderId, instrument: Instrument, price: BigDecimal, quantity: BigDecimal, timestamp: Instant) extends MarketEvent
  case class MarketIndicator(indicatorType: String, value: BigDecimal, timestamp: Instant) extends MarketEvent

  // Métriques de risque calculées
  case class RiskMetrics(
    portfolioId: PortfolioId,
    valueAtRisk: BigDecimal,
    expectedShortfall: BigDecimal,
    stressTestResult: BigDecimal,
    liquidityScore: BigDecimal,
    timestamp: Instant
  )

  // Pipeline complet : événements -> calculs -> alertes
  def createRiskPipeline(
    marketDataSource: Source[MarketEvent, NotUsed],
    portfolioSource: Source[Portfolio, NotUsed],
    alertSink: Sink[RiskAlert, NotUsed]
  ): RunnableGraph[NotUsed] = {

    // Flux 1 : Données de marché enrichies
    val enrichedMarketData = marketDataSource
      .via(enrichWithHistoricalData)
      .via(calculateVolatility)
      .via(detectAnomalies)

    // Flux 2 : Portefeuilles actifs
    val activePortfolios = portfolioSource
      .filter(_.isActive)
      .via(loadCurrentPositions)

    // Jointure temps réel : marchés + portefeuilles
    val portfolioRiskStream = activePortfolios
      .flatMapConcat(portfolio =>
        enrichedMarketData.map(marketData =>
          PortfolioMarketData(portfolio, marketData)
        )
      )
      .via(calculatePortfolioRisk)
      .via(aggregateByPortfolio)
      .via(generateRiskAlerts)

    // Exécution du pipeline
    portfolioRiskStream.to(alertSink)
  }
}
```

#### Akka Streams : l'orchestre des flux asynchrones

```scala
// Pipeline de calcul VaR temps réel avec Akka Streams
class RealTimeVaRCalculator(
  marketDataSource: Source[MarketData, NotUsed],
  portfolioRepository: PortfolioRepository
) extends Actor with ActorLogging {

  import context.dispatcher

  def receive: Receive = {
    case StartVaRCalculation(portfolioId, confidenceLevel) =>
      val requester = sender()

      // Création du pipeline de calcul
      val varPipeline = createVaRPipeline(portfolioId, confidenceLevel)

      // Exécution asynchrone
      varPipeline.run().onComplete {
        case Success(varResult) =>
          requester ! VaRCalculationResult(portfolioId, varResult, Instant.now())
        case Failure(error) =>
          log.error(s"VaR calculation failed for portfolio $portfolioId", error)
          requester ! VaRCalculationFailed(portfolioId, error)
      }

    case StopVaRCalculation(portfolioId) =>
      // Arrêt propre du pipeline
      stopPipeline(portfolioId)
      sender() ! VaRCalculationStopped(portfolioId)
  }

  private def createVaRPipeline(
    portfolioId: PortfolioId,
    confidenceLevel: Double
  ): RunnableGraph[Future[BigDecimal]] = {

    // Source : données de marché temps réel
    val marketTicks = marketDataSource
      .filter(_.instruments.exists(_.portfolioId == portfolioId))

    // Étape 1 : Calcul des rendements
    val returns = marketTicks
      .sliding(2, 1) // Fenêtre glissante de 2 éléments
      .map { window =>
        val current = window.head
        val previous = window.last
        calculateReturn(current.price, previous.price)
      }

    // Étape 2 : Simulation Monte Carlo temps réel
    val simulatedPnls = returns
      .mapAsync(4)(returnValue => simulateMonteCarlo(returnValue, 10000))

    // Étape 3 : Agrégation et calcul du percentile
    val varValue = simulatedPnls
      .fold(List.empty[BigDecimal])(_ :+ _)
      .map { allPnls =>
        val sortedPnls = allPnls.sorted
        val index = ((1 - confidenceLevel) * sortedPnls.size).toInt
        -sortedPnls(index) // VaR positif
      }

    varValue.toMat(Sink.head)(Keep.right)
  }

  private def simulateMonteCarlo(historicalReturn: BigDecimal, numSimulations: Int): Future[List[BigDecimal]] = {
    Future {
      (1 to numSimulations).map { _ =>
        // Simulation d'un jour de trading
        val volatility = 0.02 // 2% par jour
        val randomShock = Random.nextGaussian()
        historicalReturn + (volatility * randomShock)
      }.toList
    }
  }
}
```

### Kafka Streams : le traitement distribué à grande échelle

#### Topologies de calcul de risque

```scala
// Calcul de volatilité temps réel avec Kafka Streams
object VolatilityCalculatorTopology {

  def buildTopology(builder: StreamsBuilder): Unit = {

    // Source : prix des instruments
    val priceUpdates = builder.stream[String, PriceUpdate]("market-prices")
      .mapValues { update =>
        // Extraction des données pertinentes
        PricePoint(update.instrument, update.price, update.timestamp)
      }

    // Calcul de volatilité par fenêtre glissante
    val volatilityByInstrument = priceUpdates
      .groupByKey() // Groupement par instrument
      .windowedBy(TimeWindows.of(Duration.ofMinutes(5)).advanceBy(Duration.ofMinutes(1)))
      .aggregate(
        () => PriceHistory.empty,
        (instrument: String, pricePoint: PricePoint, history: PriceHistory) =>
          history.addPrice(pricePoint),
        Materialized.as[String, PriceHistory, WindowStore[Bytes, Array[Byte]]]("price-history-store")
      )
      .mapValues { (windowedKey, history) =>
        val volatility = calculateVolatility(history.prices)
        VolatilityData(windowedKey.key(), volatility, windowedKey.window().end())
      }

    // Publication des résultats
    volatilityByInstrument.toStream.to("instrument-volatility")

    // Calcul de volatilité agrégée par secteur
    val volatilityBySector = volatilityByInstrument
      .toStream
      .map { (windowedKey, volatilityData) =>
        val sector = getSectorForInstrument(volatilityData.instrument)
        (sector, volatilityData)
      }
      .groupByKey()
      .windowedBy(TimeWindows.of(Duration.ofMinutes(5)))
      .aggregate(
        () => SectorVolatility.empty,
        (sector: String, volatilityData: VolatilityData, sectorVol: SectorVolatility) =>
          sectorVol.addInstrumentVolatility(volatilityData),
        Materialized.as[String, SectorVolatility, WindowStore[Bytes, Array[Byte]]]("sector-volatility-store")
      )
      .mapValues { (windowedKey, sectorVol) =>
        SectorVolatilityData(windowedKey.key(), sectorVol.averageVolatility, windowedKey.window().end())
      }

    volatilityBySector.toStream.to("sector-volatility")
  }

  private def calculateVolatility(prices: List[PricePoint]): BigDecimal = {
    if (prices.size < 2) return BigDecimal(0)

    // Calcul des rendements logarithmiques
    val returns = prices.sliding(2).map { case List(prev, curr) =>
      Math.log(curr.price.doubleValue() / prev.price.doubleValue())
    }.toList

    // Écart-type annualisé
    val mean = returns.sum / returns.size
    val variance = returns.map(r => Math.pow(r - mean, 2)).sum / (returns.size - 1)
    val dailyVol = Math.sqrt(variance)
    val annualVol = dailyVol * Math.sqrt(252) // 252 jours de trading par an

    BigDecimal(annualVol)
  }
}
```

#### Pipeline intégré : Akka Streams + Kafka Streams

```scala
// Pipeline hybride pour le calcul de risque temps réel
object HybridRiskPipeline {

  // Étape 1 : Collecte des données avec Akka Streams
  def createDataIngestionFlow(
    kafkaConsumer: KafkaConsumer[String, String],
    websocketSource: Source[WebSocketMessage, NotUsed]
  ): Flow[MarketEvent, EnrichedMarketData, NotUsed] = {

    // Source composite : Kafka + WebSocket
    val kafkaSource = Source.unfoldAsync(kafkaConsumer) { consumer =>
      Future {
        val records = consumer.poll(Duration.ofMillis(100))
        if (records.isEmpty) None
        else Some((consumer, records.asScala.map(_.value()).toList))
      }
    }.mapConcat(identity)
     .map(deserializeMarketEvent)

    val combinedSource = Source.combine(kafkaSource, websocketSource.map(deserializeWebSocketMessage))(
      Merge(_)
    )

    // Traitement du flux combiné
    combinedSource
      .via(deduplicateEvents) // Suppression des doublons
      .via(validateDataQuality) // Validation qualité
      .via(enrichWithReferenceData) // Enrichissement
      .via(calculateDerivedMetrics) // Métriques dérivées
      .via(anomalyDetection) // Détection d'anomalies
  }

  // Étape 2 : Calcul de risque avec Kafka Streams
  def createRiskCalculationTopology(
    builder: StreamsBuilder,
    enrichedDataTopic: String
  ): Unit = {

    val enrichedData = builder.stream[String, EnrichedMarketData](enrichedDataTopic)

    // Calcul VaR temps réel
    val portfolioVaR = enrichedData
      .groupBy((key, data) => data.portfolioId.toString)
      .windowedBy(TimeWindows.of(Duration.ofMinutes(10)))
      .aggregate(
        () => PortfolioRiskState.empty,
        (portfolioId: String, data: EnrichedMarketData, state: PortfolioRiskState) =>
          state.updateWithMarketData(data),
        Materialized.as[String, PortfolioRiskState, KeyValueStore[Bytes, Array[Byte]]]("portfolio-risk-state")
      )
      .mapValues { (windowedKey, state) =>
        val var99 = calculateVaR(state.marketDataHistory, 0.99)
        PortfolioVaR(windowedKey.key(), var99, windowedKey.window().end())
      }

    portfolioVaR.toStream.to("portfolio-var")

    // Calcul du stress testing continu
    val stressTestResults = portfolioVaR
      .toStream
      .mapValues { portfolioVaR =>
        runStressScenarios(portfolioVaR.portfolioId, portfolioVaR.var99)
      }
      .flatMapValues(identity)

    stressTestResults.to("stress-test-results")

    // Agrégation par niveau d'entité
    val entityLevelRisk = stressTestResults
      .groupBy((key, stressResult) => getEntityForPortfolio(stressResult.portfolioId))
      .windowedBy(TimeWindows.of(Duration.ofHours(1)))
      .aggregate(
        () => EntityRiskAggregation.empty,
        (entityId: String, stressResult: StressTestResult, aggregation: EntityRiskAggregation) =>
          aggregation.addStressResult(stressResult),
        Materialized.as[String, EntityRiskAggregation, KeyValueStore[Bytes, Array[Byte]]]("entity-risk-aggregation")
      )

    entityLevelRisk.toStream
      .mapValues(agg => EntityRiskReport(agg.entityId, agg.aggregateRisk, agg.timestamp))
      .to("entity-risk-reports")
  }

  // Étape 3 : Alerting avec Akka Streams
  def createAlertingPipeline(
    kafkaSource: Source[RiskAlertEvent, NotUsed],
    alertDispatcher: AlertDispatcher
  ): RunnableGraph[NotUsed] = {

    kafkaSource
      .via(filterCriticalAlerts)
      .via(groupBySeverity)
      .via(deduplicateSimilarAlerts)
      .via(enrichWithContext)
      .via(routeToAppropriateChannel)
      .to(Sink.foreach(alertDispatcher.dispatch))
  }

  // Gestion des backpressure
  private def createBackpressureAwareFlow: Flow[MarketEvent, RiskMetrics, NotUsed] = {
    Flow[MarketEvent]
      .buffer(1000, OverflowStrategy.backpressure) // Backpressure explicite
      .throttle(1000, 1.second, 100, ThrottleMode.shaping) // Limite de débit
      .mapAsync(4)(calculateRiskMetrics) // Parallélisation contrôlée
      .recover {
        case ex: Exception =>
          log.error("Error in risk calculation", ex)
          RiskMetrics.empty // Valeur de fallback
      }
  }
}
```

### Optimisations pour la performance temps réel

#### Buffering intelligent et fenêtrage

```scala
// Buffering adaptatif basé sur la volatilité du marché
class AdaptiveBufferingManager(
  volatilityThreshold: BigDecimal = 0.05 // 5% de volatilité
) {

  private var currentBufferSize = 100
  private var recentVolatility = BigDecimal(0.02)

  def getOptimalBufferSize(currentMarketData: MarketData): Int = {
    // Calcul de la volatilité récente
    val newVolatility = calculateRecentVolatility(currentMarketData)

    // Ajustement de la taille du buffer
    val bufferAdjustment = if (newVolatility > volatilityThreshold) {
      // Marché volatile : réduire le buffer pour traitement plus fréquent
      -20
    } else if (newVolatility < volatilityThreshold * 0.5) {
      // Marché calme : augmenter le buffer pour efficacité
      20
    } else {
      0
    }

    currentBufferSize = math.max(10, math.min(1000, currentBufferSize + bufferAdjustment))
    recentVolatility = newVolatility

    currentBufferSize
  }

  private def calculateRecentVolatility(marketData: MarketData): BigDecimal = {
    // Calcul simplifié de la volatilité sur les dernières minutes
    val recentPrices = marketData.priceHistory.takeRight(60) // Dernière minute
    if (recentPrices.size < 2) return BigDecimal(0)

    val returns = recentPrices.sliding(2).map { case Seq(prev, curr) =>
      Math.abs((curr - prev) / prev)
    }

    val avgReturn = returns.sum / returns.size
    val variance = returns.map(r => math.pow((r - avgReturn).toDouble, 2)).sum / returns.size

    BigDecimal(math.sqrt(variance))
  }
}

// Fenêtrage temporel optimisé pour le calcul de risque
object RiskWindowing {

  // Fenêtres adaptatives basées sur l'horizon de risque
  def createAdaptiveWindows(
    baseWindowSize: Duration,
    marketVolatility: BigDecimal
  ): List[Duration] = {

    val volatilityMultiplier = if (marketVolatility > 0.05) 0.5 else 1.5

    List(
      baseWindowSize.multipliedBy((volatilityMultiplier * 0.25).toLong),  // Court terme
      baseWindowSize.multipliedBy((volatilityMultiplier * 0.5).toLong),   // Moyen terme
      baseWindowSize.multipliedBy(volatilityMultiplier.toLong),           // Long terme
      baseWindowSize.multipliedBy((volatilityMultiplier * 2).toLong)      // Très long terme
    )
  }

  // Fenêtrage glissant pour le calcul VaR temps réel
  def slidingVaRCalculation(
    priceStream: Source[BigDecimal, NotUsed],
    windowSizes: List[Int]
  ): Source[Map[String, BigDecimal], NotUsed] = {

    val windowedStreams = windowSizes.map { size =>
      val windowName = s"${size}periods"
      priceStream
        .sliding(size, 1) // Fenêtre glissante
        .map(window => calculateVaRForWindow(window, windowName))
    }

    // Combinaison des résultats de toutes les fenêtres
    windowedStreams.reduceLeft { (acc, stream) =>
      acc.zipWith(stream)((map1, map2) => map1 ++ map2)
    }
  }

  private def calculateVaRForWindow(window: Seq[BigDecimal], windowName: String): Map[String, BigDecimal] = {
    if (window.size < 10) return Map.empty

    // Calcul des rendements
    val returns = window.sliding(2).map { case Seq(prev, curr) =>
      (curr - prev) / prev
    }.toList

    // Simulation Monte Carlo simplifiée
    val simulatedLosses = (1 to 1000).map { _ =>
      val randomPath = returns.map(_ * (0.9 + Random.nextDouble() * 0.2)) // ±10%
      -randomPath.sum // Perte positive
    }.sorted

    val var95 = simulatedLosses((simulatedLosses.size * 0.95).toInt)
    val var99 = simulatedLosses((simulatedLosses.size * 0.99).toInt)

    Map(
      s"${windowName}_VaR95" -> BigDecimal(var95),
      s"${windowName}_VaR99" -> BigDecimal(var99)
    )
  }
}
```

### Gestion des erreurs et résilience

#### Circuit breakers et retry policies

```scala
// Gestion d'erreur dans les pipelines temps réel
object StreamErrorHandling {

  // Circuit breaker pour les calculs externes
  class RiskCalculationCircuitBreaker(
    failureThreshold: Int = 5,
    successThreshold: Int = 3,
    timeout: Duration = 30.seconds
  ) extends CircuitBreaker[F] {

    def protect[T](calculation: F[T]): F[T] = {
      state.get.flatMap {
        case Closed =>
          calculation.attempt.flatMap {
            case Right(result) =>
              failures.set(0).as(result)
            case Left(error) =>
              failures.updateAndGet(_ + 1).flatMap { failureCount =>
                if (failureCount >= failureThreshold) {
                  state.set(Open) *>
                  lastFailureTime.set(Instant.now()) *>
                  Async[F].raiseError(CircuitBreakerOpenException())
                } else {
                  Async[F].raiseError(error)
                }
              }
          }

        case Open =>
          lastFailureTime.get.flatMap { failureTime =>
            if (Instant.now().isAfter(failureTime.plus(timeout))) {
              state.set(HalfOpen).as(calculation)
            } else {
              Async[F].raiseError(CircuitBreakerOpenException())
            }
          }

        case HalfOpen =>
          calculation.attempt.flatMap {
            case Right(result) =>
              successes.updateAndGet(_ + 1).flatMap { successCount =>
                if (successCount >= successThreshold) {
                  state.set(Closed) *>
                  failures.set(0) *>
                  successes.set(0)
                } else {
                  Async[F].unit
                }
              }.as(result)
            case Left(error) =>
              state.set(Open) *>
              successes.set(0) *>
              Async[F].raiseError(error)
          }
      }
    }
  }

  // Retry avec backoff exponentiel
  object RetryPolicies {

    def exponentialBackoff(
      initialDelay: Duration = 100.millis,
      maxDelay: Duration = 30.seconds,
      maxRetries: Int = 5
    ): RetryPolicy[F] = {

      def calculateDelay(retryCount: Int): Duration = {
        val delayMs = initialDelay.toMillis * math.pow(2, retryCount.toDouble)
        val cappedDelay = math.min(delayMs, maxDelay.toMillis)
        Duration.ofMillis(cappedDelay.toLong)
      }

      (error: Throwable, retryCount: Int) => {
        if (retryCount < maxRetries && isRetryable(error)) {
          val delay = calculateDelay(retryCount)
          Async[F].delayBy(Async[F].unit, delay).as(true)
        } else {
          Async[F].pure(false)
        }
      }
    }

    private def isRetryable(error: Throwable): Boolean = error match {
      case _: TimeoutException => true
      case _: ConnectException => true
      case _: TemporaryFailureException => true
      case _ => false
    }
  }

  // Supervision des streams
  class StreamSupervisor extends Actor with ActorLogging {

    def receive: Receive = {
      case StreamFailed(streamId, error, restartCount) =>
        log.warning(s"Stream $streamId failed (attempt $restartCount): ${error.getMessage}")

        if (restartCount < 3) {
          // Redémarrage avec backoff
          val delay = math.pow(2, restartCount).toLong.seconds
          system.scheduler.scheduleOnce(delay, self, RestartStream(streamId))
        } else {
          // Arrêt définitif et alerte
          log.error(s"Stream $streamId failed permanently after $restartCount attempts")
          alertTeam(s"Stream $streamId permanently failed")
        }

      case RestartStream(streamId) =>
        // Logique de redémarrage du stream
        restartStream(streamId)

      case StreamRecovered(streamId) =>
        log.info(s"Stream $streamId recovered successfully")
    }
  }
}
```

### Monitoring et observabilité des pipelines

#### Métriques temps réel des streams

```scala
// Métriques détaillées pour les pipelines de calcul de risque
object StreamMetrics {

  def registerPipelineMetrics(meterRegistry: MeterRegistry): Unit = {

    // Métriques de débit
    val eventsProcessed = Counter.builder("risk.stream.events.processed")
      .description("Number of market events processed")
      .tag("pipeline", "")
      .register(meterRegistry)

    val processingRate = Meter.builder("risk.stream.processing.rate")
      .description("Rate of event processing")
      .tag("pipeline", "")
      .register(meterRegistry)

    // Métriques de latence
    val eventLatency = Timer.builder("risk.stream.event.latency")
      .description("Time from event receipt to risk calculation")
      .tag("pipeline", "")
      .register(meterRegistry)

    val endToEndLatency = Timer.builder("risk.stream.end.to.end.latency")
      .description("Total time for risk calculation pipeline")
      .tag("pipeline", "")
      .register(meterRegistry)

    // Métriques d'erreur
    val processingErrors = Counter.builder("risk.stream.processing.errors")
      .description("Number of processing errors")
      .tag("pipeline", "")
      .tag("error_type", "")
      .register(meterRegistry)

    val circuitBreakerTrips = Counter.builder("risk.stream.circuit.breaker.trips")
      .description("Number of circuit breaker activations")
      .tag("pipeline", "")
      .register(meterRegistry)

    // Métriques métier
    val riskCalculations = Counter.builder("risk.calculations.total")
      .description("Total number of risk calculations performed")
      .tag("risk_type", "")
      .register(meterRegistry)

    val alertsGenerated = Counter.builder("risk.alerts.generated")
      .description("Number of risk alerts generated")
      .tag("severity", "")
      .register(meterRegistry)
  }

  // Collecteur de métriques instrumenté
  class InstrumentedRiskCalculator(underlying: RiskCalculator) extends RiskCalculator {

    override def calculateVaR(portfolio: Portfolio, confidence: Double): Future[BigDecimal] = {
      val startTime = System.nanoTime()

      underlying.calculateVaR(portfolio, confidence).andThen {
        case Success(varValue) =>
          val latency = System.nanoTime() - startTime
          Metrics.eventLatency.record(latency, TimeUnit.NANOSECONDS)
          Metrics.riskCalculations.increment()

        case Failure(error) =>
          Metrics.processingErrors.increment()
          log.error("VaR calculation failed", error)
      }
    }

    override def calculateStressTest(portfolio: Portfolio, scenario: StressScenario): Future[StressResult] = {
      val startTime = System.nanoTime()

      underlying.calculateStressTest(portfolio, scenario).andThen {
        case Success(result) =>
          val latency = System.nanoTime() - startTime
          Metrics.endToEndLatency.record(latency, TimeUnit.NANOSECONDS)

          if (result.isSevere) {
            Metrics.alertsGenerated.increment()
          }

        case Failure(error) =>
          Metrics.processingErrors.increment()
      }
    }
  }
}
```

Ces pipelines de calcul temps réel transforment le torrent des données financières en insights de risque actionnables, permettant aux institutions financières de réagir instantanément aux mouvements des marchés et de maintenir leur résilience dans un environnement volatil. Les chapitres suivants exploreront les calculs par batch avec Apache Spark et les stratégies de détection d'anomalies.
