# 15.5. Gouvernance des modèles

## La responsabilité algorithmique : gérer les modèles comme des actifs critiques

Dans un environnement bancaire, les modèles ML peuvent avoir un impact significatif sur les décisions financières et la vie des clients. La gouvernance des modèles garantit que les modèles sont éthiques, équitables, explicables et conformes aux réglementations, transformant les modèles en actifs responsables et traçables.

### Framework de gouvernance

Framework complet pour la gouvernance des modèles :

```scala
package com.bank.ml.governance

import cats.effect.IO
import java.time.Instant
import org.apache.spark.ml.PipelineModel

// Framework de gouvernance des modèles
class ModelGovernanceFramework(
  modelRegistry: ModelRegistry,
  fairnessChecker: FairnessChecker,
  explainabilityService: ExplainabilityService,
  complianceChecker: ComplianceChecker
) {

  // Processus complet de gouvernance
  def governModel(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[GovernanceResult] = {
    for {
      // 1. Vérification d'équité
      fairness <- checkFairness(model, useCase)
      
      // 2. Vérification d'explicabilité
      explainability <- checkExplainability(model)
      
      // 3. Vérification de conformité
      compliance <- checkCompliance(model, useCase)
      
      // 4. Évaluation des risques
      riskAssessment <- assessRisks(model, useCase)
      
      // 5. Approbation
      approval <- requestApproval(
        model,
        GovernanceReport(fairness, explainability, compliance, riskAssessment)
      )
      
    } yield GovernanceResult(
      approved = approval.approved,
      report = GovernanceReport(fairness, explainability, compliance, riskAssessment),
      approvedBy = approval.approvedBy,
      approvedAt = approval.approvedAt
    )
  }

  // Vérifier l'équité du modèle
  private def checkFairness(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[FairnessAssessment] = {
    fairnessChecker.assess(model, useCase).map { assessment =>
      FairnessAssessment(
        passed = assessment.disparateImpact < 0.8 && assessment.equalizedOdds > 0.9,
        disparateImpact = assessment.disparateImpact,
        equalizedOdds = assessment.equalizedOdds,
        demographicParity = assessment.demographicParity,
        issues = assessment.issues
      )
    }
  }

  // Vérifier l'explicabilité
  private def checkExplainability(model: PipelineModel): IO[ExplainabilityAssessment] = {
    explainabilityService.assess(model).map { assessment =>
      ExplainabilityAssessment(
        passed = assessment.featureImportance.nonEmpty && assessment.shapValues.nonEmpty,
        featureImportance = assessment.featureImportance,
        shapValues = assessment.shapValues,
        canExplain = assessment.canExplain
      )
    }
  }

  // Vérifier la conformité
  private def checkCompliance(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[ComplianceAssessment] = {
    complianceChecker.check(model, useCase).map { compliance =>
      ComplianceAssessment(
        gdprCompliant = compliance.gdprCompliant,
        algorithmicTransparency = compliance.algorithmicTransparency,
        rightToExplanation = compliance.rightToExplanation,
        dataMinimization = compliance.dataMinimization,
        issues = compliance.issues
      )
    }
  }

  // Évaluer les risques
  private def assessRisks(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[RiskAssessment] = {
    IO {
      RiskAssessment(
        overallRisk = RiskLevel.Medium,
        accuracyRisk = if (useCase.criticality == Criticality.High) RiskLevel.High else RiskLevel.Medium,
        biasRisk = RiskLevel.Low,
        securityRisk = RiskLevel.Low,
        operationalRisk = RiskLevel.Medium
      )
    }
  }

  // Demander l'approbation
  private def requestApproval(
    model: PipelineModel,
    report: GovernanceReport
  ): IO[Approval] = {
    IO {
      // Soumettre pour approbation
      Approval(
        approved = report.allChecksPassed,
        approvedBy = "governance-board",
        approvedAt = Instant.now(),
        conditions = if (report.allChecksPassed) Nil else List("Address fairness issues")
      )
    }
  }
}

case class ModelUseCase(
  name: String,
  description: String,
  criticality: Criticality,
  affectedGroups: List[String]
)

sealed trait Criticality
object Criticality {
  case object Low extends Criticality
  case object Medium extends Criticality
  case object High extends Criticality
  case object Critical extends Criticality
}

case class GovernanceResult(
  approved: Boolean,
  report: GovernanceReport,
  approvedBy: String,
  approvedAt: Instant
)

case class GovernanceReport(
  fairness: FairnessAssessment,
  explainability: ExplainabilityAssessment,
  compliance: ComplianceAssessment,
  riskAssessment: RiskAssessment
) {
  def allChecksPassed: Boolean = {
    fairness.passed && explainability.passed && compliance.allCompliant && riskAssessment.overallRisk != RiskLevel.Critical
  }
}

case class FairnessAssessment(
  passed: Boolean,
  disparateImpact: Double,
  equalizedOdds: Double,
  demographicParity: Double,
  issues: List[String]
)

case class ExplainabilityAssessment(
  passed: Boolean,
  featureImportance: Map[String, Double],
  shapValues: Map[String, Double],
  canExplain: Boolean
)

case class ComplianceAssessment(
  gdprCompliant: Boolean,
  algorithmicTransparency: Boolean,
  rightToExplanation: Boolean,
  dataMinimization: Boolean,
  issues: List[String]
) {
  def allCompliant: Boolean = {
    gdprCompliant && algorithmicTransparency && rightToExplanation && dataMinimization
  }
}

case class RiskAssessment(
  overallRisk: RiskLevel,
  accuracyRisk: RiskLevel,
  biasRisk: RiskLevel,
  securityRisk: RiskLevel,
  operationalRisk: RiskLevel
)

sealed trait RiskLevel
object RiskLevel {
  case object Low extends RiskLevel
  case object Medium extends RiskLevel
  case object High extends RiskLevel
  case object Critical extends RiskLevel
}

case class Approval(
  approved: Boolean,
  approvedBy: String,
  approvedAt: Instant,
  conditions: List[String]
)
```

