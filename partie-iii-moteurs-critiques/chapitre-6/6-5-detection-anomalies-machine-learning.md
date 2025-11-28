# 6.5. Détection d'anomalies et Machine Learning

## L'intelligence artificielle au service de la détection de risques

Dans les systèmes bancaires modernes, la détection d'anomalies par Machine Learning est devenue essentielle pour identifier des patterns suspects, des fraudes potentielles, ou des comportements de marché anormaux qui échapperaient aux règles traditionnelles. Scala, avec son écosystème riche (Spark MLlib, Breeze, Smile), offre des outils puissants pour implémenter ces systèmes de détection.

### Détection d'anomalies : concepts fondamentaux

La détection d'anomalies consiste à identifier des observations qui s'écartent significativement du comportement normal. Dans le contexte bancaire, cela peut inclure :

- Transactions frauduleuses
- Comportements de trading suspects
- Mouvements de marché anormaux
- Patterns de risque inhabituels

```scala
package com.bank.ml.anomaly

import org.apache.spark.ml.feature.{VectorAssembler, StandardScaler}
import org.apache.spark.ml.clustering.KMeans
import org.apache.spark.ml.{Pipeline, PipelineModel}
import org.apache.spark.sql.{DataFrame, SparkSession}
import org.apache.spark.sql.functions._

// Modèle de détection d'anomalies basé sur le clustering
class AnomalyDetectionModel(
  spark: SparkSession,
  features: List[String]
) {

  private var pipelineModel: Option[PipelineModel] = None

  // Entraînement du modèle
  def train(trainingData: DataFrame): Unit = {
    // Assemblage des features
    val assembler = new VectorAssembler()
      .setInputCols(features.toArray)
      .setOutputCol("features")

    // Normalisation
    val scaler = new StandardScaler()
      .setInputCol("features")
      .setOutputCol("scaledFeatures")
      .setWithMean(true)
      .setWithStd(true)

    // Clustering K-Means
    val kmeans = new KMeans()
      .setK(5) // 5 clusters
      .setFeaturesCol("scaledFeatures")
      .setPredictionCol("cluster")
      .setMaxIter(20)

    // Pipeline
    val pipeline = new Pipeline()
      .setStages(Array(assembler, scaler, kmeans))

    pipelineModel = Some(pipeline.fit(trainingData))
  }

  // Détection d'anomalies
  def detectAnomalies(data: DataFrame, threshold: Double = 2.0): DataFrame = {
    val model = pipelineModel.getOrElse(
      throw new IllegalStateException("Model not trained")
    )

    val predictions = model.transform(data)

    // Calcul de la distance au centre du cluster
    val withDistances = predictions.withColumn(
      "distance",
      udf { (features: org.apache.spark.ml.linalg.Vector, cluster: Int) =>
        val clusterCenters = model.stages(2).asInstanceOf[KMeans].getClusterCenters
        val center = clusterCenters(cluster)
        math.sqrt(
          features.toArray.zip(center.toArray)
            .map { case (a, b) => math.pow(a - b, 2) }
            .sum
        )
      }.apply(col("scaledFeatures"), col("cluster"))
    )

    // Calcul de la distance moyenne par cluster
    val clusterStats = withDistances
      .groupBy("cluster")
      .agg(
        avg("distance").alias("avgDistance"),
        stddev("distance").alias("stdDistance")
      )

    // Identification des anomalies (distance > moyenne + threshold * écart-type)
    val withAnomalyFlag = withDistances
      .join(clusterStats, "cluster")
      .withColumn(
        "isAnomaly",
        col("distance") > (col("avgDistance") + threshold * col("stdDistance"))
      )

    withAnomalyFlag
  }
}
```

### Détection de fraude transactionnelle

La détection de fraude nécessite des modèles capables d'apprendre les patterns normaux et d'identifier les écarts :

