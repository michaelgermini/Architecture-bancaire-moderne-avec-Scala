# 15.2. Détection de fraude avec graphes et anomalies

## L'intelligence des réseaux : détecter la fraude par l'analyse de graphes

La détection de fraude moderne dépasse l'analyse transactionnelle simple. L'analyse de graphes permet de détecter des patterns complexes de fraude en analysant les relations entre entités (comptes, transactions, dispositifs), révélant des réseaux frauduleux invisibles à l'analyse traditionnelle.

### Modélisation des graphes de transactions

Modéliser les transactions comme un graphe pour l'analyse :

```scala
package com.bank.ml.fraud.graph

import org.apache.spark.graphx.{Graph, VertexId, Edge}
import org.apache.spark.sql.{DataFrame, SparkSession}
import cats.effect.IO
import scala.collection.mutable

// Modèle de graphe pour la détection de fraude
class TransactionGraph(
  spark: SparkSession
) {

  // Construire un graphe à partir des transactions
  def buildGraph(transactions: DataFrame): IO[Graph[VertexData, EdgeData]] = {
    IO {
      import spark.implicits._
      
      // Créer les sommets (comptes, dispositifs, merchants)
      val vertices = transactions
        .select($"fromAccount", $"toAccount", $"deviceId", $"merchantId")
        .flatMap { row =>
          List(
            (row.getAs[String]("fromAccount").hashCode.toLong, VertexData.Account(row.getAs[String]("fromAccount"))),
            (row.getAs[String]("toAccount").hashCode.toLong, VertexData.Account(row.getAs[String]("toAccount"))),
            (row.getAs[String]("deviceId").hashCode.toLong, VertexData.Device(row.getAs[String]("deviceId"))),
            (row.getAs[String]("merchantId").hashCode.toLong, VertexData.Merchant(row.getAs[String]("merchantId")))
          )
        }
        .distinct()
        .rdd
        .map { case (id, data) => (id, data) }
      
      // Créer les arêtes (transactions, utilisations de dispositifs)
      val edges = transactions
        .flatMap { row =>
          val fromAccount = row.getAs[String]("fromAccount").hashCode.toLong
          val toAccount = row.getAs[String]("toAccount").hashCode.toLong
          val deviceId = row.getAs[String]("deviceId").hashCode.toLong
          val merchantId = row.getAs[String]("merchantId").hashCode.toLong
          val amount = row.getAs[BigDecimal]("amount")
          val timestamp = row.getAs[Instant]("timestamp")
          
          List(
            Edge(fromAccount, toAccount, EdgeData.Transaction(amount, timestamp)),
            Edge(fromAccount, deviceId, EdgeData.DeviceUsage(timestamp)),
            Edge(fromAccount, merchantId, EdgeData.MerchantTransaction(amount, timestamp))
          )
        }
        .rdd
      
      Graph(vertices, edges)
    }
  }

  // Détecter les communautés suspectes
  def detectSuspiciousCommunities(
    graph: Graph[VertexData, EdgeData],
    minCommunitySize: Int = 5
  ): IO[List[SuspiciousCommunity]] = {
    IO {
      // Utiliser l'algorithme de détection de communautés
      val communities = detectCommunities(graph)
      
      // Filtrer les communautés suspectes
      communities
        .filter(_.size >= minCommunitySize)
        .filter(isSuspicious)
        .map(community => SuspiciousCommunity(
          vertices = community.vertices,
          suspiciousScore = calculateSuspiciousScore(community),
          reason = identifySuspiciousPattern(community)
        ))
    }
  }

  // Détecter les comptes mulets (money mules)
  def detectMoneyMules(graph: Graph[VertexData, EdgeData]): IO[List[MoneyMule]] = {
    IO {
      // Pattern : compte qui reçoit de nombreux comptes différents
      // et envoie vers peu de comptes (structure en étoile)
      val inDegrees = graph.inDegrees
      val outDegrees = graph.outDegrees
      
      val moneyMuleCandidates = inDegrees.join(outDegrees)
        .filter { case (vertexId, (inDegree, outDegree)) =>
          inDegree > 10 && outDegree < 3 // Reçoit beaucoup, envoie peu
        }
        .map { case (vertexId, _) => vertexId }
        .collect()
      
      moneyMuleCandidates.map { vertexId =>
        MoneyMule(
          accountId = vertexId.toString,
          suspiciousScore = 0.8,
          inDegree = inDegrees.lookup(vertexId).head,
          outDegree = outDegrees.lookup(vertexId).head
        )
      }.toList
    }
  }

  // Détecter les structures en chaîne (layering)
  def detectLayering(graph: Graph[VertexData, EdgeData]): IO[List[LayeringPattern]] = {
    IO {
      // Pattern : chaîne de transactions pour masquer l'origine
      // A -> B -> C -> D (chaîne de comptes)
      val paths = findLongPaths(graph, minLength = 4)
      
      paths.map { path =>
        LayeringPattern(
          path = path,
          suspiciousScore = calculateLayeringScore(path),
          totalAmount = calculatePathAmount(path, graph)
        )
      }
    }
  }

  private def detectCommunities(graph: Graph[VertexData, EdgeData]): List[Community] = {
    // Utiliser Label Propagation ou Louvain
    Nil // Simplifié
  }

  private def isSuspicious(community: Community): Boolean = {
    // Vérifier les caractéristiques suspectes
    true // Simplifié
  }

  private def calculateSuspiciousScore(community: Community): Double = {
    // Calculer un score de suspicion
    0.7 // Simplifié
  }

  private def identifySuspiciousPattern(community: Community): String = {
    "Multiple accounts connected to same device"
  }

  private def findLongPaths(
    graph: Graph[VertexData, EdgeData],
    minLength: Int
  ): List[List[VertexId]] = {
    // Trouver les chemins longs dans le graphe
    Nil // Simplifié
  }

  private def calculateLayeringScore(path: List[VertexId]): Double = {
    // Score basé sur la longueur et la structure
    0.8
  }

  private def calculatePathAmount(
    path: List[VertexId],
    graph: Graph[VertexData, EdgeData]
  ): BigDecimal = {
    // Calculer le montant total de la chaîne
    BigDecimal(0)
  }
}

sealed trait VertexData
object VertexData {
  case class Account(accountId: String) extends VertexData
  case class Device(deviceId: String) extends VertexData
  case class Merchant(merchantId: String) extends VertexData
}

sealed trait EdgeData
object EdgeData {
  case class Transaction(amount: BigDecimal, timestamp: Instant) extends EdgeData
  case class DeviceUsage(timestamp: Instant) extends EdgeData
  case class MerchantTransaction(amount: BigDecimal, timestamp: Instant) extends EdgeData
}

case class Community(
  vertices: List[VertexId],
  edges: List[Edge[EdgeData]]
) {
  def size: Int = vertices.size
}

case class SuspiciousCommunity(
  vertices: List[VertexId],
  suspiciousScore: Double,
  reason: String
)

case class MoneyMule(
  accountId: String,
  suspiciousScore: Double,
  inDegree: Int,
  outDegree: Int
)

case class LayeringPattern(
  path: List[VertexId],
  suspiciousScore: Double,
  totalAmount: BigDecimal
)
```