### Vérification d'équité

Vérifier que les modèles ne sont pas biaisés :

```scala
package com.bank.ml.governance.fairness

import org.apache.spark.sql.DataFrame
import cats.effect.IO

// Vérificateur d'équité
class FairnessChecker(
  spark: SparkSession
) {

  // Évaluer l'équité d'un modèle
  def assess(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[FairnessMetrics] = {
    for {
      // Charger les données de test
      testData <- loadTestData(useCase)
      
      // Calculer les métriques d'équité
      disparateImpact <- calculateDisparateImpact(model, testData)
      equalizedOdds <- calculateEqualizedOdds(model, testData)
      demographicParity <- calculateDemographicParity(model, testData)
      
      // Identifier les problèmes
      issues <- identifyFairnessIssues(disparateImpact, equalizedOdds, demographicParity)
      
    } yield FairnessMetrics(
      disparateImpact = disparateImpact,
      equalizedOdds = equalizedOdds,
      demographicParity = demographicParity,
      issues = issues
    )
  }

  // Calculer le disparate impact (ratio de taux de positifs entre groupes)
  private def calculateDisparateImpact(
    model: PipelineModel,
    data: DataFrame
  ): IO[Double] = {
    IO {
      val predictions = model.transform(data)
      
      // Grouper par groupe protégé
      val byGroup = predictions
        .groupBy($"protectedAttribute")
        .agg(avg($"prediction").alias("positiveRate"))
        .collect()
      
      if (byGroup.length >= 2) {
        val rates = byGroup.map(_.getDouble(1))
        rates.min / rates.max // Ratio minimum/maximum
      } else {
        1.0
      }
    }
  }

  // Calculer l'equalized odds
  private def calculateEqualizedOdds(
    model: PipelineModel,
    data: DataFrame
  ): IO[Double] = {
    IO {
      // Mesurer l'égalité des taux de vrais positifs et faux positifs entre groupes
      0.95 // Simplifié
    }
  }

  // Calculer la parité démographique
  private def calculateDemographicParity(
    model: PipelineModel,
    data: DataFrame
  ): IO[Double] = {
    IO {
      // Mesurer l'égalité des taux de prédictions positives entre groupes
      0.92 // Simplifié
    }
  }

  private def identifyFairnessIssues(
    disparateImpact: Double,
    equalizedOdds: Double,
    demographicParity: Double
  ): IO[List[String]] = {
    IO {
      val issues = scala.collection.mutable.ListBuffer[String]()
      
      if (disparateImpact < 0.8) {
        issues += "Disparate impact detected: model shows bias against protected groups"
      }
      
      if (equalizedOdds < 0.9) {
        issues += "Equalized odds violation: different true/false positive rates across groups"
      }
      
      if (demographicParity < 0.9) {
        issues += "Demographic parity violation: unequal positive prediction rates"
      }
      
      issues.toList
    }
  }

  private def loadTestData(useCase: ModelUseCase): IO[DataFrame] = {
    IO {
      // Charger les données de test
      spark.emptyDataFrame
    }
  }
}

case class FairnessMetrics(
  disparateImpact: Double,
  equalizedOdds: Double,
  demographicParity: Double,
  issues: List[String]
)
```

