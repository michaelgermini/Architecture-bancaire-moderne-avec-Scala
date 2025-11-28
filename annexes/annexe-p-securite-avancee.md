# Annexe P — Guide de sécurité avancée

## Chiffrement, mTLS, gestion des secrets et sécurité réseau

Cette annexe présente les configurations de sécurité avancées pour les systèmes bancaires Scala en production.

> ⚠️ **Attention** : La sécurité bancaire est réglementée. Un incident de sécurité peut entraîner des sanctions financières importantes et une perte de confiance. Ne compromettez jamais la sécurité pour la performance.

### Formules de sécurité cryptographique

**Force d'un algorithme de chiffrement :**
```
Force = 2^(taille_clé_en_bits)
AES-256 : 2^256 ≈ 1.16 × 10^77 combinaisons possibles
```

**Temps de cassage estimé (brute force) :**
```
Temps = (2^taille_clé) / (tentatives_par_seconde)
AES-256 avec 10^18 tentatives/sec : ~3.31 × 10^56 années
```

**Entropie d'un mot de passe :**
```
Entropie = log2(nombre_caractères_possibles^longueur)
Exemple : 95 caractères possibles, longueur 12
Entropie = log2(95^12) ≈ 78.8 bits
```

**Taux de rotation des secrets :**
```
Fréquence rotation = 1 / Durée_validité
Recommandation : Rotation tous les 90 jours pour clés critiques
```

### Tableau de classification des algorithmes de chiffrement

| Algorithme | Taille Clé | Force | Performance | Cas d'usage | Statut |
|------------|-----------|-------|-------------|-------------|--------|
| **AES-128** | 128 bits | Très élevée | Élevée | Données générales | ✅ Recommandé |
| **AES-256** | 256 bits | Maximale | Élevée | Données sensibles | ✅ Recommandé |
| **RSA-2048** | 2048 bits | Élevée | Faible | Échange de clés | ✅ Recommandé |
| **RSA-4096** | 4096 bits | Très élevée | Très faible | Clés long terme | ✅ Recommandé |
| **ChaCha20-Poly1305** | 256 bits | Maximale | Très élevée | Mobile, IoT | ✅ Recommandé |
| **DES** | 56 bits | Faible | Moyenne | - | ❌ Déprécié |
| **3DES** | 168 bits | Moyenne | Faible | Legacy | ⚠️ À remplacer |
| **MD5** | - | Très faible | Élevée | - | ❌ Non sécurisé |
| **SHA-256** | - | Élevée | Élevée | Hashing | ✅ Recommandé |

> 💡 **Conseil** : Utilisez AES-256 pour le chiffrement au repos et TLS 1.3 pour le chiffrement en transit. Évitez les algorithmes dépréciés même pour la compatibilité legacy.

### Chiffrement des données

#### Chiffrement au repos avec AES-256

