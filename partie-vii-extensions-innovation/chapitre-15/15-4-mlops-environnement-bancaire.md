# 15.4. MLOps dans un environnement bancaire

## L'industrialisation du ML : de l'expérimentation à la production

Dans un environnement bancaire, les modèles ML doivent être gérés comme des actifs critiques : versionnés, testés, déployés et monitorés de manière rigoureuse. MLOps apporte les pratiques DevOps au Machine Learning, garantissant que les modèles sont fiables, traçables et conformes aux réglementations.

### Pipeline MLOps complet

Pipeline MLOps pour gérer le cycle de vie des modèles :

```scala
package com.bank.mlops

import cats.effect.IO
import java.time.Instant
import org.apache.spark.ml.PipelineModel

// Gestionnaire MLOps
class MLOpsManager(
  modelRegistry: ModelRegistry,
  experimentTracker: ExperimentTracker,
  modelValidator: ModelValidator,
  deploymentManager: ModelDeploymentManager
) {

  // Pipeline complet MLOps
  def mlopsPipeline(
    experiment: Experiment,
    trainingData: DataFrame
  ): IO[ModelDeployment] = {
    for {
      // 1. Expérimentation
      experimentResult <- runExperiment(experiment, trainingData)
      
      // 2. Validation
      validationResult <- validateModel(experimentResult.model)
      
      // 3. Enregistrement
      modelVersion <- registerModel(experimentResult.model, experimentResult.metrics)
      
      // 4. Tests
      testResult <- runTests(modelVersion)
      
      // 5. Déploiement
      deployment <- if (testResult.passed) {
        deployModel(modelVersion)
      } else {
        IO.raiseError(new ModelTestsFailedException())
      }
      
      // 6. Monitoring
      _ <- startMonitoring(deployment)
      
    } yield deployment
  }

  // Exécuter une expérience
  private def runExperiment(
    experiment: Experiment,
    data: DataFrame
  ): IO[ExperimentResult] = {
    for {
      // Entraîner le modèle
      model <- trainModel(experiment.config, data)
      
      // Évaluer le modèle
      metrics <- evaluateModel(model, data)
      
      // Enregistrer l'expérience
      _ <- experimentTracker.logExperiment(experiment, metrics)
      
    } yield ExperimentResult(
      model = model,
      metrics = metrics,
      experimentId = experiment.id
    )
  }

  // Valider le modèle
  private def validateModel(model: PipelineModel): IO[ValidationResult] = {
    modelValidator.validate(model).map { validation =>
      if (validation.passed) {
        ValidationResult.Passed(validation)
      } else {
        ValidationResult.Failed(validation.errors)
      }
    }
  }

  // Enregistrer le modèle
  private def registerModel(
    model: PipelineModel,
    metrics: ModelMetrics
  ): IO[ModelVersion] = {
    modelRegistry.registerModel(
      model = model,
      metrics = metrics,
      metadata = ModelMetadata(
        trainedAt = Instant.now(),
        trainingDataVersion = "v1.0",
        framework = "Spark MLlib",
        algorithm = "RandomForest"
      )
    )
  }

  // Exécuter les tests
  private def runTests(modelVersion: ModelVersion): IO[TestResult] = {
    for {
      // Tests unitaires
      unitTests <- runUnitTests(modelVersion)
      
      // Tests d'intégration
      integrationTests <- runIntegrationTests(modelVersion)
      
      // Tests de performance
      performanceTests <- runPerformanceTests(modelVersion)
      
      // Tests de conformité
      complianceTests <- runComplianceTests(modelVersion)
      
    } yield TestResult(
      passed = unitTests.passed && integrationTests.passed && 
               performanceTests.passed && complianceTests.passed,
      unitTests = unitTests,
      integrationTests = integrationTests,
      performanceTests = performanceTests,
      complianceTests = complianceTests
    )
  }

  // Déployer le modèle
  private def deployModel(modelVersion: ModelVersion): IO[ModelDeployment] = {
    deploymentManager.deployModelWithABTest(
      model = modelRegistry.getModel(modelVersion),
      metrics = modelVersion.metrics,
      splitRatio = 0.1
    )
  }

  // Surveiller le modèle
  private def startMonitoring(deployment: ModelDeployment): IO[Unit] = {
    IO {
      // Démarrer le monitoring du modèle en production
    }
  }

  private def trainModel(config: ModelConfig, data: DataFrame): IO[PipelineModel] = {
    IO {
      // Entraîner le modèle selon la configuration
      // Simplifié ici
      modelRegistry.getCurrentModel().model
    }
  }

  private def evaluateModel(model: PipelineModel, data: DataFrame): IO[ModelMetrics] = {
    IO {
      // Évaluer le modèle
      ModelMetrics(accuracy = 0.95, precision = 0.92, recall = 0.88, f1Score = 0.90)
    }
  }

  private def runUnitTests(modelVersion: ModelVersion): IO[TestSuiteResult] = {
    IO {
      TestSuiteResult(passed = true, tests = 10, passedTests = 10)
    }
  }

  private def runIntegrationTests(modelVersion: ModelVersion): IO[TestSuiteResult] = {
    IO {
      TestSuiteResult(passed = true, tests = 5, passedTests = 5)
    }
  }

  private def runPerformanceTests(modelVersion: ModelVersion): IO[TestSuiteResult] = {
    IO {
      TestSuiteResult(passed = true, tests = 3, passedTests = 3)
    }
  }

  private def runComplianceTests(modelVersion: ModelVersion): IO[TestSuiteResult] = {
    IO {
      TestSuiteResult(passed = true, tests = 2, passedTests = 2)
    }
  }
}

case class Experiment(
  id: String,
  name: String,
  config: ModelConfig,
  createdBy: String,
  createdAt: Instant
)

case class ModelConfig(
  algorithm: String,
  hyperparameters: Map[String, Any],
  features: List[String]
)

case class ExperimentResult(
  model: PipelineModel,
  metrics: ModelMetrics,
  experimentId: String
)

sealed trait ValidationResult
object ValidationResult {
  case class Passed(validation: ModelValidation) extends ValidationResult
  case class Failed(errors: List[String]) extends ValidationResult
}

case class ModelValidation(
  passed: Boolean,
  errors: List[String],
  warnings: List[String]
)

case class ModelVersion(
  version: String,
  model: PipelineModel,
  metrics: ModelMetrics,
  metadata: ModelMetadata
)

case class ModelMetadata(
  trainedAt: Instant,
  trainingDataVersion: String,
  framework: String,
  algorithm: String
)

case class TestResult(
  passed: Boolean,
  unitTests: TestSuiteResult,
  integrationTests: TestSuiteResult,
  performanceTests: TestSuiteResult,
  complianceTests: TestSuiteResult
)

case class TestSuiteResult(
  passed: Boolean,
  tests: Int,
  passedTests: Int
)

case class ModelDeployment(
  modelVersion: String,
  deploymentStrategy: String,
  deployedAt: Instant
)

class ModelTestsFailedException extends Exception("Model tests failed")
```

