# Annexe K — Guide de tests complets

## Tests unitaires, d'intégration et de performance pour systèmes bancaires

Cette annexe présente des stratégies et exemples complets de tests pour les applications bancaires Scala, couvrant tous les niveaux de la pyramide de tests.

> 💡 **Conseil** : La pyramide de tests recommande 80% de tests unitaires, 15% d'intégration et 5% d'E2E. Cette distribution optimise la vitesse d'exécution et la maintenabilité.

### Pyramide de tests et formules de couverture

**Distribution recommandée des tests :**
```
Tests Unitaires : 80% (rapides, isolés, nombreux)
Tests Intégration : 15% (plus lents, testent les interactions)
Tests E2E : 5% (très lents, testent les scénarios complets)
```

**Couverture de code :**
```
Couverture = (Lignes exécutées / Lignes totales) × 100%
Objectif minimum : 80% pour code critique
```

**Taux de réussite des tests :**
```
Taux de réussite = (Tests réussis / Tests totaux) × 100%
Objectif : 100% (tous les tests doivent passer)
```

**Temps d'exécution des tests :**
```
Temps total = Σ(Temps test unitaire × Nombre) + 
              Σ(Temps test intégration × Nombre) + 
              Σ(Temps test E2E × Nombre)
Objectif : < 10 minutes pour suite complète
```

### Tableau de classification des types de tests

| Type de Test | Vitesse | Isolation | Couverture | Maintenance | Cas d'usage |
|--------------|---------|-----------|------------|-------------|-------------|
| **Unitaires** | Très rapide (< 1ms) | Complète | Élevée | Facile | Logique métier, domain models |
| **Intégration DB** | Rapide (10-100ms) | Partielle | Moyenne | Moyenne | Repositories, requêtes SQL |
| **Intégration API** | Moyenne (100-500ms) | Partielle | Moyenne | Moyenne | Endpoints REST, services |
| **Intégration Kafka** | Moyenne (500ms-2s) | Partielle | Moyenne | Difficile | Event processing, streams |
| **E2E** | Lente (2-30s) | Aucune | Faible | Très difficile | Scénarios utilisateur complets |
| **Performance** | Très lente (minutes) | Aucune | - | Difficile | Load testing, stress testing |

> ⚠️ **Attention** : Les tests E2E sont coûteux à maintenir et fragiles. Utilisez-les uniquement pour les scénarios critiques validant le parcours utilisateur complet.

### Tests unitaires avec ScalaTest et ScalaCheck

#### Configuration de base

```scala
// build.sbt
libraryDependencies ++= Seq(
  "org.scalatest" %% "scalatest" % "3.2.15" % Test,
  "org.scalacheck" %% "scalacheck" % "1.17.0" % Test,
  "org.mockito" %% "mockito-scala" % "1.17.12" % Test,
  "org.typelevel" %% "cats-effect-testing-scalatest" % "1.5.0" % Test
)
```

#### Tests de domain model

```scala
package com.bank.domain.test

import com.bank.domain._
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers
import org.scalacheck.Prop.forAll
import org.scalacheck.Gen

class AccountSpec extends AnyFlatSpec with Matchers {
  
  "Account" should "reject deposit when account is suspended" in {
    val account = Account(
      id = AccountId(UUID.randomUUID()),
      customerId = CustomerId(UUID.randomUUID()),
      iban = Iban("FR1420041010050500013M02606"),
      balance = Money(BigDecimal("1000.00"), CurrencyCode("EUR")),
      status = AccountStatus.Suspended,
      createdAt = Instant.now(),
      updatedAt = Instant.now()
    )
    
    val result = account.deposit(Money(BigDecimal("100.00"), CurrencyCode("EUR")))
    result shouldBe Left("Account is not active")
  }
  
  it should "accept deposit when account is active" in {
    val account = Account(
      id = AccountId(UUID.randomUUID()),
      customerId = CustomerId(UUID.randomUUID()),
      iban = Iban("FR1420041010050500013M02606"),
      balance = Money(BigDecimal("1000.00"), CurrencyCode("EUR")),
      status = AccountStatus.Active,
      createdAt = Instant.now(),
      updatedAt = Instant.now()
    )
    
    val result = account.deposit(Money(BigDecimal("100.00"), CurrencyCode("EUR")))
    result.isRight shouldBe true
    result.foreach { updated =>
      updated.balance.amount.value shouldBe BigDecimal("1100.00")
    }
  }
  
  it should "reject withdrawal when insufficient funds" in {
    val account = Account(
      id = AccountId(UUID.randomUUID()),
      customerId = CustomerId(UUID.randomUUID()),
      iban = Iban("FR1420041010050500013M02606"),
      balance = Money(BigDecimal("100.00"), CurrencyCode("EUR")),
      status = AccountStatus.Active,
      createdAt = Instant.now(),
      updatedAt = Instant.now()
    )
    
    val result = account.withdraw(Money(BigDecimal("200.00"), CurrencyCode("EUR")))
    result shouldBe Left("Insufficient funds or currency mismatch")
  }
}
```