```scala
package com.bank.ml.fraud

import org.apache.spark.ml.classification.{RandomForestClassifier, GBTClassifier}
import org.apache.spark.ml.evaluation.BinaryClassificationEvaluator
import org.apache.spark.ml.feature.{StringIndexer, OneHotEncoder, VectorAssembler}
import org.apache.spark.ml.{Pipeline, PipelineModel}
import org.apache.spark.sql.{DataFrame, SparkSession}

// Modèle de détection de fraude
class FraudDetectionModel(
  spark: SparkSession
) {

  private var model: Option[PipelineModel] = None

  // Features pour la détection de fraude
  case class TransactionFeatures(
    amount: Double,
    hourOfDay: Int,
    dayOfWeek: Int,
    merchantCategory: String,
    transactionType: String,
    isWeekend: Boolean,
    distanceFromHome: Double,
    timeSinceLastTransaction: Double,
    transactionCountLast24h: Int,
    averageAmountLast7d: Double
  )

  def train(labeledData: DataFrame): Unit = {
    // Indexation des catégories
    val merchantIndexer = new StringIndexer()
      .setInputCol("merchantCategory")
      .setOutputCol("merchantCategoryIndex")

    val typeIndexer = new StringIndexer()
      .setInputCol("transactionType")
      .setOutputCol("transactionTypeIndex")

    // Encodage one-hot
    val merchantEncoder = new OneHotEncoder()
      .setInputCol("merchantCategoryIndex")
      .setOutputCol("merchantCategoryVec")

    val typeEncoder = new OneHotEncoder()
      .setInputCol("transactionTypeIndex")
      .setOutputCol("transactionTypeVec")

    // Assemblage des features
    val assembler = new VectorAssembler()
      .setInputCols(Array(
        "amount",
        "hourOfDay",
        "dayOfWeek",
        "isWeekend",
        "distanceFromHome",
        "timeSinceLastTransaction",
        "transactionCountLast24h",
        "averageAmountLast7d",
        "merchantCategoryVec",
        "transactionTypeVec"
      ))
      .setOutputCol("features")

    // Modèle Random Forest
    val rf = new RandomForestClassifier()
      .setLabelCol("isFraud")
      .setFeaturesCol("features")
      .setNumTrees(100)
      .setMaxDepth(10)
      .setImpurity("gini")

    // Pipeline
    val pipeline = new Pipeline()
      .setStages(Array(
        merchantIndexer,
        typeIndexer,
        merchantEncoder,
        typeEncoder,
        assembler,
        rf
      ))

    model = Some(pipeline.fit(labeledData))
  }

  def predict(transactions: DataFrame): DataFrame = {
    model.getOrElse(
      throw new IllegalStateException("Model not trained")
    ).transform(transactions)
  }

  def evaluate(testData: DataFrame): Double = {
    val predictions = predict(testData)
    val evaluator = new BinaryClassificationEvaluator()
      .setLabelCol("isFraud")
      .setRawPredictionCol("rawPrediction")
      .setMetricName("areaUnderROC")

    evaluator.evaluate(predictions)
  }
}
```

### Détection d'anomalies de marché avec Isolation Forest

L'Isolation Forest est particulièrement efficace pour détecter les anomalies dans les données de marché :

