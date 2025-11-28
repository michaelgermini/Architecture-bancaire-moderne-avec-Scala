# 14.4. Agrégation de comptes et AI Advisors

## L'intelligence au service de la finance : conseillers virtuels et agrégation

L'Open Banking permet aux consommateurs d'agréger leurs comptes de multiples banques et d'utiliser des conseillers financiers alimentés par l'IA pour optimiser leurs finances. Ces services transforment les données bancaires brutes en insights actionnables, offrant une expérience financière personnalisée.

### Agrégation de comptes

Agréger les données de plusieurs banques pour une vue unifiée :

```scala
package com.bank.openbanking.aggregation

import akka.http.scaladsl.server.Route
import akka.http.scaladsl.server.Directives._
import cats.effect.IO
import cats.effect.unsafe.implicits.global
import java.time.Instant
import scala.concurrent.Future

// Service d'agrégation de comptes
class AccountAggregationService(
  openBankingClients: Map[String, OpenBankingClient],
  cache: AggregationCache
) {

  // Agrégation de comptes multi-banques
  def aggregateAccounts(userId: String): IO[AggregatedAccounts] = {
    for {
      // Récupérer les connexions bancaires de l'utilisateur
      bankConnections <- getUserBankConnections(userId)
      
      // Récupérer les comptes de chaque banque en parallèle
      accountsByBank <- bankConnections.traverse { connection =>
        fetchAccountsFromBank(connection)
      }
      
      // Fusionner tous les comptes
      allAccounts = accountsByBank.flatten
      
      // Calculer les totaux agrégés
      totals = calculateTotals(allAccounts)
      
      // Mettre en cache
      _ <- cache.store(userId, AggregatedAccounts(userId, allAccounts, totals))
      
    } yield AggregatedAccounts(userId, allAccounts, totals)
  }

  // Récupérer les comptes d'une banque
  private def fetchAccountsFromBank(
    connection: BankConnection
  ): IO[List[Account]] = {
    val client = openBankingClients.get(connection.bankId)
      .getOrElse(throw new BankClientNotFoundException(connection.bankId))
    
    client.getAccounts(connection.accessToken)
  }

  // Calculer les totaux
  private def calculateTotals(accounts: List[Account]): AccountTotals = {
    val balancesByCurrency = accounts.groupBy(_.currency).mapValues { accounts =>
      accounts.map(_.balance.amount).sum
    }
    
    AccountTotals(
      totalAccounts = accounts.size,
      totalBalance = balancesByCurrency,
      totalDebt = accounts.filter(_.accountType == AccountType.CreditCard)
        .map(_.balance.amount).sum,
      lastUpdated = Instant.now()
    )
  }

  // Synchroniser les comptes
  def syncAccounts(userId: String): IO[SyncResult] = {
    for {
      connections <- getUserBankConnections(userId)
      syncResults <- connections.traverse { connection =>
        syncBankAccounts(connection)
      }
    } yield SyncResult(
      userId = userId,
      banksSynced = syncResults.count(_.success),
      accountsUpdated = syncResults.map(_.accountsUpdated).sum,
      syncTime = Instant.now()
    )
  }

  private def syncBankAccounts(connection: BankConnection): IO[BankSyncResult] = {
    val client = openBankingClients.get(connection.bankId)
      .getOrElse(throw new BankClientNotFoundException(connection.bankId))
    
    for {
      accounts <- client.getAccounts(connection.accessToken)
      transactions <- accounts.traverse { account =>
        client.getTransactions(account.accountId, connection.accessToken)
      }
    } yield BankSyncResult(
      bankId = connection.bankId,
      success = true,
      accountsUpdated = accounts.size,
      transactionsUpdated = transactions.flatten.size
    )
  }

  private def getUserBankConnections(userId: String): IO[List[BankConnection]] = {
    IO {
      // Récupérer les connexions bancaires de l'utilisateur
      List(
        BankConnection(
          bankId = "bank1",
          accessToken = "token1",
          refreshToken = "refresh1",
          expiresAt = Instant.now().plusSeconds(3600)
        )
      )
    }
  }
}

case class BankConnection(
  bankId: String,
  accessToken: String,
  refreshToken: String,
  expiresAt: Instant
)

case class AggregatedAccounts(
  userId: String,
  accounts: List[Account],
  totals: AccountTotals
)

case class AccountTotals(
  totalAccounts: Int,
  totalBalance: Map[String, BigDecimal],
  totalDebt: BigDecimal,
  lastUpdated: Instant
)

case class SyncResult(
  userId: String,
  banksSynced: Int,
  accountsUpdated: Int,
  syncTime: Instant
)

case class BankSyncResult(
  bankId: String,
  success: Boolean,
  accountsUpdated: Int,
  transactionsUpdated: Int
)

class BankClientNotFoundException(bankId: String) extends Exception(s"Bank client not found: $bankId")
```

