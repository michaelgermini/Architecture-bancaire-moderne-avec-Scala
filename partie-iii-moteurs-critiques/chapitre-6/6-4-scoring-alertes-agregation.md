# 6.4. Scoring, alertes et agrégation

## Le système nerveux du risque : détecter et réagir en temps réel

Dans un système bancaire moderne, la gestion du risque ne se limite pas au calcul de métriques isolées. Elle nécessite un système intégré de scoring, d'alertes et d'agrégation qui transforme les données brutes en signaux actionnables, permettant aux équipes de risque de prendre des décisions éclairées en temps réel.

### Système de scoring de risque

Le scoring de risque attribue une note numérique à chaque entité (compte, portefeuille, transaction) pour faciliter la comparaison et la prise de décision :

```scala
package com.bank.risk.scoring

import cats.effect.IO
import cats.implicits._
import java.time.Instant

// Score de risque normalisé entre 0 et 1000
case class RiskScore(
  entityId: String,
  entityType: EntityType,
  score: Int, // 0 (sans risque) à 1000 (risque maximal)
  components: Map[String, ComponentScore],
  calculatedAt: Instant,
  validUntil: Instant
) {
  def riskLevel: RiskLevel = {
    if (score < 200) RiskLevel.Low
    else if (score < 500) RiskLevel.Medium
    else if (score < 800) RiskLevel.High
    else RiskLevel.Critical
  }

  def isActionable: Boolean = riskLevel == RiskLevel.High || riskLevel == RiskLevel.Critical
}

sealed trait EntityType
object EntityType {
  case object Account extends EntityType
  case object Portfolio extends EntityType
  case object Transaction extends EntityType
  case object Client extends EntityType
}

sealed trait RiskLevel
object RiskLevel {
  case object Low extends RiskLevel
  case object Medium extends RiskLevel
  case object High extends RiskLevel
  case object Critical extends RiskLevel
}

case class ComponentScore(
  componentName: String,
  score: Int,
  weight: Double,
  contribution: Int // score * weight
)

// Calculateur de score de risque
class RiskScoreCalculator(
  varCalculator: VaRCalculator,
  creditScoreCalculator: CreditScoreCalculator,
  liquidityScoreCalculator: LiquidityScoreCalculator,
  concentrationScoreCalculator: ConcentrationScoreCalculator
) {

  def calculateAccountRiskScore(
    account: BankAccount,
    marketData: MarketDataProvider,
    historicalData: HistoricalDataProvider
  ): IO[RiskScore] = {
    for {
      varScore <- calculateVaRScore(account, marketData, historicalData)
      creditScore <- calculateCreditScore(account)
      liquidityScore <- calculateLiquidityScore(account, marketData)
      concentrationScore <- calculateConcentrationScore(account)
      
      components = Map(
        "VaR" -> ComponentScore("VaR", varScore, 0.3, (varScore * 0.3).toInt),
        "Credit" -> ComponentScore("Credit", creditScore, 0.25, (creditScore * 0.25).toInt),
        "Liquidity" -> ComponentScore("Liquidity", liquidityScore, 0.25, (liquidityScore * 0.25).toInt),
        "Concentration" -> ComponentScore("Concentration", concentrationScore, 0.2, (concentrationScore * 0.2).toInt)
      )
      
      totalScore = components.values.map(_.contribution).sum
      
    } yield RiskScore(
      entityId = account.id.value,
      entityType = EntityType.Account,
      score = Math.min(1000, totalScore),
      components = components,
      calculatedAt = Instant.now(),
      validUntil = Instant.now().plusHours(1)
    )
  }

  def calculatePortfolioRiskScore(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): IO[RiskScore] = {
    for {
      varScore <- calculatePortfolioVaRScore(portfolio, marketData)
      concentrationScore <- calculatePortfolioConcentrationScore(portfolio, marketData)
      leverageScore <- calculateLeverageScore(portfolio, marketData)
      
      components = Map(
        "VaR" -> ComponentScore("VaR", varScore, 0.4, (varScore * 0.4).toInt),
        "Concentration" -> ComponentScore("Concentration", concentrationScore, 0.3, (concentrationScore * 0.3).toInt),
        "Leverage" -> ComponentScore("Leverage", leverageScore, 0.3, (leverageScore * 0.3).toInt)
      )
      
      totalScore = components.values.map(_.contribution).sum
      
    } yield RiskScore(
      entityId = portfolio.id.value,
      entityType = EntityType.Portfolio,
      score = Math.min(1000, totalScore),
      components = components,
      calculatedAt = Instant.now(),
      validUntil = Instant.now().plusHours(1)
    )
  }

  private def calculateVaRScore(
    account: BankAccount,
    marketData: MarketDataProvider,
    historicalData: HistoricalDataProvider
  ): IO[Int] = {
    for {
      var95 <- varCalculator.calculateVaR(account, 0.95, 1, marketData, historicalData)
      var99 <- varCalculator.calculateVaR(account, 0.99, 1, marketData, historicalData)
      
      // Normaliser le VaR en score 0-1000
      // Score basé sur le pourcentage du capital à risque
      accountValue = account.balance.amount
      var95Percent = if (accountValue > 0) (var95 / accountValue) * 100 else 0
      var99Percent = if (accountValue > 0) (var99 / accountValue) * 100 else 0
      
      // Score combiné avec poids pour VaR 99%
      score = Math.min(1000, (var95Percent * 0.4 + var99Percent * 0.6).toInt * 10)
    } yield score
  }

  private def calculateCreditScore(account: BankAccount): IO[Int] = {
    creditScoreCalculator.calculate(account.clientId).map { creditRating =>
      // Convertir rating en score 0-1000
      creditRating match {
        case CreditRating.AAA => 0
        case CreditRating.AA => 100
        case CreditRating.A => 200
        case CreditRating.BBB => 400
        case CreditRating.BB => 600
        case CreditRating.B => 750
        case CreditRating.CCC => 900
        case CreditRating.CC => 950
        case CreditRating.C => 1000
        case CreditRating.D => 1000
      }
    }
  }

  private def calculateLiquidityScore(
    account: BankAccount,
    marketData: MarketDataProvider
  ): IO[Int] = {
    liquidityScoreCalculator.calculate(account, marketData).map { liquidityRatio =>
      // Score basé sur le ratio de liquidité
      // Plus le ratio est faible, plus le score est élevé
      if (liquidityRatio > 0.8) 0
      else if (liquidityRatio > 0.6) 200
      else if (liquidityRatio > 0.4) 400
      else if (liquidityRatio > 0.2) 600
      else if (liquidityRatio > 0.1) 800
      else 1000
    }
  }

  private def calculateConcentrationScore(account: BankAccount): IO[Int] = {
    // Calcul simplifié de la concentration
    // Dans un vrai système, cela analyserait la diversification
    IO.pure(300) // Valeur par défaut
  }

  private def calculatePortfolioVaRScore(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): IO[Int] = {
    IO {
      val varValue = portfolio.calculateVaR(marketData, 0.95, 1)
      val portfolioValue = portfolio.totalValue(marketData)
      val varPercent = if (portfolioValue > 0) (varValue / portfolioValue) * 100 else 0
      Math.min(1000, (varPercent * 10).toInt)
    }
  }

  private def calculatePortfolioConcentrationScore(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): IO[Int] = {
    IO {
      val totalValue = portfolio.totalValue(marketData)
      val maxPositionValue = portfolio.positions.values.map { position =>
        val price = marketData.getPrice(position.instrument.id).getOrElse(BigDecimal(0))
        position.quantity * price
      }.maxOption.getOrElse(BigDecimal(0))
      
      val concentrationRatio = if (totalValue > 0) maxPositionValue / totalValue else 0
      
      // Score basé sur la concentration
      if (concentrationRatio > 0.5) 800
      else if (concentrationRatio > 0.3) 600
      else if (concentrationRatio > 0.2) 400
      else if (concentrationRatio > 0.1) 200
      else 0
    }
  }

  private def calculateLeverageScore(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): IO[Int] = {
    IO {
      val totalValue = portfolio.totalValue(marketData)
      val cashValue = portfolio.cashBalance.amount
      val leverage = if (cashValue > 0) totalValue / cashValue else BigDecimal(0)
      
      // Score basé sur le levier
      if (leverage > 10) 1000
      else if (leverage > 5) 800
      else if (leverage > 3) 600
      else if (leverage > 2) 400
      else if (leverage > 1.5) 200
      else 0
    }
  }
}
```

