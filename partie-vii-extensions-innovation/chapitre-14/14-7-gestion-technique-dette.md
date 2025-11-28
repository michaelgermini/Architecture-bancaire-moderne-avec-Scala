# 14.7. Gestion de la dette technique

## L'entretien continu : maintenir la qualité du code

La dette technique est inévitable dans tout projet logiciel. Dans un système bancaire, elle peut avoir des conséquences graves : bugs, vulnérabilités, difficultés de maintenance. Une gestion proactive de la dette technique permet de maintenir la qualité du code et d'éviter l'accumulation de problèmes.

### Identification de la dette technique

Identifier et cataloguer la dette technique :

```scala
package com.bank.technical.debt

import cats.effect.IO
import java.time.Instant

// Détecteur de dette technique
class TechnicalDebtDetector(
  codeAnalyzer: CodeAnalyzer,
  dependencyAnalyzer: DependencyAnalyzer
) {

  // Analyser le code pour identifier la dette technique
  def analyzeCodebase(): IO[TechnicalDebtReport] = {
    for {
      // Analyser le code
      codeIssues <- codeAnalyzer.analyze()
      
      // Analyser les dépendances
      dependencyIssues <- dependencyAnalyzer.analyze()
      
      // Calculer le score de dette technique
      debtScore <- calculateDebtScore(codeIssues, dependencyIssues)
      
    } yield TechnicalDebtReport(
      codeIssues = codeIssues,
      dependencyIssues = dependencyIssues,
      debtScore = debtScore,
      analyzedAt = Instant.now()
    )
  }

  // Identifier les problèmes de code
  def identifyCodeIssues(): IO[List[CodeIssue]] = {
    codeAnalyzer.analyze().map { analysis =>
      analysis.issues.filter(_.severity == IssueSeverity.High)
    }
  }

  // Identifier les dépendances obsolètes
  def identifyObsoleteDependencies(): IO[List[DependencyIssue]] = {
    dependencyAnalyzer.analyze().map { analysis =>
      analysis.dependencies.filter(_.isObsolete)
    }
  }

  private def calculateDebtScore(
    codeIssues: CodeAnalysis,
    dependencyIssues: DependencyAnalysis
  ): IO[DebtScore] = {
    IO {
      val codeScore = codeIssues.issues.map(_.severity.weight).sum
      val dependencyScore = dependencyIssues.dependencies.count(_.isObsolete) * 10
      
      DebtScore(
        total = codeScore + dependencyScore,
        codeDebt = codeScore,
        dependencyDebt = dependencyScore,
        level = determineDebtLevel(codeScore + dependencyScore)
      )
    }
  }

  private def determineDebtLevel(score: Int): DebtLevel = {
    if (score < 100) DebtLevel.Low
    else if (score < 500) DebtLevel.Medium
    else if (score < 1000) DebtLevel.High
    else DebtLevel.Critical
  }
}

case class TechnicalDebtReport(
  codeIssues: CodeAnalysis,
  dependencyIssues: DependencyAnalysis,
  debtScore: DebtScore,
  analyzedAt: Instant
)

case class CodeAnalysis(
  issues: List[CodeIssue],
  complexity: Double,
  testCoverage: Double
)

case class CodeIssue(
  file: String,
  line: Int,
  severity: IssueSeverity,
  category: IssueCategory,
  description: String,
  estimatedFixTime: Duration
)

sealed trait IssueSeverity {
  def weight: Int
}
object IssueSeverity {
  case object Low extends IssueSeverity { def weight = 1 }
  case object Medium extends IssueSeverity { def weight = 5 }
  case object High extends IssueSeverity { def weight = 10 }
  case object Critical extends IssueSeverity { def weight = 20 }
}

sealed trait IssueCategory
object IssueCategory {
  case object CodeSmell extends IssueCategory
  case object Security extends IssueCategory
  case object Performance extends IssueCategory
  case object Maintainability extends IssueCategory
  case object Testability extends IssueCategory
}

case class DependencyAnalysis(
  dependencies: List[DependencyIssue]
)

case class DependencyIssue(
  name: String,
  currentVersion: String,
  latestVersion: String,
  isObsolete: Boolean,
  securityVulnerabilities: List[SecurityVulnerability]
)

case class SecurityVulnerability(
  cve: String,
  severity: String,
  description: String
)

case class DebtScore(
  total: Int,
  codeDebt: Int,
  dependencyDebt: Int,
  level: DebtLevel
)

sealed trait DebtLevel
object DebtLevel {
  case object Low extends DebtLevel
  case object Medium extends DebtLevel
  case object High extends DebtLevel
  case object Critical extends DebtLevel
}
```