### Conseiller financier IA

Un conseiller financier alimenté par l'IA pour analyser les finances :

```scala
package com.bank.openbanking.aiadvisor

import cats.effect.IO
import org.apache.spark.ml.PipelineModel
import org.apache.spark.sql.DataFrame
import java.time.{Instant, LocalDate}

// Conseiller financier IA
class AIFinancialAdvisor(
  spendingAnalyzer: SpendingAnalyzer,
  budgetPlanner: BudgetPlanner,
  investmentAdvisor: InvestmentAdvisor,
  riskAnalyzer: RiskAnalyzer
) {

  // Analyser la situation financière
  def analyzeFinancialSituation(
    userId: String,
    accounts: AggregatedAccounts
  ): IO[FinancialAnalysis] = {
    for {
      // Analyser les dépenses
      spendingAnalysis <- spendingAnalyzer.analyze(accounts)
      
      // Planifier le budget
      budgetPlan <- budgetPlanner.createPlan(accounts, spendingAnalysis)
      
      // Recommander des investissements
      investmentRecommendations <- investmentAdvisor.recommend(accounts)
      
      // Analyser les risques
      riskAnalysis <- riskAnalyzer.analyze(accounts)
      
      // Générer des insights
      insights <- generateInsights(spendingAnalysis, budgetPlan, riskAnalysis)
      
    } yield FinancialAnalysis(
      userId = userId,
      spendingAnalysis = spendingAnalysis,
      budgetPlan = budgetPlan,
      investmentRecommendations = investmentRecommendations,
      riskAnalysis = riskAnalysis,
      insights = insights,
      generatedAt = Instant.now()
    )
  }

  // Générer des insights personnalisés
  private def generateInsights(
    spending: SpendingAnalysis,
    budget: BudgetPlan,
    risk: RiskAnalysis
  ): IO[List[Insight]] = {
    IO {
      val insights = scala.collection.mutable.ListBuffer[Insight]()
      
      // Insight sur les dépenses
      if (spending.monthlySpending > spending.monthlyIncome * 0.9) {
        insights += Insight(
          category = InsightCategory.Spending,
          severity = InsightSeverity.High,
          title = "High spending ratio",
          description = s"Your spending represents ${(spending.monthlySpending / spending.monthlyIncome * 100).toInt}% of your income",
          recommendation = "Consider reducing discretionary spending"
        )
      }
      
      // Insight sur l'épargne
      val savingsRate = (spending.monthlyIncome - spending.monthlySpending) / spending.monthlyIncome
      if (savingsRate < 0.1) {
        insights += Insight(
          category = InsightCategory.Savings,
          severity = InsightSeverity.Medium,
          title = "Low savings rate",
          description = s"Your savings rate is ${(savingsRate * 100).toInt}%",
          recommendation = "Aim for at least 20% savings rate"
        )
      }
      
      // Insight sur les risques
      if (risk.overallRisk > 0.7) {
        insights += Insight(
          category = InsightCategory.Risk,
          severity = InsightSeverity.High,
          title = "High financial risk",
          description = "Your financial situation shows high risk indicators",
          recommendation = "Build emergency fund and reduce debt"
        )
      }
      
      insights.toList
    }
  }

  // Recommander des actions
  def recommendActions(
    analysis: FinancialAnalysis
  ): IO[List[Action]] = {
    IO {
      val actions = scala.collection.mutable.ListBuffer[Action]()
      
      // Actions basées sur l'analyse
      if (analysis.spendingAnalysis.monthlySpending > analysis.spendingAnalysis.monthlyIncome) {
        actions += Action(
          priority = ActionPriority.High,
          category = ActionCategory.ReduceSpending,
          description = "Reduce monthly spending",
          estimatedImpact = "Save €500/month",
          difficulty = ActionDifficulty.Medium
        )
      }
      
      if (analysis.riskAnalysis.emergencyFundMonths < 3) {
        actions += Action(
          priority = ActionPriority.High,
          category = ActionCategory.BuildEmergencyFund,
          description = "Build emergency fund",
          estimatedImpact = "3 months of expenses",
          difficulty = ActionDifficulty.Low
        )
      }
      
      actions.toList.sortBy(_.priority.value)
    }
  }
}

case class FinancialAnalysis(
  userId: String,
  spendingAnalysis: SpendingAnalysis,
  budgetPlan: BudgetPlan,
  investmentRecommendations: List[InvestmentRecommendation],
  riskAnalysis: RiskAnalysis,
  insights: List[Insight],
  generatedAt: Instant
)

case class SpendingAnalysis(
  monthlyIncome: BigDecimal,
  monthlySpending: BigDecimal,
  spendingByCategory: Map[String, BigDecimal],
  trends: List[SpendingTrend]
)

case class SpendingTrend(
  category: String,
  direction: TrendDirection,
  changePercent: Double
)

sealed trait TrendDirection
object TrendDirection {
  case object Increasing extends TrendDirection
  case object Decreasing extends TrendDirection
  case object Stable extends TrendDirection
}

case class BudgetPlan(
  monthlyBudget: Map[String, BigDecimal],
  savingsGoal: BigDecimal,
  targetDate: LocalDate
)

case class InvestmentRecommendation(
  type: InvestmentType,
  amount: BigDecimal,
  riskLevel: RiskLevel,
  expectedReturn: Double,
  rationale: String
)

sealed trait InvestmentType
object InvestmentType {
  case object Stocks extends InvestmentType
  case object Bonds extends InvestmentType
  case object ETFs extends InvestmentType
  case object SavingsAccount extends InvestmentType
}

case class RiskAnalysis(
  overallRisk: Double,
  debtToIncomeRatio: Double,
  emergencyFundMonths: Double,
  creditScore: Option[Int]
)

case class Insight(
  category: InsightCategory,
  severity: InsightSeverity,
  title: String,
  description: String,
  recommendation: String
)

sealed trait InsightCategory
object InsightCategory {
  case object Spending extends InsightCategory
  case object Savings extends InsightCategory
  case object Risk extends InsightCategory
  case object Investment extends InsightCategory
}

sealed trait InsightSeverity
object InsightSeverity {
  case object Low extends InsightSeverity
  case object Medium extends InsightSeverity
  case object High extends InsightSeverity
}

case class Action(
  priority: ActionPriority,
  category: ActionCategory,
  description: String,
  estimatedImpact: String,
  difficulty: ActionDifficulty
)

case class ActionPriority(value: Int) extends AnyVal
object ActionPriority {
  val High = ActionPriority(1)
  val Medium = ActionPriority(2)
  val Low = ActionPriority(3)
}

sealed trait ActionCategory
object ActionCategory {
  case object ReduceSpending extends ActionCategory
  case object BuildEmergencyFund extends ActionCategory
  case object PayOffDebt extends ActionCategory
  case object Invest extends ActionCategory
}

sealed trait ActionDifficulty
object ActionDifficulty {
  case object Low extends ActionDifficulty
  case object Medium extends ActionDifficulty
  case object High extends ActionDifficulty
}
```

