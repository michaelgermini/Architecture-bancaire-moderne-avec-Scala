# 6.3. Batch risk avec Apache Spark

## Le calcul massif : quand les données historiques rencontrent le parallélisme

Imaginez un instant une bibliothèque antique où des milliers de scribes recopient simultanément d'anciens manuscrits, vérifiant chaque mot, chaque virgule, pour reconstituer l'histoire complète. Dans les systèmes financiers modernes, Apache Spark joue ce rôle de scribe collectif, traitant des téraoctets de données historiques en parallèle pour calculer des risques complexes avec une précision mathématique.

Le calcul de risque par batch avec Spark transforme les limitations du calcul séquentiel en puissance de traitement distribuée, permettant d'analyser des portefeuilles entiers, des scénarios de stress complexes et des corrélations de marché à grande échelle.

### Architecture de calcul de risque avec Spark

#### Configuration et environnement Spark

```scala
// Configuration Spark optimisée pour le calcul de risque
object SparkRiskConfig {

  // Configuration pour les calculs intensifs
  val riskCalculationConfig = Map(
    "spark.sql.adaptive.enabled" -> "true",
    "spark.sql.adaptive.coalescePartitions.enabled" -> "true",
    "spark.sql.adaptive.skewJoin.enabled" -> "true",
    "spark.sql.adaptive.localShuffleReader.enabled" -> "true",
    "spark.serializer" -> "org.apache.spark.serializer.KryoSerializer",
    "spark.kryo.registrator" -> "com.bank.risk.KryoRegistrator",
    "spark.kryo.registrationRequired" -> "true",
    "spark.memory.fraction" -> "0.8",
    "spark.memory.storageFraction" -> "0.3",
    "spark.sql.broadcastTimeout" -> "3600",
    "spark.sql.autoBroadcastJoinThreshold" -> "100MB",
    "spark.dynamicAllocation.enabled" -> "true",
    "spark.dynamicAllocation.minExecutors" -> "10",
    "spark.dynamicAllocation.maxExecutors" -> "200"
  )

  // Enregistrement Kryo pour la sérialisation optimisée
  class KryoRegistrator extends KryoRegistrator {
    override def registerClasses(kryo: Kryo): Unit = {
      kryo.register(classOf[Portfolio])
      kryo.register(classOf[Position])
      kryo.register(classOf[RiskMetrics])
      kryo.register(classOf[VaRResult])
      kryo.register(classOf[StressTestResult])
      kryo.register(classOf[Instrument])
      kryo.register(classOf[MarketData])
      kryo.register(classOf[java.math.BigDecimal])
      kryo.register(classOf[scala.collection.immutable.Vector[_]])
      kryo.register(classOf[scala.collection.immutable.HashMap[_, _]])
    }
  }

  // Fonction pour créer une session Spark configurée
  def createRiskSparkSession(appName: String): SparkSession = {
    SparkSession.builder()
      .appName(appName)
      .config(riskCalculationConfig)
      .enableHiveSupport()
      .getOrCreate()
  }

  // Configuration pour les environnements cloud
  object CloudConfigs {

    val emrConfig = Map(
      "spark.hadoop.fs.s3a.impl" -> "org.apache.hadoop.fs.s3a.S3AFileSystem",
      "spark.hadoop.fs.s3a.aws.credentials.provider" -> "com.amazonaws.auth.DefaultAWSCredentialsProviderChain",
      "spark.sql.parquet.enableVectorizedReader" -> "false",
      "spark.sql.parquet.enableVectorizedWriter" -> "false"
    )

    val dataprocConfig = Map(
      "spark.hadoop.fs.gs.impl" -> "com.google.cloud.hadoop.fs.gcs.GoogleHadoopFileSystem",
      "spark.hadoop.fs.AbstractFileSystem.gs.impl" -> "com.google.cloud.hadoop.fs.gcs.GoogleHadoopFS",
      "spark.hadoop.google.cloud.auth.service.account.enable" -> "true"
    )

    val databricksConfig = Map(
      "spark.databricks.delta.optimizeWrite.enabled" -> "true",
      "spark.databricks.delta.autoCompact.enabled" -> "true",
      "spark.databricks.io.cache.enabled" -> "true"
    )
  }
}

// Session Spark pour les calculs de risque
object RiskSparkSession {

  lazy val spark: SparkSession = {
    val builder = SparkSession.builder()
      .appName("Banking Risk Engine")
      .config(SparkRiskConfig.riskCalculationConfig)

    // Configuration basée sur l'environnement
    sys.env.get("CLOUD_PROVIDER") match {
      case Some("AWS") => builder.config(SparkRiskConfig.CloudConfigs.emrConfig)
      case Some("GCP") => builder.config(SparkRiskConfig.CloudConfigs.dataprocConfig)
      case Some("AZURE") => builder.config(SparkRiskConfig.CloudConfigs.databricksConfig)
      case _ => builder
    }

    builder.enableHiveSupport().getOrCreate()
  }

  // Nettoyage automatique
  sys.addShutdownHook {
    if (!spark.sparkContext.isStopped) {
      spark.stop()
    }
  }
}
```

