# 12.3. Load testing avec Gatling

## Tester sous la pression : valider les performances avant la production

Dans un système bancaire, les performances ne sont pas négociables. Un système qui fonctionne parfaitement avec 100 utilisateurs peut s'effondrer sous la charge de 10 000 utilisateurs simultanés. Gatling permet de simuler des charges réalistes et d'identifier les goulots d'étranglement avant qu'ils n'affectent les utilisateurs réels.

### Configuration de Gatling

Gatling est un framework de test de charge écrit en Scala, parfaitement adapté pour tester les systèmes bancaires :

```scala
package com.bank.performance.gatling

import io.gatling.core.Predef._
import io.gatling.http.Predef._
import scala.concurrent.duration._

// Configuration de base pour les tests bancaires
class BankingSimulation extends Simulation {

  // Configuration HTTP
  val httpProtocol = http
    .baseUrl("https://api.bank.com")
    .acceptHeader("application/json")
    .acceptEncodingHeader("gzip, deflate")
    .acceptLanguageHeader("en-US,en;q=0.9")
    .userAgentHeader("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")
    .shareConnections

  // Headers d'authentification
  val authHeaders = Map(
    "Authorization" -> "Bearer ${accessToken}",
    "Content-Type" -> "application/json"
  )

  // Scénario : Consultation de compte
  val viewAccountScenario = scenario("View Account")
    .exec(
      http("Login")
        .post("/api/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .check(status.is(200))
        .check(jsonPath("$.accessToken").saveAs("accessToken"))
    )
    .pause(1)
    .exec(
      http("Get Account")
        .get("/api/accounts/${accountId}")
        .headers(authHeaders)
        .check(status.is(200))
        .check(jsonPath("$.balance").exists)
    )
    .pause(2, 5)

  // Scénario : Création de transaction
  val createTransactionScenario = scenario("Create Transaction")
    .exec(
      http("Login")
        .post("/api/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .check(status.is(200))
        .check(jsonPath("$.accessToken").saveAs("accessToken"))
    )
    .pause(1)
    .exec(
      http("Create Transaction")
        .post("/api/transactions")
        .headers(authHeaders)
        .body(ElFileBody("transaction.json"))
        .check(status.is(201))
        .check(jsonPath("$.id").saveAs("transactionId"))
    )
    .pause(1)
    .exec(
      http("Get Transaction Status")
        .get("/api/transactions/${transactionId}")
        .headers(authHeaders)
        .check(status.is(200))
        .check(jsonPath("$.status").is("completed"))
    )

  // Scénario : Trading
  val tradingScenario = scenario("Trading")
    .exec(
      http("Login")
        .post("/api/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .check(status.is(200))
        .check(jsonPath("$.accessToken").saveAs("accessToken"))
    )
    .pause(1)
    .exec(
      http("Get Market Data")
        .get("/api/market-data/instruments/${instrumentId}")
        .headers(authHeaders)
        .check(status.is(200))
        .check(jsonPath("$.price").exists)
    )
    .pause(1)
    .exec(
      http("Create Order")
        .post("/api/orders")
        .headers(authHeaders)
        .body(StringBody("""
          {
            "instrumentId": "${instrumentId}",
            "side": "BUY",
            "quantity": ${quantity},
            "price": ${price},
            "orderType": "LIMIT"
          }
        """))
        .check(status.is(201))
        .check(jsonPath("$.orderId").saveAs("orderId"))
    )
    .pause(2)
    .exec(
      http("Get Order Status")
        .get("/api/orders/${orderId}")
        .headers(authHeaders)
        .check(status.is(200))
    )

  // Scénario : Consultation de portefeuille
  val portfolioScenario = scenario("View Portfolio")
    .exec(
      http("Login")
        .post("/api/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .check(status.is(200))
        .check(jsonPath("$.accessToken").saveAs("accessToken"))
    )
    .pause(1)
    .exec(
      http("Get Portfolio")
        .get("/api/portfolios/${portfolioId}")
        .headers(authHeaders)
        .check(status.is(200))
        .check(jsonPath("$.positions[*]").exists)
    )
    .pause(2, 5)
    .exec(
      http("Get Portfolio Value")
        .get("/api/portfolios/${portfolioId}/value")
        .headers(authHeaders)
        .check(status.is(200))
        .check(jsonPath("$.totalValue").exists)
    )

  // Configuration de la charge
  setUp(
    viewAccountScenario.inject(
      rampUsers(100) during (60 seconds), // Montée progressive
      constantUsersPerSec(10) during (5 minutes), // Charge constante
      rampUsersPerSec(10) to 50 during (2 minutes), // Augmentation progressive
      constantUsersPerSec(50) during (10 minutes), // Charge maximale
      rampUsersPerSec(50) to 10 during (2 minutes), // Diminution progressive
      constantUsersPerSec(10) during (2 minutes) // Stabilisation
    ),
    createTransactionScenario.inject(
      rampUsers(50) during (60 seconds),
      constantUsersPerSec(5) during (5 minutes)
    ),
    tradingScenario.inject(
      rampUsers(200) during (60 seconds),
      constantUsersPerSec(20) during (10 minutes)
    ),
    portfolioScenario.inject(
      rampUsers(150) during (60 seconds),
      constantUsersPerSec(15) during (5 minutes)
    )
  ).protocols(httpProtocol)
    .assertions(
      global.responseTime.max.lt(1000), // Temps de réponse max < 1s
      global.responseTime.mean.lt(500), // Temps de réponse moyen < 500ms
      global.responseTime.percentile3.lt(800), // p95 < 800ms
      global.successfulRequests.percent.gt(99.5), // Taux de succès > 99.5%
      forAll.failedRequests.percent.lt(0.5) // Taux d'échec < 0.5%
    )
}
```

