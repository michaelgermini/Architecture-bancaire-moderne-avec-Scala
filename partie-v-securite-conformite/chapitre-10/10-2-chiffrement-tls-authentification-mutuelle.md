# 10.2. Chiffrement TLS et authentification mutuelle

## Les sceaux inviolables : quand la confiance devient mathématique

Imaginez un instant des parchemins scellés avec des sceaux de cire indestructibles, où chaque sceau garantit non seulement l'authenticité du document mais aussi son intégrité parfaite. Dans les systèmes financiers modernes, TLS et l'authentification mutuelle jouent ce rôle de sceau numérique : protocoles cryptographiques qui garantissent que les communications sont non seulement chiffrées mais aussi authentifiées de manière bilatérale.

Le chiffrement TLS transforme les canaux de communication en tunnels inviolables, tandis que l'authentification mutuelle assure que chaque partie de l'échange est légitime et autorisée.

### Configuration TLS avancée

#### Certificates et keystores pour la finance

```scala
// Gestion des certificats et keystores pour applications bancaires
object CertificateManagement {

  // Configuration TLS pour les services financiers
  case class TLSConfig(
    keystorePath: Path,
    keystorePassword: String,
    truststorePath: Path,
    truststorePassword: String,
    keyAlias: String,
    protocols: List[String] = List("TLSv1.3", "TLSv1.2"),
    cipherSuites: List[String] = RecommendedCipherSuites,
    clientAuth: ClientAuth = ClientAuth.NEED,
    sessionTimeout: Duration = Duration.ofHours(24),
    sessionCacheSize: Int = 10000
  )

  // Suites de chiffrement recommandées pour la finance
  val RecommendedCipherSuites = List(
    "TLS_AES_256_GCM_SHA384",        // TLS 1.3
    "TLS_CHACHA20_POLY1305_SHA256",  // TLS 1.3
    "TLS_AES_128_GCM_SHA256",        // TLS 1.3
    "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",  // TLS 1.2
    "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",  // TLS 1.2
    "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256"  // TLS 1.2
  )

  enum ClientAuth {
    case NONE, WANT, NEED
  }

  // Générateur de certificats pour les environnements de développement
  class CertificateGenerator {

    def generateSelfSignedCertificate(
      subject: String,
      validityDays: Int = 365,
      keySize: Int = 2048,
      signatureAlgorithm: String = "SHA256withRSA"
    ): KeyStore = {

      // Génération de la paire de clés
      val keyPairGenerator = KeyPairGenerator.getInstance("RSA")
      keyPairGenerator.initialize(keySize)
      val keyPair = keyPairGenerator.generateKeyPair()

      // Création du certificat
      val certBuilder = new X509v3CertificateBuilder(
        generateSerialNumber(),
        new Date(System.currentTimeMillis()),
        new Date(System.currentTimeMillis() + validityDays * 24 * 60 * 60 * 1000L),
        new X500Name(s"CN=$subject"),
        SubjectPublicKeyInfo.getInstance(keyPair.getPublic.getEncoded),
        new X509v3CertificateBuilder.BasicConstraints(false)
      )

      val cert = certBuilder.build(
        new JcaContentSignerBuilder(signatureAlgorithm)
          .build(keyPair.getPrivate)
      )

      // Création du keystore
      val keystore = KeyStore.getInstance("PKCS12")
      keystore.load(null, null)
      keystore.setKeyEntry("key", keyPair.getPrivate, "changeit".toCharArray, Array(cert))

      keystore
    }

    def generateCertificateChain(
      rootSubject: String,
      intermediateSubject: String,
      leafSubject: String,
      validityDays: Int = 365
    ): (KeyStore, KeyStore, KeyStore) = {

      // Génération de l'autorité racine
      val rootKeystore = generateSelfSignedCertificate(rootSubject, validityDays * 2)

      // Génération de l'autorité intermédiaire
      val intermediateKeystore = generateSignedCertificate(
        intermediateSubject, validityDays, rootKeystore
      )

      // Génération du certificat feuille
      val leafKeystore = generateSignedCertificate(
        leafSubject, validityDays, intermediateKeystore
      )

      (rootKeystore, intermediateKeystore, leafKeystore)
    }

    private def generateSignedCertificate(
      subject: String,
      validityDays: Int,
      signerKeystore: KeyStore
    ): KeyStore = {

      // Récupération de la clé privée du signataire
      val signerPrivateKey = signerKeystore.getKey("key", "changeit".toCharArray).asInstanceOf[PrivateKey]
      val signerCert = signerKeystore.getCertificate("key").asInstanceOf[X509Certificate]

      // Génération de la nouvelle paire de clés
      val keyPairGenerator = KeyPairGenerator.getInstance("RSA")
      keyPairGenerator.initialize(2048)
      val keyPair = keyPairGenerator.generateKeyPair()

      // Création du certificat signé
      val certBuilder = new X509v3CertificateBuilder(
        generateSerialNumber(),
        new Date(System.currentTimeMillis()),
        new Date(System.currentTimeMillis() + validityDays * 24 * 60 * 60 * 1000L),
        new X500Name(s"CN=$subject"),
        SubjectPublicKeyInfo.getInstance(keyPair.getPublic.getEncoded),
        new X509v3CertificateBuilder.BasicConstraints(false)
      )

      val cert = certBuilder.build(
        new JcaContentSignerBuilder("SHA256withRSA")
          .build(signerPrivateKey)
      )

      // Création de la chaîne de certificats
      val certChain = Array(cert, signerCert)

      // Création du keystore
      val keystore = KeyStore.getInstance("PKCS12")
      keystore.load(null, null)
      keystore.setKeyEntry("key", keyPair.getPrivate, "changeit".toCharArray, certChain)

      keystore
    }

    private def generateSerialNumber(): BigInteger = {
      new BigInteger(64, new SecureRandom())
    }
  }

  // Gestionnaire de certificats en production
  class ProductionCertificateManager(
    keystorePath: Path,
    truststorePath: Path,
    passwordProvider: PasswordProvider
  ) {

    def loadTLSConfig(): TLSConfig = {
      TLSConfig(
        keystorePath = keystorePath,
        keystorePassword = passwordProvider.getKeystorePassword(),
        truststorePath = truststorePath,
        truststorePassword = passwordProvider.getTruststorePassword(),
        keyAlias = "banking-key",
        protocols = List("TLSv1.3"),
        cipherSuites = RecommendedCipherSuites,
        clientAuth = ClientAuth.NEED
      )
    }

    def rotateCertificates(): Unit = {
      // Processus de rotation automatique des certificats
      val newKeystore = generateNewKeystore()
      val oldKeystore = backupCurrentKeystore()

      try {
        // Test des nouveaux certificats
        validateNewCertificates(newKeystore)

        // Déploiement progressif
        deployNewCertificates(newKeystore)

        // Nettoyage des anciens certificats
        cleanupOldCertificates(oldKeystore)

      } catch {
        case ex: Exception =>
          // Rollback en cas d'erreur
          restoreOldCertificates(oldKeystore)
          throw ex
      }
    }

    private def generateNewKeystore(): KeyStore = {
      // Génération de nouveaux certificats via ACME ou CA
      ??? // Implémentation spécifique
    }

    private def backupCurrentKeystore(): KeyStore = {
      // Sauvegarde des certificats actuels
      ??? // Implémentation spécifique
    }

    private def validateNewCertificates(keystore: KeyStore): Unit = {
      // Validation des nouveaux certificats
      val cert = keystore.getCertificate("key").asInstanceOf[X509Certificate]

      // Vérification de la date de validité
      cert.checkValidity()

      // Vérification de la chaîne de signature
      // ... autres validations
    }

    private def deployNewCertificates(keystore: KeyStore): Unit = {
      // Déploiement des nouveaux certificats
      ??? // Implémentation spécifique
    }

    private def cleanupOldCertificates(oldKeystore: KeyStore): Unit = {
      // Suppression sécurisée des anciens certificats
      ??? // Implémentation spécifique
    }

    private def restoreOldCertificates(oldKeystore: KeyStore): Unit = {
      // Restauration des anciens certificats en cas de problème
      ??? // Implémentation spécifique
    }
  }

  // Interface pour la gestion des mots de passe
  trait PasswordProvider {
    def getKeystorePassword(): String
    def getTruststorePassword(): String
    def getKeyPassword(): String
  }

  // Implémentation avec HashiCorp Vault
  class VaultPasswordProvider(vaultClient: VaultClient) extends PasswordProvider {

    override def getKeystorePassword(): String = {
      vaultClient.readSecret("secret/banking/tls/keystore").get("password").asString
    }

    override def getTruststorePassword(): String = {
      vaultClient.readSecret("secret/banking/tls/truststore").get("password").asString
    }

    override def getKeyPassword(): String = {
      vaultClient.readSecret("secret/banking/tls/key").get("password").asString
    }
  }
}
```