#### Ingestion et préparation des données

```scala
// Pipeline d'ingestion des données de marché historique
object MarketDataIngestion {

  // Schéma des données de marché
  case class HistoricalPrice(
    instrument: String,
    date: java.sql.Date,
    open: BigDecimal,
    high: BigDecimal,
    low: BigDecimal,
    close: BigDecimal,
    volume: Long,
    source: String
  )

  // Schéma des positions de portefeuille
  case class PortfolioPosition(
    portfolioId: String,
    instrument: String,
    quantity: BigDecimal,
    averageCost: BigDecimal,
    marketValue: BigDecimal,
    currency: String,
    riskWeight: BigDecimal
  )

  // Ingestion depuis différentes sources
  class MarketDataLoader(spark: SparkSession) {

    import spark.implicits._

    def loadHistoricalPrices(
      sources: List[DataSource],
      dateRange: DateRange
    ): Dataset[HistoricalPrice] = {

      val priceDatasets = sources.map { source =>
        source match {
          case CsvSource(path) =>
            loadFromCSV(path, dateRange)

          case ParquetSource(path) =>
            loadFromParquet(path, dateRange)

          case DatabaseSource(table) =>
            loadFromDatabase(table, dateRange)

          case KafkaSource(topic) =>
            loadFromKafka(topic, dateRange)
        }
      }

      // Union de toutes les sources
      priceDatasets.reduce(_ union _)
        .dropDuplicates("instrument", "date") // Suppression des doublons
        .filter($"date".between(dateRange.start, dateRange.end))
    }

    def loadPortfolioPositions(
      portfolioIds: List[String],
      asOfDate: java.sql.Date
    ): Dataset[PortfolioPosition] = {

      // Chargement depuis le data lake
      spark.table("portfolio_positions")
        .filter($"portfolio_id".isin(portfolioIds: _*))
        .filter($"as_of_date" === asOfDate)
        .as[PortfolioPosition]
    }

    private def loadFromCSV(path: String, dateRange: DateRange): Dataset[HistoricalPrice] = {
      spark.read
        .option("header", "true")
        .option("inferSchema", "true")
        .csv(path)
        .withColumn("date", to_date($"date"))
        .filter($"date".between(dateRange.start, dateRange.end))
        .as[HistoricalPrice]
    }

    private def loadFromParquet(path: String, dateRange: DateRange): Dataset[HistoricalPrice] = {
      spark.read
        .parquet(path)
        .filter($"date".between(dateRange.start, dateRange.end))
        .as[HistoricalPrice]
    }

    private def loadFromDatabase(table: String, dateRange: DateRange): Dataset[HistoricalPrice] = {
      spark.read
        .format("jdbc")
        .option("url", sys.env("DB_URL"))
        .option("dbtable", table)
        .option("user", sys.env("DB_USER"))
        .option("password", sys.env("DB_PASSWORD"))
        .load()
        .filter($"date".between(dateRange.start, dateRange.end))
        .as[HistoricalPrice]
    }

    private def loadFromKafka(topic: String, dateRange: DateRange): Dataset[HistoricalPrice] = {
      import org.apache.spark.sql.functions._

      spark.read
        .format("kafka")
        .option("kafka.bootstrap.servers", sys.env("KAFKA_SERVERS"))
        .option("subscribe", topic)
        .option("startingOffsets", "earliest")
        .load()
        .select(from_json($"value".cast("string"), HistoricalPrice.schema).as("data"))
        .select("data.*")
        .filter($"date".between(dateRange.start, dateRange.end))
        .as[HistoricalPrice]
    }
  }

  // Enrichissement des données
  object DataEnrichment {

    def enrichWithMarketData(
      positions: Dataset[PortfolioPosition],
      marketData: Dataset[HistoricalPrice],
      asOfDate: java.sql.Date
    ): Dataset[EnrichedPosition] = {

      // Prix actuels
      val currentPrices = marketData
        .filter($"date" === asOfDate)
        .select($"instrument", $"close".as("currentPrice"))

      // Données historiques pour la volatilité
      val historicalPrices = marketData
        .filter($"date" <= asOfDate)
        .groupBy($"instrument")
        .agg(
          collect_list($"close").as("priceHistory"),
          stddev($"close").as("volatility")
        )

      positions
        .join(currentPrices, Seq("instrument"), "left_outer")
        .join(historicalPrices, Seq("instrument"), "left_outer")
        .withColumn("pnl", ($"currentPrice" - $"averageCost") * $"quantity")
        .withColumn("var_99", calculateVaR($"priceHistory", $"volatility"))
        .as[EnrichedPosition]
    }
  }
}
```