```scala
package com.bank.ml.market

import org.apache.spark.ml.feature.VectorAssembler
import org.apache.spark.ml.{Pipeline, PipelineModel}
import org.apache.spark.sql.{DataFrame, SparkSession}
import org.apache.spark.sql.functions._

// Isolation Forest pour détection d'anomalies de marché
class MarketAnomalyDetection(
  spark: SparkSession
) {

  // Features de marché
  case class MarketFeatures(
    price: Double,
    volume: Double,
    volatility: Double,
    spread: Double,
    bidAskRatio: Double,
    orderFlowImbalance: Double,
    priceChange: Double,
    volumeChange: Double
  )

  def detectAnomalies(marketData: DataFrame): DataFrame = {
    // Assemblage des features
    val assembler = new VectorAssembler()
      .setInputCols(Array(
        "price",
        "volume",
        "volatility",
        "spread",
        "bidAskRatio",
        "orderFlowImbalance",
        "priceChange",
        "volumeChange"
      ))
      .setOutputCol("features")

    // Normalisation
    val scaler = new StandardScaler()
      .setInputCol("features")
      .setOutputCol("scaledFeatures")
      .setWithMean(true)
      .setWithStd(true)

    // Isolation Forest (implémentation simplifiée)
    // Note: Spark MLlib n'a pas Isolation Forest natif, 
    // on utilise une approche basée sur la distance
    val withFeatures = assembler.transform(marketData)
    val scaled = scaler.fit(withFeatures).transform(withFeatures)

    // Calcul de la distance à la médiane (approximation d'Isolation Forest)
    val medianFeatures = scaled
      .select("scaledFeatures")
      .stat.approxQuantile("scaledFeatures", Array(0.5), 0.25)
      .head

    val withAnomalyScore = scaled.withColumn(
      "anomalyScore",
      udf { (features: org.apache.spark.ml.linalg.Vector) =>
        val median = medianFeatures.asInstanceOf[org.apache.spark.ml.linalg.Vector]
        math.sqrt(
          features.toArray.zip(median.toArray)
            .map { case (a, b) => math.pow(a - b, 2) }
            .sum
        )
      }.apply(col("scaledFeatures"))
    )

    // Seuil d'anomalie (95ème percentile)
    val threshold = withAnomalyScore
      .stat.approxQuantile("anomalyScore", Array(0.95), 0.25)
      .head

    withAnomalyScore.withColumn(
      "isAnomaly",
      col("anomalyScore") > threshold
    )
  }
}
```

### Détection de patterns suspects avec LSTM

Pour les séquences temporelles (comme les séries de transactions), les réseaux de neurones récurrents peuvent détecter des patterns complexes :

```scala
package com.bank.ml.sequence

import org.apache.spark.ml.feature.{VectorAssembler, MinMaxScaler}
import org.apache.spark.sql.{DataFrame, SparkSession}
import org.apache.spark.sql.functions._

// Détection de patterns suspects dans les séquences
class SequenceAnomalyDetection(
  spark: SparkSession
) {

  // Préparation des séquences pour LSTM
  def prepareSequences(transactions: DataFrame, sequenceLength: Int = 10): DataFrame = {
    val windowSpec = org.apache.spark.sql.expressions.Window
      .partitionBy("accountId")
      .orderBy("timestamp")
      .rowsBetween(-sequenceLength + 1, 0)

    val withSequence = transactions
      .withColumn(
        "amountSequence",
        collect_list("amount").over(windowSpec)
      )
      .withColumn(
        "timeSequence",
        collect_list("timestamp").over(windowSpec)
      )
      .filter(size(col("amountSequence")) === sequenceLength)

    withSequence
  }

  // Calcul de features statistiques sur les séquences
  def extractSequenceFeatures(sequences: DataFrame): DataFrame = {
    sequences
      .withColumn(
        "sequenceMean",
        udf { (seq: Seq[Double]) => seq.sum / seq.size }.apply(col("amountSequence"))
      )
      .withColumn(
        "sequenceStd",
        udf { (seq: Seq[Double]) =>
          val mean = seq.sum / seq.size
          math.sqrt(seq.map(x => math.pow(x - mean, 2)).sum / seq.size)
        }.apply(col("amountSequence"))
      )
      .withColumn(
        "sequenceTrend",
        udf { (seq: Seq[Double]) =>
          if (seq.size < 2) 0.0
          else {
            val first = seq.head
            val last = seq.last
            (last - first) / first
          }
        }.apply(col("amountSequence"))
      )
      .withColumn(
        "sequenceVolatility",
        udf { (seq: Seq[Double]) =>
          val returns = seq.sliding(2).map { case Seq(a, b) => (b - a) / a }.toSeq
          if (returns.nonEmpty) {
            val mean = returns.sum / returns.size
            math.sqrt(returns.map(r => math.pow(r - mean, 2)).sum / returns.size)
          } else 0.0
        }.apply(col("amountSequence"))
      )
  }

  // Détection d'anomalies basée sur les features de séquence
  def detectSequenceAnomalies(features: DataFrame): DataFrame = {
    // Z-score pour chaque feature
    val stats = features
      .agg(
        avg("sequenceMean").alias("mean_mean"),
        stddev("sequenceMean").alias("std_mean"),
        avg("sequenceStd").alias("mean_std"),
        stddev("sequenceStd").alias("std_std"),
        avg("sequenceTrend").alias("mean_trend"),
        stddev("sequenceTrend").alias("std_trend"),
        avg("sequenceVolatility").alias("mean_vol"),
        stddev("sequenceVolatility").alias("std_vol")
      )
      .head

    val mean_mean = stats.getAs[Double]("mean_mean")
    val std_mean = stats.getAs[Double]("std_mean")
    val mean_std = stats.getAs[Double]("mean_std")
    val std_std = stats.getAs[Double]("std_std")
    val mean_trend = stats.getAs[Double]("mean_trend")
    val std_trend = stats.getAs[Double]("std_trend")
    val mean_vol = stats.getAs[Double]("mean_vol")
    val std_vol = stats.getAs[Double]("std_vol")

    features
      .withColumn(
        "zscore_mean",
        abs((col("sequenceMean") - mean_mean) / std_mean)
      )
      .withColumn(
        "zscore_std",
        abs((col("sequenceStd") - mean_std) / std_std)
      )
      .withColumn(
        "zscore_trend",
        abs((col("sequenceTrend") - mean_trend) / std_trend)
      )
      .withColumn(
        "zscore_vol",
        abs((col("sequenceVolatility") - mean_vol) / std_vol)
      )
      .withColumn(
        "anomalyScore",
        (col("zscore_mean") + col("zscore_std") + col("zscore_trend") + col("zscore_vol")) / 4
      )
      .withColumn(
        "isAnomaly",
        col("anomalyScore") > 3.0 // Seuil à 3 écarts-types
      )
  }
}
```