```scala
package com.bank.security.encryption

import javax.crypto.Cipher
import javax.crypto.spec.{SecretKeySpec, IvParameterSpec}
import java.security.SecureRandom
import java.util.Base64
import cats.effect.IO

class AESEncryption(key: Array[Byte]) {
  // AES-256 nécessite une clé de 32 bytes (256 bits)
  // Formule : Taille clé = 256 bits / 8 = 32 bytes
  require(key.length == 32, s"AES-256 requires 32-byte key, got ${key.length} bytes")
  
  private val algorithm = "AES/CBC/PKCS5Padding"
  private val keySpec = new SecretKeySpec(key, "AES")
  
  def encrypt(plaintext: String): IO[String] = IO.delay {
    val cipher = Cipher.getInstance(algorithm)
    // IV (Initialization Vector) : 16 bytes pour AES (128 bits)
    // Formule : Taille IV = Taille bloc AES = 128 bits = 16 bytes
    val iv = new Array[Byte](16)
    new SecureRandom().nextBytes(iv)
    val ivSpec = new IvParameterSpec(iv)
    
    cipher.init(Cipher.ENCRYPT_MODE, keySpec, ivSpec)
    val ciphertext = cipher.doFinal(plaintext.getBytes("UTF-8"))
    
    // Préfixer l'IV au ciphertext pour permettre le déchiffrement
    // Taille totale = Taille IV (16) + Taille ciphertext
    val combined = iv ++ ciphertext
    Base64.getEncoder.encodeToString(combined)
  }
  
> ✓ **Bonnes pratiques** : Utilisez toujours un IV aléatoire unique pour chaque chiffrement. Ne réutilisez jamais le même IV avec la même clé.
  
  def decrypt(ciphertext: String): IO[String] = IO.delay {
    val combined = Base64.getDecoder.decode(ciphertext)
    val iv = combined.take(16)
    val encrypted = combined.drop(16)
    
    val cipher = Cipher.getInstance(algorithm)
    val ivSpec = new IvParameterSpec(iv)
    cipher.init(Cipher.DECRYPT_MODE, keySpec, ivSpec)
    
    val plaintext = cipher.doFinal(encrypted)
    new String(plaintext, "UTF-8")
  }
}

// Usage pour chiffrer les données sensibles
class SecureAccountRepository[F[_]: Sync](
  underlying: AccountRepository[F],
  encryption: AESEncryption
) extends AccountRepository[F] {
  
  override def save(account: Account): F[Account] = {
    val encryptedIban = encryption.encrypt(account.iban.value)
    val encryptedAccount = account.copy(iban = Iban(encryptedIban))
    underlying.save(encryptedAccount)
  }
  
  override def findById(id: AccountId): F[Option[Account]] = {
    underlying.findById(id).map(_.map { account =>
      val decryptedIban = encryption.decrypt(account.iban.value)
      account.copy(iban = Iban(decryptedIban))
    })
  }
}
```

#### Chiffrement en transit avec TLS 1.3

```scala
package com.bank.security.tls

import org.http4s.server.Server
import org.http4s.ember.server.EmberServerBuilder
import cats.effect.IO
import javax.net.ssl.{SSLContext, KeyManagerFactory, TrustManagerFactory}
import java.security.KeyStore
import java.io.FileInputStream

class TLSServerConfig(
  keystorePath: String,
  keystorePassword: String,
  truststorePath: String,
  truststorePassword: String
) {
  
  def createSSLContext: IO[SSLContext] = IO.delay {
    val sslContext = SSLContext.getInstance("TLSv1.3")
    
    // KeyManager pour le serveur
    val keyStore = KeyStore.getInstance("JKS")
    keyStore.load(new FileInputStream(keystorePath), keystorePassword.toCharArray)
    val keyManagerFactory = KeyManagerFactory.getInstance("SunX509")
    keyManagerFactory.init(keyStore, keystorePassword.toCharArray)
    
    // TrustManager pour valider les certificats clients
    val trustStore = KeyStore.getInstance("JKS")
    trustStore.load(new FileInputStream(truststorePath), truststorePassword.toCharArray)
    val trustManagerFactory = TrustManagerFactory.getInstance("SunX509")
    trustManagerFactory.init(trustStore)
    
    sslContext.init(
      keyManagerFactory.getKeyManagers,
      trustManagerFactory.getTrustManagers,
      new SecureRandom()
    )
    
    sslContext
  }
  
  def createServer(routes: HttpRoutes[IO]): Resource[IO, Server] = {
    for {
      sslContext <- Resource.eval(createSSLContext)
      server <- EmberServerBuilder.default[IO]
        .withHost(host"0.0.0.0")
        .withPort(port"8443")
        .withTLS(sslContext)
        .withHttpApp(routes.orNotFound)
        .build
    } yield server
  }
}
```

### Mutual TLS (mTLS)

#### Configuration mTLS pour microservices