### Planification du remboursement

Planifier le remboursement de la dette technique :

```scala
package com.bank.technical.debt.repayment

import cats.effect.IO
import java.time.{Duration, Instant}

// Planificateur de remboursement
class DebtRepaymentPlanner(
  debtDetector: TechnicalDebtDetector,
  priorityCalculator: PriorityCalculator
) {

  // Créer un plan de remboursement
  def createRepaymentPlan(): IO[RepaymentPlan] = {
    for {
      // Analyser la dette
      debtReport <- debtDetector.analyzeCodebase()
      
      // Prioriser les problèmes
      prioritizedIssues <- priorityCalculator.prioritize(debtReport.codeIssues.issues)
      
      // Créer les sprints de remboursement
      sprints <- createSprints(prioritizedIssues)
      
    } yield RepaymentPlan(
      issues = prioritizedIssues,
      sprints = sprints,
      totalDuration = calculateTotalDuration(sprints),
      estimatedCost = calculateCost(sprints),
      createdAt = Instant.now()
    )
  }

  // Créer des sprints de remboursement
  private def createSprints(
    issues: List[PrioritizedIssue]
  ): IO[List[RepaymentSprint]] = {
    IO {
      val sprintCapacity = 40 // heures par sprint
      val sprints = scala.collection.mutable.ListBuffer[RepaymentSprint]()
      var remainingIssues = issues
      var sprintNumber = 1
      
      while (remainingIssues.nonEmpty) {
        val sprintIssues = scala.collection.mutable.ListBuffer[PrioritizedIssue]()
        var sprintHours = 0
        
        remainingIssues.foreach { issue =>
          if (sprintHours + issue.estimatedFixTime.toHours <= sprintCapacity) {
            sprintIssues += issue
            sprintHours += issue.estimatedFixTime.toHours
          }
        }
        
        if (sprintIssues.nonEmpty) {
          sprints += RepaymentSprint(
            number = sprintNumber,
            issues = sprintIssues.toList,
            estimatedHours = sprintHours,
            priority = sprintIssues.head.priority
          )
          
          remainingIssues = remainingIssues.filterNot(sprintIssues.contains)
          sprintNumber += 1
        } else {
          // Si aucun problème ne rentre, prendre le premier
          val firstIssue = remainingIssues.head
          sprints += RepaymentSprint(
            number = sprintNumber,
            issues = List(firstIssue),
            estimatedHours = firstIssue.estimatedFixTime.toHours.toInt,
            priority = firstIssue.priority
          )
          remainingIssues = remainingIssues.tail
          sprintNumber += 1
        }
      }
      
      sprints.toList
    }
  }

  private def calculateTotalDuration(sprints: List[RepaymentSprint]): Duration = {
    Duration.ofWeeks(sprints.size * 2) // 2 semaines par sprint
  }

  private def calculateCost(sprints: List[RepaymentSprint]): BigDecimal = {
    val totalHours = sprints.map(_.estimatedHours).sum
    BigDecimal(totalHours * 100) // 100€/heure
  }
}

case class RepaymentPlan(
  issues: List[PrioritizedIssue],
  sprints: List[RepaymentSprint],
  totalDuration: Duration,
  estimatedCost: BigDecimal,
  createdAt: Instant
)

case class PrioritizedIssue(
  issue: CodeIssue,
  priority: Priority,
  businessImpact: BusinessImpact
)

case class Priority(value: Int) extends AnyVal
object Priority {
  val Critical = Priority(1)
  val High = Priority(2)
  val Medium = Priority(3)
  val Low = Priority(4)
}

case class BusinessImpact(
  affectedUsers: Int,
  riskLevel: RiskLevel,
  costOfNotFixing: BigDecimal
)

case class RepaymentSprint(
  number: Int,
  issues: List[PrioritizedIssue],
  estimatedHours: Int,
  priority: Priority
)
```

### Prévention de la dette technique

Prévenir l'accumulation de dette technique :

