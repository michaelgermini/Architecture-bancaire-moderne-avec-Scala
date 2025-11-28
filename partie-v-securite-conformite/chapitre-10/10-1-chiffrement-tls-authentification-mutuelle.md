# 10.1. Chiffrement, TLS et authentification mutuelle

## La forteresse numérique : quand la sécurité devient une obsession

Imaginez un instant que vous êtes le gardien d'une banque fort knoxienne moderne. Les murs sont impénétrables, les coffres-forts sont à combinaison rotative, et chaque employé porte une carte d'accès biométrique. Mais dans le monde numérique, cette sécurité physique doit être reproduite bit par bit, connexion par connexion.

Dans les systèmes bancaires, la sécurité n'est pas une fonctionnalité optionnelle – c'est le fondement même de la confiance. Une faille de sécurité ne coûte pas seulement de l'argent ; elle détruit la réputation et peut faire chavirer des économies entières. Scala, avec son système de types forts et son écosystème de sécurité, transforme cette complexité en architectures robustes et vérifiables.

### Les piliers de la sécurité réseau

#### TLS 1.3 : le chiffrement de bout en bout

```scala
// Configuration TLS avancée pour les applications bancaires
object TLSConfiguration {

  // Certificats et clés pour l'authentification mutuelle
  case class TLSCredentials(
    serverCert: X509Certificate,
    serverKey: PrivateKey,
    clientCAs: Set[X509Certificate], // Autorités de certification client
    trustStore: KeyStore,
    keyStore: KeyStore
  )

  // Configuration SSLContext pour TLS 1.3
  def createSecureSSLContext(credentials: TLSCredentials): SSLContext = {
    val sslContext = SSLContext.getInstance("TLSv1.3")

    // KeyManager pour le certificat serveur
    val keyManagerFactory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm)
    credentials.keyStore.load(null, null)
    keyManagerFactory.init(credentials.keyStore, Array.emptyCharArray)

    // TrustManager pour la validation des certificats clients
    val trustManagerFactory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm)
    credentials.trustStore.load(null, null)
    trustManagerFactory.init(credentials.trustStore)

    // Configuration du SSLContext
    sslContext.init(
      keyManagerFactory.getKeyManagers,
      trustManagerFactory.getTrustManagers,
      new SecureRandom()
    )

    sslContext
  }

  // Paramètres de sécurité renforcés
  val secureSSLParameters = {
    val params = SSLParameters()

    // Protocoles autorisés (TLS 1.3 uniquement)
    params.setProtocols(Array("TLSv1.3"))

    // Suites de chiffrement approuvées par la BSI/ANSSI
    params.setCipherSuites(Array(
      "TLS_AES_256_GCM_SHA384",     // Suite recommandée
      "TLS_AES_128_GCM_SHA256",     // Suite de fallback
      "TLS_CHACHA20_POLY1305_SHA256" // Alternative moderne
    ))

    // Authentification mutuelle obligatoire
    params.setNeedClientAuth(true)

    // Renégociation désactivée (vulnérabilité ancienne)
    params.setEnableRetransmissions(false)

    params
  }
}

// Client TLS sécurisé avec Scala
class SecureTLSClient(sslContext: SSLContext) {

  def createSecureConnection(host: String, port: Int): SSLSocket = {
    val socketFactory = sslContext.getSocketFactory
    val socket = socketFactory.createSocket(host, port).asInstanceOf[SSLSocket]

    // Application des paramètres de sécurité
    socket.setSSLParameters(TLSConfiguration.secureSSLParameters)

    // Validation supplémentaire du certificat
    socket.addHandshakeCompletedListener { event =>
      val session = event.getSession
      validateCertificateChain(session.getPeerCertificates)
      validateCertificateRevocation(session.getPeerCertificates.head)
    }

    socket
  }

  private def validateCertificateChain(chain: Array[X509Certificate]): Unit = {
    try {
      val certPath = CertificateFactory.getInstance("X.509")
        .generateCertPath(chain.toList.asJava)

      val pkixParams = new PKIXParameters(TLSConfiguration.trustStore)
      pkixParams.setRevocationEnabled(true)

      val validator = CertPathValidator.getInstance("PKIX")
      validator.validate(certPath, pkixParams)
    } catch {
      case e: CertPathValidatorException =>
        throw new SecurityException("Chaîne de certificats invalide", e)
      case e: CertificateException =>
        throw new SecurityException("Certificat mal formé", e)
    }
  }

  private def validateCertificateRevocation(cert: X509Certificate): Unit = {
    // Vérification OCSP (Online Certificate Status Protocol)
    val ocspUrl = getOCSPUrl(cert)
    val ocspResponse = queryOCSP(ocspUrl, cert)

    if (ocspResponse.getCertStatus != null) {
      throw new SecurityException("Certificat révoqué")
    }
  }
}
```

