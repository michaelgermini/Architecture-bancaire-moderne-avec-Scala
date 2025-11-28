# 15.1. Machine Learning et analytique

## L'intelligence artificielle au service de la finance : quand les données prédisent l'avenir

Imaginez un instant un cristal capable de révéler non seulement le présent mais aussi les futurs possibles, anticipant les crises avant qu'elles n'éclatent et révélant les opportunités cachées. Dans les systèmes financiers modernes, le Machine Learning incarne cette boule de cristal numérique : des algorithmes qui transforment les données historiques en insights prédictifs, permettant aux institutions financières d'anticiper les comportements, détecter les fraudes et optimiser les décisions.

L'analytique avancée devient l'arme secrète des banques modernes, transformant les océans de données en avantage compétitif stratégique.

### Pipeline de Machine Learning avec Apache Spark MLlib

```scala
// Pipeline complet de Machine Learning pour la finance avec Spark MLlib
object FinancialMLPipeline {

  import org.apache.spark.ml.{Pipeline, PipelineModel}
  import org.apache.spark.ml.feature._
  import org.apache.spark.ml.classification._
  import org.apache.spark.ml.regression._
  import org.apache.spark.ml.evaluation._
  import org.apache.spark.ml.tuning._
  import org.apache.spark.sql.DataFrame
  import org.apache.spark.sql.functions._

  // Configuration du pipeline ML
  case class MLPipelineConfig(
    features: List[String],
    label: String,
    modelType: ModelType,
    hyperparameters: Map[String, ParamGridBuilder] = Map.empty,
    crossValidationFolds: Int = 3,
    trainValidationSplit: Double = 0.8
  )

  enum ModelType {
    case BINARY_CLASSIFICATION, MULTICLASS_CLASSIFICATION, REGRESSION, CLUSTERING
  }

  // Pipeline de détection de fraude
  class FraudDetectionPipeline(spark: SparkSession, config: MLPipelineConfig) {

    // Étape 1 : Ingestion et préparation des données
    def prepareData(rawData: DataFrame): DataFrame = {
      // Nettoyage des données
      val cleanedData = rawData
        .na.drop() // Suppression des valeurs nulles
        .filter($"amount" > 0) // Transactions positives seulement
        .filter($"amount" < 1000000) // Filtrage des montants extrêmes

      // Feature engineering
      val featureEngineeredData = cleanedData
        .withColumn("hour_of_day", hour($"timestamp"))
        .withColumn("day_of_week", dayofweek($"timestamp"))
        .withColumn("is_weekend", $"day_of_week".isin(1, 7))
        .withColumn("is_business_hours", $"hour_of_day".between(9, 17))
        .withColumn("amount_log", log($"amount" + 1))
        .withColumn("amount_zscore", standardizeAmount($"amount"))
        .withColumn("transaction_velocity", calculateVelocity($"user_id", $"timestamp"))

      featureEngineeredData
    }

    // Étape 2 : Construction du pipeline ML
    def buildPipeline(): Pipeline = {
      // Encodeurs pour les variables catégorielles
      val stringIndexers = config.features
        .filter(feature => isCategorical(feature))
        .map(feature => new StringIndexer()
          .setInputCol(feature)
          .setOutputCol(s"${feature}_indexed")
          .setHandleInvalid("keep"))

      // One-hot encoding
      val oneHotEncoders = stringIndexers.map { indexer =>
        new OneHotEncoder()
          .setInputCol(indexer.getOutputCol)
          .setOutputCol(s"${indexer.getInputCol}_encoded")
      }

      // Assembleur de features
      val featureCols = config.features.map { feature =>
        if (isCategorical(feature)) s"${feature}_encoded" else feature
      } ++ List("amount_log", "amount_zscore", "transaction_velocity")

      val assembler = new VectorAssembler()
        .setInputCols(featureCols.toArray)
        .setOutputCol("features")

      // Normalisation
      val scaler = new StandardScaler()
        .setInputCol("features")
        .setOutputCol("scaled_features")
        .setWithStd(true)
        .setWithMean(true)

      // Sélection de features (optionnel)
      val featureSelector = new ChiSqSelector()
        .setFeaturesCol("scaled_features")
        .setLabelCol(config.label)
        .setOutputCol("selected_features")
        .setNumTopFeatures(20)

      // Modèle de classification
      val classifier = config.modelType match {
        case ModelType.BINARY_CLASSIFICATION =>
          new RandomForestClassifier()
            .setLabelCol(config.label)
            .setFeaturesCol("selected_features")
            .setNumTrees(100)
            .setMaxDepth(10)
            .setImpurity("gini")

        case ModelType.MULTICLASS_CLASSIFICATION =>
          new LogisticRegression()
            .setLabelCol(config.label)
            .setFeaturesCol("selected_features")
            .setMaxIter(100)
            .setRegParam(0.1)

        case _ =>
          throw new IllegalArgumentException("Unsupported model type for fraud detection")
      }

      // Construction du pipeline
      val stages = stringIndexers ++ oneHotEncoders ++
                   List(assembler, scaler, featureSelector, classifier)

      new Pipeline().setStages(stages.toArray)
    }

    // Étape 3 : Entraînement avec optimisation des hyperparamètres
    def trainModel(trainingData: DataFrame): PipelineModel = {
      val pipeline = buildPipeline()

      // Grille d'hyperparamètres
      val paramGrid = config.hyperparameters.getOrElse("default", new ParamGridBuilder()
        .addGrid(pipeline.getStages().last.asInstanceOf[RandomForestClassifier].numTrees, Array(50, 100, 150))
        .addGrid(pipeline.getStages().last.asInstanceOf[RandomForestClassifier].maxDepth, Array(5, 10, 15))
        .build())

      // Validation croisée
      val cv = new CrossValidator()
        .setEstimator(pipeline)
        .setEvaluator(new BinaryClassificationEvaluator().setLabelCol(config.label))
        .setEstimatorParamMaps(paramGrid)
        .setNumFolds(config.crossValidationFolds)
        .setParallelism(4)

      // Entraînement
      cv.fit(trainingData)
    }

    // Étape 4 : Évaluation du modèle
    def evaluateModel(model: PipelineModel, testData: DataFrame): ModelEvaluation = {
      val predictions = model.transform(testData)

      // Métriques de classification
      val evaluator = new BinaryClassificationEvaluator()
        .setLabelCol(config.label)
        .setRawPredictionCol("rawPrediction")

      val auc = evaluator.evaluate(predictions)

      // Matrice de confusion
      val confusionMatrix = predictions
        .groupBy(config.label, "prediction")
        .count()
        .collect()
        .map(row => (row.getDouble(0), row.getDouble(1), row.getLong(2)))
        .toMap

      // Métriques détaillées
      val metrics = new MulticlassMetrics(
        predictions.select("prediction", config.label)
          .rdd.map(row => (row.getDouble(0), row.getDouble(1)))
      )

      ModelEvaluation(
        auc = auc,
        accuracy = metrics.accuracy,
        precision = metrics.weightedPrecision,
        recall = metrics.weightedRecall,
        f1Score = metrics.weightedFMeasure,
        confusionMatrix = confusionMatrix,
        featureImportance = extractFeatureImportance(model)
      )
    }

    // Étape 5 : Déploiement et scoring temps réel
    def deployModel(model: PipelineModel, modelPath: String): Unit = {
      // Sauvegarde du modèle
      model.write.overwrite().save(modelPath)

      // Création d'un scorer temps réel
      val scorer = new RealTimeFraudScorer(model)

      // Enregistrement auprès du service de scoring
      FraudScoringService.registerModel("fraud_detection_v1", scorer)
    }

    // Méthodes utilitaires
    private def isCategorical(feature: String): Boolean = {
      // Liste des features catégorielles
      Set("merchant_category", "transaction_type", "country", "device_type").contains(feature)
    }

    private def standardizeAmount = udf { amount: Double =>
      // Standardisation du montant (simplifié)
      (amount - 100) / 50 // Moyenne 100, écart-type 50
    }

    private def calculateVelocity = udf { (userId: String, timestamp: java.sql.Timestamp) =>
      // Calcul de la vélocité des transactions (simplifié)
      // En production, utiliser une vraie fenêtre temporelle
      5.0 // 5 transactions par heure
    }

    private def extractFeatureImportance(model: PipelineModel): Map[String, Double] = {
      val rfModel = model.stages.last.asInstanceOf[RandomForestClassificationModel]
      val featureImportances = rfModel.featureImportances

      // Mapping avec les noms de features (simplifié)
      Map(
        "amount" -> featureImportances(0),
        "merchant_category" -> featureImportances(1),
        "hour_of_day" -> featureImportances(2)
      )
    }
  }

  // Pipeline de scoring de crédit
  class CreditScoringPipeline(spark: SparkSession) {

    def buildCreditScoringModel(clientData: DataFrame): PipelineModel = {
      // Features pour le scoring de crédit
      val features = Array(
        "age", "income", "debt_ratio", "employment_years",
        "credit_history_length", "previous_defaults", "payment_history"
      )

      // Pipeline de preprocessing
      val indexer = new StringIndexer()
        .setInputCol("employment_status")
        .setOutputCol("employment_indexed")

      val encoder = new OneHotEncoder()
        .setInputCol("employment_indexed")
        .setOutputCol("employment_encoded")

      val assembler = new VectorAssembler()
        .setInputCols(features ++ Array("employment_encoded"))
        .setOutputCol("features")

      val scaler = new StandardScaler()
        .setInputCol("features")
        .setOutputCol("scaled_features")

      // Modèle de régression pour le score de crédit
      val lr = new LinearRegression()
        .setLabelCol("credit_score")
        .setFeaturesCol("scaled_features")
        .setMaxIter(100)
        .setRegParam(0.1)
        .setElasticNetParam(0.8)

      // Pipeline complet
      val pipeline = new Pipeline()
        .setStages(Array(indexer, encoder, assembler, scaler, lr))

      pipeline.fit(clientData)
    }

    // Calcul du score de crédit avec interprétabilité
    def explainCreditScore(model: PipelineModel, clientData: DataFrame): DataFrame = {
      val predictions = model.transform(clientData)

      // Calcul des contributions de chaque feature
      predictions.withColumn("feature_contributions",
        explainPredictions($"features", $"prediction"))
    }

    private val explainPredictions = udf { (features: org.apache.spark.ml.linalg.Vector, prediction: Double) =>
      // Calcul des contributions individuelles (simplifié)
      s"Base score: 300, Income contribution: +50, Age contribution: +20"
    }
  }

  // Pipeline de clustering pour la segmentation client
  class CustomerSegmentationPipeline(spark: SparkSession) {

    def buildSegmentationModel(customerData: DataFrame): PipelineModel = {
      // Features pour la segmentation
      val features = Array(
        "age", "income", "transaction_volume", "account_balance",
        "login_frequency", "product_usage_score"
      )

      // Preprocessing
      val assembler = new VectorAssembler()
        .setInputCols(features)
        .setOutputCol("features")

      val scaler = new StandardScaler()
        .setInputCol("features")
        .setOutputCol("scaled_features")

      // K-Means pour la segmentation
      val kmeans = new KMeans()
        .setK(5) // 5 segments de clients
        .setFeaturesCol("scaled_features")
        .setPredictionCol("segment")
        .setMaxIter(100)
        .setSeed(42)

      val pipeline = new Pipeline()
        .setStages(Array(assembler, scaler, kmeans))

      pipeline.fit(customerData)
    }

    // Analyse des segments
    def analyzeSegments(segmentedData: DataFrame): Map[Int, SegmentProfile] = {
      segmentedData.groupBy("segment").agg(
        count("*").as("count"),
        avg("age").as("avg_age"),
        avg("income").as("avg_income"),
        avg("transaction_volume").as("avg_transaction_volume"),
        avg("account_balance").as("avg_balance")
      ).collect().map { row =>
        val segmentId = row.getInt(0)
        val profile = SegmentProfile(
          size = row.getLong(1),
          avgAge = row.getDouble(2),
          avgIncome = row.getDouble(3),
          avgTransactionVolume = row.getDouble(4),
          avgBalance = row.getDouble(5)
        )
        segmentId -> profile
      }.toMap
    }
  }

  // Structures de données
  case class ModelEvaluation(
    auc: Double,
    accuracy: Double,
    precision: Double,
    recall: Double,
    f1Score: Double,
    confusionMatrix: Map[(Double, Double), Long],
    featureImportance: Map[String, Double]
  )

  case class SegmentProfile(
    size: Long,
    avgAge: Double,
    avgIncome: Double,
    avgTransactionVolume: Double,
    avgBalance: Double
  )
}
```

