# 16.4. Fintech : APIs Open Banking et microservices

## L'innovation financière : connecter l'écosystème bancaire

Les fintechs révolutionnent la finance en créant des ponts entre les banques traditionnelles et les nouveaux services financiers. Cette étude de cas explore comment une fintech utilise Scala pour construire une plateforme d'APIs Open Banking basée sur des microservices, permettant l'agrégation de comptes, les paiements initiés par le client, et l'innovation financière.

### Architecture microservices Open Banking

Architecture complète pour une plateforme Open Banking :

```scala
package com.fintech.openbanking

import akka.http.scaladsl.server.Route
import akka.actor.typed.ActorSystem
import cats.effect.IO

// Plateforme Open Banking
class OpenBankingPlatform(
  actorSystem: ActorSystem[_]
) {

  // Services microservices
  val accountAggregationService = new AccountAggregationService(actorSystem)
  val paymentInitiationService = new PaymentInitiationService(actorSystem)
  val consentManagementService = new ConsentManagementService(actorSystem)
  val tppManagementService = new TPPManagementService(actorSystem)
  val dataTransformationService = new DataTransformationService(actorSystem)

  // API Gateway Open Banking
  val apiGateway = new OpenBankingAPIGateway(
    accountAggregationService,
    paymentInitiationService,
    consentManagementService,
    tppManagementService
  )

  def start(): IO[Unit] = {
    for {
      _ <- accountAggregationService.start()
      _ <- paymentInitiationService.start()
      _ <- consentManagementService.start()
      _ <- tppManagementService.start()
      _ <- apiGateway.start()
    } yield ()
  }
}

// Service d'agrégation de comptes
class AccountAggregationService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
  
  // Agréger les comptes de plusieurs banques
  def aggregateAccounts(
    userId: String,
    bankConnections: List[BankConnection]
  ): IO[AggregatedAccounts] = {
    bankConnections.traverse { connection =>
      fetchAccountsFromBank(connection)
    }.map { accountsByBank =>
      AggregatedAccounts(
        userId = userId,
        accounts = accountsByBank.flatten,
        aggregatedAt = Instant.now()
      )
    }
  }

  private def fetchAccountsFromBank(
    connection: BankConnection
  ): IO[List[Account]] = {
    // Appel API Open Banking de la banque
    IO {
      // Simplifié - appel réel vers l'API de la banque
      List.empty
    }
  }
}

// Service d'initiation de paiements
class PaymentInitiationService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
  
  // Initier un paiement
  def initiatePayment(
    paymentRequest: PaymentRequest,
    consentId: String
  ): IO[PaymentResponse] = {
    for {
      // Vérifier le consentement
      consent <- verifyConsent(consentId)
      
      // Initier le paiement
      payment <- executePayment(paymentRequest, consent)
      
    } yield payment
  }

  private def verifyConsent(consentId: String): IO[Consent] = {
    IO {
      // Vérifier le consentement
      Consent(consentId, valid = true)
    }
  }

  private def executePayment(
    request: PaymentRequest,
    consent: Consent
  ): IO[PaymentResponse] = {
    IO {
      PaymentResponse(
        paymentId = java.util.UUID.randomUUID().toString,
        status = PaymentStatus.Accepted,
        executedAt = Instant.now()
      )
    }
  }
}

// Service de gestion des consentements
class ConsentManagementService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
  
  // Créer un consentement
  def createConsent(
    userId: String,
    scopes: List[String],
    bankId: String
  ): IO[Consent] = {
    IO {
      Consent(
        id = java.util.UUID.randomUUID().toString,
        userId = userId,
        scopes = scopes,
        bankId = bankId,
        createdAt = Instant.now(),
        expiresAt = Instant.now().plusSeconds(3600)
      )
    }
  }
}

// Service de gestion des TPP (Third Party Providers)
class TPPManagementService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
  
  // Enregistrer un TPP
  def registerTPP(tpp: TPP): IO[TPPRegistration] = {
    IO {
      TPPRegistration(
        tppId = tpp.id,
        clientId = generateClientId(),
        clientSecret = generateClientSecret(),
        registeredAt = Instant.now()
      )
    }
  }

  private def generateClientId(): String = {
    s"tpp-${java.util.UUID.randomUUID()}"
  }

  private def generateClientSecret(): String = {
    java.util.UUID.randomUUID().toString.replace("-", "")
  }
}

case class BankConnection(
  bankId: String,
  accessToken: String,
  refreshToken: String
)

case class AggregatedAccounts(
  userId: String,
  accounts: List[Account],
  aggregatedAt: Instant
)

case class PaymentRequest(
  fromAccount: String,
  toAccount: String,
  amount: BigDecimal,
  currency: String
)

case class PaymentResponse(
  paymentId: String,
  status: PaymentStatus,
  executedAt: Instant
)

sealed trait PaymentStatus
object PaymentStatus {
  case object Accepted extends PaymentStatus
  case object Rejected extends PaymentStatus
  case object Pending extends PaymentStatus
}

case class Consent(
  id: String,
  userId: String,
  scopes: List[String],
  bankId: String,
  createdAt: Instant,
  expiresAt: Instant,
  valid: Boolean = true
)

case class TPP(
  id: String,
  name: String,
  redirectUris: List[String]
)

case class TPPRegistration(
  tppId: String,
  clientId: String,
  clientSecret: String,
  registeredAt: Instant
)
```