#### Authentification mutuelle avancée

```scala
// Système d'authentification mutuelle avec certificats clients
object MutualAuthentication {

  // Validation étendue des certificats clients
  class EnhancedTrustManager(trustedCAs: Set[X509Certificate]) extends X509TrustManager {

    override def checkClientTrusted(chain: Array[X509Certificate], authType: String): Unit = {
      val clientCert = chain.head

      // Validation de base de la chaîne
      checkCertificateChain(chain)

      // Validation métier spécifique aux clients bancaires
      validateClientCertificate(clientCert)

      // Vérification des contraintes d'usage
      validateKeyUsage(clientCert)

      // Contrôle de révocation en temps réel
      checkCertificateRevocation(clientCert)
    }

    override def checkServerTrusted(chain: Array[X509Certificate], authType: String): Unit = {
      // Pour l'authentification mutuelle, on valide aussi le serveur
      checkCertificateChain(chain)
    }

    override def getAcceptedIssuers: Array[X509Certificate] = trustedCAs.toArray

    private def validateClientCertificate(cert: X509Certificate): Unit = {
      // Extraction du DN (Distinguished Name)
      val subjectDN = cert.getSubjectX500Principal.getName

      // Validation du format bancaire (ex: CN=bank-client-123,O=BankCorp,C=FR)
      val requiredFields = Set("CN", "O", "C")
      val presentFields = parseDN(subjectDN).keySet

      if (!requiredFields.subsetOf(presentFields)) {
        throw new CertificateException("Certificat client incomplet")
      }

      // Validation de l'organisation autorisée
      val organization = extractOrganization(subjectDN)
      if (!authorizedOrganizations.contains(organization)) {
        throw new CertificateException(s"Organisation non autorisée: $organization")
      }
    }

    private def validateKeyUsage(cert: X509Certificate): Unit = {
      val keyUsage = cert.getKeyUsage

      // Vérification que le certificat est destiné à l'authentification client
      if (keyUsage == null || !keyUsage(0)) { // digitalSignature
        throw new CertificateException("Usage de clé invalide pour l'authentification")
      }
    }

    private def checkCertificateRevocation(cert: X509Certificate): Unit = {
      // Vérification CRL (Certificate Revocation List)
      val crlUrls = getCRLUrls(cert)
      crlUrls.foreach { url =>
        val crl = downloadCRL(url)
        if (crl.isRevoked(cert)) {
          throw new CertificateException("Certificat révoqué (CRL)")
        }
      }
    }
  }

  // Gestion des sessions TLS sécurisées
  class SecureTLSSessionManager {

    private val sessions = mutable.Map[String, SSLSession]()

    def registerSession(sessionId: String, session: SSLSession): Unit = {
      // Validation de la session avant enregistrement
      validateSessionSecurity(session)
      sessions.put(sessionId, session)

      // Expiration automatique
      scheduleSessionExpiration(sessionId, session.getCreationTime)
    }

    private def validateSessionSecurity(session: SSLSession): Unit = {
      val cipherSuite = session.getCipherSuite

      // Vérification de la suite de chiffrement
      if (!approvedCipherSuites.contains(cipherSuite)) {
        throw new SecurityException(s"Suite de chiffrement non approuvée: $cipherSuite")
      }

      // Validation de la force de chiffrement
      val keySize = getKeySize(session)
      if (keySize < 256) {
        throw new SecurityException(s"Clé de chiffrement trop faible: $keySize bits")
      }

      // Vérification du certificat client
      val peerCertificates = session.getPeerCertificates
      if (peerCertificates.isEmpty) {
        throw new SecurityException("Aucun certificat client fourni")
      }

      // Validation de la chaîne complète
      validateCertificateChain(peerCertificates)
    }

    private def scheduleSessionExpiration(sessionId: String, creationTime: Long): Unit = {
      val expirationTime = creationTime + sessionTimeout.toMillis
      system.scheduler.scheduleOnce(
        FiniteDuration(expirationTime - System.currentTimeMillis(), MILLISECONDS)
      ) {
        sessions.remove(sessionId)
      }
    }
  }
}
```

