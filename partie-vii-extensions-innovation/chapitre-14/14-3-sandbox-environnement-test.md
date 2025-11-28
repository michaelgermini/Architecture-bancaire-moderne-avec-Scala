# 14.3. Sandbox et environnement de test

## L'espace de jeu sécurisé : tester sans risque

Dans l'Open Banking, les TPP (Third Party Providers) ont besoin d'un environnement de test pour développer et valider leurs intégrations avant d'accéder à la production. Un sandbox fournit un environnement réaliste mais isolé, permettant de tester les APIs sans risque pour les données réelles.

### Architecture du sandbox

Un sandbox reproduit l'environnement de production de manière isolée :

```scala
package com.bank.openbanking.sandbox

import akka.http.scaladsl.server.Route
import akka.http.scaladsl.server.Directives._
import cats.effect.IO
import java.time.Instant

// Configuration du sandbox
case class SandboxConfig(
  baseUrl: String,
  mockDataEnabled: Boolean = true,
  realisticDelays: Boolean = true,
  errorInjectionEnabled: Boolean = true
)

// Gestionnaire de sandbox
class SandboxManager(
  config: SandboxConfig,
  mockDataProvider: MockDataProvider,
  delaySimulator: DelaySimulator,
  errorInjector: ErrorInjector
) {

  // Créer un environnement sandbox pour un TPP
  def createSandboxEnvironment(tppId: String): IO[SandboxEnvironment] = {
    for {
      // Créer des données mockées
      mockAccounts <- mockDataProvider.createMockAccounts(tppId)
      mockTransactions <- mockDataProvider.createMockTransactions(mockAccounts)
      
      // Configurer les délais réalistes
      _ <- delaySimulator.configureForTPP(tppId, config.realisticDelays)
      
      // Configurer l'injection d'erreurs
      _ <- errorInjector.configureForTPP(tppId, config.errorInjectionEnabled)
      
    } yield SandboxEnvironment(
      tppId = tppId,
      accounts = mockAccounts,
      transactions = mockTransactions,
      createdAt = Instant.now()
    )
  }

  // Routes sandbox (simulent les APIs de production)
  def sandboxRoutes: Route = {
    pathPrefix("sandbox" / "v1") {
      // Routes identiques à la production mais avec données mockées
      accountRoutes ~
      transactionRoutes ~
      paymentRoutes
    }
  }

  private def accountRoutes: Route = {
    path("accounts") {
      get {
        // Retourner des comptes mockés
        complete(mockDataProvider.getMockAccounts())
      }
    } ~
    path("accounts" / Segment / "balances") { accountId =>
      get {
        // Simuler un délai réaliste
        onSuccess(delaySimulator.simulateDelay("get_balances").unsafeToFuture()) {
          complete(mockDataProvider.getMockBalances(accountId))
        }
      }
    }
  }

  private def transactionRoutes: Route = {
    path("accounts" / Segment / "transactions") { accountId =>
      get {
        parameters("fromBookingDateTime".optional, "toBookingDateTime".optional) {
          (from, to) =>
            // Simuler un délai et retourner des transactions mockées
            onSuccess(delaySimulator.simulateDelay("get_transactions").unsafeToFuture()) {
              complete(mockDataProvider.getMockTransactions(accountId, from, to))
            }
        }
      }
    }
  }

  private def paymentRoutes: Route = {
    path("payments") {
      post {
        entity(as[PaymentRequest]) { request =>
          // Simuler le traitement d'un paiement
          onSuccess(processMockPayment(request).unsafeToFuture()) {
            case Right(payment) =>
              complete(StatusCodes.Created, payment)
            case Left(error) =>
              complete(StatusCodes.BadRequest, error)
          }
        }
      }
    }
  }

  private def processMockPayment(request: PaymentRequest): IO[Either[String, PaymentResponse]] = {
    // Simuler le traitement avec possibilité d'erreur
    errorInjector.maybeInjectError("payment").flatMap {
      case Some(error) =>
        IO.pure(Left(error))
      case None =>
        IO.pure(Right(PaymentResponse(
          paymentId = s"mock-${java.util.UUID.randomUUID()}",
          status = PaymentStatus.Accepted,
          createdAt = Instant.now()
        )))
    }
  }
}

case class SandboxEnvironment(
  tppId: String,
  accounts: List[MockAccount],
  transactions: List[MockTransaction],
  createdAt: Instant
)

case class MockAccount(
  accountId: String,
  accountType: String,
  currency: String,
  balance: BigDecimal
)

case class MockTransaction(
  transactionId: String,
  accountId: String,
  amount: BigDecimal,
  currency: String,
  timestamp: Instant
)
```

### Fournisseur de données mockées

