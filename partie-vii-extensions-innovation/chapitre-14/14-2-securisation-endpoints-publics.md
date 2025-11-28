# 14.2. Sécurisation des endpoints publics

## La porte d'entrée sécurisée : protéger les APIs ouvertes

Dans le contexte de l'Open Banking, les APIs sont exposées publiquement, ce qui les rend vulnérables aux attaques. La sécurisation des endpoints publics nécessite une approche en couches : authentification forte, autorisation granulaire, rate limiting, et protection contre les attaques courantes.

### Authentification OAuth2 pour APIs publiques

Les APIs Open Banking utilisent OAuth2 avec des flux spécifiques :

```scala
package com.bank.openbanking.security

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.model.StatusCodes
import cats.effect.IO
import com.bank.security.oauth2.{OAuth2AuthorizationServer, TokenService}

// Serveur OAuth2 pour Open Banking
class OpenBankingOAuth2Server(
  tokenService: TokenService,
  clientRegistry: OpenBankingClientRegistry
) extends OAuth2AuthorizationServer(tokenService, null, null) {

  // Endpoint d'autorisation avec consentement utilisateur
  def authorizationEndpointWithConsent: Route = {
    path("oauth" / "authorize") {
      get {
        parameters(
          "response_type".as[String],
          "client_id".as[String],
          "redirect_uri".as[String],
          "scope".as[String],
          "state".optional,
          "consent_id".optional
        ) { (responseType, clientId, redirectUri, scope, state, consentId) =>
          // Vérifier le client TPP (Third Party Provider)
          onSuccess(clientRegistry.findTPP(clientId).unsafeToFuture()) {
            case Some(tpp) =>
              // Vérifier le consentement utilisateur
              consentId match {
                case Some(id) =>
                  // Vérifier que le consentement est valide
                  checkConsent(id, scope).flatMap { valid =>
                    if (valid) {
                      // Générer le code d'autorisation
                      generateAuthorizationCode(clientId, redirectUri, scope, id)
                        .map(code => redirect(s"$redirectUri?code=$code&state=${state.getOrElse("")}", StatusCodes.Found))
                    } else {
                      complete(StatusCodes.BadRequest, "Invalid or expired consent")
                    }
                  }
                case None =>
                  // Rediriger vers la page de consentement
                  redirect(s"/consent?client_id=$clientId&scope=$scope&redirect_uri=$redirectUri&state=${state.getOrElse("")}", StatusCodes.Found)
              }
            case None =>
              complete(StatusCodes.BadRequest, "Invalid TPP client")
          }
        }
      }
    }
  }

  // Vérifier le consentement utilisateur
  private def checkConsent(consentId: String, requestedScope: String): IO[Boolean] = {
    IO {
      // Vérifier que le consentement existe, est valide et couvre les scopes demandés
      true // Simplifié
    }
  }

  // Générer un code d'autorisation
  private def generateAuthorizationCode(
    clientId: String,
    redirectUri: String,
    scope: String,
    consentId: String
  ): IO[String] = {
    IO {
      // Générer un code d'autorisation unique
      java.util.UUID.randomUUID().toString
    }
  }
}

// Registre des TPP (Third Party Providers)
class OpenBankingClientRegistry {
  def findTPP(clientId: String): IO[Option[TPPClient]] = {
    IO {
      // Rechercher le TPP dans le registre
      Some(TPPClient(
        id = clientId,
        name = "Example TPP",
        redirectUris = List("https://tpp.example.com/callback"),
        scopes = List("accounts", "payments", "transactions"),
        certificate: Option[String] = None
      ))
    }
  }
}

case class TPPClient(
  id: String,
  name: String,
  redirectUris: List[String],
  scopes: List[String],
  certificate: Option[String]
)
```

### Sécurisation avec mTLS

L'authentification mutuelle TLS (mTLS) pour les APIs critiques :