### Système de détection en temps réel avec streaming

Pour la détection en temps réel, on utilise Spark Streaming :

```scala
package com.bank.ml.streaming

import org.apache.spark.sql.{DataFrame, SparkSession}
import org.apache.spark.sql.streaming.{StreamingQuery, Trigger}
import org.apache.spark.sql.functions._

// Détection d'anomalies en streaming
class StreamingAnomalyDetection(
  spark: SparkSession,
  fraudModel: FraudDetectionModel,
  anomalyModel: AnomalyDetectionModel
) {

  def processStream(inputStream: DataFrame): StreamingQuery = {
    // Traitement par micro-batch
    val processed = inputStream
      .withWatermark("timestamp", "1 minute")
      .groupBy(
        window(col("timestamp"), "1 minute", "30 seconds"),
        col("accountId")
      )
      .agg(
        count("*").alias("transactionCount"),
        sum("amount").alias("totalAmount"),
        avg("amount").alias("avgAmount"),
        stddev("amount").alias("stdAmount"),
        collect_list("merchantCategory").alias("merchants")
      )

    // Détection de fraude
    val withFraudScore = processed
      .withColumn(
        "fraudProbability",
        udf { (features: Map[String, Double]) =>
          // Utiliser le modèle de fraude
          fraudModel.predict(features)
        }.apply(
          struct(
            col("totalAmount").alias("amount"),
            hour(col("window.start")).alias("hourOfDay"),
            dayofweek(col("window.start")).alias("dayOfWeek"),
            // ... autres features
          )
        )
      )

    // Détection d'anomalies
    val withAnomalyFlag = anomalyModel.detectAnomalies(
      withFraudScore.select("features"),
      threshold = 2.5
    )

    // Alertes
    val alerts = withAnomalyFlag
      .filter(
        col("fraudProbability") > 0.7 || col("isAnomaly") === true
      )
      .select(
        col("accountId"),
        col("window"),
        col("fraudProbability"),
        col("isAnomaly"),
        current_timestamp().alias("detectedAt")
      )

    // Écriture des alertes
    alerts
      .writeStream
      .outputMode("append")
      .format("kafka")
      .option("kafka.bootstrap.servers", "localhost:9092")
      .option("topic", "fraud-alerts")
      .trigger(Trigger.ProcessingTime("10 seconds"))
      .start()
  }
}
```