#### Property-based testing avec ScalaCheck

```scala
package com.bank.domain.test

import com.bank.domain._
import org.scalacheck.Properties
import org.scalacheck.Prop.forAll
import org.scalacheck.Gen

object AccountProperties extends Properties("Account") {
  
  val positiveAmountGen: Gen[BigDecimal] = Gen.choose(0.01, 1000000.0).map(BigDecimal(_))
  val currencyGen: Gen[String] = Gen.oneOf("EUR", "USD", "GBP")
  
  property("deposit is commutative") = forAll(positiveAmountGen, positiveAmountGen) { (amount1, amount2) =>
    val account = createTestAccount()
    val money1 = Money(amount1, CurrencyCode("EUR"))
    val money2 = Money(amount2, CurrencyCode("EUR"))
    
    val result1 = account.deposit(money1).flatMap(_.deposit(money2))
    val result2 = account.deposit(money2).flatMap(_.deposit(money1))
    
    result1.map(_.balance.amount.value) == result2.map(_.balance.amount.value)
  }
  
  property("deposit then withdraw equals original balance") = forAll(positiveAmountGen) { amount =>
    val account = createTestAccount()
    val money = Money(amount, CurrencyCode("EUR"))
    
    val result = for {
      afterDeposit <- account.deposit(money)
      afterWithdraw <- afterDeposit.withdraw(money)
    } yield afterWithdraw
    
    result.map(_.balance.amount.value) == Right(account.balance.amount.value)
  }
  
  property("balance never goes negative") = forAll(positiveAmountGen) { amount =>
    val account = createTestAccount()
    val money = Money(amount, CurrencyCode("EUR"))
    
    account.withdraw(money) match {
      case Right(updated) => updated.balance.amount.value >= BigDecimal(0)
      case Left(_) => true // Rejected withdrawal is also valid
    }
  }
  
  private def createTestAccount(): Account = Account(
    id = AccountId(UUID.randomUUID()),
    customerId = CustomerId(UUID.randomUUID()),
    iban = Iban("FR1420041010050500013M02606"),
    balance = Money(BigDecimal("1000.00"), CurrencyCode("EUR")),
    status = AccountStatus.Active,
    createdAt = Instant.now(),
    updatedAt = Instant.now()
  )
}
```

#### Tests de services avec Cats Effect