### Chiffrement des données en transit et au repos

#### Chiffrement transparent des communications

```scala
// Pipeline de chiffrement pour les messages Akka
object EncryptedMessaging {

  // Chiffrement AES-256-GCM pour les messages sensibles
  case class EncryptedMessage(
    encryptedData: Array[Byte],
    iv: Array[Byte],              // Vecteur d'initialisation
    authTag: Array[Byte],         // Tag d'authentification GCM
    keyId: String                 // Identifiant de la clé utilisée
  )

  class MessageEncryptor(keyManager: KeyManager) {

    def encrypt(message: AnyRef): EncryptedMessage = {
      val key = keyManager.getCurrentKey()
      val iv = generateSecureIV()

      val cipher = Cipher.getInstance("AES/GCM/NoPadding")
      val gcmParameterSpec = new GCMParameterSpec(128, iv) // 128 bits auth tag
      cipher.init(Cipher.ENCRYPT_MODE, key, gcmParameterSpec)

      // Sérialisation du message
      val messageBytes = serializeMessage(message)

      // Chiffrement
      val encryptedData = cipher.doFinal(messageBytes)

      // Extraction du tag d'authentification (dernier bloc)
      val authTag = encryptedData.takeRight(16) // 128 bits = 16 bytes
      val ciphertext = encryptedData.dropRight(16)

      EncryptedMessage(ciphertext, iv, authTag, key.getId())
    }

    def decrypt(encryptedMessage: EncryptedMessage): AnyRef = {
      val key = keyManager.getKey(encryptedMessage.keyId)

      val cipher = Cipher.getInstance("AES/GCM/NoPadding")

      // Reconstruction du paramètre GCM
      val gcmParameterSpec = new GCMParameterSpec(128, encryptedMessage.iv)
      cipher.init(Cipher.DECRYPT_MODE, key, gcmParameterSpec)

      // Recomposition des données chiffrées avec le tag
      val encryptedDataWithTag = encryptedMessage.encryptedData ++ encryptedMessage.authTag

      // Déchiffrement
      val decryptedBytes = cipher.doFinal(encryptedDataWithTag)

      // Désérialisation
      deserializeMessage(decryptedBytes)
    }

    private def generateSecureIV(): Array[Byte] = {
      val iv = new Array[Byte](12) // 96 bits pour GCM
      new SecureRandom().nextBytes(iv)
      iv
    }
  }

  // Intégration avec Akka Serialization
  class EncryptedSerializer(system: ExtendedActorSystem) extends SerializerWithStringManifest {

    private val encryptor = new MessageEncryptor(system)

    override def identifier: Int = 999

    override def manifest(o: AnyRef): String = o.getClass.getName

    override def toBinary(o: AnyRef): Array[Byte] = {
      val encrypted = encryptor.encrypt(o)
      serializeEncryptedMessage(encrypted)
    }

    override def fromBinary(bytes: Array[Byte], manifest: String): AnyRef = {
      val encrypted = deserializeEncryptedMessage(bytes)
      encryptor.decrypt(encrypted)
    }

    // Détermine si un message doit être chiffré
    def shouldEncrypt(message: AnyRef): Boolean = message match {
      case _: FinancialTransaction => true
      case _: AccountDetails => true
      case _: SensitiveData => true
      case _ => false
    }
  }
}
```