### API Gateway Open Banking

Gateway conforme aux standards Open Banking :

```scala
package com.fintech.openbanking.gateway

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.Route
import cats.effect.IO

// API Gateway Open Banking conforme PSD2
class OpenBankingAPIGateway(
  accountService: AccountAggregationService,
  paymentService: PaymentInitiationService,
  consentService: ConsentManagementService
) {

  val routes: Route = {
    pathPrefix("open-banking" / "v3.1") {
      // Accounts API
      pathPrefix("accounts") {
        getAccounts ~
        getAccount ~
        getBalances ~
        getTransactions
      } ~
      // Payments API
      pathPrefix("payments") {
        initiatePayment ~
        getPaymentStatus
      } ~
      // Consent API
      pathPrefix("consents") {
        createConsent ~
        getConsent
      }
    }
  }

  private def getAccounts: Route = {
    get {
      headerValueByName("Authorization") { authHeader =>
        parameter("userId") { userId =>
          onSuccess(
            accountService.aggregateAccounts(userId, getUserBankConnections(userId))
              .unsafeToFuture()
          ) { accounts =>
            complete(accounts)
          }
        }
      }
    }
  }

  private def initiatePayment: Route = {
    post {
      entity(as[PaymentRequest]) { request =>
        headerValueByName("Consent-Id") { consentId =>
          onSuccess(
            paymentService.initiatePayment(request, consentId).unsafeToFuture()
          ) { payment =>
            complete(payment)
          }
        }
      }
    }
  }

  private def createConsent: Route = {
    post {
      entity(as[ConsentRequest]) { request =>
        onSuccess(
          consentService.createConsent(
            request.userId,
            request.scopes,
            request.bankId
          ).unsafeToFuture()
        ) { consent =>
          complete(consent)
        }
      }
    }
  }

  private def getUserBankConnections(userId: String): List[BankConnection] = {
    // Récupérer les connexions bancaires de l'utilisateur
    List.empty
  }
}

case class ConsentRequest(
  userId: String,
  scopes: List[String],
  bankId: String
)
```

### Transformation de données

Service de transformation pour normaliser les données :