### Registre de modèles

Gérer les versions et les métadonnées des modèles :

```scala
package com.bank.mlops.registry

import cats.effect.IO
import cats.effect.Ref
import java.time.Instant
import org.apache.spark.ml.PipelineModel

// Registre de modèles
class ModelRegistry(
  storage: ModelStorage
) {

  private val models = Ref.of[IO, Map[String, ModelVersion]](Map.empty).unsafeRunSync()
  private val currentModelRef = Ref.of[IO, Option[String]](None).unsafeRunSync()

  // Enregistrer un modèle
  def registerModel(
    model: PipelineModel,
    metrics: ModelMetrics,
    metadata: ModelMetadata
  ): IO[ModelVersion] = {
    for {
      version <- generateVersion()
      modelVersion = ModelVersion(version, model, metrics, metadata)
      
      // Sauvegarder le modèle
      _ <- storage.saveModel(version, model)
      
      // Enregistrer les métadonnées
      _ <- models.update(_ + (version -> modelVersion))
      
    } yield modelVersion
  }

  // Obtenir un modèle par version
  def getModel(version: String): IO[PipelineModel] = {
    storage.loadModel(version)
  }

  // Obtenir le modèle actuel
  def getCurrentModel(): ModelVersion = {
    val currentVersion = currentModelRef.get.unsafeRunSync()
      .getOrElse(throw new NoCurrentModelException())
    models.get.unsafeRunSync()(currentVersion)
  }

  // Obtenir les métriques d'un modèle
  def getModelMetrics(version: String): IO[ModelMetrics] = {
    models.get.map(_.get(version).map(_.metrics)
      .getOrElse(throw new ModelNotFoundException(version)))
  }

  // Lister tous les modèles
  def listModels(): IO[List[ModelVersion]] = {
    models.get.map(_.values.toList.sortBy(_.metadata.trainedAt.toEpochMilli).reverse)
  }

  // Marquer un modèle comme actuel
  def setCurrentModel(version: String): IO[Unit] = {
    currentModelRef.set(Some(version))
  }

  private def generateVersion(): IO[String] = {
    IO {
      s"v${Instant.now().toEpochMilli}"
    }
  }
}

trait ModelStorage {
  def saveModel(version: String, model: PipelineModel): IO[Unit]
  def loadModel(version: String): IO[PipelineModel]
  def deleteModel(version: String): IO[Unit]
}

class NoCurrentModelException extends Exception("No current model set")
class ModelNotFoundException(version: String) extends Exception(s"Model not found: $version")
```

