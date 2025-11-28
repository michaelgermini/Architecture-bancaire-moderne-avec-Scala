# 10.4. Sécurisation des flux Kafka et REST

## Protéger les communications : sécuriser chaque canal de données

Dans un système bancaire distribué, les données transitent par de nombreux canaux : Kafka pour le messaging asynchrone, REST pour les APIs synchrones. Chaque canal doit être sécurisé pour protéger les données sensibles contre les interceptions, les modifications et les accès non autorisés.

### Sécurisation de Kafka

Kafka offre plusieurs mécanismes de sécurité : SSL/TLS pour le chiffrement, SASL pour l'authentification, et ACL pour l'autorisation :

```scala
package com.bank.security.kafka

import org.apache.kafka.clients.CommonClientConfigs
import org.apache.kafka.clients.consumer.{ConsumerConfig, KafkaConsumer}
import org.apache.kafka.clients.producer.{KafkaProducer, ProducerConfig}
import org.apache.kafka.common.config.SaslConfigs
import org.apache.kafka.common.security.auth.SecurityProtocol
import org.apache.kafka.common.serialization.{StringDeserializer, StringSerializer}
import java.util.Properties

// Configuration sécurisée pour les producteurs Kafka
class SecureKafkaProducerConfig(
  bootstrapServers: String,
  sslEnabled: Boolean = true,
  saslEnabled: Boolean = true,
  username: String,
  password: String
) {

  def createProducerConfig(): Properties = {
    val props = new Properties()
    
    // Configuration de base
    props.put(ProducerConfig.BOOTSTRAP_SERVERS_CONFIG, bootstrapServers)
    props.put(ProducerConfig.KEY_SERIALIZER_CLASS_CONFIG, classOf[StringSerializer].getName)
    props.put(ProducerConfig.VALUE_SERIALIZER_CLASS_CONFIG, classOf[StringSerializer].getName)
    
    // Configuration SSL/TLS
    if (sslEnabled) {
      props.put(CommonClientConfigs.SECURITY_PROTOCOL_CONFIG, SecurityProtocol.SASL_SSL.name)
      props.put(SslConfigs.SSL_TRUSTSTORE_LOCATION_CONFIG, "/path/to/truststore.jks")
      props.put(SslConfigs.SSL_TRUSTSTORE_PASSWORD_CONFIG, "truststore-password")
      props.put(SslConfigs.SSL_KEYSTORE_LOCATION_CONFIG, "/path/to/keystore.jks")
      props.put(SslConfigs.SSL_KEYSTORE_PASSWORD_CONFIG, "keystore-password")
      props.put(SslConfigs.SSL_KEY_PASSWORD_CONFIG, "key-password")
      props.put(SslConfigs.SSL_ENDPOINT_IDENTIFICATION_ALGORITHM_CONFIG, "https")
    }
    
    // Configuration SASL
    if (saslEnabled) {
      props.put(SaslConfigs.SASL_MECHANISM, "PLAIN")
      props.put(SaslConfigs.SASL_JAAS_CONFIG, 
        s"org.apache.kafka.common.security.plain.PlainLoginModule required username=\"$username\" password=\"$password\";")
    }
    
    // Configuration de sécurité supplémentaire
    props.put(ProducerConfig.ENABLE_IDEMPOTENCE_CONFIG, "true")
    props.put(ProducerConfig.ACKS_CONFIG, "all")
    props.put(ProducerConfig.MAX_IN_FLIGHT_REQUESTS_PER_CONNECTION, "1")
    
    props
  }

  def createProducer[K, V](): KafkaProducer[K, V] = {
    new KafkaProducer[K, V](createProducerConfig())
  }
}

// Configuration sécurisée pour les consommateurs Kafka
class SecureKafkaConsumerConfig(
  bootstrapServers: String,
  groupId: String,
  sslEnabled: Boolean = true,
  saslEnabled: Boolean = true,
  username: String,
  password: String
) {

  def createConsumerConfig(): Properties = {
    val props = new Properties()
    
    // Configuration de base
    props.put(ConsumerConfig.BOOTSTRAP_SERVERS_CONFIG, bootstrapServers)
    props.put(ConsumerConfig.GROUP_ID_CONFIG, groupId)
    props.put(ConsumerConfig.KEY_DESERIALIZER_CLASS_CONFIG, classOf[StringDeserializer].getName)
    props.put(ConsumerConfig.VALUE_DESERIALIZER_CLASS_CONFIG, classOf[StringDeserializer].getName)
    
    // Configuration SSL/TLS
    if (sslEnabled) {
      props.put(CommonClientConfigs.SECURITY_PROTOCOL_CONFIG, SecurityProtocol.SASL_SSL.name)
      props.put(SslConfigs.SSL_TRUSTSTORE_LOCATION_CONFIG, "/path/to/truststore.jks")
      props.put(SslConfigs.SSL_TRUSTSTORE_PASSWORD_CONFIG, "truststore-password")
      props.put(SslConfigs.SSL_KEYSTORE_LOCATION_CONFIG, "/path/to/keystore.jks")
      props.put(SslConfigs.SSL_KEYSTORE_PASSWORD_CONFIG, "keystore-password")
      props.put(SslConfigs.SSL_KEY_PASSWORD_CONFIG, "key-password")
      props.put(SslConfigs.SSL_ENDPOINT_IDENTIFICATION_ALGORITHM_CONFIG, "https")
    }
    
    // Configuration SASL
    if (saslEnabled) {
      props.put(SaslConfigs.SASL_MECHANISM, "PLAIN")
      props.put(SaslConfigs.SASL_JAAS_CONFIG,
        s"org.apache.kafka.common.security.plain.PlainLoginModule required username=\"$username\" password=\"$password\";")
    }
    
    // Configuration de sécurité
    props.put(ConsumerConfig.ENABLE_AUTO_COMMIT_CONFIG, "false")
    props.put(ConsumerConfig.AUTO_OFFSET_RESET_CONFIG, "earliest")
    
    props
  }

  def createConsumer[K, V](): KafkaConsumer[K, V] = {
    new KafkaConsumer[K, V](createConsumerConfig())
  }
}

// Chiffrement des messages Kafka
class KafkaMessageEncryption(
  encryptionService: EncryptionService
) {

  // Chiffrer un message avant l'envoi
  def encryptMessage[V](message: V): EncryptedMessage = {
    val serialized = serializeMessage(message)
    val encrypted = encryptionService.encrypt(serialized)
    
    EncryptedMessage(
      encryptedData = encrypted.ciphertext,
      iv = encrypted.iv,
      keyId = encrypted.keyId,
      algorithm = encrypted.algorithm
    )
  }

  // Déchiffrer un message après réception
  def decryptMessage[V](encryptedMessage: EncryptedMessage)(implicit decoder: io.circe.Decoder[V]): V = {
    val decrypted = encryptionService.decrypt(
      EncryptedData(
        ciphertext = encryptedMessage.encryptedData,
        iv = encryptedMessage.iv,
        keyId = encryptedMessage.keyId,
        algorithm = encryptedMessage.algorithm
      )
    )
    
    deserializeMessage[V](decrypted)
  }

  private def serializeMessage[V](message: V): Array[Byte] = {
    import io.circe.syntax._
    message.asJson.noSpaces.getBytes("UTF-8")
  }

  private def deserializeMessage[V](data: Array[Byte])(implicit decoder: io.circe.Decoder[V]): V = {
    import io.circe.parser._
    decode[V](new String(data, "UTF-8")) match {
      case Right(value) => value
      case Left(error) => throw new DeserializationException(s"Failed to deserialize message: $error")
    }
  }
}

case class EncryptedMessage(
  encryptedData: String,
  iv: String,
  keyId: String,
  algorithm: String
)

class DeserializationException(message: String) extends Exception(message)
```