```scala
package com.bank.service.test

import com.bank.service.AccountService
import com.bank.persistence.AccountRepository
import cats.effect.IO
import cats.effect.testing.scalatest.AsyncIOSpec
import org.scalatest.flatspec.AsyncFlatSpec
import org.scalatest.matchers.should.Matchers
import org.mockito.MockitoSugar

class AccountServiceSpec extends AsyncFlatSpec with Matchers with MockitoSugar with AsyncIOSpec {
  
  "AccountService" should "create account successfully" in {
    val mockRepo = mock[AccountRepository[IO]]
    val mockEventPublisher = mock[EventPublisher[IO]]
    val service = new AccountService[IO](mockRepo, mockEventPublisher)
    
    val customerId = CustomerId(UUID.randomUUID())
    val iban = Iban("FR1420041010050500013M02606")
    val initialBalance = Money(BigDecimal("100.00"), CurrencyCode("EUR"))
    
    when(mockRepo.save(any[Account])).thenReturn(IO.pure(account))
    when(mockEventPublisher.publish(any[AccountEvent])).thenReturn(IO.unit)
    
    service.openAccount(customerId, iban, initialBalance).asserting { account =>
      account.customerId shouldBe customerId
      account.iban shouldBe iban
      account.balance shouldBe initialBalance
      account.status shouldBe AccountStatus.Active
    }
  }
  
  it should "handle deposit failure gracefully" in {
    val mockRepo = mock[AccountRepository[IO]]
    val mockEventPublisher = mock[EventPublisher[IO]]
    val service = new AccountService[IO](mockRepo, mockEventPublisher)
    
    val accountId = AccountId(UUID.randomUUID())
    val amount = Money(BigDecimal("100.00"), CurrencyCode("EUR"))
    
    when(mockRepo.findById(accountId)).thenReturn(IO.pure(None))
    
    service.deposit(accountId, amount).asserting { result =>
      result shouldBe Left("Account not found")
    }
  }
}
```

### Tests d'intégration avec TestContainers

#### Configuration TestContainers

```scala
// build.sbt
libraryDependencies ++= Seq(
  "com.dimafeng" %% "testcontainers-scala-postgresql" % "0.40.12" % Test,
  "com.dimafeng" %% "testcontainers-scala-kafka" % "0.40.12" % Test
)
```

#### Tests d'intégration base de données

```scala
package com.bank.integration.test

import com.bank.persistence.DoobieAccountRepository
import com.bank.domain._
import doobie.Transactor
import cats.effect.IO
import cats.effect.unsafe.implicits.global
import com.dimafeng.testcontainers.PostgreSQLContainer
import com.dimafeng.testcontainers.scalatest.TestContainerForAll
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers

class AccountRepositoryIntegrationSpec 
  extends AnyFlatSpec 
  with Matchers 
  with TestContainerForAll {
  
  override val containerDef = PostgreSQLContainer.Def()
  
  var transactor: Transactor[IO] = _
  var repository: DoobieAccountRepository = _
  
  override def afterContainersStart(containers: Containers): Unit = {
    val postgres = containers.container
    transactor = Transactor.fromDriverManager[IO](
      "org.postgresql.Driver",
      postgres.jdbcUrl,
      postgres.username,
      postgres.password
    )
    repository = new DoobieAccountRepository(transactor)
    
    // Création du schéma de test
    createSchema()
  }
  
  "DoobieAccountRepository" should "save and retrieve account" in {
    val account = Account(
      id = AccountId(UUID.randomUUID()),
      customerId = CustomerId(UUID.randomUUID()),
      iban = Iban("FR1420041010050500013M02606"),
      balance = Money(BigDecimal("1000.00"), CurrencyCode("EUR")),
      status = AccountStatus.Active,
      createdAt = Instant.now(),
      updatedAt = Instant.now()
    )
    
    val result = (for {
      saved <- repository.save(account)
      retrieved <- repository.findById(saved.id)
    } yield retrieved).unsafeRunSync()
    
    result shouldBe Some(account)
  }
  
  it should "find accounts by customer ID" in {
    val customerId = CustomerId(UUID.randomUUID())
    val account1 = createAccount(customerId)
    val account2 = createAccount(customerId)
    val account3 = createAccount(CustomerId(UUID.randomUUID()))
    
    val result = repository.findByCustomerId(customerId).unsafeRunSync()
    
    result should have length 2
    result.map(_.id).toSet shouldBe Set(account1.id, account2.id)
  }
  
  private def createSchema(): Unit = {
    val createTable = """
      CREATE TABLE accounts (
        id UUID PRIMARY KEY,
        customer_id UUID NOT NULL,
        iban VARCHAR(34) NOT NULL UNIQUE,
        balance_amount DECIMAL(20,2) NOT NULL,
        balance_currency VARCHAR(3) NOT NULL,
        status VARCHAR(20) NOT NULL,
        created_at TIMESTAMP NOT NULL,
        updated_at TIMESTAMP NOT NULL
      )
    """
    transactor.exec.apply(createTable).unsafeRunSync()
  }
}
```