### Système d'alertes

Les alertes déclenchent des actions automatiques ou notifient les équipes lorsque des seuils de risque sont dépassés :

```scala
package com.bank.risk.alerts

import akka.actor.typed.{ActorRef, Behavior}
import akka.actor.typed.scaladsl.Behaviors
import cats.effect.IO
import java.time.Instant

// Types d'alertes
sealed trait AlertSeverity
object AlertSeverity {
  case object Info extends AlertSeverity
  case object Warning extends AlertSeverity
  case object Critical extends AlertSeverity
  case object Emergency extends AlertSeverity
}

case class RiskAlert(
  id: AlertId,
  entityId: String,
  entityType: EntityType,
  alertType: AlertType,
  severity: AlertSeverity,
  message: String,
  riskScore: Option[RiskScore],
  threshold: Option[Threshold],
  currentValue: BigDecimal,
  triggeredAt: Instant,
  acknowledgedAt: Option[Instant] = None,
  resolvedAt: Option[Instant] = None
) {
  def isActive: Boolean = resolvedAt.isEmpty
  def isAcknowledged: Boolean = acknowledgedAt.isDefined
}

case class AlertId(value: String) extends AnyVal

sealed trait AlertType
object AlertType {
  case object VaRBreach extends AlertType
  case object CreditLimitExceeded extends AlertType
  case object LiquidityCrisis extends AlertType
  case object ConcentrationRisk extends AlertType
  case object LeverageLimit extends AlertType
  case object UnusualActivity extends AlertType
}

case class Threshold(
  thresholdType: ThresholdType,
  value: BigDecimal,
  operator: ThresholdOperator
)

sealed trait ThresholdType
object ThresholdType {
  case object Absolute extends ThresholdType
  case object Percentage extends ThresholdType
  case object Score extends ThresholdType
}

sealed trait ThresholdOperator
object ThresholdOperator {
  case object GreaterThan extends ThresholdOperator
  case object LessThan extends ThresholdOperator
  case object Equal extends ThresholdOperator
}

// Évaluateur d'alertes
class AlertEvaluator(
  riskScoreCalculator: RiskScoreCalculator,
  alertRepository: AlertRepository,
  notificationService: NotificationService
) {

  def evaluateRiskScore(riskScore: RiskScore): IO[List[RiskAlert]] = {
    val alerts = scala.collection.mutable.ListBuffer[RiskAlert]()
    
    // Vérifier les seuils de score global
    riskScore.riskLevel match {
      case RiskLevel.Critical =>
        alerts += createAlert(
          riskScore.entityId,
          riskScore.entityType,
          AlertType.VaRBreach,
          AlertSeverity.Critical,
          s"Critical risk score: ${riskScore.score}",
          Some(riskScore),
          None,
          BigDecimal(riskScore.score)
        )
      case RiskLevel.High =>
        alerts += createAlert(
          riskScore.entityId,
          riskScore.entityType,
          AlertType.VaRBreach,
          AlertSeverity.Warning,
          s"High risk score: ${riskScore.score}",
          Some(riskScore),
          None,
          BigDecimal(riskScore.score)
        )
      case _ => // Pas d'alerte pour Low/Medium
    }

    // Vérifier les composants individuels
    riskScore.components.foreach { case (name, component) =>
      if (component.score > 700) {
        alerts += createAlert(
          riskScore.entityId,
          riskScore.entityType,
          AlertType.VaRBreach, // Type générique, devrait être spécifique au composant
          AlertSeverity.Warning,
          s"High ${name} component score: ${component.score}",
          Some(riskScore),
          Some(Threshold(ThresholdType.Score, BigDecimal(700), ThresholdOperator.GreaterThan)),
          BigDecimal(component.score)
        )
      }
    }

    val alertList = alerts.toList
    alertList.traverse(alertRepository.save) *> 
    alertList.traverse(notificationService.send) *>
    IO.pure(alertList)
  }

  def evaluateThreshold(
    entityId: String,
    entityType: EntityType,
    threshold: Threshold,
    currentValue: BigDecimal
  ): IO[Option[RiskAlert]] = {
    val shouldAlert = threshold.operator match {
      case ThresholdOperator.GreaterThan => currentValue > threshold.value
      case ThresholdOperator.LessThan => currentValue < threshold.value
      case ThresholdOperator.Equal => currentValue == threshold.value
    }

    if (shouldAlert) {
      val severity = if (Math.abs(currentValue - threshold.value) / threshold.value > 0.2) {
        AlertSeverity.Critical
      } else {
        AlertSeverity.Warning
      }

      val alert = createAlert(
        entityId,
        entityType,
        AlertType.VaRBreach, // Devrait être déterminé par le contexte
        severity,
        s"Threshold breached: $currentValue ${threshold.operator} ${threshold.value}",
        None,
        Some(threshold),
        currentValue
      )

      alertRepository.save(alert) *>
      notificationService.send(alert) *>
      IO.pure(Some(alert))
    } else {
      IO.pure(None)
    }
  }

  private def createAlert(
    entityId: String,
    entityType: EntityType,
    alertType: AlertType,
    severity: AlertSeverity,
    message: String,
    riskScore: Option[RiskScore],
    threshold: Option[Threshold],
    currentValue: BigDecimal
  ): RiskAlert = {
    RiskAlert(
      id = AlertId(java.util.UUID.randomUUID().toString),
      entityId = entityId,
      entityType = entityType,
      alertType = alertType,
      severity = severity,
      message = message,
      riskScore = riskScore,
      threshold = threshold,
      currentValue = currentValue,
      triggeredAt = Instant.now()
    )
  }
}

// Service de notification
trait NotificationService {
  def send(alert: RiskAlert): IO[Unit]
}

class MultiChannelNotificationService(
  emailService: EmailNotificationService,
  smsService: SmsNotificationService,
  slackService: SlackNotificationService,
  pagerDutyService: PagerDutyService
) extends NotificationService {

  def send(alert: RiskAlert): IO[Unit] = {
    alert.severity match {
      case AlertSeverity.Emergency =>
        // Tous les canaux pour les urgences
        pagerDutyService.send(alert) *>
        smsService.send(alert) *>
        slackService.send(alert) *>
        emailService.send(alert)
      
      case AlertSeverity.Critical =>
        // PagerDuty + Slack + Email
        pagerDutyService.send(alert) *>
        slackService.send(alert) *>
        emailService.send(alert)
      
      case AlertSeverity.Warning =>
        // Slack + Email
        slackService.send(alert) *>
        emailService.send(alert)
      
      case AlertSeverity.Info =>
        // Email uniquement
        emailService.send(alert)
    }
  }
}
```