### Sécurisation des APIs REST

Les APIs REST doivent être protégées avec HTTPS, authentification et autorisation :

```scala
package com.bank.security.rest

import akka.http.scaladsl.model.{HttpHeader, StatusCodes}
import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.{RejectionHandler, Route}
import com.bank.security.jwt.JWTService
import com.typesafe.sslconfig.akka.AkkaSSLConfig
import javax.net.ssl.SSLContext

// Configuration HTTPS
class HTTPSConfig(
  keystorePath: String,
  keystorePassword: String,
  truststorePath: String,
  truststorePassword: String
) {

  def createSSLContext(): SSLContext = {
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
    sslContext
  }
}

// Middleware de sécurité pour les APIs REST
class RESTSecurityMiddleware(
  jwtService: JWTService,
  rateLimiter: RateLimiter,
  corsConfig: CORSConfig
) {

  // Directive pour forcer HTTPS
  def requireHTTPS: Route = {
    extractRequest { request =>
      if (request.uri.scheme == "https" || request.header("X-Forwarded-Proto").exists(_.value() == "https")) {
        pass
      } else {
        redirect(uri"https://${request.uri.authority}${request.uri.path}", StatusCodes.MovedPermanently)
      }
    }
  }

  // Directive pour la validation JWT
  def validateJWT: Directive1[JwtClaims] = {
    extractCredentials.flatMap {
      case Some(Authorization(OAuth2BearerToken(token))) =>
        jwtService.validateToken(token) match {
          case Right(claims) =>
            // Vérifier l'expiration
            claims.exp match {
              case Some(exp) if exp > System.currentTimeMillis() / 1000 =>
                provide(claims)
              case _ =>
                complete(StatusCodes.Unauthorized, "Token expired")
            }
          case Left(error) =>
            complete(StatusCodes.Unauthorized, s"Invalid token: $error")
        }
      case _ =>
        complete(StatusCodes.Unauthorized, "Missing or invalid authorization header")
    }
  }

  // Directive pour le rate limiting
  def rateLimit(clientId: String): Route = {
    extractClientIP { ip =>
      val identifier = s"$clientId:$ip"
      onSuccess(rateLimiter.checkRateLimit(identifier).unsafeToFuture()) {
        case RateLimitResult.Allowed =>
          pass
        case RateLimitResult.RateLimited(remaining, resetAt) =>
          respondWithHeaders(
            RawHeader("X-RateLimit-Limit", rateLimiter.limit.toString),
            RawHeader("X-RateLimit-Remaining", remaining.toString),
            RawHeader("X-RateLimit-Reset", resetAt.toString)
          ) {
            complete(StatusCodes.TooManyRequests, "Rate limit exceeded")
          }
      }
    }
  }

  // Directive pour CORS
  def handleCORS: Route = {
    respondWithHeaders(
      RawHeader("Access-Control-Allow-Origin", corsConfig.allowedOrigins.mkString(", ")),
      RawHeader("Access-Control-Allow-Methods", corsConfig.allowedMethods.mkString(", ")),
      RawHeader("Access-Control-Allow-Headers", corsConfig.allowedHeaders.mkString(", ")),
      RawHeader("Access-Control-Max-Age", corsConfig.maxAge.toString)
    )
  }

  // Directive pour les headers de sécurité
  def securityHeaders: Route = {
    respondWithHeaders(
      RawHeader("Strict-Transport-Security", "max-age=31536000; includeSubDomains"),
      RawHeader("X-Content-Type-Options", "nosniff"),
      RawHeader("X-Frame-Options", "DENY"),
      RawHeader("X-XSS-Protection", "1; mode=block"),
      RawHeader("Content-Security-Policy", "default-src 'self'"),
      RawHeader("Referrer-Policy", "strict-origin-when-cross-origin")
    )
  }

  // Route sécurisée complète
  def secureRoute(inner: Route): Route = {
    requireHTTPS {
      securityHeaders {
        handleCORS {
          validateJWT { claims =>
            rateLimit(claims.sub) {
              inner
            }
          }
        }
      }
    }
  }
}

case class CORSConfig(
  allowedOrigins: List[String],
  allowedMethods: List[String] = List("GET", "POST", "PUT", "DELETE", "OPTIONS"),
  allowedHeaders: List[String] = List("Content-Type", "Authorization"),
  maxAge: Int = 3600
)

// Rate limiter
class RateLimiter(
  limit: Int = 100,
  windowSeconds: Int = 60
) {
  private val cache = new java.util.concurrent.ConcurrentHashMap[String, RateLimitInfo]()

  def checkRateLimit(identifier: String): IO[RateLimitResult] = {
    IO {
      val now = System.currentTimeMillis()
      val windowStart = now - (windowSeconds * 1000)
      
      val info = cache.compute(identifier, (_, existing) => {
        existing match {
          case null =>
            RateLimitInfo(count = 1, windowStart = now)
          case existing if existing.windowStart < windowStart =>
            RateLimitInfo(count = 1, windowStart = now)
          case existing =>
            existing.copy(count = existing.count + 1)
        }
      })
      
      if (info.count <= limit) {
        RateLimitResult.Allowed
      } else {
        val resetAt = info.windowStart + (windowSeconds * 1000)
        RateLimitResult.RateLimited(
          remaining = 0,
          resetAt = resetAt
        )
      }
    }
  }
}

case class RateLimitInfo(
  count: Int,
  windowStart: Long
)

sealed trait RateLimitResult
object RateLimitResult {
  case object Allowed extends RateLimitResult
  case class RateLimited(remaining: Int, resetAt: Long) extends RateLimitResult
}
```