### Calculs de risque massifs avec Spark

#### Value at Risk (VaR) historique

```scala
// Calcul de VaR historique avec Spark
object HistoricalVaRCalculator {

  import org.apache.spark.sql.functions._
  import org.apache.spark.sql.expressions.Window

  def calculatePortfolioVaR(
    spark: SparkSession,
    portfolioPositions: Dataset[PortfolioPosition],
    historicalPrices: Dataset[HistoricalPrice],
    confidenceLevel: Double = 0.99,
    timeHorizon: Int = 1
  ): Dataset[PortfolioVaRResult] = {

    import spark.implicits._

    // Étape 1 : Préparation des rendements
    val returns = calculateHistoricalReturns(historicalPrices, timeHorizon)

    // Étape 2 : Calcul des rendements du portefeuille
    val portfolioReturns = calculatePortfolioReturns(portfolioPositions, returns)

    // Étape 3 : Calcul de la VaR par portefeuille
    val varResults = portfolioReturns
      .groupByKey(_.portfolioId)
      .mapGroups { (portfolioId, returns) =>
        val sortedReturns = returns.map(_.returnValue).toArray.sorted
        val varIndex = ((1 - confidenceLevel) * sortedReturns.length).toInt
        val varValue = -sortedReturns(varIndex) // Pertes positives

        PortfolioVaRResult(
          portfolioId = portfolioId,
          var99 = varValue,
          confidenceLevel = confidenceLevel,
          timeHorizon = timeHorizon,
          calculationDate = java.time.LocalDate.now(),
          methodology = "Historical Simulation"
        )
      }

    spark.createDataset(varResults)
  }

  private def calculateHistoricalReturns(
    prices: Dataset[HistoricalPrice],
    timeHorizon: Int
  ): Dataset[InstrumentReturn] = {

    import org.apache.spark.sql.expressions.Window

    val windowSpec = Window
      .partitionBy("instrument")
      .orderBy("date")

    prices
      .withColumn("prevPrice", lag("close", timeHorizon).over(windowSpec))
      .filter($"prevPrice".isNotNull)
      .withColumn("return", (($"close" - $"prevPrice") / $"prevPrice"))
      .select($"instrument", $"date", $"return".as("returnValue"))
      .as[InstrumentReturn]
  }

  private def calculatePortfolioReturns(
    positions: Dataset[PortfolioPosition],
    returns: Dataset[InstrumentReturn]
  ): Dataset[PortfolioReturn] = {

    positions
      .join(returns, Seq("instrument"))
      .groupBy($"portfolioId", $"date")
      .agg(sum($"quantity" * $"averageCost" * $"returnValue").as("portfolioReturn"))
      .select($"portfolioId", $"portfolioReturn".as("returnValue"), $"date")
      .as[PortfolioReturn]
  }

  // Calcul de VaR avec simulation Monte Carlo
  def calculateMonteCarloVaR(
    spark: SparkSession,
    positions: Dataset[PortfolioPosition],
    returns: Dataset[InstrumentReturn],
    confidenceLevel: Double,
    numSimulations: Int = 10000
  ): Dataset[PortfolioVaRResult] = {

    import spark.implicits._

    // Distribution des rendements par instrument
    val returnDistributions = returns
      .groupByKey(_.instrument)
      .mapGroups { (instrument, returns) =>
        val returnValues = returns.map(_.returnValue).toArray
        val mean = returnValues.sum / returnValues.length
        val variance = returnValues.map(r => math.pow(r - mean, 2)).sum / returnValues.length
        val stdDev = math.sqrt(variance)

        ReturnDistribution(instrument, mean, stdDev, returnValues)
      }

    // Simulation Monte Carlo distribuée
    val mcResults = returnDistributions
      .join(positions, Seq("instrument"))
      .groupByKey(_.portfolioId)
      .mapGroups { (portfolioId, positionData) =>
        val positions = positionData.map(_._2).toList
        val distributions = positionData.map(_._1).toList

        // Simulation de N scénarios
        val simulatedLosses = (1 to numSimulations).map { _ =>
          simulatePortfolioLoss(positions, distributions)
        }.sorted

        val varIndex = ((1 - confidenceLevel) * simulatedLosses.length).toInt
        val varValue = simulatedLosses(varIndex)

        PortfolioVaRResult(
          portfolioId = portfolioId,
          var99 = varValue,
          confidenceLevel = confidenceLevel,
          timeHorizon = 1,
          calculationDate = java.time.LocalDate.now(),
          methodology = s"Monte Carlo ($numSimulations simulations)"
        )
      }

    spark.createDataset(mcResults)
  }

  private def simulatePortfolioLoss(
    positions: List[PortfolioPosition],
    distributions: List[ReturnDistribution]
  ): BigDecimal = {

    // Simulation d'un choc de marché
    val marketShock = distributions.zip(positions).map { case (dist, pos) =>
      val randomReturn = dist.sample()
      (pos.marketValue * randomReturn).toDouble
    }.sum

    BigDecimal(marketShock).abs // Pertes positives
  }
}

// Classes de données
case class InstrumentReturn(instrument: String, date: java.sql.Date, returnValue: Double)
case class PortfolioReturn(portfolioId: String, returnValue: Double, date: java.sql.Date)
case class ReturnDistribution(instrument: String, mean: Double, stdDev: Double, historicalReturns: Array[Double]) {
  def sample(): Double = {
    // Échantillonnage selon la distribution historique
    val randomIndex = scala.util.Random.nextInt(historicalReturns.length)
    historicalReturns(randomIndex)
  }
}
case class PortfolioVaRResult(
  portfolioId: String,
  var99: BigDecimal,
  confidenceLevel: Double,
  timeHorizon: Int,
  calculationDate: java.time.LocalDate,
  methodology: String
)
```