### Agrégation de risques

L'agrégation permet de consolider les risques à différents niveaux (compte, client, portefeuille, institution) :

```scala
package com.bank.risk.aggregation

import cats.effect.IO
import cats.implicits._
import scala.collection.immutable.TreeMap

// Agrégation de risques
case class AggregatedRisk(
  aggregationLevel: AggregationLevel,
  entityId: String,
  totalRiskScore: Int,
  componentScores: Map[String, Int],
  riskDistribution: Map[RiskLevel, Int], // Nombre d'entités par niveau
  topRisks: List[RiskScore],
  calculatedAt: Instant
)

sealed trait AggregationLevel
object AggregationLevel {
  case object Account extends AggregationLevel
  case object Client extends AggregationLevel
  case object Portfolio extends AggregationLevel
  case object Institution extends AggregationLevel
}

class RiskAggregator(
  riskScoreCalculator: RiskScoreCalculator,
  riskScoreRepository: RiskScoreRepository
) {

  def aggregateClientRisk(
    clientId: ClientId,
    accounts: List[BankAccount],
    portfolios: List[Portfolio]
  ): IO[AggregatedRisk] = {
    for {
      accountScores <- accounts.traverse { account =>
        riskScoreCalculator.calculateAccountRiskScore(account, marketData, historicalData)
      }
      
      portfolioScores <- portfolios.traverse { portfolio =>
        riskScoreCalculator.calculatePortfolioRiskScore(portfolio, marketData)
      }
      
      allScores = accountScores ++ portfolioScores
      
      // Agrégation pondérée
      totalScore = calculateWeightedScore(allScores)
      
      // Distribution par niveau de risque
      riskDistribution = allScores.groupBy(_.riskLevel).mapValues(_.size)
      
      // Top 10 risques
      topRisks = allScores.sortBy(-_.score).take(10)
      
      // Agrégation des composants
      componentScores = aggregateComponents(allScores)
      
    } yield AggregatedRisk(
      aggregationLevel = AggregationLevel.Client,
      entityId = clientId.value,
      totalRiskScore = totalScore,
      componentScores = componentScores,
      riskDistribution = riskDistribution,
      topRisks = topRisks,
      calculatedAt = Instant.now()
    )
  }

  def aggregateInstitutionRisk(
    clients: List[ClientId],
    marketData: MarketDataProvider
  ): IO[AggregatedRisk] = {
    for {
      clientRisks <- clients.traverse { clientId =>
        for {
          accounts <- accountRepository.getByClient(clientId)
          portfolios <- portfolioRepository.getByClient(clientId)
          aggregated <- aggregateClientRisk(clientId, accounts, portfolios)
        } yield aggregated
      }
      
      // Agrégation au niveau institution
      totalScore = calculateWeightedScore(clientRisks.map(_.totalRiskScore))
      riskDistribution = clientRisks.flatMap(_.riskDistribution).groupBy(_._1).mapValues(_.map(_._2).sum)
      topRisks = clientRisks.flatMap(_.topRisks).sortBy(-_.score).take(20)
      componentScores = aggregateComponents(clientRisks.flatMap(_.componentScores))
      
    } yield AggregatedRisk(
      aggregationLevel = AggregationLevel.Institution,
      entityId = "INSTITUTION",
      totalRiskScore = totalScore,
      componentScores = componentScores,
      riskDistribution = riskDistribution,
      topRisks = topRisks,
      calculatedAt = Instant.now()
    )
  }

  private def calculateWeightedScore(scores: List[RiskScore]): Int = {
    if (scores.isEmpty) 0
    else {
      // Moyenne pondérée par l'importance de l'entité
      val totalWeight = scores.map(score => getEntityWeight(score.entityType)).sum
      val weightedSum = scores.map { score =>
        score.score * getEntityWeight(score.entityType)
      }.sum
      (weightedSum / totalWeight).toInt
    }
  }

  private def getEntityWeight(entityType: EntityType): Double = {
    entityType match {
      case EntityType.Portfolio => 2.0
      case EntityType.Account => 1.0
      case EntityType.Client => 1.5
      case EntityType.Transaction => 0.5
    }
  }

  private def aggregateComponents(scores: List[RiskScore]): Map[String, Int] = {
    val allComponents = scores.flatMap(_.components.keys).distinct
    allComponents.map { componentName =>
      val componentScores = scores.flatMap(_.components.get(componentName).map(_.score))
      val averageScore = if (componentScores.nonEmpty) {
        componentScores.sum / componentScores.size
      } else {
        0
      }
      componentName -> averageScore
    }.toMap
  }
}
```

