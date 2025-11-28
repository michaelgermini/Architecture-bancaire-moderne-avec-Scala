# 15.3. Streaming ML et mise à jour des modèles

## L'apprentissage continu : des modèles qui s'adaptent en temps réel

Dans un système bancaire, les patterns de fraude et de risque évoluent constamment. Les modèles de Machine Learning doivent être mis à jour en continu pour rester efficaces. Le streaming ML permet d'entraîner et de mettre à jour les modèles en temps réel, s'adaptant aux nouvelles données sans interruption du service.

### Pipeline de streaming ML

Pipeline ML qui traite les données en streaming :

```scala
package com.bank.ml.streaming

import org.apache.spark.sql.streaming.{StreamingQuery, Trigger}
import org.apache.spark.sql.{DataFrame, SparkSession}
import org.apache.spark.ml.{PipelineModel, Pipeline}
import cats.effect.IO
import java.time.Instant

// Pipeline de streaming ML
class StreamingMLPipeline(
  spark: SparkSession,
  modelRegistry: ModelRegistry
) {

  // Traiter les données en streaming et mettre à jour le modèle
  def processStreamingData(
    inputStream: DataFrame,
    updateInterval: Duration = Duration.ofHours(1)
  ): IO[StreamingQuery] = {
    IO {
      // Fenêtre glissante pour l'entraînement
      val windowedData = inputStream
        .withWatermark("timestamp", "1 hour")
        .groupBy(
          window($"timestamp", "1 hour", "30 minutes"),
          $"accountId"
        )
        .agg(
          collect_list($"transaction").alias("transactions"),
          count("*").alias("transactionCount")
        )

      // Traitement par micro-batch
      val query = windowedData
        .writeStream
        .foreachBatch { (batchDF: DataFrame, batchId: Long) =>
          processBatch(batchDF, batchId)
        }
        .trigger(Trigger.ProcessingTime("5 minutes"))
        .start()

      query
    }
  }

  // Traiter un micro-batch
  private def processBatch(batchDF: DataFrame, batchId: Long): Unit = {
    // Extraire les features
    val featuresDF = extractFeatures(batchDF)
    
    // Vérifier si le modèle doit être mis à jour
    if (shouldUpdateModel(batchId)) {
      // Entraîner un nouveau modèle
      val newModel = trainModel(featuresDF)
      
      // Évaluer le nouveau modèle
      val metrics = evaluateModel(newModel, featuresDF)
      
      // Comparer avec le modèle actuel
      val currentModel = modelRegistry.getCurrentModel()
      if (metrics.isBetterThan(currentModel.metrics)) {
        // Déployer le nouveau modèle
        deployModel(newModel, metrics)
      }
    } else {
      // Utiliser le modèle actuel pour la prédiction
      val currentModel = modelRegistry.getCurrentModel()
      val predictions = currentModel.model.transform(featuresDF)
      
      // Traiter les prédictions
      processPredictions(predictions)
    }
  }

  // Entraîner un modèle incrémental
  def trainIncrementalModel(
    newData: DataFrame,
    baseModel: PipelineModel
  ): IO[PipelineModel] = {
    IO {
      // Entraînement incrémental (online learning)
      // Utiliser les nouvelles données pour mettre à jour le modèle
      val updatedModel = updateModelWeights(baseModel, newData)
      updatedModel
    }
  }

  // Mise à jour des poids du modèle
  private def updateModelWeights(
    model: PipelineModel,
    newData: DataFrame
  ): PipelineModel = {
    // Mise à jour incrémentale des poids
    // Simplifié ici - nécessiterait une implémentation spécifique selon l'algorithme
    model
  }

  private def extractFeatures(df: DataFrame): DataFrame = {
    // Extraire les features des données
    df
  }

  private def shouldUpdateModel(batchId: Long): Boolean = {
    // Mettre à jour le modèle toutes les N heures
    batchId % 12 == 0 // Toutes les heures (12 batches de 5 minutes)
  }

  private def trainModel(data: DataFrame): PipelineModel = {
    // Entraîner un nouveau modèle
    // Simplifié ici
    modelRegistry.getCurrentModel().model
  }

  private def evaluateModel(
    model: PipelineModel,
    data: DataFrame
  ): ModelMetrics = {
    // Évaluer les métriques du modèle
    ModelMetrics(
      accuracy = 0.95,
      precision = 0.92,
      recall = 0.88,
      f1Score = 0.90
    )
  }

  private def deployModel(
    model: PipelineModel,
    metrics: ModelMetrics
  ): Unit = {
    // Déployer le nouveau modèle
    modelRegistry.registerModel(model, metrics)
  }

  private def processPredictions(predictions: DataFrame): Unit = {
    // Traiter les prédictions en temps réel
    // - Alerter en cas de fraude détectée
    // - Bloquer les transactions suspectes
  }
}

case class ModelMetrics(
  accuracy: Double,
  precision: Double,
  recall: Double,
  f1Score: Double
) {
  def isBetterThan(other: ModelMetrics): Boolean = {
    f1Score > other.f1Score
  }
}
```