#### Scoring temps réel avec MLeap

```scala
// Scoring temps réel avec MLeap pour le déploiement de modèles ML
object RealTimeScoring {

  import ml.combust.mleap.runtime.frame.{DefaultLeapFrame, Row}
  import ml.combust.mleap.core.types._
  import ml.combust.mleap.runtime.MleapSupport._

  // Scorer de fraude temps réel
  class RealTimeFraudScorer(model: PipelineModel) {

    // Conversion du modèle Spark ML vers MLeap
    private val mleapModel = model.toMleap

    def scoreTransaction(transaction: TransactionData): FraudScore = {
      // Conversion des données en LeapFrame
      val leapFrame = transactionToLeapFrame(transaction)

      // Scoring avec MLeap
      val resultFrame = mleapModel.transform(leapFrame).get

      // Extraction du score
      val prediction = resultFrame.dataset.head
        .getDouble(resultFrame.schema.indexOf("prediction").get)

      val probability = resultFrame.dataset.head
        .getDouble(resultFrame.schema.indexOf("probability").get)

      FraudScore(
        transactionId = transaction.id,
        fraudProbability = probability,
        isFraudulent = prediction > 0.5,
        score = (probability * 1000).toInt,
        timestamp = Instant.now()
      )
    }

    def scoreBatch(transactions: Seq[TransactionData]): Seq[FraudScore] = {
      transactions.par.map(scoreTransaction).seq
    }

    private def transactionToLeapFrame(tx: TransactionData): DefaultLeapFrame = {
      val schema = StructType(Seq(
        StructField("amount", ScalarType.Double),
        StructField("merchant_category", ScalarType.String),
        StructField("hour_of_day", ScalarType.Int),
        StructField("amount_log", ScalarType.Double),
        StructField("amount_zscore", ScalarType.Double)
      )).get

      val row = Row(
        tx.amount,
        tx.merchantCategory,
        tx.hourOfDay,
        math.log(tx.amount + 1),
        (tx.amount - 100) / 50 // Standardisation simplifiée
      )

      DefaultLeapFrame(schema, Seq(row))
    }
  }

  // Service de scoring haute performance
  class HighPerformanceScoringService {

    private val scorer = new RealTimeFraudScorer(loadModelFromStorage())
    private val scoringStats = new AtomicReference(ScoringStats.empty)

    // Scoring avec cache et métriques
    def scoreWithMetrics(transaction: TransactionData): FraudScore = {
      val startTime = System.nanoTime()

      try {
        // Vérification du cache
        val cacheKey = CacheKey(transaction.id, transaction.amount, transaction.merchantCategory)
        cache.get(cacheKey) match {
          case Some(cachedScore) if isCacheValid(cachedScore) =>
            updateStats(cacheHit = true, duration = System.nanoTime() - startTime)
            return cachedScore

          case _ =>
            // Scoring réel
            val score = scorer.scoreTransaction(transaction)

            // Mise en cache
            cache.put(cacheKey, score)

            updateStats(cacheHit = false, duration = System.nanoTime() - startTime)
            score
        }
      } catch {
        case ex: Exception =>
          // Scoring par défaut en cas d'erreur
          logger.error("Error during fraud scoring", ex)
          updateStats(error = true, duration = System.nanoTime() - startTime)
          FraudScore.default(transaction.id)
      }
    }

    // Scoring asynchrone avec Akka Streams
    def scoreStream: Flow[TransactionData, FraudScore, NotUsed] = {
      Flow[TransactionData]
        .mapAsync(4)(tx => Future { scoreWithMetrics(tx) })
        .withAttributes(ActorAttributes.supervisionStrategy { ex =>
          logger.error("Error in scoring stream", ex)
          Supervision.Resume
        })
    }

    // Métriques de performance
    def getScoringStats(): ScoringStats = scoringStats.get()

    private def updateStats(cacheHit: Boolean = false, error: Boolean = false, duration: Long): Unit = {
      val current = scoringStats.get()
      val updated = current.copy(
        totalRequests = current.totalRequests + 1,
        cacheHits = if (cacheHit) current.cacheHits + 1 else current.cacheHits,
        errors = if (error) current.errors + 1 else current.errors,
        totalLatencyNanos = current.totalLatencyNanos + duration,
        lastRequestTime = Instant.now()
      )
      scoringStats.set(updated)
    }

    private def loadModelFromStorage(): PipelineModel = {
      // Chargement du modèle depuis le stockage distribué
      PipelineModel.load("/models/fraud-detection/latest")
    }

    private def isCacheValid(score: FraudScore): Boolean = {
      // Cache valide pendant 5 minutes
      Duration.between(score.timestamp, Instant.now()).toMinutes < 5
    }
  }

  // Cache haute performance
  object Cache {
    private val caffeine = Caffeine.newBuilder()
      .maximumSize(100000)
      .expireAfterWrite(10, TimeUnit.MINUTES)
      .recordStats()
      .build[CacheKey, FraudScore]()

    def get(key: CacheKey): Option[FraudScore] = Option(caffeine.getIfPresent(key))
    def put(key: CacheKey, score: FraudScore): Unit = caffeine.put(key, score)
    def stats(): CacheStats = CacheStats(
      size = caffeine.estimatedSize(),
      hitRate = caffeine.stats().hitRate(),
      missRate = caffeine.stats().missRate()
    )
  }

  // Intégration avec les pipelines temps réel
  class StreamingMLIntegration(
    scoringService: HighPerformanceScoringService,
    kafkaConsumer: KafkaConsumer[String, String],
    kafkaProducer: KafkaProducer[String, String]
  ) extends Actor with ActorLogging {

    import context.dispatcher

    def receive: Receive = {
      case StartMLProcessing =>
        startMLProcessingPipeline()

      case StopMLProcessing =>
        stopMLProcessingPipeline()
    }

    private def startMLProcessingPipeline(): Unit = {
      // Source Kafka des transactions
      val transactionSource = Source.unfoldAsync(kafkaConsumer) { consumer =>
        Future {
          val records = consumer.poll(Duration.ofMillis(100))
          if (records.isEmpty) None
          else Some((consumer, records.asScala.map(_.value()).toList))
        }
      }.mapConcat(identity)
       .map(deserializeTransaction)

      // Flow de scoring ML
      val scoringFlow = Flow[TransactionData]
        .mapAsync(8)(tx => Future { scoringService.scoreWithMetrics(tx) })
        .withAttributes(ActorAttributes.supervisionStrategy { ex =>
          log.error("ML scoring error", ex)
          Supervision.Resume
        })

      // Sink vers Kafka avec les résultats
      val resultSink = Sink.foreach[FraudScore] { score =>
        val message = new ProducerRecord[String, String](
          "fraud-scores",
          score.transactionId,
          score.asJson.noSpaces
        )
        kafkaProducer.send(message)
      }

      // Construction du pipeline
      val mlPipeline = transactionSource
        .via(scoringFlow)
        .to(resultSink)
        .run()

      // Monitoring du pipeline
      mlPipeline.onComplete {
        case Success(_) => log.info("ML processing pipeline completed successfully")
        case Failure(ex) => log.error("ML processing pipeline failed", ex)
      }
    }

    private def stopMLProcessingPipeline(): Unit = {
      // Arrêt propre du pipeline
      log.info("Stopping ML processing pipeline")
    }

    private def deserializeTransaction(json: String): TransactionData = {
      // Désérialisation depuis JSON
      decode[TransactionData](json).right.get
    }
  }

  // Structures de données
  case class TransactionData(
    id: String,
    amount: Double,
    merchantCategory: String,
    hourOfDay: Int,
    userId: String,
    timestamp: Instant
  )

  case class FraudScore(
    transactionId: String,
    fraudProbability: Double,
    isFraudulent: Boolean,
    score: Int,
    timestamp: Instant
  )

  object FraudScore {
    def default(transactionId: String): FraudScore = FraudScore(
      transactionId = transactionId,
      fraudProbability = 0.0,
      isFraudulent = false,
      score = 0,
      timestamp = Instant.now()
    )
  }

  case class CacheKey(transactionId: String, amount: Double, merchantCategory: String)

  case class ScoringStats(
    totalRequests: Long = 0,
    cacheHits: Long = 0,
    errors: Long = 0,
    totalLatencyNanos: Long = 0,
    lastRequestTime: Instant = Instant.now()
  ) {
    def averageLatencyMs: Double = if (totalRequests > 0) {
      (totalLatencyNanos.toDouble / totalRequests) / 1_000_000
    } else 0.0

    def cacheHitRate: Double = if (totalRequests > 0) {
      cacheHits.toDouble / totalRequests
    } else 0.0

    def errorRate: Double = if (totalRequests > 0) {
      errors.toDouble / totalRequests
    } else 0.0
  }

  object ScoringStats {
    val empty: ScoringStats = ScoringStats()
  }

  case class CacheStats(
    size: Long,
    hitRate: Double,
    missRate: Double
  )

  // Messages d'acteur
  case object StartMLProcessing
  case object StopMLProcessing
}
```