### Analyseur de dépenses avec ML

Utiliser le Machine Learning pour analyser les dépenses :

```scala
package com.bank.openbanking.aiadvisor.spending

import org.apache.spark.ml.{Pipeline, PipelineModel}
import org.apache.spark.ml.clustering.KMeans
import org.apache.spark.ml.feature.{VectorAssembler, StandardScaler}
import org.apache.spark.sql.{DataFrame, SparkSession}
import cats.effect.IO

// Analyseur de dépenses avec ML
class SpendingAnalyzer(
  spark: SparkSession
) {

  private var model: Option[PipelineModel] = None

  // Analyser les dépenses
  def analyze(accounts: AggregatedAccounts): IO[SpendingAnalysis] = {
    for {
      // Préparer les données
      transactionsDF <- prepareTransactionsData(accounts)
      
      // Analyser avec ML
      spendingPatterns <- analyzeSpendingPatterns(transactionsDF)
      
      // Calculer les statistiques
      monthlyIncome = calculateMonthlyIncome(accounts)
      monthlySpending = calculateMonthlySpending(accounts)
      spendingByCategory = groupByCategory(accounts)
      trends = analyzeTrends(accounts)
      
    } yield SpendingAnalysis(
      monthlyIncome = monthlyIncome,
      monthlySpending = monthlySpending,
      spendingByCategory = spendingByCategory,
      trends = trends
    )
  }

  // Analyser les patterns de dépenses avec clustering
  private def analyzeSpendingPatterns(transactionsDF: DataFrame): IO[List[SpendingPattern]] = {
    IO {
      // Features pour le clustering
      val assembler = new VectorAssembler()
        .setInputCols(Array("amount", "dayOfWeek", "dayOfMonth", "category"))
        .setOutputCol("features")
      
      val scaler = new StandardScaler()
        .setInputCol("features")
        .setOutputCol("scaledFeatures")
      
      val kmeans = new KMeans()
        .setK(5)
        .setFeaturesCol("scaledFeatures")
        .setPredictionCol("cluster")
      
      val pipeline = new Pipeline()
        .setStages(Array(assembler, scaler, kmeans))
      
      val model = pipeline.fit(transactionsDF)
      val predictions = model.transform(transactionsDF)
      
      // Extraire les patterns
      extractPatterns(predictions)
    }
  }

  private def prepareTransactionsData(accounts: AggregatedAccounts): IO[DataFrame] = {
    IO {
      // Convertir les transactions en DataFrame
      val transactions = accounts.accounts.flatMap(_.transactions)
      import spark.implicits._
      transactions.toDF()
    }
  }

  private def calculateMonthlyIncome(accounts: AggregatedAccounts): BigDecimal = {
    // Calculer le revenu mensuel moyen
    accounts.accounts
      .filter(_.accountType == AccountType.Savings)
      .flatMap(_.transactions)
      .filter(_.creditDebitIndicator == CreditDebitIndicator.Credit)
      .map(_.amount.amount)
      .sum / 12 // Moyenne mensuelle
  }

  private def calculateMonthlySpending(accounts: AggregatedAccounts): BigDecimal = {
    // Calculer les dépenses mensuelles moyennes
    accounts.accounts
      .flatMap(_.transactions)
      .filter(_.creditDebitIndicator == CreditDebitIndicator.Debit)
      .map(_.amount.amount)
      .sum / 12
  }

  private def groupByCategory(accounts: AggregatedAccounts): Map[String, BigDecimal] = {
    accounts.accounts
      .flatMap(_.transactions)
      .filter(_.creditDebitIndicator == CreditDebitIndicator.Debit)
      .groupBy(_.merchantDetails.flatMap(_.merchantCategoryCode).getOrElse("Other"))
      .mapValues(_.map(_.amount.amount).sum)
  }

  private def analyzeTrends(accounts: AggregatedAccounts): List[SpendingTrend] = {
    // Analyser les tendances de dépenses
    Nil // Simplifié
  }

  private def extractPatterns(predictions: DataFrame): List[SpendingPattern] = {
    // Extraire les patterns de dépenses
    Nil // Simplifié
  }
}

case class SpendingPattern(
  cluster: Int,
  averageAmount: BigDecimal,
  typicalCategories: List[String],
  typicalDays: List[Int]
)
```

L'agrégation de comptes et les conseillers IA transforment les données Open Banking en outils puissants pour la gestion financière personnelle, offrant des insights et recommandations personnalisées.