### Validation et sanitization des entrées

Toutes les entrées doivent être validées et sanitizées :

```scala
package com.bank.security.validation

import akka.http.scaladsl.server.Directives._
import cats.data.Validated
import cats.implicits._

// Validateur d'entrées
class InputValidator {

  // Validation des entrées utilisateur
  def validateInput[T](input: T, validators: List[Validator[T]]): Validated[List[ValidationError], T] = {
    validators.traverse(_.validate(input)).map(_ => input)
  }

  // Sanitization pour prévenir les injections
  def sanitize(input: String): String = {
    input
      .replaceAll("<script[^>]*>.*?</script>", "") // XSS
      .replaceAll("'", "''") // SQL injection
      .replaceAll(";", "") // Command injection
      .trim
  }

  // Validation de format
  def validateEmail(email: String): Validated[ValidationError, String] = {
    val emailRegex = "^[A-Za-z0-9+_.-]+@[A-Za-z0-9.-]+\\.[A-Z|a-z]{2,}$".r
    if (emailRegex.matches(email)) {
      Validated.valid(email)
    } else {
      Validated.invalid(ValidationError("Invalid email format"))
    }
  }

  def validateAccountNumber(accountNumber: String): Validated[ValidationError, String] = {
    val accountRegex = "^[0-9]{8,12}$".r
    if (accountRegex.matches(accountNumber)) {
      Validated.valid(accountNumber)
    } else {
      Validated.invalid(ValidationError("Invalid account number format"))
    }
  }

  def validateAmount(amount: BigDecimal): Validated[ValidationError, BigDecimal] = {
    if (amount > 0 && amount <= 1000000) {
      Validated.valid(amount)
    } else {
      Validated.invalid(ValidationError("Amount must be between 0 and 1,000,000"))
    }
  }
}

trait Validator[T] {
  def validate(value: T): Validated[ValidationError, T]
}

case class ValidationError(message: String)

// Directive de validation
def validateRequest[T](validator: Validator[T]): Directive1[T] = {
  entity(as[T]).flatMap { value =>
    validator.validate(value) match {
      case Validated.Valid(validValue) =>
        provide(validValue)
      case Validated.Invalid(errors) =>
        complete(StatusCodes.BadRequest, errors.map(_.message).mkString(", "))
    }
  }
}
```