Générer des données réalistes pour les tests :

```scala
package com.bank.openbanking.sandbox.mock

import cats.effect.IO
import java.time.{Instant, LocalDate}
import scala.util.Random

// Fournisseur de données mockées
class MockDataProvider(
  randomSeed: Long = System.currentTimeMillis()
) {

  private val random = new Random(randomSeed)

  // Créer des comptes mockés
  def createMockAccounts(tppId: String, count: Int = 5): IO[List[MockAccount]] = {
    IO {
      (1 to count).map { i =>
        MockAccount(
          accountId = s"$tppId-account-$i",
          accountType = if (i % 2 == 0) "CurrentAccount" else "Savings",
          currency = if (random.nextBoolean()) "EUR" else "USD",
          balance = BigDecimal(random.nextDouble() * 10000)
        )
      }.toList
    }
  }

  // Créer des transactions mockées
  def createMockTransactions(
    accounts: List[MockAccount],
    transactionsPerAccount: Int = 20
  ): IO[List[MockTransaction]] = {
    IO {
      accounts.flatMap { account =>
        (1 to transactionsPerAccount).map { i =>
          MockTransaction(
            transactionId = s"${account.accountId}-tx-$i",
            accountId = account.accountId,
            amount = BigDecimal(random.nextDouble() * 1000),
            currency = account.currency,
            timestamp = Instant.now().minusSeconds(random.nextInt(86400 * 30)) // Derniers 30 jours
          )
        }
      }
    }
  }

  // Obtenir des comptes mockés
  def getMockAccounts(): List[Account] = {
    // Retourner des comptes au format Open Banking
    List(
      Account(
        accountId = AccountId("mock-account-1"),
        status = AccountStatus.Enabled,
        accountType = AccountType.Personal,
        currency = "EUR",
        accountSubType = AccountSubType.CurrentAccount,
        nickname = Some("Main Account"),
        openingDate = LocalDate.now().minusYears(2),
        maturityDate = None
      )
    )
  }

  // Obtenir des soldes mockés
  def getMockBalances(accountId: String): List[AccountBalance] = {
    List(
      AccountBalance(
        accountId = AccountId(accountId),
        creditDebitIndicator = CreditDebitIndicator.Credit,
        `type` = BalanceType.ClosingAvailable,
        dateTime = Instant.now(),
        amount = Amount("EUR", "1000.00")
      )
    )
  }

  // Obtenir des transactions mockées
  def getMockTransactions(
    accountId: String,
    from: Option[String],
    to: Option[String]
  ): List[Transaction] = {
    // Filtrer selon les dates
    val transactions = createMockTransactionsForAccount(accountId)
    transactions.filter { tx =>
      val fromDate = from.map(Instant.parse).getOrElse(Instant.MIN)
      val toDate = to.map(Instant.parse).getOrElse(Instant.MAX)
      tx.bookingDateTime.isAfter(fromDate) && tx.bookingDateTime.isBefore(toDate)
    }
  }

  private def createMockTransactionsForAccount(accountId: String): List[Transaction] = {
    (1 to 20).map { i =>
      Transaction(
        transactionId = TransactionId(s"mock-tx-$i"),
        accountId = AccountId(accountId),
        transactionReference = Some(s"REF-$i"),
        amount = Amount("EUR", s"${random.nextDouble() * 1000}"),
        creditDebitIndicator = if (random.nextBoolean()) CreditDebitIndicator.Credit else CreditDebitIndicator.Debit,
        status = if (random.nextDouble() > 0.1) TransactionStatus.Booked else TransactionStatus.Pending,
        bookingDateTime = Instant.now().minusSeconds(random.nextInt(86400 * 30)),
        valueDateTime = Some(Instant.now().minusSeconds(random.nextInt(86400 * 30))),
        transactionInformation = Some(s"Mock transaction $i"),
        merchantDetails = Some(MerchantDetails(
          merchantName = Some(s"Merchant $i"),
          merchantCategoryCode = Some("5411")
        ))
      )
    }.toList
  }
}
```

### Simulateur de délais

Simuler les délais réalistes de production :