#### MLOps et gestion du cycle de vie des modèles

```scala
// MLOps pour la gestion du cycle de vie des modèles ML
object MLOpsLifecycle {

  // Gestionnaire de modèles en production
  class ModelManager(
    modelRegistry: ModelRegistry,
    monitoringService: ModelMonitoringService,
    deploymentService: ModelDeploymentService
  ) {

    // Déploiement d'un nouveau modèle
    def deployModel(
      modelPackage: ModelPackage,
      deploymentConfig: DeploymentConfig
    ): Future[DeploymentResult] = {

      for {
        // Validation du modèle
        validationResult <- validateModel(modelPackage)

        // Enregistrement dans le registry
        registeredModel <- modelRegistry.register(modelPackage)

        // Déploiement
        deployment <- deploymentService.deploy(
          registeredModel,
          deploymentConfig
        )

        // Configuration du monitoring
        _ <- monitoringService.setupMonitoring(
          deployment.modelId,
          deployment.endpoint
        )

        // Activation du modèle (blue-green deployment)
        activation <- activateModel(deployment)

      } yield activation
    }

    // Validation d'un modèle avant déploiement
    private def validateModel(modelPackage: ModelPackage): Future[ValidationResult] = {
      Future {
        // Tests fonctionnels
        val functionalTests = runFunctionalTests(modelPackage)

        // Tests de performance
        val performanceTests = runPerformanceTests(modelPackage)

        // Tests de biais et équité
        val biasTests = runBiasTests(modelPackage)

        // Tests de robustesse
        val robustnessTests = runRobustnessTests(modelPackage)

        ValidationResult(
          passed = functionalTests && performanceTests && biasTests && robustnessTests,
          functionalTests = functionalTests,
          performanceTests = performanceTests,
          biasTests = biasTests,
          robustnessTests = robustnessTests
        )
      }
    }

    // Activation progressive du modèle (canary deployment)
    def canaryDeploy(
      newModel: ModelId,
      trafficPercentage: Double,
      duration: Duration
    ): Future[CanaryResult] = {

      for {
        // Démarrage du déploiement canary
        canaryId <- deploymentService.startCanary(newModel, trafficPercentage)

        // Monitoring pendant la période de test
        monitoringResults <- monitoringService.monitorCanary(
          canaryId,
          duration
        )

        // Évaluation des résultats
        evaluation <- evaluateCanaryResults(monitoringResults)

        // Décision d'activation complète ou rollback
        finalResult <- if (evaluation.shouldPromote) {
          deploymentService.promoteCanary(canaryId)
        } else {
          deploymentService.rollbackCanary(canaryId)
        }

      } yield finalResult
    }

    // Re-entraînement automatique du modèle
    def scheduleRetraining(
      modelId: ModelId,
      trigger: RetrainingTrigger,
      schedule: Schedule
    ): Unit = {

      val retrainingJob = new RetrainingJob(modelId, trigger)

      scheduler.schedule(schedule, retrainingJob)
    }

    // A/B Testing de modèles
    def startABTest(
      modelA: ModelId,
      modelB: ModelId,
      trafficSplit: Double,
      duration: Duration,
      metric: String
    ): Future[ABTestResult] = {

      for {
        // Configuration du test A/B
        testId <- deploymentService.startABTest(modelA, modelB, trafficSplit)

        // Exécution du test
        testResults <- monitoringService.monitorABTest(testId, duration)

        // Analyse statistique
        analysis <- statisticalAnalyzer.analyzeABTest(testResults, metric)

      } yield ABTestResult(
        testId = testId,
        winner = analysis.winner,
        confidence = analysis.confidence,
        improvement = analysis.improvement,
        recommendations = analysis.recommendations
      )
    }

    // Rollback d'urgence
    def emergencyRollback(modelId: ModelId, reason: String): Future[RollbackResult] = {
      for {
        // Arrêt du modèle défaillant
        _ <- deploymentService.stopModel(modelId)

        // Restauration du modèle précédent
        previousModel <- modelRegistry.getPreviousVersion(modelId)
        rollback <- deploymentService.deploy(previousModel, DeploymentConfig.emergency)

        // Notification des équipes
        _ <- notificationService.sendAlert(
          s"Emergency rollback for model $modelId: $reason"
        )

      } yield RollbackResult(success = true, rolledBackTo = previousModel.version)
    }

    // Métriques de performance des modèles
    def getModelMetrics(modelId: ModelId, timeRange: TimeRange): Future[ModelMetrics] = {
      monitoringService.getModelMetrics(modelId, timeRange)
    }

    // Optimisation automatique des modèles
    def optimizeModel(modelId: ModelId): Future[OptimizationResult] = {
      for {
        currentMetrics <- getModelMetrics(modelId, TimeRange.lastWeek)

        // Analyse des points d'amélioration
        optimizationOpportunities <- analyzer.findOptimizationOpportunities(currentMetrics)

        // Application des optimisations
        optimizedModel <- optimizer.applyOptimizations(modelId, optimizationOpportunities)

        // Validation des améliorations
        validation <- validator.validateOptimization(optimizedModel, currentMetrics)

      } yield validation
    }
  }

  // Service de monitoring des modèles
  class ModelMonitoringService {

    // Métriques de performance
    def getModelMetrics(modelId: ModelId, timeRange: TimeRange): Future[ModelMetrics] = {
      val query = s"""
        SELECT
          AVG(latency) as avg_latency,
          PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY latency) as p95_latency,
          AVG(accuracy) as avg_accuracy,
          COUNT(*) FILTER (WHERE prediction_error) as error_count,
          COUNT(*) as total_predictions
        FROM model_predictions
        WHERE model_id = '$modelId'
        AND timestamp BETWEEN '${timeRange.start}' AND '${timeRange.end}'
      """

      database.run(sql(query)).map { result =>
        ModelMetrics(
          avgLatency = result.getDouble("avg_latency"),
          p95Latency = result.getDouble("p95_latency"),
          avgAccuracy = result.getDouble("avg_accuracy"),
          errorRate = result.getLong("error_count").toDouble / result.getLong("total_predictions"),
          throughput = result.getLong("total_predictions").toDouble / timeRange.duration.toHours
        )
      }
    }

    // Détection de dérive des données
    def detectDataDrift(modelId: ModelId): Future[DriftDetection] = {
      for {
        trainingData <- getTrainingData(modelId)
        productionData <- getRecentProductionData(modelId)

        // Calcul des statistiques de distribution
        trainingStats <- calculateDataStatistics(trainingData)
        productionStats <- calculateDataStatistics(productionData)

        // Test de Kolmogorov-Smirnov pour la dérive
        driftDetected <- kolmogorovSmirnovTest(trainingStats, productionStats)

      } yield DriftDetection(
        modelId = modelId,
        driftDetected = driftDetected.pValue < 0.05,
        driftMagnitude = driftDetected.statistic,
        affectedFeatures = identifyAffectedFeatures(trainingStats, productionStats),
        timestamp = Instant.now()
      )
    }

    // Alertes de performance
    def setupPerformanceAlerts(modelId: ModelId, thresholds: AlertThresholds): Unit = {
      // Alerte sur la latence
      alertManager.createAlert(
        name = s"high_latency_$modelId",
        query = s"rate(model_latency_seconds{model=\"$modelId\"}[5m]) > ${thresholds.maxLatency}",
        severity = AlertSeverity.Warning
      )

      // Alerte sur l'accuracy
      alertManager.createAlert(
        name = s"low_accuracy_$modelId",
        query = s"model_accuracy{model=\"$modelId\"} < ${thresholds.minAccuracy}",
        severity = AlertSeverity.Critical
      )

      // Alerte sur le taux d'erreur
      alertManager.createAlert(
        name = s"high_error_rate_$modelId",
        query = s"rate(model_errors_total{model=\"$modelId\"}[5m]) > ${thresholds.maxErrorRate}",
        severity = AlertSeverity.Major
      )
    }

    private def kolmogorovSmirnovTest(
      training: DataStatistics,
      production: DataStatistics
    ): Future[KSTestResult] = {
      // Test statistique de Kolmogorov-Smirnov
      Future {
        // Implémentation du test KS (simplifié)
        val maxDifference = training.distributions.zip(production.distributions)
          .map { case (train, prod) => math.abs(train - prod) }
          .max

        KSTestResult(
          statistic = maxDifference,
          pValue = math.exp(-2 * maxDifference * maxDifference * training.sampleSize)
        )
      }
    }
  }

  // Structures de données
  case class ModelPackage(
    model: Any, // Modèle sérialisé
    metadata: ModelMetadata,
    trainingData: DataSummary,
    validationMetrics: ValidationMetrics
  )

  case class ModelMetadata(
    id: ModelId,
    name: String,
    version: String,
    algorithm: String,
    createdAt: Instant,
    author: String,
    description: String
  )

  case class DeploymentConfig(
    environment: String,
    resources: ResourceRequirements,
    scaling: ScalingConfig,
    canary: Option[CanaryConfig]
  )

  object DeploymentConfig {
    val emergency: DeploymentConfig = DeploymentConfig(
      environment = "production",
      resources = ResourceRequirements.high,
      scaling = ScalingConfig.fixed(1),
      canary = None
    )
  }

  case class ResourceRequirements(
    cpu: String,
    memory: String,
    gpu: Option[String]
  )

  object ResourceRequirements {
    val low = ResourceRequirements("500m", "512Mi", None)
    val medium = ResourceRequirements("1000m", "1Gi", None)
    val high = ResourceRequirements("2000m", "4Gi", Some("nvidia-tesla-k80"))
  }

  case class ScalingConfig(
    minReplicas: Int,
    maxReplicas: Int,
    targetCPUUtilization: Int
  )

  object ScalingConfig {
    def fixed(replicas: Int): ScalingConfig =
      ScalingConfig(replicas, replicas, 80)
  }

  case class CanaryConfig(
    initialTraffic: Double,
    stepSize: Double,
    stepDuration: Duration
  )

  case class ValidationResult(
    passed: Boolean,
    functionalTests: Boolean,
    performanceTests: Boolean,
    biasTests: Boolean,
    robustnessTests: Boolean
  )

  case class DeploymentResult(
    modelId: ModelId,
    endpoint: String,
    version: String
  )

  case class ModelMetrics(
    avgLatency: Double,
    p95Latency: Double,
    avgAccuracy: Double,
    errorRate: Double,
    throughput: Double
  )

  case class TimeRange(start: Instant, end: Instant) {
    def duration: Duration = Duration.between(start, end)
  }

  object TimeRange {
    val lastHour: TimeRange = TimeRange(Instant.now().minus(1, HOURS), Instant.now())
    val lastDay: TimeRange = TimeRange(Instant.now().minus(1, DAYS), Instant.now())
    val lastWeek: TimeRange = TimeRange(Instant.now().minus(7, DAYS), Instant.now())
  }

  case class AlertThresholds(
    maxLatency: Double = 100.0, // ms
    minAccuracy: Double = 0.95,
    maxErrorRate: Double = 0.05
  )

  case class DriftDetection(
    modelId: ModelId,
    driftDetected: Boolean,
    driftMagnitude: Double,
    affectedFeatures: List[String],
    timestamp: Instant
  )

  case class DataStatistics(
    distributions: List[Double],
    sampleSize: Int
  )

  case class KSTestResult(statistic: Double, pValue: Double)

  case class ModelId(value: String)

  enum RetrainingTrigger {
    case SCHEDULED, PERFORMANCE_DEGRADATION, DATA_DRIFT, ACCURACY_DROP
  }

  case class Schedule(cronExpression: String)

  case class ABTestResult(
    testId: String,
    winner: Option[ModelId],
    confidence: Double,
    improvement: Double,
    recommendations: List[String]
  )

  case class CanaryResult(
    canaryId: String,
    promoted: Boolean,
    metrics: ModelMetrics
  )

  case class RollbackResult(
    success: Boolean,
    rolledBackTo: String
  )

  case class OptimizationResult(
    modelId: ModelId,
    improvements: List[String],
    performanceGain: Double
  )
}
```

Cette architecture de Machine Learning transforme les institutions financières en organisations data-driven, capables d'anticiper les risques, d'optimiser les décisions et de détecter les opportunités cachées dans les océans de données financières. Le chapitre suivant conclura le livre avec les études de cas et les perspectives d'avenir.