### Dashboard et visualisation

```scala
package com.bank.risk.dashboard

import akka.http.scaladsl.server.Route
import akka.http.scaladsl.server.Directives._

class RiskDashboardAPI(
  riskAggregator: RiskAggregator,
  alertRepository: AlertRepository
) {

  val routes: Route = {
    pathPrefix("api" / "risk") {
      path("dashboard" / "client" / Segment) { clientId =>
        get {
          complete {
            riskAggregator.aggregateClientRisk(
              ClientId(clientId),
              accounts = Nil, // Récupérer depuis le repository
              portfolios = Nil
            ).map(aggregatedRisk => 
              DashboardResponse(
                totalRiskScore = aggregatedRisk.totalRiskScore,
                riskLevel = getRiskLevel(aggregatedRisk.totalRiskScore),
                topRisks = aggregatedRisk.topRisks.take(5),
                activeAlerts = Nil, // Récupérer depuis alertRepository
                riskDistribution = aggregatedRisk.riskDistribution
              )
            )
          }
        }
      } ~
      path("alerts" / "active") {
        get {
          complete {
            alertRepository.getActiveAlerts().map(_.map(alertToResponse))
          }
        }
      }
    }
  }

  private def getRiskLevel(score: Int): String = {
    if (score < 200) "LOW"
    else if (score < 500) "MEDIUM"
    else if (score < 800) "HIGH"
    else "CRITICAL"
  }

  private def alertToResponse(alert: RiskAlert): AlertResponse = {
    AlertResponse(
      id = alert.id.value,
      entityId = alert.entityId,
      severity = alert.severity.toString,
      message = alert.message,
      triggeredAt = alert.triggeredAt.toString,
      isAcknowledged = alert.isAcknowledged
    )
  }
}

case class DashboardResponse(
  totalRiskScore: Int,
  riskLevel: String,
  topRisks: List[RiskScore],
  activeAlerts: List[AlertResponse],
  riskDistribution: Map[RiskLevel, Int]
)

case class AlertResponse(
  id: String,
  entityId: String,
  severity: String,
  message: String,
  triggeredAt: String,
  isAcknowledged: Boolean
)
```

Le système de scoring, d'alertes et d'agrégation transforme les données de risque brutes en informations actionnables, permettant une gestion proactive du risque dans les systèmes bancaires modernes.