### Détection d'anomalies avec isolation forest

Utiliser l'isolation forest pour détecter les transactions anormales :

```scala
package com.bank.ml.fraud.isolation

import org.apache.spark.ml.feature.{VectorAssembler, StandardScaler}
import org.apache.spark.ml.{Pipeline, PipelineModel}
import org.apache.spark.sql.{DataFrame, SparkSession}
import cats.effect.IO

// Détecteur d'anomalies avec isolation forest
class IsolationForestFraudDetector(
  spark: SparkSession
) {

  // Entraîner le modèle d'isolation forest
  def trainModel(transactions: DataFrame): IO[PipelineModel] = {
    IO {
      // Features pour la détection
      val assembler = new VectorAssembler()
        .setInputCols(Array(
          "amount",
          "hourOfDay",
          "dayOfWeek",
          "distanceFromHome",
          "timeSinceLastTransaction",
          "transactionCountLast24h",
          "merchantCategory",
          "deviceType"
        ))
        .setOutputCol("features")
      
      val scaler = new StandardScaler()
        .setInputCol("features")
        .setOutputCol("scaledFeatures")
        .setWithMean(true)
        .setWithStd(true)
      
      // Isolation Forest (approximation avec K-Means)
      val kmeans = new org.apache.spark.ml.clustering.KMeans()
        .setK(10)
        .setFeaturesCol("scaledFeatures")
        .setPredictionCol("cluster")
      
      val pipeline = new Pipeline()
        .setStages(Array(assembler, scaler, kmeans))
      
      pipeline.fit(transactions)
    }
  }

  // Détecter les anomalies
  def detectAnomalies(
    transactions: DataFrame,
    model: PipelineModel
  ): IO[DataFrame] = {
    IO {
      val predictions = model.transform(transactions)
      
      // Calculer la distance au centre du cluster
      val withAnomalyScore = predictions.withColumn(
        "anomalyScore",
        udf { (features: org.apache.spark.ml.linalg.Vector, cluster: Int) =>
          val clusterCenters = model.stages(2).asInstanceOf[org.apache.spark.ml.clustering.KMeans].getClusterCenters
          val center = clusterCenters(cluster)
          math.sqrt(
            features.toArray.zip(center.toArray)
              .map { case (a, b) => math.pow(a - b, 2) }
              .sum
          )
        }.apply(col("scaledFeatures"), col("cluster"))
      )
      
      // Identifier les anomalies (score > seuil)
      val threshold = calculateThreshold(withAnomalyScore)
      withAnomalyScore.withColumn(
        "isAnomaly",
        col("anomalyScore") > threshold
      )
    }
  }

  private def calculateThreshold(predictions: DataFrame): Double = {
    val scores = predictions.select("anomalyScore").rdd.map(_.getDouble(0)).collect()
    val sorted = scores.sorted
    val percentile95 = sorted((sorted.length * 0.95).toInt)
    percentile95
  }
}
```