#### Tests d'intégration Kafka

```scala
package com.bank.integration.test

import com.bank.messaging.KafkaEventPublisher
import com.bank.messaging.KafkaEventConsumer
import com.dimafeng.testcontainers.KafkaContainer
import com.dimafeng.testcontainers.scalatest.TestContainerForAll
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers
import cats.effect.IO
import cats.effect.unsafe.implicits.global

class KafkaIntegrationSpec 
  extends AnyFlatSpec 
  with Matchers 
  with TestContainerForAll {
  
  override val containerDef = KafkaContainer.Def()
  
  "KafkaEventPublisher" should "publish and consume events" in {
    val kafka = containers.container
    val bootstrapServers = kafka.bootstrapServers
    
    val publisher = new KafkaEventPublisher(bootstrapServers)
    val consumedEvents = scala.collection.mutable.ListBuffer[AccountEventMessage]()
    
    val consumer = new KafkaEventConsumer(
      bootstrapServers,
      "test-group",
      (event: AccountEventMessage) => IO.delay(consumedEvents += event)
    )
    
    val event = AccountEventMessage(
      eventId = UUID.randomUUID().toString,
      eventType = "ACCOUNT_OPENED",
      accountId = UUID.randomUUID().toString,
      amount = Some(BigDecimal("1000.00")),
      currency = Some("EUR"),
      timestamp = System.currentTimeMillis()
    )
    
    val test = for {
      _ <- publisher.publish(event)
      _ <- IO.sleep(java.time.Duration.ofSeconds(2))
      _ <- consumer.consume.take(1).compile.drain
    } yield ()
    
    test.unsafeRunSync()
    
    consumedEvents should have length 1
    consumedEvents.head shouldBe event
  }
}
```

### Tests de performance avec Gatling

#### Configuration Gatling

```scala
// build.sbt
enablePlugins(GatlingPlugin)

libraryDependencies ++= Seq(
  "io.gatling.highcharts" % "gatling-charts-highcharts" % "3.9.5" % Test,
  "io.gatling" % "gatling-test-framework" % "3.9.5" % Test
)
```

#### Scénario de test de charge

```scala
package com.bank.performance.test

import io.gatling.core.Predef._
import io.gatling.http.Predef._
import scala.concurrent.duration._

class BankingApiLoadTest extends Simulation {
  
  val httpProtocol = http
    .baseUrl("http://localhost:8080")
    .acceptHeader("application/json")
    .contentTypeHeader("application/json")
  
  val scn = scenario("Banking API Load Test")
    .exec(
      http("Create Account")
        .post("/api/v1/accounts")
        .body(StringBody("""
          {
            "customerId": "${customerId}",
            "iban": "FR1420041010050500013M02606",
            "initialBalance": 1000.00,
            "currency": "EUR"
          }
        """))
        .check(status.is(201))
        .check(jsonPath("$.id").saveAs("accountId"))
    )
    .pause(1 second)
    .exec(
      http("Deposit Funds")
        .post("/api/v1/accounts/${accountId}/deposit")
        .body(StringBody("""
          {
            "amount": 100.00,
            "currency": "EUR"
          }
        """))
        .check(status.is(200))
    )
    .pause(1 second)
    .exec(
      http("Get Account")
        .get("/api/v1/accounts/${accountId}")
        .check(status.is(200))
        .check(jsonPath("$.balance").is("1100.00"))
    )
  
  setUp(
    scn.inject(
      rampUsers(100) during (30 seconds),
      constantUsersPerSec(50) during (2 minutes),
      rampUsers(200) during (30 seconds)
    )
  ).protocols(httpProtocol)
    .assertions(
      global.responseTime.max.lt(500),
      global.responseTime.mean.lt(200),
      global.successfulRequests.percent.gt(99.9)
    )
}
```