```scala
package com.bank.openbanking.sandbox.delay

import cats.effect.IO
import cats.effect.Temporal
import scala.concurrent.duration._
import scala.util.Random

// Simulateur de délais réalistes
class DelaySimulator(
  enabled: Boolean = true
)(implicit timer: Temporal[IO]) {

  private val delays = Map(
    "get_accounts" -> Duration.ofMillis(100),
    "get_account" -> Duration.ofMillis(50),
    "get_balances" -> Duration.ofMillis(150),
    "get_transactions" -> Duration.ofMillis(200),
    "create_payment" -> Duration.ofMillis(500),
    "get_payment" -> Duration.ofMillis(100)
  )

  // Simuler un délai pour un endpoint
  def simulateDelay(endpoint: String): IO[Unit] = {
    if (enabled) {
      val baseDelay = delays.getOrElse(endpoint, Duration.ofMillis(100))
      val jitter = Duration.ofMillis(Random.nextInt(50).toLong) // Ajouter du bruit
      val totalDelay = baseDelay.plus(jitter)
      Temporal[IO].sleep(totalDelay.toMillis.milliseconds)
    } else {
      IO.unit
    }
  }

  // Configurer les délais pour un TPP
  def configureForTPP(tppId: String, realistic: Boolean): IO[Unit] = {
    IO {
      // Activer ou désactiver les délais réalistes
      // Simplifié ici
    }
  }
}
```

### Injecteur d'erreurs

Injecter des erreurs pour tester la robustesse :

```scala
package com.bank.openbanking.sandbox.errors

import cats.effect.IO
import scala.util.Random

// Injecteur d'erreurs pour tester la robustesse
class ErrorInjector(
  enabled: Boolean = true,
  errorRate: Double = 0.1 // 10% d'erreurs par défaut
) {

  private val errorScenarios = Map(
    "payment" -> List(
      ErrorScenario("insufficient_funds", 0.3),
      ErrorScenario("invalid_account", 0.2),
      ErrorScenario("timeout", 0.1),
      ErrorScenario("server_error", 0.1)
    ),
    "get_accounts" -> List(
      ErrorScenario("timeout", 0.2),
      ErrorScenario("server_error", 0.1)
    )
  )

  // Peut-être injecter une erreur
  def maybeInjectError(endpoint: String): IO[Option[String]] = {
    if (enabled && Random.nextDouble() < errorRate) {
      val scenarios = errorScenarios.getOrElse(endpoint, Nil)
      if (scenarios.nonEmpty) {
        val selected = selectErrorScenario(scenarios)
        IO.pure(Some(selected.error))
      } else {
        IO.pure(None)
      }
    } else {
      IO.pure(None)
    }
  }

  private def selectErrorScenario(scenarios: List[ErrorScenario]): ErrorScenario = {
    val random = Random.nextDouble()
    var cumulative = 0.0
    scenarios.find { scenario =>
      cumulative += scenario.probability
      random <= cumulative
    }.getOrElse(scenarios.head)
  }

  // Configurer l'injection d'erreurs pour un TPP
  def configureForTPP(tppId: String, enabled: Boolean): IO[Unit] = {
    IO {
      // Configurer les paramètres d'injection d'erreurs
      // Simplifié ici
    }
  }
}

case class ErrorScenario(
  error: String,
  probability: Double
)
```

### Documentation et exemples

Fournir une documentation complète pour le sandbox :

```scala
package com.bank.openbanking.sandbox.docs

import akka.http.scaladsl.server.Route
import akka.http.scaladsl.server.Directives._

// Documentation du sandbox
class SandboxDocumentation {

  val documentationRoutes: Route = {
    pathPrefix("sandbox" / "docs") {
      path("getting-started") {
        get {
          complete("""
            # Getting Started with Sandbox
            
            ## 1. Register your TPP
            POST /sandbox/register
            {
              "tppName": "Your TPP Name",
              "contactEmail": "contact@tpp.com"
            }
            
            ## 2. Get your credentials
            You will receive:
            - Client ID
            - Client Secret
            - Sandbox environment URL
            
            ## 3. Authenticate
            POST /sandbox/oauth/token
            {
              "grant_type": "client_credentials",
              "client_id": "your-client-id",
              "client_secret": "your-client-secret"
            }
            
            ## 4. Test the APIs
            GET /sandbox/v1/accounts
            Authorization: Bearer {access_token}
          """)
        }
      } ~
      path("mock-data") {
        get {
          complete("""
            # Mock Data Guide
            
            The sandbox provides realistic mock data:
            - 5 accounts per TPP
            - 20 transactions per account
            - Realistic delays (100-500ms)
            - Error injection (10% error rate)
          """)
        }
      } ~
      path("examples") {
        get {
          complete("""
            # Code Examples
            
            ## Scala
            ```scala
            val client = OpenBankingClient(sandboxUrl, clientId, clientSecret)
            val accounts = client.getAccounts()
            ```
            
            ## cURL
            ```bash
            curl -X GET "https://sandbox.bank.com/v1/accounts" \
              -H "Authorization: Bearer {token}"
            ```
          """)
        }
      }
    }
  }
}
```

Le sandbox fournit un environnement de test sécurisé et réaliste pour les TPP, permettant de développer et tester les intégrations Open Banking sans risque pour les données réelles.