#### Chiffrement des données au repos

```scala
// Chiffrement transparent des bases de données
object DatabaseEncryption {

  // Stratégie de chiffrement par colonne
  sealed trait EncryptionStrategy
  case object AESEncryption extends EncryptionStrategy      // Données sensibles
  case object HashEncryption extends EncryptionStrategy     // Mots de passe
  case object DeterministicEncryption extends EncryptionStrategy // Recherche possible
  case object RandomizedEncryption extends EncryptionStrategy    // Pas de recherche

  case class ColumnEncryption(
    tableName: String,
    columnName: String,
    strategy: EncryptionStrategy,
    keyId: String
  )

  class TransparentEncryptionHandler(
    encryptionConfig: List[ColumnEncryption],
    keyManager: KeyManager
  ) {

    def encryptBeforeInsert(table: String, data: Map[String, Any]): Map[String, Any] = {
      encryptionConfig
        .filter(_.tableName == table)
        .foldLeft(data) { (acc, config) =>
          acc.get(config.columnName) match {
            case Some(value) =>
              val encryptedValue = encryptValue(value, config.strategy, config.keyId)
              acc + (config.columnName -> encryptedValue)
            case None => acc
          }
        }
    }

    def decryptAfterSelect(table: String, data: Map[String, Any]): Map[String, Any] = {
      encryptionConfig
        .filter(_.tableName == table)
        .foldLeft(data) { (acc, config) =>
          acc.get(config.columnName) match {
            case Some(encryptedValue) =>
              val decryptedValue = decryptValue(encryptedValue, config.strategy, config.keyId)
              acc + (config.columnName -> decryptedValue)
            case None => acc
          }
        }
    }

    private def encryptValue(value: Any, strategy: EncryptionStrategy, keyId: String): Any = {
      val key = keyManager.getKey(keyId)

      strategy match {
        case AESEncryption =>
          aesEncrypt(value.toString, key)

        case HashEncryption =>
          // PBKDF2 pour les mots de passe
          pbkdf2Hash(value.toString, key)

        case DeterministicEncryption =>
          // Chiffrement déterministe pour permettre la recherche
          deterministicEncrypt(value.toString, key)

        case RandomizedEncryption =>
          // Chiffrement randomisé (meilleure sécurité)
          randomizedEncrypt(value.toString, key)
      }
    }

    private def aesEncrypt(plainText: String, key: SecretKey): Array[Byte] = {
      val cipher = Cipher.getInstance("AES/GCM/NoPadding")
      val iv = new Array[Byte](12)
      new SecureRandom().nextBytes(iv)

      val gcmSpec = new GCMParameterSpec(128, iv)
      cipher.init(Cipher.ENCRYPT_MODE, key, gcmSpec)

      val encrypted = cipher.doFinal(plainText.getBytes(UTF_8))
      // Format: IV (12 bytes) + Ciphertext + Auth Tag (16 bytes)
      iv ++ encrypted
    }

    private def pbkdf2Hash(password: String, salt: SecretKey): Array[Byte] = {
      val spec = new PBEKeySpec(password.toCharArray, salt.getEncoded, 65536, 256)
      val factory = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
      factory.generateSecret(spec).getEncoded
    }
  }

  // Intégration avec Doobie pour le chiffrement transparent
  class EncryptedDoobieInterpreter(
    underlying: DoobieInterpreter,
    encryptionHandler: TransparentEncryptionHandler
  ) extends DoobieInterpreter {

    override def insert(table: String, data: Map[String, Any]): ConnectionIO[Int] = {
      val encryptedData = encryptionHandler.encryptBeforeInsert(table, data)
      underlying.insert(table, encryptedData)
    }

    override def select(table: String, where: Map[String, Any]): ConnectionIO[List[Map[String, Any]]] = {
      underlying.select(table, where).map { results =>
        results.map(row => encryptionHandler.decryptAfterSelect(table, row))
      }
    }
  }
}
```