### Évaluation et monitoring des modèles

```scala
package com.bank.ml.evaluation

import org.apache.spark.ml.evaluation.{BinaryClassificationEvaluator, MulticlassClassificationEvaluator}
import org.apache.spark.sql.DataFrame

// Évaluation des modèles de détection d'anomalies
class ModelEvaluator {

  def evaluateFraudModel(predictions: DataFrame): ModelMetrics = {
    val binaryEvaluator = new BinaryClassificationEvaluator()
      .setLabelCol("isFraud")
      .setRawPredictionCol("rawPrediction")

    val auc = binaryEvaluator.setMetricName("areaUnderROC").evaluate(predictions)
    val pr = binaryEvaluator.setMetricName("areaUnderPR").evaluate(predictions)

    // Métriques de classification
    val multiclassEvaluator = new MulticlassClassificationEvaluator()
      .setLabelCol("isFraud")
      .setPredictionCol("prediction")

    val accuracy = multiclassEvaluator.setMetricName("accuracy").evaluate(predictions)
    val f1 = multiclassEvaluator.setMetricName("f1").evaluate(predictions)
    val precision = multiclassEvaluator.setMetricName("weightedPrecision").evaluate(predictions)
    val recall = multiclassEvaluator.setMetricName("weightedRecall").evaluate(predictions)

    ModelMetrics(
      auc = auc,
      pr = pr,
      accuracy = accuracy,
      f1 = f1,
      precision = precision,
      recall = recall
    )
  }

  def evaluateAnomalyDetection(
    predictions: DataFrame,
    groundTruth: Option[DataFrame] = None
  ): AnomalyMetrics = {
    val total = predictions.count()
    val anomalies = predictions.filter(col("isAnomaly") === true).count()
    val anomalyRate = anomalies.toDouble / total

    // Si ground truth disponible, calculer précision/rappel
    val (precision, recall, f1) = groundTruth match {
      case Some(truth) =>
        val joined = predictions.join(truth, "id")
        val tp = joined.filter(
          col("isAnomaly") === true && col("isAnomaly_truth") === true
        ).count()
        val fp = joined.filter(
          col("isAnomaly") === true && col("isAnomaly_truth") === false
        ).count()
        val fn = joined.filter(
          col("isAnomaly") === false && col("isAnomaly_truth") === true
        ).count()

        val p = if (tp + fp > 0) tp.toDouble / (tp + fp) else 0.0
        val r = if (tp + fn > 0) tp.toDouble / (tp + fn) else 0.0
        val f = if (p + r > 0) 2 * p * r / (p + r) else 0.0

        (p, r, f)
      case None =>
        (0.0, 0.0, 0.0)
    }

    AnomalyMetrics(
      totalSamples = total,
      anomaliesDetected = anomalies,
      anomalyRate = anomalyRate,
      precision = precision,
      recall = recall,
      f1 = f1
    )
  }
}

case class ModelMetrics(
  auc: Double,
  pr: Double,
  accuracy: Double,
  f1: Double,
  precision: Double,
  recall: Double
)

case class AnomalyMetrics(
  totalSamples: Long,
  anomaliesDetected: Long,
  anomalyRate: Double,
  precision: Double,
  recall: Double,
  f1: Double
)
```

Le Machine Learning pour la détection d'anomalies transforme les systèmes bancaires en systèmes intelligents capables d'identifier les risques et fraudes de manière proactive, améliorant ainsi la sécurité et la stabilité des institutions financières.