#### Stress testing à grande échelle

```scala
// Moteur de stress testing avec Spark
object StressTestingEngine {

  // Scénarios de stress prédéfinis
  object StressScenarios {

    val EquityCrash = Map(
      "equity" -> -0.20,    // -20% sur les actions
      "bond" -> -0.05,      // -5% sur les obligations
      "commodity" -> -0.15  // -15% sur les matières premières
    )

    val InterestRateShock = Map(
      "bond_2y" -> -0.01,   // +1% sur les taux 2 ans
      "bond_10y" -> -0.02,  // +2% sur les taux 10 ans
      "equity" -> -0.10     // -10% sur les actions
    )

    val LiquidityCrisis = Map(
      "high_yield_bond" -> -0.30,  // -30% sur le high yield
      "emerging_market" -> -0.25,  // -25% sur les marchés émergents
      "real_estate" -> -0.20       // -20% sur l'immobilier
    )

    val PandemicScenario = Map(
      "airline" -> -0.60,    // -60% sur les compagnies aériennes
      "hospitality" -> -0.50, // -50% sur l'hôtellerie
      "energy" -> -0.40,     // -40% sur l'énergie
      "consumer_discretionary" -> -0.35 // -35% sur les biens de consommation
    )

    // Scénarios réglementaires (EBA, Fed)
    val RegulatoryScenarios = List(
      "EBA_Stress_Test_2023",
      "Fed_CCAR_2024",
      "ECB_Comprehensive_Assessment"
    )
  }

  def runStressTest(
    spark: SparkSession,
    portfolios: Dataset[PortfolioPosition],
    scenarios: Map[String, Map[String, Double]]
  ): Dataset[StressTestResult] = {

    import spark.implicits._

    // Application de chaque scénario
    val scenarioResults = scenarios.flatMap { case (scenarioName, shocks) =>
      applyScenario(portfolios, scenarioName, shocks)
    }

    // Agrégation par portefeuille et scénario
    spark.createDataset(scenarioResults)
      .groupByKey(result => (result.portfolioId, result.scenarioName))
      .mapGroups { case ((portfolioId, scenarioName), results) =>
        val aggregated = results.reduce(_ combine _)

        StressTestResult(
          portfolioId = portfolioId,
          scenarioName = scenarioName,
          pnl = aggregated.pnl,
          varEquivalent = aggregated.varEquivalent,
          liquidityImpact = aggregated.liquidityImpact,
          concentrationRisk = aggregated.concentrationRisk,
          runDate = java.time.LocalDate.now()
        )
      }
  }

  private def applyScenario(
    portfolios: Dataset[PortfolioPosition],
    scenarioName: String,
    shocks: Map[String, Double]
  ): List[ScenarioApplicationResult] = {

    // Application des chocs par secteur/asset class
    portfolios.map { position =>
      val shock = shocks.getOrElse(position.sector, 0.0)
      val shockedValue = position.marketValue * (1 + shock)

      ScenarioApplicationResult(
        portfolioId = position.portfolioId,
        scenarioName = scenarioName,
        pnl = shockedValue - position.marketValue,
        varEquivalent = calculateVaREquivalent(shockedValue, position),
        liquidityImpact = assessLiquidityImpact(position, shock),
        concentrationRisk = calculateConcentrationImpact(position, shock)
      )
    }.collect().toList
  }

  private def calculateVaREquivalent(shockedValue: BigDecimal, position: PortfolioPosition): BigDecimal = {
    // Estimation de l'impact VaR équivalent
    val loss = position.marketValue - shockedValue
    loss * position.riskWeight
  }

  private def assessLiquidityImpact(position: PortfolioPosition, shock: Double): LiquidityImpact = {
    // Évaluation de l'impact sur la liquidité
    val severity = if (shock < -0.10) High else if (shock < -0.05) Medium else Low
    val estimatedCost = position.marketValue * math.abs(shock) * 0.02 // 2% de coût de liquidation

    LiquidityImpact(severity, estimatedCost)
  }

  private def calculateConcentrationImpact(position: PortfolioPosition, shock: Double): BigDecimal = {
    // Impact sur la concentration du portefeuille
    position.marketValue * math.abs(shock) * position.concentrationWeight
  }

  // Tests de stress réglementaires
  object RegulatoryStressTests {

    def runEBAStressTest(
      spark: SparkSession,
      portfolios: Dataset[PortfolioPosition]
    ): Dataset[RegulatoryStressResult] = {

      val ebaScenarios = Map(
        "Baseline" -> Map.empty[String, Double],
        "Adverse" -> Map(
          "equity" -> -0.39,
          "real_estate" -> -0.25,
          "corporate_bond" -> -0.23,
          "sovereign_bond" -> -0.14
        ),
        "Severe" -> Map(
          "equity" -> -0.55,
          "real_estate" -> -0.35,
          "corporate_bond" -> -0.35,
          "sovereign_bond" -> -0.25
        )
      )

      runStressTest(spark, portfolios, ebaScenarios)
        .map(result => RegulatoryStressResult.fromStressResult(result, "EBA"))
    }
  }
}

// Classes de données pour les résultats
case class ScenarioApplicationResult(
  portfolioId: String,
  scenarioName: String,
  pnl: BigDecimal,
  varEquivalent: BigDecimal,
  liquidityImpact: LiquidityImpact,
  concentrationRisk: BigDecimal
)

case class StressTestResult(
  portfolioId: String,
  scenarioName: String,
  pnl: BigDecimal,
  varEquivalent: BigDecimal,
  liquidityImpact: LiquidityImpact,
  concentrationRisk: BigDecimal,
  runDate: java.time.LocalDate
)

case class LiquidityImpact(severity: LiquiditySeverity, estimatedCost: BigDecimal)
enum LiquiditySeverity { case Low, Medium, High, Critical }

case class RegulatoryStressResult(
  portfolioId: String,
  regulatoryFramework: String,
  scenarioName: String,
  capitalImpact: BigDecimal,
  liquidityImpact: LiquidityImpact,
  riskWeightedAssets: BigDecimal,
  runDate: java.time.LocalDate
)
```