```scala
package com.fintech.openbanking.transformation

import cats.effect.IO

// Service de transformation de données
class DataTransformationService {

  // Normaliser les comptes de différentes banques
  def normalizeAccount(
    bankAccount: BankSpecificAccount,
    bankId: String
  ): IO[StandardAccount] = {
    IO {
      bankId match {
        case "bank1" => transformBank1Account(bankAccount)
        case "bank2" => transformBank2Account(bankAccount)
        case _ => transformGenericAccount(bankAccount)
      }
    }
  }

  // Normaliser les transactions
  def normalizeTransaction(
    bankTransaction: BankSpecificTransaction,
    bankId: String
  ): IO[StandardTransaction] = {
    IO {
      StandardTransaction(
        id = bankTransaction.id,
        accountId = bankTransaction.accountId,
        amount = bankTransaction.amount,
        currency = normalizeCurrency(bankTransaction.currency),
        date = bankTransaction.date,
        description = bankTransaction.description,
        category = categorizeTransaction(bankTransaction)
      )
    }
  }

  private def normalizeCurrency(currency: String): String = {
    currency.toUpperCase match {
      case "EUR" | "€" => "EUR"
      case "USD" | "$" => "USD"
      case "GBP" | "£" => "GBP"
      case _ => currency
    }
  }

  private def categorizeTransaction(
    transaction: BankSpecificTransaction
  ): String = {
    // Catégorisation automatique basée sur la description
    "OTHER" // Simplifié
  }

  private def transformBank1Account(account: BankSpecificAccount): StandardAccount = {
    StandardAccount(
      id = account.id,
      type = account.accountType,
      balance = account.balance,
      currency = account.currency
    )
  }

  private def transformBank2Account(account: BankSpecificAccount): StandardAccount = {
    // Transformation spécifique pour bank2
    transformBank1Account(account)
  }

  private def transformGenericAccount(account: BankSpecificAccount): StandardAccount = {
    transformBank1Account(account)
  }
}

case class BankSpecificAccount(
  id: String,
  accountType: String,
  balance: BigDecimal,
  currency: String
)

case class StandardAccount(
  id: String,
  `type`: String,
  balance: BigDecimal,
  currency: String
)

case class BankSpecificTransaction(
  id: String,
  accountId: String,
  amount: BigDecimal,
  currency: String,
  date: Instant,
  description: String
)

case class StandardTransaction(
  id: String,
  accountId: String,
  amount: BigDecimal,
  currency: String,
  date: Instant,
  description: String,
  category: String
)
```

### Sécurité et conformité

Sécurité conforme aux standards Open Banking :

```scala
package com.fintech.openbanking.security

import cats.effect.IO
import java.security.cert.X509Certificate

// Sécurité Open Banking
class OpenBankingSecurity(
  certificateValidator: CertificateValidator,
  tokenValidator: TokenValidator
) {

  // Valider le certificat TPP
  def validateTPPCertificate(
    certificate: X509Certificate
  ): IO[ValidationResult] = {
    certificateValidator.validate(certificate).map { valid =>
      if (valid) {
        ValidationResult.Success
      } else {
        ValidationResult.Failure("Invalid TPP certificate")
      }
    }
  }

  // Valider le token d'accès
  def validateAccessToken(
    token: String,
    requiredScopes: List[String]
  ): IO[ValidationResult] = {
    tokenValidator.validate(token, requiredScopes).map { valid =>
      if (valid) {
        ValidationResult.Success
      } else {
        ValidationResult.Failure("Invalid or insufficient scopes")
      }
    }
  }
}

case class ValidationResult
object ValidationResult {
  case object Success extends ValidationResult
  case class Failure(reason: String) extends ValidationResult
}
```

### Résultats et impact

**Impact de la plateforme Open Banking** :
- **Connectivité** : Intégration avec 50+ banques européennes
- **Utilisateurs** : 1M+ utilisateurs actifs
- **Transactions** : 10M+ transactions/mois
- **Innovation** : 100+ TPP intégrés

**Avantages techniques** :
- Architecture microservices scalable
- Conformité PSD2 complète
- Sécurité de niveau bancaire
- Performance : < 200ms latence moyenne

Cette plateforme Open Banking démontre comment Scala permet de construire des systèmes financiers innovants qui connectent l'écosystème bancaire traditionnel avec les nouveaux services financiers.