### Gestion des clés et rotation

#### Architecture de gestion des clés

```scala
// Système de gestion des clés de chiffrement
object KeyManagement {

  // Hiérarchie des clés
  case class KeyMetadata(
    id: String,
    version: Int,
    algorithm: String,
    keySize: Int,
    creationDate: Instant,
    expirationDate: Instant,
    status: KeyStatus
  )

  sealed trait KeyStatus
  case object Active extends KeyStatus
  case object Rotating extends KeyStatus
  case object Retired extends KeyStatus
  case object Compromised extends KeyStatus

  // Service de gestion des clés
  class KeyManagementService(
    keyStore: KeyStore,
    rotationPolicy: RotationPolicy
  ) {

    def getActiveKey(purpose: KeyPurpose): SecretKey = {
      val activeKeys = keyStore.getKeys(purpose).filter(_.status == Active)

      if (activeKeys.isEmpty) {
        throw new SecurityException(s"Aucune clé active pour: $purpose")
      }

      // Sélection de la clé la plus récente
      activeKeys.maxBy(_.version).key
    }

    def getKey(keyId: String): Option[SecretKey] = {
      keyStore.getKey(keyId).map(_.key)
    }

    def rotateKey(purpose: KeyPurpose): Unit = {
      val newKey = generateNewKey(purpose)
      val newMetadata = KeyMetadata(
        id = generateKeyId(),
        version = getNextVersion(purpose),
        algorithm = newKey.getAlgorithm,
        keySize = newKey.getEncoded.length * 8,
        creationDate = Instant.now(),
        expirationDate = Instant.now().plus(rotationPolicy.lifetime),
        status = Active
      )

      // Stockage de la nouvelle clé
      keyStore.storeKey(newMetadata, newKey)

      // Marquage de l'ancienne clé comme en rotation
      val oldKey = getActiveKey(purpose)
      keyStore.updateKeyStatus(oldKey.id, Rotating)

      // Planification de la retraite de l'ancienne clé
      scheduleKeyRetirement(oldKey.id, rotationPolicy.transitionPeriod)
    }

    def revokeKey(keyId: String, reason: RevocationReason): Unit = {
      keyStore.updateKeyStatus(keyId, Compromised)

      // Notification des systèmes dépendants
      notifyKeyCompromise(keyId, reason)

      // Invalidation immédiate des sessions utilisant cette clé
      invalidateSessionsUsingKey(keyId)
    }

    private def generateNewKey(purpose: KeyPurpose): SecretKey = {
      val keyGen = KeyGenerator.getInstance(purpose.algorithm)
      keyGen.init(purpose.keySize)
      keyGen.generateKey()
    }

    private def scheduleKeyRetirement(keyId: String, transitionPeriod: Duration): Unit = {
      system.scheduler.scheduleOnce(transitionPeriod) {
        keyStore.updateKeyStatus(keyId, Retired)
        cleanupRetiredKey(keyId)
      }
    }
  }

  // Politiques de rotation
  case class RotationPolicy(
    lifetime: Duration,           // Durée de vie d'une clé
    transitionPeriod: Duration,   // Période de transition
    overlapPeriod: Duration       // Période de chevauchement
  )

  object StandardPolicies {
    val BankingDataPolicy = RotationPolicy(
      lifetime = 1.year,
      transitionPeriod = 30.days,
      overlapPeriod = 7.days
    )

    val SessionKeyPolicy = RotationPolicy(
      lifetime = 24.hours,
      transitionPeriod = 1.hour,
      overlapPeriod = 15.minutes
    )

    val TLSCertificatePolicy = RotationPolicy(
      lifetime = 90.days,
      transitionPeriod = 7.days,
      overlapPeriod = 1.day
    )
  }
}
```