```scala
package com.bank.security.mtls

import org.http4s.client.Client
import org.http4s.ember.client.EmberClientBuilder
import cats.effect.IO
import javax.net.ssl.{SSLContext, KeyManagerFactory, TrustManagerFactory}
import java.security.KeyStore

class MTLSClientConfig(
  clientKeystorePath: String,
  clientKeystorePassword: String,
  serverTruststorePath: String,
  serverTruststorePassword: String
) {
  
  def createSSLContext: IO[SSLContext] = IO.delay {
    val sslContext = SSLContext.getInstance("TLSv1.3")
    
    // KeyManager pour l'authentification client
    val clientKeyStore = KeyStore.getInstance("PKCS12")
    clientKeyStore.load(
      new FileInputStream(clientKeystorePath),
      clientKeystorePassword.toCharArray
    )
    val keyManagerFactory = KeyManagerFactory.getInstance("SunX509")
    keyManagerFactory.init(clientKeyStore, clientKeystorePassword.toCharArray)
    
    // TrustManager pour valider le certificat serveur
    val serverTrustStore = KeyStore.getInstance("JKS")
    serverTrustStore.load(
      new FileInputStream(serverTruststorePath),
      serverTruststorePassword.toCharArray
    )
    val trustManagerFactory = TrustManagerFactory.getInstance("SunX509")
    trustManagerFactory.init(serverTrustStore)
    
    sslContext.init(
      keyManagerFactory.getKeyManagers,
      trustManagerFactory.getTrustManagers,
      new SecureRandom()
    )
    
    sslContext
  }
  
  def createClient: Resource[IO, Client[IO]] = {
    for {
      sslContext <- Resource.eval(createSSLContext)
      client <- EmberClientBuilder.default[IO]
        .withTLSContext(sslContext)
        .build
    } yield client
  }
}

// Middleware pour valider les certificats clients
class MTLSMiddleware[F[_]: Sync] extends HttpRoutes[F] {
  
  def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes[F] { req =>
      val clientCert = req.attributes.lookup(org.http4s.server.ssl.SSLSessionKey)
      
      clientCert match {
        case Some(session) =>
          val peerCertificates = session.getPeerCertificates
          if (peerCertificates.nonEmpty && validateCertificate(peerCertificates.head)) {
            routes(req)
          } else {
            Response[F](Status.Forbidden)
              .withEntity("Invalid client certificate")
              .pure[F]
          }
        case None =>
          Response[F](Status.Unauthorized)
            .withEntity("Client certificate required")
            .pure[F]
      }
    }
  }
  
  private def validateCertificate(cert: java.security.cert.Certificate): Boolean = {
    // Valider le certificat selon les règles métier
    // Vérifier le CN, l'émetteur, la date d'expiration, etc.
    true
  }
}
```

### Gestion des secrets

#### Intégration avec HashiCorp Vault

```scala
package com.bank.security.secrets

import org.http4s.client.Client
import org.http4s.{Uri, Method, Request}
import io.circe.generic.auto._
import cats.effect.IO

case class VaultSecret(
  data: Map[String, String]
)

class VaultSecretManager[F[_]: Sync](
  vaultUrl: String,
  vaultToken: String,
  httpClient: Client[F]
) {
  
  def getSecret(path: String): F[Map[String, String]] = {
    val uri = Uri.unsafeFromString(s"$vaultUrl/v1/secret/data/$path")
    val request = Request[F](
      method = Method.GET,
      uri = uri
    ).putHeaders(
      Header("X-Vault-Token", vaultToken)
    )
    
    httpClient.expect[VaultSecret](request).map(_.data)
  }
  
  def rotateSecret(path: String): F[Unit] = {
    // Générer un nouveau secret
    val newSecret = generateSecureSecret()
    
    // Stocker dans Vault
    val uri = Uri.unsafeFromString(s"$vaultUrl/v1/secret/data/$path")
    val request = Request[F](
      method = Method.POST,
      uri = uri
    ).putHeaders(
      Header("X-Vault-Token", vaultToken)
    ).withEntity(
      Map("data" -> Map("value" -> newSecret))
    )
    
    httpClient.expect[Unit](request)
  }
  
  private def generateSecureSecret(): String = {
    val random = new SecureRandom()
    val bytes = new Array[Byte](32)
    random.nextBytes(bytes)
    Base64.getEncoder.encodeToString(bytes)
  }
}

// Usage dans l'application
class SecureConfigLoader[F[_]: Sync](
  vaultManager: VaultSecretManager[F]
) {
  
  def loadDatabaseConfig: F[DatabaseConfig] = {
    for {
      secrets <- vaultManager.getSecret("banking/database")
      config = DatabaseConfig(
        url = secrets("url"),
        username = secrets("username"),
        password = secrets("password")
      )
    } yield config
  }
  
  def loadApiKeys: F[ApiKeys] = {
    for {
      secrets <- vaultManager.getSecret("banking/api-keys")
      keys = ApiKeys(
        internalApiKey = secrets("internal"),
        externalApiKey = secrets("external")
      )
    } yield keys
  }
}
```