#### Configuration TLS avec Akka HTTP

```scala
// Configuration TLS avancée avec Akka HTTP
object AkkaHttpTLS {

  // Configuration HTTPS pour les services bancaires
  class BankingHttpsConfig(tlsConfig: TLSConfig) {

    // Configuration SSLContext
    lazy val sslContext: SSLContext = {
      val keyManagers = loadKeyManagers()
      val trustManagers = loadTrustManagers()

      val sslContext = SSLContext.getInstance("TLS")
      sslContext.init(keyManagers, trustManagers, new SecureRandom())
      sslContext
    }

    // Configuration HttpsConnectionContext
    lazy val httpsContext: HttpsConnectionContext = {
      ConnectionContext.https(
        sslContext,
        sslConfig = Some(createSSLConfig()),
        enabledProtocols = Some(tlsConfig.protocols),
        enabledCipherSuites = Some(tlsConfig.cipherSuites)
      )
    }

    private def loadKeyManagers(): Array[KeyManager] = {
      val keystore = KeyStore.getInstance("PKCS12")
      val keystoreStream = Files.newInputStream(tlsConfig.keystorePath)
      try {
        keystore.load(keystoreStream, tlsConfig.keystorePassword.toCharArray)
      } finally {
        keystoreStream.close()
      }

      val keyManagerFactory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm)
      keyManagerFactory.init(keystore, tlsConfig.keystorePassword.toCharArray)
      keyManagerFactory.getKeyManagers
    }

    private def loadTrustManagers(): Array[TrustManager] = {
      val truststore = KeyStore.getInstance("PKCS12")
      val truststoreStream = Files.newInputStream(tlsConfig.truststorePath)
      try {
        truststore.load(truststoreStream, tlsConfig.truststorePassword.toCharArray)
      } finally {
        truststoreStream.close()
      }

      val trustManagerFactory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm)
      trustManagerFactory.init(truststore)
      trustManagerFactory.getTrustManagers
    }

    private def createSSLConfig(): SSLConfig = {
      val sslConfig = SSLConfig()

      // Configuration avancée pour la sécurité bancaire
      sslConfig.withClientAuth(tlsConfig.clientAuth match {
        case CertificateManagement.ClientAuth.NONE => ClientAuth.None
        case CertificateManagement.ClientAuth.WANT => ClientAuth.Want
        case CertificateManagement.ClientAuth.NEED => ClientAuth.Need
      })
    }

    // Bindings HTTPS avec configuration de sécurité
    def bindHttpsRoutes(routes: Route, host: String, port: Int): Future[Http.ServerBinding] = {
      val serverSettings = ServerSettings(system)
        .withTimeouts(
          ServerSettings.Timeouts(
            idleTimeout = 60.seconds,
            requestTimeout = 30.seconds,
            bindTimeout = 10.seconds
          )
        )
        .withParserSettings(
          ParserSettings(system)
            .withMaxContentLength(10 * 1024 * 1024) // 10MB max pour les payloads financiers
            .withHeaderValueCacheLimits(headerValueCacheLimits = Map.empty.withDefaultValue(64))
        )

      Http().newServerAt(host, port)
        .enableHttps(httpsContext)
        .withSettings(serverSettings)
        .bind(routes)
    }
  }

  // Gestionnaire de sessions TLS sécurisé
  class TLSSessionManager {

    private val sessionCache = mutable.Map[String, SSLSession]()

    def getSession(sessionId: String): Option[SSLSession] = {
      sessionCache.get(sessionId)
    }

    def storeSession(session: SSLSession): Unit = {
      val sessionId = Base64.getEncoder.encodeToString(session.getId)
      sessionCache.put(sessionId, session)

      // Nettoyage automatique des sessions expirées
      cleanupExpiredSessions()
    }

    def invalidateSession(sessionId: String): Unit = {
      sessionCache.remove(sessionId)
    }

    private def cleanupExpiredSessions(): Unit = {
      val now = System.currentTimeMillis()
      val expiredSessions = sessionCache.filter { case (_, session) =>
        session.getCreationTime + session.getTimeout * 1000 < now
      }

      expiredSessions.keys.foreach(sessionCache.remove)
    }

    // Statistiques des sessions
    def getSessionStats(): SessionStats = {
      val activeSessions = sessionCache.size
      val averageSessionTime = sessionCache.values.map(_.getCreationTime).sum / activeSessions.toDouble
      val protocolDistribution = sessionCache.values.groupBy(_.getProtocol).mapValues(_.size)

      SessionStats(activeSessions, averageSessionTime, protocolDistribution)
    }

    case class SessionStats(
      activeSessions: Int,
      averageSessionTime: Double,
      protocolDistribution: Map[String, Int]
    )
  }

  // Intercepteur TLS pour la journalisation de sécurité
  class TLSSecurityInterceptor extends ChannelInboundHandlerAdapter {

    private val logger = LoggerFactory.getLogger(getClass)

    override def userEventTriggered(ctx: ChannelHandlerContext, evt: Any): Unit = {
      evt match {
        case sslHandshake: SslHandshakeCompletionEvent =>
          if (sslHandshake.isSuccess) {
            val session = sslHandshake.sslSession()
            logSuccessfulHandshake(session)
          } else {
            logFailedHandshake(sslHandshake.cause())
          }

        case _ => super.userEventTriggered(ctx, evt)
      }
    }

    private def logSuccessfulHandshake(session: SSLSession): Unit = {
      logger.info(s"TLS handshake successful - Protocol: ${session.getProtocol}, " +
        s"Cipher: ${session.getCipherSuite}, Peer: ${session.getPeerHost}")
    }

    private def logFailedHandshake(cause: Throwable): Unit = {
      logger.warn(s"TLS handshake failed: ${cause.getMessage}", cause)
    }
  }
}
```