```scala
package com.bank.openbanking.mtls

import akka.http.scaladsl.{ConnectionContext, HttpsConnectionContext}
import akka.http.scaladsl.server.Directives._
import javax.net.ssl.{SSLContext, TrustManager, X509TrustManager}
import java.security.cert.X509Certificate

// Configuration mTLS
class MTLSConfiguration(
  keystorePath: String,
  keystorePassword: String,
  truststorePath: String,
  truststorePassword: String
) {

  def createMTLSContext(): HttpsConnectionContext = {
    val keyStore = java.security.KeyStore.getInstance("JKS")
    val keyStoreFile = new java.io.FileInputStream(keystorePath)
    keyStore.load(keyStoreFile, keystorePassword.toCharArray)
    keyStoreFile.close()

    val trustStore = java.security.KeyStore.getInstance("JKS")
    val trustStoreFile = new java.io.FileInputStream(truststorePath)
    trustStore.load(trustStoreFile, truststorePassword.toCharArray)
    trustStoreFile.close()

    val keyManagerFactory = javax.net.ssl.KeyManagerFactory.getInstance("SunX509")
    keyManagerFactory.init(keyStore, keystorePassword.toCharArray)

    val trustManagerFactory = javax.net.ssl.TrustManagerFactory.getInstance("SunX509")
    trustManagerFactory.init(trustStore)

    val sslContext = SSLContext.getInstance("TLS")
    sslContext.init(keyManagerFactory.getKeyManagers, trustManagerFactory.getTrustManagers, null)

    ConnectionContext.https(sslContext)
  }

  // Vérifier le certificat client
  def verifyClientCertificate(certificate: X509Certificate): IO[Boolean] = {
    IO {
      // Vérifier que le certificat est dans le truststore
      // Vérifier la validité du certificat
      // Vérifier la chaîne de certificats
      true // Simplifié
    }
  }
}

// Middleware pour extraire le certificat client
def extractClientCertificate: Directive1[Option[X509Certificate]] = {
  extractRequest.flatMap { request =>
    // Extraire le certificat client de la requête TLS
    provide(None) // Simplifié
  }
}

// Route protégée par mTLS
val mTLSProtectedRoute = {
  extractClientCertificate { certOpt =>
    certOpt match {
      case Some(cert) =>
        // Vérifier le certificat
        onSuccess(verifyCertificate(cert).unsafeToFuture()) {
          case true =>
            // Route protégée accessible
            complete("Access granted")
          case false =>
            complete(StatusCodes.Unauthorized, "Invalid client certificate")
        }
      case None =>
        complete(StatusCodes.Unauthorized, "Client certificate required")
    }
  }
}
```

### Rate limiting avancé

Rate limiting adaptatif pour protéger contre les abus :

```scala
package com.bank.openbanking.ratelimit

import akka.http.scaladsl.server.Directives._
import cats.effect.IO
import cats.effect.Ref
import java.time.{Duration, Instant}
import scala.collection.mutable

// Rate limiter adaptatif
class AdaptiveRateLimiter(
  baseLimit: Int = 100,
  windowSeconds: Int = 60
) {

  private val limits = mutable.Map[String, RateLimitInfo]()
  private val counters = mutable.Map[String, RequestCounter]()

  // Vérifier le rate limit avec stratégie adaptative
  def checkRateLimit(
    identifier: String,
    endpoint: String,
    userTier: UserTier = UserTier.Standard
  ): IO[RateLimitResult] = {
    IO {
      val key = s"$identifier:$endpoint"
      val counter = counters.getOrElseUpdate(key, RequestCounter())
      
      // Calculer la limite selon le tier utilisateur
      val limit = calculateLimit(userTier, endpoint)
      
      // Réinitialiser le compteur si la fenêtre est expirée
      val now = Instant.now()
      if (Duration.between(counter.windowStart, now).toSeconds >= windowSeconds) {
        counter.reset(now)
      }
      
      // Vérifier la limite
      if (counter.count < limit) {
        counter.increment()
        RateLimitResult.Allowed(limit - counter.count)
      } else {
        RateLimitResult.RateLimited(
          limit = limit,
          resetAt = counter.windowStart.plusSeconds(windowSeconds)
        )
      }
    }
  }

  private def calculateLimit(tier: UserTier, endpoint: String): Int = {
    val base = tier match {
      case UserTier.Basic => baseLimit
      case UserTier.Standard => baseLimit * 2
      case UserTier.Premium => baseLimit * 5
      case UserTier.Enterprise => baseLimit * 10
    }
    
    // Ajuster selon l'endpoint
    endpoint match {
      case "/api/accounts" => base
      case "/api/transactions" => base * 2
      case "/api/payments" => base / 2 // Plus restrictif pour les paiements
      case _ => base
    }
  }
}

sealed trait UserTier
object UserTier {
  case object Basic extends UserTier
  case object Standard extends UserTier
  case object Premium extends UserTier
  case object Enterprise extends UserTier
}

case class RequestCounter(
  count: Int = 0,
  windowStart: Instant = Instant.now()
) {
  def increment(): RequestCounter = copy(count = count + 1)
  def reset(newStart: Instant): RequestCounter = copy(count = 0, windowStart = newStart)
}

sealed trait RateLimitResult
object RateLimitResult {
  case class Allowed(remaining: Int) extends RateLimitResult
  case class RateLimited(limit: Int, resetAt: Instant) extends RateLimitResult
}
```

### Protection contre les attaques

Protection contre les attaques courantes :