### Tests de charge réalistes

Simulation de scénarios bancaires réalistes :

```scala
package com.bank.performance.gatling.scenarios

import io.gatling.core.Predef._
import io.gatling.http.Predef._
import scala.concurrent.duration._
import scala.util.Random

// Scénario de pic de charge (market open)
class MarketOpenScenario extends Simulation {

  val httpProtocol = http
    .baseUrl("https://api.bank.com")
    .acceptHeader("application/json")

  // Simulation du pic de charge à l'ouverture du marché
  val marketOpenScenario = scenario("Market Open")
    .feed(csv("users.csv").random)
    .exec(
      http("Login")
        .post("/api/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .check(status.is(200))
        .check(jsonPath("$.accessToken").saveAs("accessToken"))
    )
    .pause(1)
    .repeat(10) {
      exec(
        http("Get Market Data")
          .get("/api/market-data/instruments/${instrumentId}")
          .header("Authorization", "Bearer ${accessToken}")
          .check(status.is(200))
      )
      .pause(100 milliseconds, 500 milliseconds) // Latence réaliste
    }
    .exec(
      http("Create Order")
        .post("/api/orders")
        .header("Authorization", "Bearer ${accessToken}")
        .body(StringBody("""
          {
            "instrumentId": "${instrumentId}",
            "side": "${side}",
            "quantity": ${quantity},
            "price": ${price}
          }
        """))
        .check(status.is(201))
    )

  setUp(
    marketOpenScenario.inject(
      // Pic de charge : 1000 utilisateurs en 30 secondes
      rampUsers(1000) during (30 seconds),
      // Maintenir la charge pendant 5 minutes
      constantUsersPerSec(1000) during (5 minutes),
      // Diminution progressive
      rampUsersPerSec(1000) to 100 during (2 minutes)
    )
  ).protocols(httpProtocol)
    .maxDuration(10 minutes)
}

// Scénario de stress test
class StressTestScenario extends Simulation {

  val httpProtocol = http
    .baseUrl("https://api.bank.com")
    .acceptHeader("application/json")

  val stressScenario = scenario("Stress Test")
    .exec(
      http("Health Check")
        .get("/health")
        .check(status.is(200))
    )
    .pause(1)
    .exec(
      http("Get Account")
        .get("/api/accounts/${accountId}")
        .header("Authorization", "Bearer ${accessToken}")
        .check(status.is(200))
    )

  setUp(
    stressScenario.inject(
      // Augmentation progressive jusqu'à la limite
      rampUsersPerSec(1) to 1000 during (10 minutes),
      // Maintenir la charge maximale
      constantUsersPerSec(1000) during (5 minutes)
    )
  ).protocols(httpProtocol)
    .assertions(
      global.responseTime.max.lt(5000), // Tolérance plus élevée en stress test
      global.successfulRequests.percent.gt(95) // Au moins 95% de succès
    )
}

// Scénario de test d'endurance
class EnduranceTestScenario extends Simulation {

  val httpProtocol = http
    .baseUrl("https://api.bank.com")
    .acceptHeader("application/json")

  val enduranceScenario = scenario("Endurance Test")
    .exec(
      http("Get Account")
        .get("/api/accounts/${accountId}")
        .header("Authorization", "Bearer ${accessToken}")
        .check(status.is(200))
    )
    .pause(5, 10)

  setUp(
    enduranceScenario.inject(
      // Charge constante pendant une longue période
      constantUsersPerSec(100) during (2 hours)
    )
  ).protocols(httpProtocol)
    .assertions(
      // Vérifier qu'il n'y a pas de dégradation au fil du temps
      global.responseTime.mean.lt(500),
      global.successfulRequests.percent.gt(99)
    )
}
```

### Tests de charge pour Kafka

Tester les performances de Kafka avec Gatling :