### Optimisations de performance

#### Cache et persistance des résultats

```scala
// Système de cache pour les calculs de risque coûteux
object RiskCalculationCache {

  // Cache avec expiration temporelle
  private val varCache = CacheBuilder.newBuilder()
    .maximumSize(10000)
    .expireAfterWrite(1, TimeUnit.HOURS)
    .build[VaRCalculationKey, VaRResult]()

  private val stressTestCache = CacheBuilder.newBuilder()
    .maximumSize(1000)
    .expireAfterWrite(24, TimeUnit.HOURS)
    .build[StressTestKey, StressTestResult]()

  def getVaR(key: VaRCalculationKey): Option[VaRResult] = {
    Option(varCache.getIfPresent(key))
  }

  def putVaR(key: VaRCalculationKey, result: VaRResult): Unit = {
    varCache.put(key, result)
  }

  def getStressTest(key: StressTestKey): Option[StressTestResult] = {
    Option(stressTestCache.getIfPresent(key))
  }

  def putStressTest(key: StressTestKey, result: StressTestResult): Unit = {
    stressTestCache.put(key, result)
  }

  // Clés de cache avec hachage pour l'efficacité
  case class VaRCalculationKey(
    portfolioId: String,
    confidenceLevel: Double,
    timeHorizon: Int,
    dataHash: String  // Hash des données d'entrée
  )

  case class StressTestKey(
    portfolioId: String,
    scenarioHash: String,  // Hash du scénario
    dataHash: String       // Hash des données de portefeuille
  )

  // Persistance des résultats dans le data lake
  object ResultPersistence {

    def saveVaRResults(spark: SparkSession, results: Dataset[VaRResult]): Unit = {
      results
        .withColumn("calculation_date", current_date())
        .write
        .mode("overwrite")
        .partitionBy("portfolio_id", "calculation_date")
        .parquet("/data/risk/var-results")
    }

    def saveStressTestResults(spark: SparkSession, results: Dataset[StressTestResult]): Unit = {
      results
        .withColumn("run_date", current_date())
        .write
        .mode("append")
        .partitionBy("portfolio_id", "run_date")
        .parquet("/data/risk/stress-test-results")
    }

    // Lecture optimisée avec prédicats
    def loadHistoricalVaR(
      spark: SparkSession,
      portfolioId: String,
      dateRange: DateRange
    ): Dataset[VaRResult] = {
      spark.read
        .parquet("/data/risk/var-results")
        .filter($"portfolio_id" === portfolioId)
        .filter($"calculation_date".between(dateRange.start, dateRange.end))
        .as[VaRResult]
    }
  }
}
```