```scala
package com.bank.openbanking.protection

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.model.StatusCodes
import cats.effect.IO
import scala.collection.mutable

// Protection contre les attaques
class AttackProtection(
  ipWhitelist: Set[String] = Set.empty,
  ipBlacklist: Set[String] = Set.empty
) {

  private val suspiciousIPs = mutable.Map[String, SuspiciousActivity]()

  // Vérifier et bloquer les IPs suspectes
  def checkIP(ip: String): IO[IPCheckResult] = {
    IO {
      if (ipBlacklist.contains(ip)) {
        IPCheckResult.Blocked("IP is blacklisted")
      } else if (ipWhitelist.nonEmpty && !ipWhitelist.contains(ip)) {
        IPCheckResult.Blocked("IP not whitelisted")
      } else {
        checkSuspiciousActivity(ip) match {
          case Some(activity) if activity.score > 100 =>
            IPCheckResult.Blocked(s"Suspicious activity detected: ${activity.reason}")
          case _ =>
            IPCheckResult.Allowed
        }
      }
    }
  }

  // Détecter les activités suspectes
  private def checkSuspiciousActivity(ip: String): Option[SuspiciousActivity] = {
    suspiciousIPs.get(ip)
  }

  // Enregistrer une activité suspecte
  def recordSuspiciousActivity(
    ip: String,
    activityType: ActivityType,
    details: String
  ): Unit = {
    val activity = suspiciousIPs.getOrElseUpdate(ip, SuspiciousActivity(ip, 0, ""))
    val newScore = activity.score + (activityType match {
      case ActivityType.BruteForce => 50
      case ActivityType.SQLInjection => 30
      case ActivityType.XSS => 20
      case ActivityType.RateLimitExceeded => 10
      case _ => 5
    })
    suspiciousIPs(ip) = activity.copy(score = newScore, reason = details)
  }
}

case class SuspiciousActivity(
  ip: String,
  score: Int,
  reason: String
)

sealed trait ActivityType
object ActivityType {
  case object BruteForce extends ActivityType
  case object SQLInjection extends ActivityType
  case object XSS extends ActivityType
  case object RateLimitExceeded extends ActivityType
  case object UnusualPattern extends ActivityType
}

sealed trait IPCheckResult
object IPCheckResult {
  case object Allowed extends IPCheckResult
  case class Blocked(reason: String) extends IPCheckResult
}

// Protection contre l'injection SQL
class SQLInjectionProtection {
  def sanitizeInput(input: String): String = {
    // Liste de patterns SQL injection
    val sqlPatterns = List(
      "'.*OR.*'.*='.*'",
      "'.*UNION.*SELECT.*",
      "'.*DROP.*TABLE.*",
      "'.*DELETE.*FROM.*",
      "'.*INSERT.*INTO.*",
      "'.*UPDATE.*SET.*"
    )
    
    val sanitized = sqlPatterns.foldLeft(input) { (acc, pattern) =>
      acc.replaceAll(pattern, "")
    }
    
    sanitized
  }

  def validateInput(input: String): Boolean = {
    val sqlPatterns = List(
      "'.*OR.*'.*='.*'",
      "'.*UNION.*SELECT.*",
      "'.*DROP.*TABLE.*"
    )
    
    !sqlPatterns.exists(pattern => input.matches(pattern))
  }
}

// Protection contre XSS
class XSSProtection {
  def sanitizeInput(input: String): String = {
    input
      .replaceAll("<script[^>]*>.*?</script>", "")
      .replaceAll("<iframe[^>]*>.*?</iframe>", "")
      .replaceAll("javascript:", "")
      .replaceAll("on\\w+\\s*=", "")
  }

  def validateInput(input: String): Boolean = {
    val xssPatterns = List(
      "<script.*>",
      "<iframe.*>",
      "javascript:",
      "on\\w+\\s*="
    )
    
    !xssPatterns.exists(pattern => input.matches(pattern))
  }
}
```

### WAF (Web Application Firewall)

Intégration d'un WAF pour protection supplémentaire :

```scala
package com.bank.openbanking.waf

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.model.{HttpRequest, HttpResponse}
import cats.effect.IO

// WAF intégré
class WebApplicationFirewall(
  rules: List[WAFRule]
) {

  // Vérifier une requête contre les règles WAF
  def checkRequest(request: HttpRequest): IO[WAFResult] = {
    IO {
      val violations = rules.flatMap { rule =>
        if (rule.matches(request)) {
          Some(WAFViolation(rule.id, rule.severity, rule.description))
        } else {
          None
        }
      }
      
      if (violations.nonEmpty) {
        WAFResult.Blocked(violations)
      } else {
        WAFResult.Allowed
      }
    }
  }

  // Middleware WAF
  def wafMiddleware: Route = {
    extractRequest { request =>
      onSuccess(checkRequest(request).unsafeToFuture()) {
        case WAFResult.Allowed =>
          pass
        case WAFResult.Blocked(violations) =>
          complete(StatusCodes.Forbidden, s"Request blocked by WAF: ${violations.map(_.description).mkString(", ")}")
      }
    }
  }
}

case class WAFRule(
  id: String,
  name: String,
  pattern: String,
  severity: Severity,
  description: String
) {
  def matches(request: HttpRequest): Boolean = {
    val uri = request.uri.toString()
    val headers = request.headers.map(_.value()).mkString(" ")
    val body = "" // Le body devrait être lu si nécessaire
    
    (uri + headers + body).matches(pattern)
  }
}

sealed trait WAFResult
object WAFResult {
  case object Allowed extends WAFResult
  case class Blocked(violations: List[WAFViolation]) extends WAFResult
}

case class WAFViolation(
  ruleId: String,
  severity: Severity,
  description: String
)
```

La sécurisation des endpoints publics est critique pour l'Open Banking, nécessitant une approche en couches pour protéger contre les attaques tout en permettant l'accès légitime aux APIs.