### Analyse de comportement avec séquences

Analyser les séquences de transactions pour détecter des patterns suspects :

```scala
package com.bank.ml.fraud.sequence

import org.apache.spark.ml.feature.{Tokenizer, Word2Vec}
import org.apache.spark.sql.{DataFrame, SparkSession}
import cats.effect.IO

// Analyseur de séquences pour la détection de fraude
class SequenceFraudDetector(
  spark: SparkSession
) {

  // Analyser les séquences de transactions
  def analyzeSequences(transactions: DataFrame): IO[List[SuspiciousSequence]] = {
    IO {
      import spark.implicits._
      
      // Grouper les transactions par compte et créer des séquences
      val sequences = transactions
        .groupBy($"accountId")
        .agg(collect_list($"merchantCategory").alias("sequence"))
        .select($"accountId", $"sequence")
      
      // Détecter les patterns suspects
      detectSuspiciousPatterns(sequences)
    }
  }

  // Détecter les patterns suspects dans les séquences
  private def detectSuspiciousPatterns(sequences: DataFrame): List[SuspiciousSequence] = {
    val suspicious = mutable.ListBuffer[SuspiciousSequence]()
    
    sequences.collect().foreach { row =>
      val accountId = row.getAs[String]("accountId")
      val sequence = row.getAs[Seq[String]]("sequence")
      
      // Pattern : transactions rapides dans différents pays
      if (hasRapidGeographicChange(sequence)) {
        suspicious += SuspiciousSequence(
          accountId = accountId,
          pattern = "Rapid geographic change",
          sequence = sequence.toList,
          suspiciousScore = 0.9
        )
      }
      
      // Pattern : séquence inhabituelle de catégories
      if (hasUnusualCategorySequence(sequence)) {
        suspicious += SuspiciousSequence(
          accountId = accountId,
          pattern = "Unusual category sequence",
          sequence = sequence.toList,
          suspiciousScore = 0.7
        )
      }
    }
    
    suspicious.toList
  }

  private def hasRapidGeographicChange(sequence: Seq[String]): Boolean = {
    // Vérifier si la séquence montre des changements géographiques rapides
    false // Simplifié
  }

  private def hasUnusualCategorySequence(sequence: Seq[String]): Boolean = {
    // Vérifier si la séquence de catégories est inhabituelle
    false // Simplifié
  }
}

case class SuspiciousSequence(
  accountId: String,
  pattern: String,
  sequence: List[String],
  suspiciousScore: Double
)
```

### Système de scoring de fraude

Combiner plusieurs méthodes pour un score de fraude global :

```scala
package com.bank.ml.fraud.scoring

import cats.effect.IO
import java.time.Instant

// Système de scoring de fraude
class FraudScoringSystem(
  graphDetector: TransactionGraph,
  isolationDetector: IsolationForestFraudDetector,
  sequenceDetector: SequenceFraudDetector
) {

  // Calculer un score de fraude global
  def calculateFraudScore(transaction: Transaction): IO[FraudScore] = {
    for {
      // Score d'isolation forest
      isolationScore <- calculateIsolationScore(transaction)
      
      // Score de graphe
      graphScore <- calculateGraphScore(transaction)
      
      // Score de séquence
      sequenceScore <- calculateSequenceScore(transaction)
      
      // Score combiné
      combinedScore = combineScores(isolationScore, graphScore, sequenceScore)
      
    } yield FraudScore(
      transactionId = transaction.id,
      isolationScore = isolationScore,
      graphScore = graphScore,
      sequenceScore = sequenceScore,
      combinedScore = combinedScore,
      isFraud = combinedScore > 0.7,
      calculatedAt = Instant.now()
    )
  }

  private def calculateIsolationScore(transaction: Transaction): IO[Double] = {
    IO {
      // Score basé sur l'isolation forest
      0.5 // Simplifié
    }
  }

  private def calculateGraphScore(transaction: Transaction): IO[Double] = {
    IO {
      // Score basé sur l'analyse de graphe
      0.6 // Simplifié
    }
  }

  private def calculateSequenceScore(transaction: Transaction): IO[Double] = {
    IO {
      // Score basé sur l'analyse de séquence
      0.4 // Simplifié
    }
  }

  private def combineScores(
    isolation: Double,
    graph: Double,
    sequence: Double
  ): Double = {
    // Combinaison pondérée
    (isolation * 0.4) + (graph * 0.4) + (sequence * 0.2)
  }
}

case class FraudScore(
  transactionId: String,
  isolationScore: Double,
  graphScore: Double,
  sequenceScore: Double,
  combinedScore: Double,
  isFraud: Boolean,
  calculatedAt: Instant
)
```

La détection de fraude avec graphes et anomalies permet d'identifier des patterns complexes de fraude invisibles aux méthodes traditionnelles, améliorant significativement la sécurité des systèmes bancaires.