#### Monitoring et alerting

```scala
// Monitoring des calculs de risque par batch
object RiskCalculationMonitoring {

  // Métriques de performance
  case class BatchMetrics(
    batchId: String,
    startTime: Instant,
    endTime: Instant,
    recordsProcessed: Long,
    portfoliosCalculated: Int,
    sparkMetrics: SparkMetrics,
    calculationMetrics: CalculationMetrics
  )

  case class SparkMetrics(
    executorsUsed: Int,
    totalCores: Int,
    memoryUsed: Long,
    shuffleReadBytes: Long,
    shuffleWriteBytes: Long
  )

  case class CalculationMetrics(
    varCalculations: Int,
    stressTests: Int,
    averageCalculationTime: Duration,
    errorCount: Int,
    dataQualityIssues: Int
  )

  class RiskCalculationMonitor(metricsRegistry: MeterRegistry) {

    // Métriques Prometheus
    private val calculationsCounter = Counter.builder("risk_calculations_total")
      .description("Total number of risk calculations performed")
      .tag("calculation_type", "")
      .register(metricsRegistry)

    private val calculationDuration = Timer.builder("risk_calculation_duration")
      .description("Time taken for risk calculations")
      .tag("calculation_type", "")
      .register(metricsRegistry)

    private val errorCounter = Counter.builder("risk_calculation_errors")
      .description("Number of calculation errors")
      .tag("error_type", "")
      .register(metricsRegistry)

    def recordBatchCompletion(batchMetrics: BatchMetrics): Unit = {
      // Enregistrement des métriques de batch
      batchMetrics.calculationMetrics match {
        case metrics =>
          calculationsCounter.tags("calculation_type", "var").increment(metrics.varCalculations)
          calculationsCounter.tags("calculation_type", "stress_test").increment(metrics.stressTests)

          if (metrics.errorCount > 0) {
            errorCounter.tags("error_type", "calculation_error").increment(metrics.errorCount)
          }
      }

      // Alertes sur les anomalies
      checkForAnomalies(batchMetrics)
    }

    private def checkForAnomalies(metrics: BatchMetrics): Unit = {
      val duration = Duration.between(metrics.startTime, metrics.endTime)

      // Alerte si le batch prend trop de temps
      if (duration > Duration.ofHours(2)) {
        alert("Batch duration exceeded threshold", Map(
          "batch_id" -> metrics.batchId,
          "duration" -> duration.toString(),
          "threshold" -> "2 hours"
        ))
      }

      // Alerte sur les erreurs
      if (metrics.calculationMetrics.errorCount > metrics.portfoliosCalculated * 0.05) {
        alert("High error rate in risk calculations", Map(
          "batch_id" -> metrics.batchId,
          "error_rate" -> s"${metrics.calculationMetrics.errorCount.toDouble / metrics.portfoliosCalculated * 100}%"
        ))
      }

      // Alerte sur la qualité des données
      if (metrics.calculationMetrics.dataQualityIssues > 0) {
        alert("Data quality issues detected", Map(
          "batch_id" -> metrics.batchId,
          "issues_count" -> metrics.calculationMetrics.dataQualityIssues.toString
        ))
      }
    }

    private def alert(message: String, details: Map[String, String]): Unit = {
      // Intégration avec le système d'alerting
      AlertingService.sendAlert(Alert(
        severity = AlertSeverity.Warning,
        message = message,
        details = details,
        timestamp = Instant.now()
      ))
    }
  }

  // Intégration avec Spark listeners
  class SparkMetricsCollector extends SparkListener {

    override def onJobEnd(jobEnd: SparkListenerJobEnd): Unit = {
      // Collecte des métriques Spark
      val metrics = SparkMetrics(
        executorsUsed = getActiveExecutors(),
        totalCores = getTotalCores(),
        memoryUsed = getMemoryUsed(),
        shuffleReadBytes = getShuffleReadBytes(),
        shuffleWriteBytes = getShuffleWriteBytes()
      )

      // Publication des métriques
      MetricsRegistry.recordSparkMetrics(metrics)
    }
  }
}
```

Cette implémentation de calcul de risque par batch avec Apache Spark démontre comment traiter des volumes massifs de données financières avec une scalabilité et une performance exceptionnelles, tout en maintenant la précision mathématique requise par les institutions financières. Le chapitre suivant explorera les stratégies de détection d'anomalies et les approches d'IA/ML pour l'analyse de risque avancée.