#### Sécurité des communications inter-services

```scala
// Service mesh avec chiffrement mTLS
object ServiceMeshSecurity {

  // Configuration mTLS pour les communications inter-services
  case class ServiceMeshConfig(
    serviceName: String,
    certificatePath: Path,
    keyPath: Path,
    caCertificatePath: Path,
    allowedPeers: Set[String]
  )

  class MTLSClient(config: ServiceMeshConfig) {

    private val sslContext = createMTLSContext()

    def callService(peerService: String, request: HttpRequest): HttpResponse = {
      if (!config.allowedPeers.contains(peerService)) {
        throw new SecurityException(s"Communication non autorisée vers: $peerService")
      }

      val connection = createSecureConnection(peerService)
      sendRequest(connection, request)
    }

    private def createMTLSContext(): SSLContext = {
      // Chargement des certificats
      val certificate = loadCertificate(config.certificatePath)
      val privateKey = loadPrivateKey(config.keyPath)
      val caCert = loadCertificate(config.caCertificatePath)

      // Configuration du KeyStore
      val keyStore = KeyStore.getInstance("PKCS12")
      keyStore.load(null, null)
      keyStore.setKeyEntry("client", privateKey, Array.emptyCharArray, Array(certificate))

      val trustStore = KeyStore.getInstance("JKS")
      trustStore.load(null, null)
      trustStore.setCertificateEntry("ca", caCert)

      // Création du SSLContext
      val sslContext = SSLContext.getInstance("TLSv1.3")

      val keyManagerFactory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm)
      keyManagerFactory.init(keyStore, Array.emptyCharArray)

      val trustManagerFactory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm)
      trustManagerFactory.init(trustStore)

      sslContext.init(
        keyManagerFactory.getKeyManagers,
        trustManagerFactory.getTrustManagers,
        new SecureRandom()
      )

      sslContext
    }

    private def createSecureConnection(serviceName: String): SSLSocket = {
      // Résolution du service via service discovery
      val serviceAddress = serviceDiscovery.resolve(serviceName)

      val socketFactory = sslContext.getSocketFactory
      val socket = socketFactory.createSocket(serviceAddress.host, serviceAddress.port)
        .asInstanceOf[SSLSocket]

      // Configuration mTLS
      socket.setSSLParameters(MTLSParameters)
      socket.setUseClientMode(true)

      socket
    }
  }

  // Paramètres mTLS renforcés
  val MTLSParameters = {
    val params = SSLParameters()
    params.setProtocols(Array("TLSv1.3"))
    params.setCipherSuites(Array(
      "TLS_AES_256_GCM_SHA384",
      "TLS_AES_128_GCM_SHA256"
    ))
    params.setNeedClientAuth(true)
    params.setWantClientAuth(true)
    params
  }

  // Audit des communications sécurisées
  class SecurityAuditLogger {

    def logSecureCommunication(
      fromService: String,
      toService: String,
      cipherSuite: String,
      clientCert: Option[X509Certificate],
      success: Boolean,
      duration: Duration
    ): Unit = {

      val auditEntry = AuditEntry(
        timestamp = Instant.now(),
        eventType = "SECURE_COMMUNICATION",
        fromService = fromService,
        toService = toService,
        cipherSuite = cipherSuite,
        clientCertificate = clientCert.map(_.getSubjectX500Principal.getName),
        success = success,
        duration = duration,
        correlationId = generateCorrelationId()
      )

      auditStore.recordEntry(auditEntry)

      if (!success) {
        alertSecurityTeam(s"Échec de communication sécurisée: $fromService -> $toService")
      }
    }
  }
}
```

Cette architecture de sécurité crée une forteresse numérique où chaque bit est protégé, chaque connexion authentifiée, et chaque communication chiffrée. Dans le monde bancaire, cette sécurité n'est pas un coût – c'est un investissement essentiel pour maintenir la confiance des clients et la stabilité du système financier.