### Authentification mutuelle (mTLS)

```scala
// Implémentation de l'authentification mutuelle (mTLS)
object MutualTLS {

  // Validateur de certificats client pour la finance
  class BankingClientCertificateValidator extends X509TrustManager {

    private val trustAnchors = loadTrustAnchors()
    private val crlChecker = new CertificateRevocationChecker()

    override def checkClientTrusted(chain: Array[X509Certificate], authType: String): Unit = {
      validateCertificateChain(chain)
      checkRevocationStatus(chain(0))
      validateExtendedKeyUsage(chain(0))
      validateCertificatePolicies(chain(0))
      performAdditionalBankingValidations(chain(0))
    }

    override def checkServerTrusted(chain: Array[X509Certificate], authType: String): Unit = {
      // Pour mTLS, on peut aussi valider les serveurs
      checkClientTrusted(chain, authType)
    }

    override def getAcceptedIssuers: Array[X509Certificate] = {
      trustAnchors.toArray
    }

    private def validateCertificateChain(chain: Array[X509Certificate]): Unit = {
      try {
        val validator = TrustAnchorCertPathValidator.builder(trustAnchors.head).build()
        val certPath = CertificateFactory.getInstance("X.509").generateCertPath(chain.toList.asJava)
        validator.validate(certPath, CertPathValidatorParams.builder(trustAnchors.asJava).build())
      } catch {
        case ex: CertPathValidatorException =>
          throw new CertificateException("Certificate chain validation failed", ex)
      }
    }

    private def checkRevocationStatus(certificate: X509Certificate): Unit = {
      if (crlChecker.isRevoked(certificate)) {
        throw new CertificateException("Certificate has been revoked")
      }
    }

    private def validateExtendedKeyUsage(certificate: X509Certificate): Unit = {
      val extendedKeyUsage = certificate.getExtendedKeyUsage
      if (extendedKeyUsage == null || !extendedKeyUsage.contains("1.3.6.1.5.5.7.3.2")) {
        throw new CertificateException("Certificate missing client authentication extended key usage")
      }
    }

    private def validateCertificatePolicies(certificate: X509Certificate): Unit = {
      // Validation des politiques de certificat pour la finance
      val policies = certificate.getCertificatePolicies
      val requiredPolicies = Set(
        "2.23.140.1.2.1", // DVCP (Domain Validated Certificate Policy)
        "2.23.140.1.2.2"  // OVCP (Organization Validated Certificate Policy)
      )

      if (policies == null || !policies.asScala.exists(p => requiredPolicies.contains(p.getPolicyIdentifier.getId))) {
        throw new CertificateException("Certificate does not contain required certificate policies")
      }
    }

    private def performAdditionalBankingValidations(certificate: X509Certificate): Unit = {
      // Validations spécifiques aux institutions financières

      // Vérification de l'autorité de certification approuvée
      val issuerDN = certificate.getIssuerX500Principal.getName
      if (!isApprovedCertificateAuthority(issuerDN)) {
        throw new CertificateException(s"Certificate issued by non-approved CA: $issuerDN")
      }

      // Vérification de la période de validité (pas plus de 2 ans pour la finance)
      val notAfter = certificate.getNotAfter
      val twoYearsFromNow = Date.from(Instant.now().plus(730, ChronoUnit.DAYS))
      if (notAfter.after(twoYearsFromNow)) {
        throw new CertificateException("Certificate validity period exceeds 2 years")
      }

      // Vérification de l'algorithme de signature
      val sigAlg = certificate.getSigAlgName
      val approvedAlgorithms = Set("SHA256withRSA", "SHA384withRSA", "SHA512withRSA")
      if (!approvedAlgorithms.contains(sigAlg)) {
        throw new CertificateException(s"Certificate uses non-approved signature algorithm: $sigAlg")
      }
    }

    private def isApprovedCertificateAuthority(issuerDN: String): Boolean = {
      // Liste des autorités de certification approuvées pour la finance
      val approvedCAs = Set(
        "CN=GlobalSign, O=GlobalSign, OU=GlobalSign Root CA - R3",
        "CN=DigiCert SHA2 Extended Validation Server CA, O=DigiCert Inc, OU=www.digicert.com",
        // ... autres CA approuvées
      )
      approvedCAs.exists(issuerDN.contains)
    }

    private def loadTrustAnchors(): Set[X509Certificate] = {
      // Chargement des certificats racine de confiance
      val truststore = KeyStore.getInstance("PKCS12")
      val truststoreStream = Files.newInputStream(Paths.get("/etc/ssl/certs/truststore.p12"))
      try {
        truststore.load(truststoreStream, "changeit".toCharArray)
        truststore.aliases().asScala
          .filter(truststore.isCertificateEntry)
          .map(alias => truststore.getCertificate(alias).asInstanceOf[X509Certificate])
          .toSet
      } finally {
        truststoreStream.close()
      }
    }
  }

  // Gestionnaire d'identités client
  class ClientIdentityManager {

    private val clientCertificates = mutable.Map[String, ClientIdentity]()

    def registerClient(certificate: X509Certificate, clientId: String): Unit = {
      val fingerprint = calculateFingerprint(certificate)
      val identity = ClientIdentity(
        clientId = clientId,
        certificateFingerprint = fingerprint,
        certificate = certificate,
        registeredAt = Instant.now(),
        permissions = loadClientPermissions(clientId)
      )

      clientCertificates.put(fingerprint, identity)
    }

    def authenticateClient(certificate: X509Certificate): Option[ClientIdentity] = {
      val fingerprint = calculateFingerprint(certificate)
      clientCertificates.get(fingerprint).filter(_.isValid)
    }

    def revokeClient(clientId: String): Unit = {
      clientCertificates.values.find(_.clientId == clientId).foreach { identity =>
        clientCertificates.remove(identity.certificateFingerprint)
        logClientRevocation(identity)
      }
    }

    private def calculateFingerprint(certificate: X509Certificate): String = {
      val md = MessageDigest.getInstance("SHA-256")
      val fingerprint = md.digest(certificate.getEncoded)
      fingerprint.map("%02x".format(_)).mkString.toUpperCase
    }

    private def loadClientPermissions(clientId: String): Set[String] = {
      // Chargement des permissions depuis une base de données ou un système d'autorisation
      // Par exemple : Set("TRADE_EXECUTE", "PORTFOLIO_READ", "SETTLEMENT_INITIATE")
      Set.empty // Implémentation spécifique
    }

    private def logClientRevocation(identity: ClientIdentity): Unit = {
      logger.info(s"Client certificate revoked - ClientId: ${identity.clientId}, " +
        s"Fingerprint: ${identity.certificateFingerprint}")
    }

    case class ClientIdentity(
      clientId: String,
      certificateFingerprint: String,
      certificate: X509Certificate,
      registeredAt: Instant,
      permissions: Set[String]
    ) {
      def isValid: Boolean = {
        try {
          certificate.checkValidity()
          !isRevoked
        } catch {
          case _: Exception => false
        }
      }

      private def isRevoked: Boolean = {
        // Vérification auprès d'une CRL ou OCSP
        false // Implémentation spécifique
      }
    }
  }

  // Intercepteur mTLS pour Akka HTTP
  class MutualTLSInterceptor(
    certificateValidator: BankingClientCertificateValidator,
    identityManager: ClientIdentityManager
  ) extends Directive0 {

    def tapply(f: Unit => Route): Route = {
      extractClientCertificate { certOption =>
        certOption match {
          case Some(clientCert) =>
            try {
              // Validation du certificat
              certificateValidator.checkClientTrusted(Array(clientCert), "RSA")

              // Authentification de l'identité
              identityManager.authenticateClient(clientCert) match {
                case Some(identity) =>
                  // Injection de l'identité dans le contexte
                  withIdentity(identity) {
                    f(())
                  }

                case None =>
                  complete(HttpResponse(
                    StatusCodes.Unauthorized,
                    entity = "Client certificate not registered"
                  ))
              }

            } catch {
              case ex: CertificateException =>
                complete(HttpResponse(
                  StatusCodes.Unauthorized,
                  entity = s"Certificate validation failed: ${ex.getMessage}"
                ))
            }

          case None =>
            complete(HttpResponse(
              StatusCodes.Unauthorized,
              entity = "Client certificate required for mutual TLS"
            ))
        }
      }
    }

    private def withIdentity(identity: ClientIdentityManager#ClientIdentity): Directive0 = {
      mapRequestContext { ctx =>
        ctx.withAttributes(
          ctx.attributes.updated(
            AttributeKey[ClientIdentityManager#ClientIdentity]("client-identity"),
            identity
          )
        )
      }
    }
  }

  // Directives pour l'autorisation basée sur les certificats
  object CertificateBasedAuthorization {

    def requirePermission(permission: String): Directive0 = {
      extractClientIdentity.flatMap { identity =>
        if (identity.permissions.contains(permission)) {
          pass
        } else {
          complete(HttpResponse(
            StatusCodes.Forbidden,
            entity = s"Permission '$permission' required"
          ))
        }
      }
    }

    def requireAnyPermission(permissions: Set[String]): Directive0 = {
      extractClientIdentity.flatMap { identity =>
        if (permissions.exists(identity.permissions.contains)) {
          pass
        } else {
          complete(HttpResponse(
            StatusCodes.Forbidden,
            entity = s"One of permissions ${permissions.mkString(", ")} required"
          ))
        }
      }
    }

    private def extractClientIdentity: Directive1[ClientIdentityManager#ClientIdentity] = {
      extractRequestContext.flatMap { ctx =>
        ctx.attributes.get(AttributeKey[ClientIdentityManager#ClientIdentity]("client-identity")) match {
          case Some(identity) => provide(identity)
          case None =>
            complete(HttpResponse(
              StatusCodes.InternalServerError,
              entity = "Client identity not found in context"
            ))
        }
      }
    }
  }
}
```