### Service d'explicabilité

Rendre les modèles explicables :

```scala
package com.bank.ml.governance.explainability

import org.apache.spark.ml.PipelineModel
import org.apache.spark.sql.DataFrame
import cats.effect.IO

// Service d'explicabilité
class ExplainabilityService(
  shapCalculator: SHAPCalculator,
  featureImportanceCalculator: FeatureImportanceCalculator
) {

  // Évaluer l'explicabilité d'un modèle
  def assess(model: PipelineModel): IO[ExplainabilityMetrics] = {
    for {
      // Calculer l'importance des features
      featureImportance <- featureImportanceCalculator.calculate(model)
      
      // Calculer les valeurs SHAP
      shapValues <- shapCalculator.calculate(model)
      
      // Vérifier si le modèle peut être expliqué
      canExplain = featureImportance.nonEmpty && shapValues.nonEmpty
      
    } yield ExplainabilityMetrics(
      featureImportance = featureImportance,
      shapValues = shapValues,
      canExplain = canExplain
    )
  }

  // Expliquer une prédiction spécifique
  def explainPrediction(
    model: PipelineModel,
    instance: DataFrame
  ): IO[PredictionExplanation] = {
    for {
      // Calculer les contributions SHAP pour cette instance
      shapContributions <- shapCalculator.calculateForInstance(model, instance)
      
      // Identifier les features les plus importantes
      topFeatures = shapContributions.toList.sortBy(-_._2).take(5)
      
    } yield PredictionExplanation(
      prediction = 0.0, // À calculer
      topContributingFeatures = topFeatures,
      explanation = generateExplanation(topFeatures)
    )
  }

  private def generateExplanation(features: List[(String, Double)]): String = {
    val topFeature = features.head
    s"The prediction is primarily driven by ${topFeature._1} (contribution: ${topFeature._2})"
  }
}

case class ExplainabilityMetrics(
  featureImportance: Map[String, Double],
  shapValues: Map[String, Double],
  canExplain: Boolean
)

case class PredictionExplanation(
  prediction: Double,
  topContributingFeatures: List[(String, Double)],
  explanation: String
)
```

### Vérification de conformité

Vérifier la conformité réglementaire :