#### Rotation automatique des secrets

```scala
package com.bank.security.rotation

import cats.effect.IO
import cats.effect.Temporal
import scala.concurrent.duration._

class SecretRotationService[F[_]: Temporal](
  vaultManager: VaultSecretManager[F],
  rotationInterval: FiniteDuration = 30.days
) {
  
  def startRotation: F[Unit] = {
    val rotationTask = Temporal[F].sleep(rotationInterval) >> rotateAllSecrets >> startRotation
    
    Temporal[F].start(rotationTask).void
  }
  
  private def rotateAllSecrets: F[Unit] = {
    val secretPaths = List(
      "banking/database",
      "banking/api-keys",
      "banking/encryption-keys"
    )
    
    secretPaths.traverse_(vaultManager.rotateSecret)
  }
}
```

### Sécurité réseau

#### Rate Limiting

```scala
package com.bank.security.ratelimit

import cats.effect.IO
import cats.effect.Ref
import scala.concurrent.duration._

case class RateLimitConfig(
  maxRequests: Int,
  window: FiniteDuration
)

class RateLimiter[F[_]: Sync](
  config: RateLimitConfig
) {
  private case class RequestWindow(
    count: Int,
    resetAt: Long
  )
  
  private val requests: Ref[F, Map[String, RequestWindow]] = 
    Ref.unsafe(Map.empty)
  
  def checkLimit(clientId: String): F[Boolean] = {
    val now = System.currentTimeMillis()
    
    requests.modify { map =>
      map.get(clientId) match {
        case Some(window) if window.resetAt > now =>
          if (window.count < config.maxRequests) {
            val updated = window.copy(count = window.count + 1)
            (map + (clientId -> updated), true)
          } else {
            (map, false)
          }
        case _ =>
          val newWindow = RequestWindow(
            count = 1,
            resetAt = now + config.window.toMillis
          )
          (map + (clientId -> newWindow), true)
      }
    }
  }
}

// Middleware de rate limiting
class RateLimitMiddleware[F[_]: Sync](
  rateLimiter: RateLimiter[F]
) extends HttpRoutes[F] {
  
  def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes[F] { req =>
      extractClientId(req).flatMap { clientId =>
        rateLimiter.checkLimit(clientId).flatMap {
          case true => routes(req)
          case false =>
            Response[F](Status.TooManyRequests)
              .withHeaders(Header("Retry-After", "60"))
              .withEntity("Rate limit exceeded")
              .pure[F]
        }
      }
    }
  }
  
  private def extractClientId(req: Request[F]): F[String] = {
    req.headers.get("X-Client-Id")
      .map(_.value)
      .orElse(req.remoteAddr.map(_.toString))
      .getOrElse("unknown")
      .pure[F]
  }
}
```

#### IP Whitelisting

```scala
package com.bank.security.network

import org.http4s.HttpRoutes
import cats.effect.IO
import java.net.InetAddress

class IPWhitelistMiddleware[F[_]: Sync](
  allowedIPs: Set[String]
) extends HttpRoutes[F] {
  
  def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes[F] { req =>
      req.remoteAddr match {
        case Some(addr) if isAllowed(addr.toString) =>
          routes(req)
        case _ =>
          Response[F](Status.Forbidden)
            .withEntity("IP address not whitelisted")
            .pure[F]
      }
    }
  }
  
  private def isAllowed(ip: String): Boolean = {
    allowedIPs.contains(ip) || 
    allowedIPs.exists(allowed => ipMatchesCIDR(ip, allowed))
  }
  
  private def ipMatchesCIDR(ip: String, cidr: String): Boolean = {
    // Implémentation de vérification CIDR
    // Exemple: "10.0.0.0/8" matches "10.1.2.3"
    true // Simplifié
  }
}
```

### Audit de sécurité

#### Journalisation des événements de sécurité