```scala
package com.bank.technical.debt.prevention

import cats.effect.IO
import java.time.Instant

// Prévention de la dette technique
class DebtPrevention(
  codeReviewer: CodeReviewer,
  qualityGate: QualityGate,
  refactoringScheduler: RefactoringScheduler
) {

  // Vérifier le code avant merge
  def checkBeforeMerge(pullRequest: PullRequest): IO[ReviewResult] = {
    for {
      // Analyser le code
      analysis <- codeReviewer.analyze(pullRequest)
      
      // Vérifier les quality gates
      gateResult <- qualityGate.check(analysis)
      
      // Bloquer si nécessaire
      _ <- if (!gateResult.passed) {
        blockMerge(pullRequest, gateResult.reasons)
      } else {
        IO.unit
      }
      
    } yield ReviewResult(
      passed = gateResult.passed,
      issues = analysis.issues,
      recommendations = analysis.recommendations
    )
  }

  // Planifier le refactoring préventif
  def schedulePreventiveRefactoring(): IO[Unit] = {
    refactoringScheduler.schedule(
      RefactoringTask(
        description = "Refactor high-complexity methods",
        priority = Priority.Medium,
        estimatedDuration = Duration.ofHours(8)
      )
    )
  }

  // Bloquer un merge
  private def blockMerge(
    pullRequest: PullRequest,
    reasons: List[String]
  ): IO[Unit] = {
    IO {
      // Bloquer le merge avec les raisons
    }
  }
}

case class PullRequest(
  id: String,
  author: String,
  files: List[String],
  linesChanged: Int
)

case class ReviewResult(
  passed: Boolean,
  issues: List[CodeIssue],
  recommendations: List[String]
)

case class QualityGate(
  maxComplexity: Int = 10,
  minTestCoverage: Double = 0.8,
  maxDebtRatio: Double = 0.05
) {
  def check(analysis: CodeAnalysis): IO[QualityGateResult] = {
    IO {
      val complexityPassed = analysis.complexity <= maxComplexity
      val coveragePassed = analysis.testCoverage >= minTestCoverage
      val debtRatio = analysis.issues.size.toDouble / analysis.linesOfCode
      val debtPassed = debtRatio <= maxDebtRatio
      
      QualityGateResult(
        passed = complexityPassed && coveragePassed && debtPassed,
        reasons = List(
          if (!complexityPassed) Some("Complexity too high") else None,
          if (!coveragePassed) Some("Test coverage too low") else None,
          if (!debtPassed) Some("Debt ratio too high") else None
        ).flatten
      )
    }
  }
}

case class QualityGateResult(
  passed: Boolean,
  reasons: List[String]
)

case class RefactoringTask(
  description: String,
  priority: Priority,
  estimatedDuration: Duration
)
```

### Monitoring de la dette technique

Surveiller l'évolution de la dette technique :

```scala
package com.bank.technical.debt.monitoring

import cats.effect.IO
import cats.effect.Temporal
import java.time.Instant
import scala.concurrent.duration._

// Moniteur de dette technique
class DebtMonitor(
  debtDetector: TechnicalDebtDetector,
  metricsCollector: MetricsCollector
) {

  // Surveiller la dette technique
  def monitorDebt(): IO[Unit] = {
    def monitorLoop(): IO[Unit] = {
      for {
        // Analyser la dette
        report <- debtDetector.analyzeCodebase()
        
        // Enregistrer les métriques
        _ <- metricsCollector.record(
          DebtMetrics(
            totalDebt = report.debtScore.total,
            codeDebt = report.debtScore.codeDebt,
            dependencyDebt = report.debtScore.dependencyDebt,
            level = report.debtScore.level,
            timestamp = Instant.now()
          )
        )
        
        // Alerter si nécessaire
        _ <- if (report.debtScore.level == DebtLevel.Critical) {
          alertCriticalDebt(report)
        } else {
          IO.unit
        }
        
        // Attendre avant la prochaine analyse
        _ <- Temporal[IO].sleep(1.day)
        _ <- monitorLoop()
      } yield ()
    }
    monitorLoop()
  }

  // Alerter en cas de dette critique
  private def alertCriticalDebt(report: TechnicalDebtReport): IO[Unit] = {
    IO {
      alertManager.sendAlert(
        DebtAlert(
          level = AlertLevel.Critical,
          message = s"Technical debt has reached critical level: ${report.debtScore.total}",
          report = report,
          timestamp = Instant.now()
        )
      )
    }
  }
}

case class DebtMetrics(
  totalDebt: Int,
  codeDebt: Int,
  dependencyDebt: Int,
  level: DebtLevel,
  timestamp: Instant
)

case class DebtAlert(
  level: AlertLevel,
  message: String,
  report: TechnicalDebtReport,
  timestamp: Instant
)

sealed trait AlertLevel
object AlertLevel {
  case object Info extends AlertLevel
  case object Warning extends AlertLevel
  case object Critical extends AlertLevel
}
```

La gestion de la dette technique permet de maintenir la qualité du code dans un système bancaire, évitant l'accumulation de problèmes qui pourraient compromettre la sécurité et la maintenabilité.