```scala
package com.bank.performance.gatling.kafka

import io.gatling.core.Predef._
import io.gatling.kafka.Predef._
import org.apache.kafka.clients.producer.ProducerConfig
import scala.concurrent.duration._

// Test de charge pour les producteurs Kafka
class KafkaProducerLoadTest extends Simulation {

  val kafkaProtocol = kafka
    .topic("banking-transactions")
    .properties(
      Map(
        ProducerConfig.BOOTSTRAP_SERVERS_CONFIG -> "localhost:9092",
        ProducerConfig.KEY_SERIALIZER_CLASS_CONFIG -> "org.apache.kafka.common.serialization.StringSerializer",
        ProducerConfig.VALUE_SERIALIZER_CLASS_CONFIG -> "org.apache.kafka.common.serialization.StringSerializer",
        ProducerConfig.ACKS_CONFIG -> "all",
        ProducerConfig.RETRIES_CONFIG -> "3"
      )
    )

  val scn = scenario("Kafka Producer")
    .exec(
      kafka("Send Transaction")
        .send[String, String](
          topic = "banking-transactions",
          key = "${transactionId}",
          payload = """
            {
              "id": "${transactionId}",
              "accountId": "${accountId}",
              "amount": ${amount},
              "currency": "EUR",
              "timestamp": "${timestamp}"
            }
          """
        )
    )

  setUp(
    scn.inject(
      rampUsersPerSec(1) to 1000 during (5 minutes),
      constantUsersPerSec(1000) during (10 minutes)
    )
  ).protocols(kafkaProtocol)
    .maxDuration(20 minutes)
}
```

### Analyse des résultats

Analyser les résultats des tests de charge :

```scala
package com.bank.performance.gatling.analysis

import io.gatling.core.stats.writer.RunMessage
import io.gatling.core.stats.Result

// Analyseur de résultats Gatling
class GatlingResultAnalyzer {

  def analyzeResults(runMessage: RunMessage, results: Result): PerformanceReport = {
    val responseTimes = results.stats.responseTimeStats
    val requestStats = results.stats.requestStats
    
    PerformanceReport(
      totalRequests = results.stats.numberOfRequests,
      successfulRequests = results.stats.numberOfRequestsOK,
      failedRequests = results.stats.numberOfRequestsKO,
      successRate = (results.stats.numberOfRequestsOK.toDouble / results.stats.numberOfRequests) * 100,
      meanResponseTime = responseTimes.mean,
      minResponseTime = responseTimes.min,
      maxResponseTime = responseTimes.max,
      p50ResponseTime = responseTimes.percentile(50),
      p95ResponseTime = responseTimes.percentile(95),
      p99ResponseTime = responseTimes.percentile(99),
      requestsPerSecond = results.stats.meanNumberOfRequestsPerSecond,
      bottlenecks = identifyBottlenecks(requestStats),
      recommendations = generateRecommendations(results)
    )
  }

  private def identifyBottlenecks(requestStats: Map[String, RequestStats]): List[Bottleneck] = {
    requestStats
      .filter { case (_, stats) => stats.responseTimeStats.percentile(95) > 1000 }
      .map { case (name, stats) =>
        Bottleneck(
          endpoint = name,
          p95ResponseTime = stats.responseTimeStats.percentile(95),
          errorRate = (stats.numberOfRequestsKO.toDouble / stats.numberOfRequests) * 100
        )
      }
      .toList
      .sortBy(-_.p95ResponseTime)
  }

  private def generateRecommendations(results: Result): List[String] = {
    val recommendations = scala.collection.mutable.ListBuffer[String]()
    
    val p95 = results.stats.responseTimeStats.percentile(95)
    if (p95 > 1000) {
      recommendations += "p95 response time exceeds 1 second. Consider optimizing slow endpoints."
    }
    
    val errorRate = (results.stats.numberOfRequestsKO.toDouble / results.stats.numberOfRequests) * 100
    if (errorRate > 1) {
      recommendations += s"Error rate is ${errorRate}%. Consider investigating failed requests."
    }
    
    recommendations.toList
  }
}

case class PerformanceReport(
  totalRequests: Long,
  successfulRequests: Long,
  failedRequests: Long,
  successRate: Double,
  meanResponseTime: Int,
  minResponseTime: Int,
  maxResponseTime: Int,
  p50ResponseTime: Int,
  p95ResponseTime: Int,
  p99ResponseTime: Int,
  requestsPerSecond: Double,
  bottlenecks: List[Bottleneck],
  recommendations: List[String]
)

case class Bottleneck(
  endpoint: String,
  p95ResponseTime: Int,
  errorRate: Double
)
```

Les tests de charge avec Gatling permettent de valider les performances d'un système bancaire avant la mise en production, identifiant les goulots d'étranglement et garantissant que le système peut supporter la charge attendue.