### Sécurisation des communications inter-services

```scala
// Sécurisation des communications entre microservices
object ServiceMeshSecurity {

  // Configuration mTLS pour service mesh
  case class ServiceMeshTLSConfig(
    serviceName: String,
    namespace: String,
    certificateTTL: Duration = Duration.ofHours(24),
    rotationInterval: Duration = Duration.ofHours(1),
    allowedServices: Set[String] = Set.empty
  )

  // Gestionnaire de certificats pour service mesh
  class ServiceMeshCertificateManager(
    config: ServiceMeshTLSConfig,
    caClient: CertificateAuthorityClient
  ) {

    private var currentCertificate: Option[X509Certificate] = None
    private var currentPrivateKey: Option[PrivateKey] = None

    def getCurrentCertificate(): Option[X509Certificate] = currentCertificate

    def getCurrentPrivateKey(): Option[PrivateKey] = currentPrivateKey

    def rotateCertificates(): Unit = {
      val certificateRequest = CertificateRequest(
        serviceName = config.serviceName,
        namespace = config.namespace,
        validityPeriod = config.certificateTTL
      )

      val newCert = caClient.requestCertificate(certificateRequest)
      val newKey = generatePrivateKey()

      // Validation du nouveau certificat
      validateCertificate(newCert, newKey)

      // Mise à jour atomique
      synchronized {
        currentCertificate = Some(newCert)
        currentPrivateKey = Some(newKey)
      }

      // Notification des autres services
      notifyCertificateRotation()
    }

    private def generatePrivateKey(): PrivateKey = {
      val keyPairGenerator = KeyPairGenerator.getInstance("RSA")
      keyPairGenerator.initialize(2048)
      keyPairGenerator.generateKeyPair().getPrivate
    }

    private def validateCertificate(certificate: X509Certificate, privateKey: PrivateKey): Unit = {
      // Validation de la correspondance certificat/clé
      val certPublicKey = certificate.getPublicKey
      val keyPair = generateKeyPairFromPrivate(privateKey)

      if (!certPublicKey.equals(keyPair.getPublic)) {
        throw new CertificateException("Certificate and private key do not match")
      }

      // Validation de la chaîne de signature
      certificate.checkValidity()
    }

    private def generateKeyPairFromPrivate(privateKey: PrivateKey): KeyPair = {
      // Reconstruction de la clé publique depuis la clé privée
      val factory = KeyFactory.getInstance("RSA")
      val keySpec = factory.getKeySpec(privateKey, classOf[RSAPrivateKeySpec])
      val publicKeySpec = new RSAPublicKeySpec(
        keySpec.getModulus,
        BigInteger.valueOf(65537) // Exponent standard
      )
      val publicKey = factory.generatePublic(publicKeySpec)
      new KeyPair(publicKey, privateKey)
    }

    private def notifyCertificateRotation(): Unit = {
      // Notification via service discovery (Consul, Kubernetes API, etc.)
      val notification = CertificateRotationNotification(
        serviceName = config.serviceName,
        namespace = config.namespace,
        certificateFingerprint = calculateFingerprint(currentCertificate.get),
        timestamp = Instant.now()
      )

      ServiceDiscovery.notifyCertificateRotation(notification)
    }

    private def calculateFingerprint(certificate: X509Certificate): String = {
      val md = MessageDigest.getInstance("SHA-256")
      val fingerprint = md.digest(certificate.getEncoded)
      Base64.getEncoder.encodeToString(fingerprint)
    }

    // Démarrage de la rotation automatique
    def startAutomaticRotation(): Unit = {
      system.scheduler.scheduleAtFixedRate(
        initialDelay = config.rotationInterval,
        interval = config.rotationInterval,
        () => rotateCertificates()
      )
    }
  }

  // Intercepteur de trafic pour mTLS
  class ServiceMeshTrafficInterceptor extends ChannelDuplexHandler {

    private val certificateManager: ServiceMeshCertificateManager = ???

    override def channelRead(ctx: ChannelHandlerContext, msg: Any): Unit = {
      msg match {
        case request: HttpRequest =>
          if (isInterServiceRequest(request)) {
            // Injection des headers mTLS
            val enrichedRequest = enrichWithMTLSHeaders(request)
            super.channelRead(ctx, enrichedRequest)
          } else {
            super.channelRead(ctx, msg)
          }

        case _ => super.channelRead(ctx, msg)
      }
    }

    private def isInterServiceRequest(request: HttpRequest): Boolean = {
      // Détection des requêtes inter-services
      request.headers.exists(h => h.name() == "X-Service-Name")
    }

    private def enrichWithMTLSHeaders(request: HttpRequest): HttpRequest = {
      val certificate = certificateManager.getCurrentCertificate().getOrElse(
        throw new IllegalStateException("No certificate available")
      )

      val fingerprint = calculateFingerprint(certificate)

      request.addHeader("X-Client-Certificate", Base64.getEncoder.encodeToString(certificate.getEncoded))
        .addHeader("X-Certificate-Fingerprint", fingerprint)
        .addHeader("X-Service-Mesh", "true")
    }

    private def calculateFingerprint(certificate: X509Certificate): String = {
      val md = MessageDigest.getInstance("SHA-256")
      val fingerprint = md.digest(certificate.getEncoded)
      Base64.getEncoder.encodeToString(fingerprint)
    }
  }

  // Validation des communications inter-services
  class InterServiceValidator {

    def validateInterServiceRequest(request: HttpRequest): ValidationResult = {
      // Extraction des informations de sécurité
      val clientCertHeader = request.headers.find(_.name() == "X-Client-Certificate")
      val fingerprintHeader = request.headers.find(_.name() == "X-Certificate-Fingerprint")
      val serviceMeshHeader = request.headers.find(_.name() == "X-Service-Mesh")

      (clientCertHeader, fingerprintHeader, serviceMeshHeader) match {
        case (Some(certHeader), Some(fpHeader), Some(meshHeader)) if meshHeader.value() == "true" =>
          validateCertificateAndFingerprint(certHeader.value(), fpHeader.value())

        case _ =>
          ValidationResult.Invalid("Missing required security headers for inter-service communication")
      }
    }

    private def validateCertificateAndFingerprint(
      certBase64: String,
      expectedFingerprint: String
    ): ValidationResult = {
      try {
        val certBytes = Base64.getDecoder.decode(certBase64)
        val certificate = CertificateFactory.getInstance("X.509")
          .generateCertificate(new ByteArrayInputStream(certBytes))
          .asInstanceOf[X509Certificate]

        // Validation du certificat
        certificate.checkValidity()

        // Validation de l'empreinte
        val actualFingerprint = calculateFingerprint(certificate)
        if (actualFingerprint == expectedFingerprint) {
          ValidationResult.Valid(certificate)
        } else {
          ValidationResult.Invalid("Certificate fingerprint mismatch")
        }

      } catch {
        case ex: Exception =>
          ValidationResult.Invalid(s"Certificate validation failed: ${ex.getMessage}")
      }
    }

    private def calculateFingerprint(certificate: X509Certificate): String = {
      val md = MessageDigest.getInstance("SHA-256")
      val fingerprint = md.digest(certificate.getEncoded)
      Base64.getEncoder.encodeToString(fingerprint)
    }

    sealed trait ValidationResult
    object ValidationResult {
      case class Valid(certificate: X509Certificate) extends ValidationResult
      case class Invalid(reason: String) extends ValidationResult
    }
  }

  // Classes de données
  case class CertificateRequest(
    serviceName: String,
    namespace: String,
    validityPeriod: Duration
  )

  case class CertificateRotationNotification(
    serviceName: String,
    namespace: String,
    certificateFingerprint: String,
    timestamp: Instant
  )

  trait CertificateAuthorityClient {
    def requestCertificate(request: CertificateRequest): X509Certificate
  }
}
```

Cette architecture de sécurité TLS et d'authentification mutuelle transforme les systèmes financiers en forteresses numériques inviolables, où chaque communication est non seulement chiffrée mais aussi authentifiée de manière bilatérale, garantissant l'intégrité et la confidentialité des échanges sensibles. Les chapitres suivants exploreront les aspects de conformité et d'audit de ces systèmes critiques.