```scala
package com.bank.security.audit

import java.time.Instant
import java.util.UUID

sealed trait SecurityEvent
case class AuthenticationSuccess(userId: String, ip: String, timestamp: Instant) extends SecurityEvent
case class AuthenticationFailure(userId: String, ip: String, reason: String, timestamp: Instant) extends SecurityEvent
case class AuthorizationFailure(userId: String, resource: String, action: String, timestamp: Instant) extends SecurityEvent
case class SecretAccess(path: String, userId: String, timestamp: Instant) extends SecurityEvent
case class RateLimitExceeded(clientId: String, ip: String, timestamp: Instant) extends SecurityEvent

class SecurityAuditLogger[F[_]: Sync](
  repository: AuditRepository[F]
) {
  
  def log(event: SecurityEvent): F[Unit] = {
    val auditLog = AuditLog(
      id = UUID.randomUUID(),
      eventType = event.getClass.getSimpleName,
      userId = extractUserId(event),
      details = serializeEvent(event),
      timestamp = Instant.now(),
      severity = determineSeverity(event)
    )
    
    repository.save(auditLog)
  }
  
  private def extractUserId(event: SecurityEvent): Option[String] = event match {
    case AuthenticationSuccess(userId, _, _) => Some(userId)
    case AuthenticationFailure(userId, _, _, _) => Some(userId)
    case AuthorizationFailure(userId, _, _, _) => Some(userId)
    case SecretAccess(_, userId, _) => Some(userId)
    case _ => None
  }
  
  private def serializeEvent(event: SecurityEvent): Map[String, String] = {
    // Sérialisation de l'événement
    Map.empty
  }
  
  private def determineSeverity(event: SecurityEvent): String = event match {
    case AuthenticationFailure(_, _, _, _) => "HIGH"
    case AuthorizationFailure(_, _, _, _) => "HIGH"
    case RateLimitExceeded(_, _, _) => "MEDIUM"
    case _ => "LOW"
  }
}
```

### Tableau de rotation des secrets

| Type de Secret | Durée Validité | Fréquence Rotation | Méthode | Criticité |
|----------------|----------------|-------------------|---------|-----------|
| **Clés de chiffrement** | 90 jours | Automatique | Vault | Critique |
| **Certificats TLS** | 1 an | Automatique (Let's Encrypt) | ACME | Critique |
| **Mots de passe DB** | 180 jours | Automatique | Vault | Haute |
| **API Keys** | 365 jours | Manuelle | Rotation manuelle | Moyenne |
| **Tokens OAuth2** | 1 heure | Automatique | Refresh token | Haute |
| **JWT Secrets** | 90 jours | Automatique | Vault | Haute |

**Formule de calcul de la date de rotation :**
```
Date rotation = Date création + Durée validité
Exemple : Créé le 2024-01-01, validité 90 jours
          Rotation le 2024-03-31
```

> ⚠️ **Attention** : Les secrets expirés doivent être immédiatement invalidés. Ne gardez jamais d'anciens secrets "au cas où".

### Checklist de sécurité

#### Configuration de base
- [ ] TLS 1.3 activé pour toutes les communications
- [ ] mTLS configuré pour les communications inter-services
- [ ] Chiffrement au repos pour les données sensibles (AES-256)
- [ ] Secrets stockés dans un gestionnaire de secrets (Vault)
- [ ] Rotation automatique des secrets configurée selon le tableau ci-dessus

> 💡 **Conseil** : Automatisez autant que possible la rotation des secrets. Les rotations manuelles sont souvent oubliées et créent des risques de sécurité.

#### Réseau
- [ ] Rate limiting activé sur tous les endpoints publics
- [ ] IP whitelisting pour les endpoints sensibles
- [ ] Firewall configuré correctement
- [ ] Network policies Kubernetes en place

#### Authentification et autorisation
- [ ] OAuth2/JWT implémenté correctement
- [ ] Validation des tokens avec vérification de signature
- [ ] Expiration des tokens configurée
- [ ] Refresh tokens implémentés

#### Audit
- [ ] Tous les événements de sécurité journalisés
- [ ] Alertes configurées pour les événements critiques
- [ ] Rétention des logs conforme aux réglementations
- [ ] Accès aux logs restreint et audité

Cette configuration de sécurité avancée garantit la protection des systèmes bancaires contre les menaces modernes.