### Tests de résilience avec Chaos Engineering

#### Configuration Chaos Mesh

```scala
package com.bank.resilience.test

import io.chaosmesh.client.ChaosMeshClient
import cats.effect.IO
import scala.concurrent.duration._

class ResilienceTest {
  
  val chaosClient = new ChaosMeshClient("http://chaos-mesh:2333")
  
  def testCircuitBreaker(): IO[Unit] = {
    for {
      // Injecter une panne réseau
      _ <- chaosClient.injectNetworkChaos(
        podSelector = Map("app" -> "banking-service"),
        delay = 5.seconds,
        loss = 50.percent
      )
      
      // Vérifier que le circuit breaker s'ouvre
      _ <- verifyCircuitBreakerOpen()
      
      // Arrêter le chaos
      _ <- chaosClient.removeNetworkChaos()
      
      // Vérifier la récupération
      _ <- verifyCircuitBreakerRecovery()
    } yield ()
  }
  
  def testDatabaseFailure(): IO[Unit] = {
    for {
      // Injecter une panne de base de données
      _ <- chaosClient.injectPodChaos(
        podSelector = Map("app" -> "postgres"),
        action = "pod-failure"
      )
      
      // Vérifier le fallback
      _ <- verifyFallbackBehavior()
      
      // Récupération
      _ <- chaosClient.removePodChaos()
      _ <- verifyServiceRecovery()
    } yield ()
  }
}
```

### Tests de sécurité

#### Tests d'authentification

```scala
package com.bank.security.test

import com.bank.security.OAuth2Service
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers

class SecurityTest extends AnyFlatSpec with Matchers {
  
  "OAuth2Service" should "reject expired tokens" in {
    val expiredToken = generateExpiredToken()
    val result = oauth2Service.validateToken(expiredToken)
    
    result.isLeft shouldBe true
  }
  
  it should "reject tokens with insufficient scope" in {
    val token = generateToken(scopes = Set("read"))
    val result = oauth2Service.validateTokenForScope(token, "write")
    
    result.isLeft shouldBe true
  }
  
  it should "accept valid tokens" in {
    val token = generateValidToken()
    val result = oauth2Service.validateToken(token)
    
    result.isRight shouldBe true
  }
}
```

### Stratégie de test complète

#### Pyramide de tests

```
        /\
       /  \      E2E Tests (5%) - Scénarios critiques
      /____\
     /      \    Integration Tests (15%) - Interactions
    /________\
   /          \  Unit Tests (80%) - Logique métier
  /____________\
```

**Calcul du nombre de tests recommandés :**
```
Tests unitaires = Nombre de méthodes × 3-5 tests/méthode
Tests intégration = Nombre de services × 2-3 tests/service
Tests E2E = Nombre de scénarios critiques (5-10 max)
```

**Exemple concret :**
- Application avec 50 méthodes métier
- Tests unitaires : 50 × 4 = 200 tests
- Tests intégration : 10 services × 2 = 20 tests
- Tests E2E : 5 scénarios critiques
- **Total : 225 tests**

> ✓ **Bonnes pratiques** : Maintenez un ratio de 10:1 entre tests unitaires et tests d'intégration. Cela garantit une suite de tests rapide et maintenable.

#### Checklist de couverture

- [ ] Tests unitaires pour tous les domain models
- [ ] Property-based tests pour les invariants métier
- [ ] Tests d'intégration pour les repositories
- [ ] Tests d'intégration pour les services
- [ ] Tests d'intégration pour les APIs REST
- [ ] Tests de performance (latence, débit)
- [ ] Tests de charge (Gatling)
- [ ] Tests de résilience (chaos engineering)
- [ ] Tests de sécurité (authentification, autorisation)
- [ ] Tests de conformité réglementaire

Cette stratégie de test complète garantit la qualité et la fiabilité des systèmes bancaires en production.