### Suivi d'expériences

Suivre et comparer les expériences ML :

```scala
package com.bank.mlops.tracking

import cats.effect.IO
import java.time.Instant

// Suivi d'expériences
class ExperimentTracker(
  experimentStore: ExperimentStore
) {

  // Enregistrer une expérience
  def logExperiment(
    experiment: Experiment,
    metrics: ModelMetrics
  ): IO[ExperimentRecord] = {
    val record = ExperimentRecord(
      experimentId = experiment.id,
      name = experiment.name,
      config = experiment.config,
      metrics = metrics,
      createdAt = Instant.now(),
      createdBy = experiment.createdBy
    )
    
    experimentStore.save(record) >> IO.pure(record)
  }

  // Comparer des expériences
  def compareExperiments(
    experimentIds: List[String]
  ): IO[ExperimentComparison] = {
    for {
      records <- experimentIds.traverse(experimentStore.get)
      
      comparison = ExperimentComparison(
        experiments = records,
        bestByAccuracy = records.maxBy(_.metrics.accuracy),
        bestByF1Score = records.maxBy(_.metrics.f1Score),
        bestByPrecision = records.maxBy(_.metrics.precision),
        bestByRecall = records.maxBy(_.metrics.recall)
      )
      
    } yield comparison
  }

  // Rechercher des expériences
  def searchExperiments(
    filters: ExperimentFilters
  ): IO[List[ExperimentRecord]] = {
    experimentStore.search(filters)
  }
}

case class ExperimentRecord(
  experimentId: String,
  name: String,
  config: ModelConfig,
  metrics: ModelMetrics,
  createdAt: Instant,
  createdBy: String
)

case class ExperimentComparison(
  experiments: List[ExperimentRecord],
  bestByAccuracy: ExperimentRecord,
  bestByF1Score: ExperimentRecord,
  bestByPrecision: ExperimentRecord,
  bestByRecall: ExperimentRecord
)

case class ExperimentFilters(
  minAccuracy: Option[Double] = None,
  algorithm: Option[String] = None,
  createdAfter: Option[Instant] = None
)

trait ExperimentStore {
  def save(record: ExperimentRecord): IO[Unit]
  def get(experimentId: String): IO[ExperimentRecord]
  def search(filters: ExperimentFilters): IO[List[ExperimentRecord]]
}
```