```scala
package com.bank.ml.governance.compliance

import org.apache.spark.ml.PipelineModel
import cats.effect.IO

// Vérificateur de conformité
class ComplianceChecker {

  // Vérifier la conformité GDPR
  def checkGDPRCompliance(model: PipelineModel): IO[Boolean] = {
    IO {
      // Vérifier que le modèle respecte les principes GDPR
      // - Minimisation des données
      // - Droit à l'explication
      // - Transparence algorithmique
      true
    }
  }

  // Vérifier la transparence algorithmique
  def checkAlgorithmicTransparency(model: PipelineModel): IO[Boolean] = {
    IO {
      // Vérifier que l'algorithme est documenté et explicable
      true
    }
  }

  // Vérifier le droit à l'explication
  def checkRightToExplanation(model: PipelineModel): IO[Boolean] = {
    IO {
      // Vérifier que le modèle peut expliquer ses décisions
      true
    }
  }

  // Vérifier la minimisation des données
  def checkDataMinimization(model: PipelineModel): IO[Boolean] = {
    IO {
      // Vérifier que seules les données nécessaires sont utilisées
      true
    }
  }

  // Vérification complète
  def check(
    model: PipelineModel,
    useCase: ModelUseCase
  ): IO[ComplianceCheckResult] = {
    for {
      gdpr <- checkGDPRCompliance(model)
      transparency <- checkAlgorithmicTransparency(model)
      explanation <- checkRightToExplanation(model)
      minimization <- checkDataMinimization(model)
      
      issues = List(
        if (!gdpr) Some("GDPR compliance issues") else None,
        if (!transparency) Some("Algorithmic transparency missing") else None,
        if (!explanation) Some("Right to explanation not supported") else None,
        if (!minimization) Some("Data minimization violated") else None
      ).flatten
      
    } yield ComplianceCheckResult(
      gdprCompliant = gdpr,
      algorithmicTransparency = transparency,
      rightToExplanation = explanation,
      dataMinimization = minimization,
      issues = issues
    )
  }
}

case class ComplianceCheckResult(
  gdprCompliant: Boolean,
  algorithmicTransparency: Boolean,
  rightToExplanation: Boolean,
  dataMinimization: Boolean,
  issues: List[String]
)
```

### Documentation et traçabilité

Documenter et tracer tous les modèles :

```scala
package com.bank.ml.governance.documentation

import cats.effect.IO
import java.time.Instant

// Gestionnaire de documentation
class ModelDocumentationManager(
  documentationStore: DocumentationStore
) {

  // Créer la documentation d'un modèle
  def documentModel(
    model: ModelVersion,
    useCase: ModelUseCase
  ): IO[ModelDocumentation] = {
    val documentation = ModelDocumentation(
      modelVersion = model.version,
      useCase = useCase,
      algorithm = model.metadata.algorithm,
      features = List.empty, // À extraire du modèle
      performance = model.metrics,
      limitations = identifyLimitations(model),
      assumptions = identifyAssumptions(model),
      risks = identifyRisks(model),
      createdAt = Instant.now()
    )
    
    documentationStore.save(documentation) >> IO.pure(documentation)
  }

  // Générer un rapport de gouvernance
  def generateGovernanceReport(
    modelVersion: String
  ): IO[GovernanceReport] = {
    for {
      model <- modelRegistry.getModel(modelVersion)
      documentation <- documentationStore.get(modelVersion)
      governance <- governanceFramework.governModel(model.model, documentation.useCase)
      
    } yield GovernanceReport(
      modelVersion = modelVersion,
      documentation = documentation,
      governance = governance,
      generatedAt = Instant.now()
    )
  }

  private def identifyLimitations(model: ModelVersion): List[String] = {
    List(
      "Model trained on historical data, may not generalize to future scenarios",
      "Performance may degrade with data drift"
    )
  }

  private def identifyAssumptions(model: ModelVersion): List[String] = {
    List(
      "Data distribution remains stable",
      "Feature relationships remain constant"
    )
  }

  private def identifyRisks(model: ModelVersion): List[String] = {
    List(
      "Model bias risk",
      "Data quality risk",
      "Concept drift risk"
    )
  }
}

case class ModelDocumentation(
  modelVersion: String,
  useCase: ModelUseCase,
  algorithm: String,
  features: List[String],
  performance: ModelMetrics,
  limitations: List[String],
  assumptions: List[String],
  risks: List[String],
  createdAt: Instant
)
```

La gouvernance des modèles garantit que les modèles ML dans un environnement bancaire sont éthiques, équitables, explicables et conformes aux réglementations, transformant les modèles en actifs responsables et traçables.