### Audit des accès

Tous les accès aux APIs doivent être audités :

```scala
package com.bank.security.audit

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.model.HttpRequest
import java.time.Instant

// Middleware d'audit
class AuditMiddleware(
  auditLogger: AuditLogger
) {

  def auditAccess: Route = {
    extractRequest { request =>
      extractClientIP { ip =>
        extractCredentials { credentials =>
          val auditEntry = AuditEntry(
            timestamp = Instant.now(),
            method = request.method.value,
            path = request.uri.path.toString(),
            queryParams = request.uri.queryString().getOrElse(""),
            clientIP = ip.toOption.map(_.getHostAddress).getOrElse("unknown"),
            userAgent = request.header("User-Agent").map(_.value()).getOrElse("unknown"),
            userId = credentials.map(_.identifier()).getOrElse("anonymous"),
            statusCode = None, // Sera rempli après la réponse
            responseTime = None // Sera calculé après la réponse
          )
          
          val startTime = System.currentTimeMillis()
          
          mapResponse { response =>
            val endTime = System.currentTimeMillis()
            val responseTime = endTime - startTime
            
            auditLogger.log(auditEntry.copy(
              statusCode = Some(response.status.intValue()),
              responseTime = Some(responseTime)
            ))
            
            response
          }
        }
      }
    }
  }
}

case class AuditEntry(
  timestamp: Instant,
  method: String,
  path: String,
  queryParams: String,
  clientIP: String,
  userAgent: String,
  userId: String,
  statusCode: Option[Int],
  responseTime: Option[Long]
)

trait AuditLogger {
  def log(entry: AuditEntry): Unit
}
```

La sécurisation des flux Kafka et REST est essentielle pour protéger les données sensibles dans un système bancaire distribué, garantissant la confidentialité, l'intégrité et la disponibilité des communications.