### Monitoring de modèles en production

Surveiller les performances des modèles en production :

```scala
package com.bank.mlops.monitoring

import cats.effect.IO
import cats.effect.Temporal
import java.time.{Duration, Instant}
import scala.concurrent.duration._

// Moniteur de modèles
class ModelMonitor(
  modelRegistry: ModelRegistry,
  metricsCollector: MetricsCollector,
  driftDetector: DataDriftDetector
) {

  // Surveiller un modèle en production
  def monitorModel(modelVersion: String): IO[Unit] = {
    def monitorLoop(): IO[Unit] = {
      for {
        // Collecter les métriques
        metrics <- collectMetrics(modelVersion)
        
        // Détecter la dérive des données
        drift <- detectDataDrift(modelVersion)
        
        // Vérifier la performance
        performance <- checkPerformance(modelVersion, metrics)
        
        // Alerter si nécessaire
        _ <- if (drift.detected || !performance.meetsSLO) {
          alertModelDegradation(modelVersion, drift, performance)
        } else {
          IO.unit
        }
        
        // Attendre avant la prochaine vérification
        _ <- Temporal[IO].sleep(5.minutes)
        _ <- monitorLoop()
      } yield ()
    }
    monitorLoop()
  }

  // Collecter les métriques
  private def collectMetrics(modelVersion: String): IO[ModelProductionMetrics] = {
    IO {
      ModelProductionMetrics(
        predictionsCount = 10000,
        averageLatency = 50, // millisecondes
        errorRate = 0.01,
        accuracy = 0.94,
        precision = 0.91,
        recall = 0.89,
        collectedAt = Instant.now()
      )
    }
  }

  // Détecter la dérive des données
  private def detectDataDrift(modelVersion: String): IO[DataDriftResult] = {
    driftDetector.detect(modelVersion).map { drift =>
      DataDriftResult(
        detected = drift.score > 0.3,
        score = drift.score,
        affectedFeatures = drift.features
      )
    }
  }

  // Vérifier la performance
  private def checkPerformance(
    modelVersion: String,
    metrics: ModelProductionMetrics
  ): IO[PerformanceCheck] = {
    val model = modelRegistry.getCurrentModel()
    val meetsSLO = metrics.accuracy >= model.metrics.accuracy * 0.95 // 95% de la performance d'entraînement
    
    IO.pure(PerformanceCheck(
      meetsSLO = meetsSLO,
      currentAccuracy = metrics.accuracy,
      targetAccuracy = model.metrics.accuracy
    ))
  }

  // Alerter en cas de dégradation
  private def alertModelDegradation(
    modelVersion: String,
    drift: DataDriftResult,
    performance: PerformanceCheck
  ): IO[Unit] = {
    IO {
      // Envoyer une alerte
      alertManager.sendAlert(
        ModelDegradationAlert(
          modelVersion = modelVersion,
          driftDetected = drift.detected,
          performanceIssue = !performance.meetsSLO,
          timestamp = Instant.now()
        )
      )
    }
  }
}

case class ModelProductionMetrics(
  predictionsCount: Long,
  averageLatency: Long,
  errorRate: Double,
  accuracy: Double,
  precision: Double,
  recall: Double,
  collectedAt: Instant
)

case class DataDriftResult(
  detected: Boolean,
  score: Double,
  affectedFeatures: List[String]
)

case class PerformanceCheck(
  meetsSLO: Boolean,
  currentAccuracy: Double,
  targetAccuracy: Double
)

case class ModelDegradationAlert(
  modelVersion: String,
  driftDetected: Boolean,
  performanceIssue: Boolean,
  timestamp: Instant
)
```

MLOps dans un environnement bancaire garantit que les modèles ML sont gérés de manière rigoureuse, versionnés, testés et monitorés, assurant leur fiabilité et leur conformité aux réglementations.