### Mise à jour progressive des modèles

Mettre à jour les modèles de manière progressive pour éviter les interruptions :

```scala
package com.bank.ml.deployment

import cats.effect.IO
import cats.effect.Ref
import java.time.Instant

// Gestionnaire de déploiement de modèles
class ModelDeploymentManager(
  modelRegistry: ModelRegistry,
  trafficSplitter: TrafficSplitter
) {

  // Déployer un nouveau modèle avec A/B testing
  def deployModelWithABTest(
    newModel: PipelineModel,
    metrics: ModelMetrics,
    splitRatio: Double = 0.1 // 10% du trafic vers le nouveau modèle
  ): IO[DeploymentResult] = {
    for {
      // Enregistrer le nouveau modèle
      modelVersion <- modelRegistry.registerModel(newModel, metrics)
      
      // Configurer le split de trafic
      _ <- trafficSplitter.configureSplit(
        currentModel = modelRegistry.getCurrentModel().version,
        newModel = modelVersion,
        splitRatio = splitRatio
      )
      
      // Surveiller les performances
      _ <- monitorABTest(modelVersion)
      
    } yield DeploymentResult(
      modelVersion = modelVersion,
      deploymentStrategy = "A/B Test",
      splitRatio = splitRatio
    )
  }

  // Promouvoir un modèle après validation
  def promoteModel(modelVersion: String): IO[Unit] = {
    for {
      // Vérifier les métriques du modèle
      metrics <- modelRegistry.getModelMetrics(modelVersion)
      
      _ <- if (metrics.f1Score > 0.9) {
        // Promouvoir le modèle comme modèle principal
        trafficSplitter.setPrimaryModel(modelVersion)
      } else {
        IO.raiseError(new ModelNotReadyException(modelVersion))
      }
    } yield ()
  }

  // Rollback vers un modèle précédent
  def rollbackModel(): IO[Unit] = {
    for {
      previousModel <- modelRegistry.getPreviousModel()
      _ <- trafficSplitter.setPrimaryModel(previousModel.version)
    } yield ()
  }

  private def monitorABTest(modelVersion: String): IO[Unit] = {
    // Surveiller les performances du modèle en A/B test
    IO.unit
  }
}

case class DeploymentResult(
  modelVersion: String,
  deploymentStrategy: String,
  splitRatio: Double
)

class ModelNotReadyException(version: String) extends Exception(s"Model $version not ready for promotion")
```

### Apprentissage en ligne

Apprentissage en ligne pour les modèles qui s'adaptent continuellement :

```scala
package com.bank.ml.online

import org.apache.spark.ml.classification.LogisticRegressionModel
import org.apache.spark.sql.DataFrame
import cats.effect.IO

// Apprentissage en ligne avec SGD (Stochastic Gradient Descent)
class OnlineLearningModel(
  baseModel: LogisticRegressionModel,
  learningRate: Double = 0.01
) {

  // Mettre à jour le modèle avec une nouvelle observation
  def update(
    features: org.apache.spark.ml.linalg.Vector,
    label: Double
  ): IO[Unit] = {
    IO {
      // Mise à jour des poids avec SGD
      val prediction = baseModel.predict(features)
      val error = label - prediction
      
      // Mettre à jour les poids
      val weights = baseModel.coefficients.toArray
      val updatedWeights = weights.zip(features.toArray).map { case (w, x) =>
        w + learningRate * error * x
      }
      
      // Mettre à jour le modèle (simplifié - nécessiterait une implémentation spécifique)
    }
  }

  // Mettre à jour avec un batch de données
  def updateBatch(data: DataFrame): IO[Unit] = {
    IO {
      data.collect().foreach { row =>
        val features = row.getAs[org.apache.spark.ml.linalg.Vector]("features")
        val label = row.getAs[Double]("label")
        update(features, label).unsafeRunSync()
      }
    }
  }
}
```

Le streaming ML et la mise à jour continue des modèles permettent aux systèmes bancaires de s'adapter rapidement aux nouveaux patterns de fraude et de risque, maintenant l'efficacité des modèles de détection.

