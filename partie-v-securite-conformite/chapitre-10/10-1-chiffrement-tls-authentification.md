# 10.1. Chiffrement, TLS et authentification

## Les murs invisibles de la sécurité bancaire

Dans un monde où les cyberattaques coûtent des milliards aux institutions financières, la sécurité n'est pas un luxe mais une obligation existentielle. Le chiffrement et l'authentification constituent les premières lignes de défense : ils transforment les données sensibles en secrets impénétrables et garantissent que seules les personnes autorisées peuvent accéder aux systèmes critiques.

Les systèmes bancaires modernes doivent maîtriser des protocoles cryptographiques avancés tout en maintenant des performances élevées et une expérience utilisateur fluide.

### Chiffrement de bout en bout dans les systèmes bancaires

```scala
// Implémentation du chiffrement de bout en bout pour les transactions bancaires
object EndToEndEncryption {

  // Service de chiffrement des données sensibles
  class DataEncryptionService(
    keyManagementService: KeyManagementService,
    cryptoProvider: CryptoProvider = BouncyCastleCryptoProvider()
  ) {

    // Chiffrement des données de carte bancaire
    def encryptCardData(cardData: CardData): IO[EncryptedCardData] = {
      for {
        // Générer une clé de données unique
        dataKey <- keyManagementService.generateDataKey()

        // Chiffrer les données sensibles
        encryptedPan <- encryptField(cardData.pan, dataKey)
        encryptedExpiry <- encryptField(cardData.expiryDate, dataKey)
        encryptedCvv <- encryptField(cardData.cvv, dataKey)

        // Chiffrer la clé de données avec la clé maître
        encryptedKey <- keyManagementService.encryptDataKey(dataKey)

      } yield EncryptedCardData(
        id = cardData.id,
        encryptedPan = encryptedPan,
        encryptedExpiry = encryptedExpiry,
        encryptedCvv = encryptedCvv,
        encryptedKey = encryptedKey,
        keyVersion = encryptedKey.version,
        algorithm = "AES-256-GCM",
        createdAt = Instant.now()
      )
    }

    // Déchiffrement des données
    def decryptCardData(encryptedData: EncryptedCardData): IO[CardData] = {
      for {
        // Déchiffrer la clé de données
        dataKey <- keyManagementService.decryptDataKey(encryptedData.encryptedKey)

        // Déchiffrer les champs
        pan <- decryptField(encryptedData.encryptedPan, dataKey)
        expiry <- decryptField(encryptedData.expiryDate, dataKey)
        cvv <- decryptField(encryptedData.cvv, dataKey)

      } yield CardData(
        id = encryptedData.id,
        pan = pan,
        expiryDate = expiry,
        cvv = cvv
      )
    }

    // Chiffrement de champs individuels avec AES-GCM
    private def encryptField(data: String, key: SecretKey): IO[EncryptedField] = {
      IO.delay {
        val cipher = cryptoProvider.createCipher("AES/GCM/NoPadding")
        val iv = cryptoProvider.generateIv(12) // 96 bits pour GCM

        cipher.init(Cipher.ENCRYPT_MODE, key, new GCMParameterSpec(128, iv))

        val encryptedBytes = cipher.doFinal(data.getBytes(StandardCharsets.UTF_8))
        val authTag = encryptedBytes.takeRight(16) // GCM tag
        val ciphertext = encryptedBytes.dropRight(16)

        EncryptedField(
          ciphertext = Base64.getEncoder.encodeToString(ciphertext),
          iv = Base64.getEncoder.encodeToString(iv),
          authTag = Base64.getEncoder.encodeToString(authTag)
        )
      }
    }

    // Déchiffrement de champs
    private def decryptField(encryptedField: EncryptedField, key: SecretKey): IO[String] = {
      IO.delay {
        val cipher = cryptoProvider.createCipher("AES/GCM/NoPadding")

        val iv = Base64.getDecoder.decode(encryptedField.iv)
        val ciphertext = Base64.getDecoder.decode(encryptedField.ciphertext)
        val authTag = Base64.getDecoder.decode(encryptedField.authTag)

        val gcmParam = new GCMParameterSpec(128, iv)
        cipher.init(Cipher.DECRYPT_MODE, key, gcmParam)

        val encryptedWithTag = ciphertext ++ authTag
        val decryptedBytes = cipher.doFinal(encryptedWithTag)

        new String(decryptedBytes, StandardCharsets.UTF_8)
      }
    }

    // Chiffrement de fichiers volumineux (streaming)
    def encryptFileStream(
      inputStream: InputStream,
      outputStream: OutputStream,
      fileId: String
    ): IO[EncryptedFileMetadata] = {

      for {
        dataKey <- keyManagementService.generateDataKey()
        encryptedKey <- keyManagementService.encryptDataKey(dataKey)

        metadata <- IO.delay {
          val cipher = cryptoProvider.createCipher("AES/GCM/NoPadding")
          val iv = cryptoProvider.generateIv(12)

          cipher.init(Cipher.ENCRYPT_MODE, dataKey, new GCMParameterSpec(128, iv))

          val buffer = new Array[Byte](8192)
          var bytesRead: Int = 0
          var totalBytes: Long = 0

          // Écrire l'IV en clair
          outputStream.write(iv)

          // Chiffrer le fichier par blocs
          while ({ bytesRead = inputStream.read(buffer); bytesRead } != -1) {
            val encryptedBlock = cipher.update(buffer, 0, bytesRead)
            if (encryptedBlock != null) {
              outputStream.write(encryptedBlock)
            }
            totalBytes += bytesRead
          }

          // Finaliser le chiffrement (inclut le tag d'authentification)
          val finalBlock = cipher.doFinal()
          outputStream.write(finalBlock)

          EncryptedFileMetadata(
            fileId = fileId,
            encryptedKey = encryptedKey,
            iv = Base64.getEncoder.encodeToString(iv),
            algorithm = "AES-256-GCM",
            originalSize = totalBytes,
            encryptedSize = totalBytes + 16 + 12, // data + tag + iv
            createdAt = Instant.now()
          )
        }

      } yield metadata
    }
  }

  // Gestion des clés cryptographiques
  class KeyManagementService(
    keyStore: KeyStore,
    keyRotationPolicy: KeyRotationPolicy = KeyRotationPolicy.default
  ) {

    // Génération de clés de données éphémères
    def generateDataKey(): IO[SecretKey] = {
      IO.delay {
        val keyGen = KeyGenerator.getInstance("AES")
        keyGen.init(256)
        keyGen.generateKey()
      }
    }

    // Chiffrement de clés de données avec la clé maître
    def encryptDataKey(dataKey: SecretKey): IO[EncryptedKey] = {
      for {
        masterKey <- getCurrentMasterKey()
        encryptedKey <- IO.delay {
          val cipher = Cipher.getInstance("AES/GCM/NoPadding")
          val iv = new Array[Byte](12)
          SecureRandom.getInstanceStrong().nextBytes(iv)

          cipher.init(Cipher.ENCRYPT_MODE, masterKey, new GCMParameterSpec(128, iv))

          val keyBytes = dataKey.getEncoded
          val encryptedBytes = cipher.doFinal(keyBytes)

          EncryptedKey(
            ciphertext = Base64.getEncoder.encodeToString(encryptedBytes),
            iv = Base64.getEncoder.encodeToString(iv),
            keyVersion = masterKey.getVersion(),
            algorithm = "AES-256-GCM"
          )
        }

      } yield encryptedKey
    }

    // Déchiffrement de clés de données
    def decryptDataKey(encryptedKey: EncryptedKey): IO[SecretKey] = {
      for {
        masterKey <- getMasterKeyByVersion(encryptedKey.keyVersion)
        decryptedKey <- IO.delay {
          val cipher = Cipher.getInstance("AES/GCM/NoPadding")

          val iv = Base64.getDecoder.decode(encryptedKey.iv)
          val ciphertext = Base64.getDecoder.decode(encryptedKey.ciphertext)

          cipher.init(Cipher.DECRYPT_MODE, masterKey, new GCMParameterSpec(128, iv))

          val decryptedBytes = cipher.doFinal(ciphertext)
          new SecretKeySpec(decryptedBytes, "AES")
        }

      } yield decryptedKey
    }

    // Rotation automatique des clés
    def rotateMasterKey(): IO[KeyRotationResult] = {
      for {
        newMasterKey <- generateMasterKey()
        oldMasterKey <- getCurrentMasterKey()

        // Re-chiffrer toutes les clés de données avec la nouvelle clé maître
        reEncryptedKeys <- reEncryptAllDataKeys(oldMasterKey, newMasterKey)

        // Mettre à jour la clé maître courante
        _ <- updateCurrentMasterKey(newMasterKey)

        // Archiver l'ancienne clé
        _ <- archiveMasterKey(oldMasterKey)

      } yield KeyRotationResult(
        newKeyVersion = newMasterKey.getVersion(),
        reEncryptedKeysCount = reEncryptedKeys.size,
        rotationTime = Instant.now()
      )
    }

    // Planification de la rotation des clés
    def scheduleKeyRotation(): IO[Unit] = {
      val rotationSchedule = keyRotationPolicy.schedule

      rotationSchedule.foreach { schedule =>
        scheduler.scheduleAtFixedRate(
          () => rotateMasterKey().void,
          schedule.initialDelay,
          schedule.interval,
          schedule.timeUnit
        )
      }
    }

    private def getCurrentMasterKey(): IO[MasterKey] = ???
    private def getMasterKeyByVersion(version: Int): IO[MasterKey] = ???
    private def generateMasterKey(): IO[MasterKey] = ???
    private def reEncryptAllDataKeys(oldKey: MasterKey, newKey: MasterKey): IO[List[EncryptedKey]] = ???
    private def updateCurrentMasterKey(key: MasterKey): IO[Unit] = ???
    private def archiveMasterKey(key: MasterKey): IO[Unit] = ???
  }

  // Chiffrement homomorphique pour les calculs sur données chiffrées
  object HomomorphicEncryption {

    // Service de chiffrement homomorphique pour les calculs de risque
    class HomomorphicRiskCalculator(cryptoSystem: HomomorphicCryptoSystem) {

      // Calcul du ratio de solvabilité sur données chiffrées
      def calculateEncryptedCapitalRatio(
        encryptedAssets: EncryptedAmount,
        encryptedLiabilities: EncryptedAmount
      ): IO[EncryptedRatio] = {

        for {
          // Addition homomorphique: Actifs + Passifs
          totalAssets <- cryptoSystem.homomorphicAdd(encryptedAssets, encryptedAssets)

          // Soustraction homomorphique: Actifs - Passifs
          equity <- cryptoSystem.homomorphicSubtract(totalAssets, encryptedLiabilities)

          // Division homomorphique: Fonds propres / Actifs totaux
          capitalRatio <- cryptoSystem.homomorphicDivide(equity, totalAssets)

        } yield capitalRatio
      }

      // Agrégation de positions de trading chiffrées
      def aggregateEncryptedPositions(
        positions: List[EncryptedPosition]
      ): IO[EncryptedPortfolio] = {

        val initialPortfolio = EncryptedPortfolio.empty

        positions.foldLeft(IO.pure(initialPortfolio)) { (acc, position) =>
          for {
            portfolio <- acc
            updatedPortfolio <- addPositionToPortfolio(portfolio, position)
          } yield updatedPortfolio
        }
      }

      private def addPositionToPortfolio(
        portfolio: EncryptedPortfolio,
        position: EncryptedPosition
      ): IO[EncryptedPortfolio] = {

        for {
          // Addition homomorphique des quantités
          newQuantity <- cryptoSystem.homomorphicAdd(
            portfolio.encryptedQuantity,
            position.encryptedQuantity
          )

          // Calcul du prix moyen pondéré (plus complexe)
          newAvgPrice <- calculateWeightedAveragePrice(
            portfolio.encryptedQuantity,
            portfolio.encryptedAvgPrice,
            position.encryptedQuantity,
            position.encryptedPrice
          )

        } yield portfolio.copy(
          encryptedQuantity = newQuantity,
          encryptedAvgPrice = newAvgPrice
        )
      }

      private def calculateWeightedAveragePrice(
        qty1: EncryptedAmount,
        price1: EncryptedAmount,
        qty2: EncryptedAmount,
        price2: EncryptedAmount
      ): IO[EncryptedAmount] = {

        for {
          // Calcul: (qty1 * price1 + qty2 * price2) / (qty1 + qty2)
          value1 <- cryptoSystem.homomorphicMultiply(qty1, price1)
          value2 <- cryptoSystem.homomorphicMultiply(qty2, price2)
          totalValue <- cryptoSystem.homomorphicAdd(value1, value2)

          totalQuantity <- cryptoSystem.homomorphicAdd(qty1, qty2)

          weightedAvg <- cryptoSystem.homomorphicDivide(totalValue, totalQuantity)

        } yield weightedAvg
      }
    }

    // Interface pour les opérations homomorphiques
    trait HomomorphicCryptoSystem {
      def homomorphicAdd(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount]
      def homomorphicMultiply(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount]
      def homomorphicSubtract(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount]
      def homomorphicDivide(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount]
    }

    // Implémentation avec Paillier (additive homomorphic)
    class PaillierCryptoSystem(keyPair: PaillierKeyPair) extends HomomorphicCryptoSystem {

      def homomorphicAdd(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount] = {
        IO.delay {
          val paillier = new Paillier(keyPair.getPrivate(), keyPair.getPublic())

          val result = paillier.add(
            new BigInteger(a.ciphertext),
            new BigInteger(b.ciphertext)
          )

          EncryptedAmount(result.toString, a.keyVersion)
        }
      }

      def homomorphicMultiply(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount] = {
        // Paillier ne supporte que l'addition homomorphique
        // Pour la multiplication, utiliser une autre approche
        IO.raiseError(new UnsupportedOperationException("Multiplication not supported in Paillier"))
      }

      def homomorphicSubtract(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount] = {
        // Soustraction = addition avec l'opposé
        homomorphicAdd(a, negate(b))
      }

      def homomorphicDivide(a: EncryptedAmount, b: EncryptedAmount): IO[EncryptedAmount] = {
        // Division nécessite des opérations plus complexes
        IO.raiseError(new UnsupportedOperationException("Division not supported in Paillier"))
      }

      private def negate(amount: EncryptedAmount): EncryptedAmount = {
        // Négation dans Paillier: multiplier par -1
        EncryptedAmount(amount.ciphertext, amount.keyVersion) // Implémentation simplifiée
      }
    }
  }

  // Structures de données
  case class CardData(id: String, pan: String, expiryDate: String, cvv: String)
  case class EncryptedCardData(
    id: String,
    encryptedPan: EncryptedField,
    encryptedExpiry: EncryptedField,
    encryptedCvv: EncryptedField,
    encryptedKey: EncryptedKey,
    keyVersion: Int,
    algorithm: String,
    createdAt: Instant
  )

  case class EncryptedField(
    ciphertext: String,
    iv: String,
    authTag: String
  )

  case class EncryptedKey(
    ciphertext: String,
    iv: String,
    keyVersion: Int,
    algorithm: String
  )

  case class EncryptedFileMetadata(
    fileId: String,
    encryptedKey: EncryptedKey,
    iv: String,
    algorithm: String,
    originalSize: Long,
    encryptedSize: Long,
    createdAt: Instant
  )

  case class MasterKey(version: Int, key: SecretKey) {
    def getVersion(): Int = version
  }

  case class KeyRotationPolicy(
    schedule: Option[RotationSchedule]
  )

  object KeyRotationPolicy {
    val default = KeyRotationPolicy(Some(RotationSchedule(
      initialDelay = 0,
      interval = 90,
      timeUnit = TimeUnit.DAYS
    )))
  }

  case class RotationSchedule(
    initialDelay: Long,
    interval: Long,
    timeUnit: TimeUnit
  )

  case class KeyRotationResult(
    newKeyVersion: Int,
    reEncryptedKeysCount: Int,
    rotationTime: Instant
  )

  case class EncryptedAmount(ciphertext: String, keyVersion: Int)
  case class EncryptedRatio(ciphertext: String, keyVersion: Int)
  case class EncryptedPosition(
    instrument: String,
    encryptedQuantity: EncryptedAmount,
    encryptedPrice: EncryptedAmount
  )
  case class EncryptedPortfolio(
    encryptedQuantity: EncryptedAmount,
    encryptedAvgPrice: EncryptedAmount
  )

  object EncryptedPortfolio {
    val empty = EncryptedPortfolio(
      encryptedQuantity = EncryptedAmount("0", 0),
      encryptedAvgPrice = EncryptedAmount("0", 0)
    )
  }

  // Interfaces
  trait KeyStore {
    def store(key: MasterKey): IO[Unit]
    def retrieve(version: Int): IO[Option[MasterKey]]
    def listVersions(): IO[List[Int]]
  }

  trait CryptoProvider {
    def createCipher(transformation: String): Cipher
    def generateIv(size: Int): Array[Byte]
  }

  case class BouncyCastleCryptoProvider() extends CryptoProvider {
    // Implémentation avec Bouncy Castle
    override def createCipher(transformation: String): Cipher = {
      Cipher.getInstance(transformation, "BC")
    }

    override def generateIv(size: Int): Array[Byte] = {
      val iv = new Array[Byte](size)
      SecureRandom.getInstanceStrong().nextBytes(iv)
      iv
    }
  }
}
```

#### TLS et sécurité des communications

```scala
// Configuration TLS avancée pour les services bancaires
object TLSConfiguration {

  // Configuration TLS 1.3 pour les API REST
  class BankingTLSConfig(
    keyStorePath: String,
    trustStorePath: String,
    keyPassword: String,
    trustPassword: String
  ) {

    // Configuration SSLContext pour TLS 1.3
    def createSSLContext(): SSLContext = {
      val keyStore = loadKeyStore(keyStorePath, keyPassword)
      val trustStore = loadTrustStore(trustStorePath, trustPassword)

      val keyManagerFactory = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm)
      keyManagerFactory.init(keyStore, keyPassword.toCharArray)

      val trustManagerFactory = TrustManagerFactory.getInstance(TrustManagerFactory.getDefaultAlgorithm)
      trustManagerFactory.init(trustStore)

      val sslContext = SSLContext.getInstance("TLSv1.3")
      sslContext.init(
        keyManagerFactory.getKeyManagers,
        trustManagerFactory.getTrustManagers,
        SecureRandom.getInstanceStrong()
      )

      sslContext
    }

    // Configuration Http4s avec TLS
    def configureHttp4sTLS(): BlazeServerBuilder[IO] = {
      val sslContext = createSSLContext()

      BlazeServerBuilder[IO]
        .bindHttp(8443, "0.0.0.0")
        .withSSLContext(sslContext)
        .withSSLContextAndParameters(sslContext, sslParameters())
    }

    // Paramètres SSL avancés
    private def sslParameters(): SSLParameters = {
      val params = new SSLParameters()

      // Protocoles autorisés
      params.setProtocols(Array("TLSv1.3", "TLSv1.2"))

      // Suites cryptographiques prioritaires
      params.setCipherSuites(Array(
        "TLS_AES_256_GCM_SHA384",     // TLS 1.3
        "TLS_AES_128_GCM_SHA256",     // TLS 1.3
        "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384", // TLS 1.2
        "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256"  // TLS 1.2
      ))

      // Client certificate required pour certaines routes
      params.setNeedClientAuth(true)

      params
    }

    private def loadKeyStore(path: String, password: String): KeyStore = {
      val keyStore = KeyStore.getInstance("PKCS12")
      val inputStream = new FileInputStream(path)
      try {
        keyStore.load(inputStream, password.toCharArray)
      } finally {
        inputStream.close()
      }
      keyStore
    }

    private def loadTrustStore(path: String, password: String): KeyStore = {
      val trustStore = KeyStore.getInstance("JKS")
      val inputStream = new FileInputStream(path)
      try {
        trustStore.load(inputStream, password.toCharArray)
      } finally {
        inputStream.close()
      }
      trustStore
    }
  }

  // Gestion des certificats avec Let's Encrypt
  class CertificateManager(
    acmeClient: AcmeClient,
    domainService: DomainService
  ) {

    // Renouvellement automatique des certificats
    def renewCertificates(): IO[List[CertificateRenewalResult]] = {
      for {
        domains <- domainService.getActiveDomains()

        renewalResults <- domains.parTraverse(renewDomainCertificate)

        // Mise à jour des keystores
        _ <- updateKeyStores(renewalResults.collect { case CertificateRenewalResult.Success(domain, cert, _) =>
          (domain, cert)
        })

      } yield renewalResults
    }

    private def renewDomainCertificate(domain: String): IO[CertificateRenewalResult] = {
      IO.async { callback =>
        acmeClient.requestCertificate(domain, new CertificateCallback {
          override def onSuccess(certificate: X509Certificate, privateKey: PrivateKey): Unit = {
            callback(Right(CertificateRenewalResult.Success(domain, certificate, privateKey)))
          }

          override def onFailure(error: Throwable): Unit = {
            callback(Right(CertificateRenewalResult.Failure(domain, error.getMessage)))
          }
        })
      }
    }

    private def updateKeyStores(certificates: List[(String, X509Certificate)]): IO[Unit] = {
      certificates.traverse { case (domain, cert) =>
        for {
          keyStore <- loadKeyStoreForDomain(domain)
          _ <- IO.delay(keyStore.setCertificateEntry(domain, cert))
          _ <- saveKeyStore(keyStore, domain)
        } yield ()
      }.void
    }

    private def loadKeyStoreForDomain(domain: String): IO[KeyStore] = ???
    private def saveKeyStore(keyStore: KeyStore, domain: String): IO[Unit] = ???
  }

  // Authentification mutuelle (mTLS)
  class MutualTLSService(
    clientCertValidator: ClientCertificateValidator,
    authorizationService: AuthorizationService
  ) {

    // Filtre pour l'authentification mTLS
    def mTLSFilter(): HttpRoutes[IO] => HttpRoutes[IO] = { routes =>
      HttpRoutes.of[IO] {
        case request @ GET -> Root / "secure" / path =>
          for {
            clientCert <- extractClientCertificate(request)

            validationResult <- clientCertValidator.validateCertificate(clientCert)

            response <- validationResult match {
              case CertificateValidationResult.Valid(clientId, permissions) =>
                // Authentification réussie
                val authenticatedRequest = request.withAttribute("clientId", clientId)
                routes.run(authenticatedRequest)

              case CertificateValidationResult.Invalid(reason) =>
                // Authentification échouée
                Forbidden(s"Certificate validation failed: $reason")

              case CertificateValidationResult.Expired =>
                // Certificat expiré
                Unauthorized("Client certificate expired")
            }
          } yield response
      }
    }

    // Extraction du certificat client depuis la requête
    private def extractClientCertificate(request: Request[IO]): IO[X509Certificate] = {
      IO.delay {
        val sslSession = request.attributes.get("javax.servlet.request.X509Certificate")
          .getOrElse(throw new IllegalStateException("No client certificate in request"))

        sslSession.asInstanceOf[Array[X509Certificate]](0)
      }
    }

    // Validation des certificats clients
    class ClientCertificateValidator(
      certificateStore: CertificateStore,
      revocationChecker: CertificateRevocationChecker
    ) {

      def validateCertificate(certificate: X509Certificate): IO[CertificateValidationResult] = {
        for {
          // Vérification de la chaîne de confiance
          chainValid <- validateCertificateChain(certificate)

          // Vérification de la révocation
          notRevoked <- revocationChecker.checkRevocation(certificate)

          // Vérification de l'expiration
          notExpired = certificate.getNotAfter.after(new Date())

          // Extraction des informations client
          clientInfo <- extractClientInfo(certificate)

          result = if (chainValid && notRevoked && notExpired) {
            CertificateValidationResult.Valid(clientInfo.clientId, clientInfo.permissions)
          } else if (!notExpired) {
            CertificateValidationResult.Expired
          } else {
            CertificateValidationResult.Invalid("Certificate validation failed")
          }

        } yield result
      }

      private def validateCertificateChain(certificate: X509Certificate): IO[Boolean] = {
        // Validation de la chaîne avec les AC racine de confiance
        IO.delay {
          // Implémentation avec PKIX CertPathValidator
          val validator = CertPathValidator.getInstance("PKIX")
          val certPath = CertificateFactory.getInstance("X.509")
            .generateCertPath(List(certificate).asJava)

          try {
            validator.validate(certPath, new PKIXParameters(trustAnchors))
            true
          } catch {
            case _: CertPathValidatorException => false
          }
        }
      }

      private def extractClientInfo(certificate: X509Certificate): IO[ClientCertificateInfo] = {
        IO.delay {
          // Extraction des informations depuis les extensions du certificat
          val subjectDN = certificate.getSubjectX500Principal.getName
          val clientId = extractCN(subjectDN)
          val permissions = extractPermissions(certificate)

          ClientCertificateInfo(clientId, permissions)
        }
      }

      private def extractCN(subjectDN: String): String = {
        // Extraction du CN depuis le DN
        val cnPattern = "CN=([^,]+)".r
        cnPattern.findFirstMatchIn(subjectDN).map(_.group(1)).getOrElse("")
      }

      private def extractPermissions(certificate: X509Certificate): Set[String] = {
        // Extraction des permissions depuis les extensions
        Set("READ_ACCOUNT", "EXECUTE_TRADE") // Simplifié
      }
    }
  }

  // Authentification OAuth2/OIDC pour les API
  class OAuth2AuthenticationService(
    tokenValidator: TokenValidator,
    userService: UserService,
    authorizationService: AuthorizationService
  ) {

    // Middleware d'authentification OAuth2
    def oauth2AuthMiddleware(): HttpRoutes[IO] => HttpRoutes[IO] = { routes =>
      HttpRoutes.of[IO] {
        case request @ GET -> path =>
          for {
            authHeader <- extractAuthorizationHeader(request)

            tokenResult <- validateAccessToken(authHeader)

            response <- tokenResult match {
              case TokenValidationResult.Valid(userId, scopes, clientId) =>
                // Vérification des permissions
                authorizationResult <- authorizationService.checkPermissions(userId, path, request.method)

                if (authorizationResult.allowed) {
                  val authenticatedRequest = request
                    .withAttribute("userId", userId)
                    .withAttribute("scopes", scopes)
                    .withAttribute("clientId", clientId)

                  routes.run(authenticatedRequest)
                } else {
                  Forbidden("Insufficient permissions")
                }

              case TokenValidationResult.Invalid(reason) =>
                Unauthorized(s"Invalid token: $reason")

              case TokenValidationResult.Expired =>
                Unauthorized("Token expired")
            }
          } yield response
      }
    }

    // Validation des tokens JWT
    class JWTTokenValidator(
      jwkSet: JWKSet,
      expectedIssuer: String,
      expectedAudience: String
    ) extends TokenValidator {

      def validateToken(token: String): IO[TokenValidationResult] = {
        IO.delay {
          try {
            val jwt = SignedJWT.parse(token)
            val verifier = new RSASSAVerifier(jwkSet.getKeyByKeyId(jwt.getHeader.getKeyID).asInstanceOf[RSAKey])

            if (!jwt.verify(verifier)) {
              TokenValidationResult.Invalid("Signature verification failed")
            } else if (jwt.getJWTClaimsSet.getIssuer != expectedIssuer) {
              TokenValidationResult.Invalid("Invalid issuer")
            } else if (!jwt.getJWTClaimsSet.getAudience.contains(expectedAudience)) {
              TokenValidationResult.Invalid("Invalid audience")
            } else if (jwt.getJWTClaimsSet.getExpirationTime.before(new Date())) {
              TokenValidationResult.Expired
            } else {
              val userId = jwt.getJWTClaimsSet.getSubject
              val scopes = jwt.getJWTClaimsSet.getStringListClaim("scope").asScala.toSet
              val clientId = jwt.getJWTClaimsSet.getStringClaim("client_id")

              TokenValidationResult.Valid(userId, scopes, clientId)
            }
          } catch {
            case e: Exception =>
              TokenValidationResult.Invalid(s"Token parsing failed: ${e.getMessage}")
          }
        }
      }
    }

    // Intégration avec Keycloak
    class KeycloakAuthenticationService(
      keycloakConfig: KeycloakConfig,
      httpClient: Http4sClient
    ) {

      def authenticateUser(username: String, password: String): IO[Either[AuthError, AccessToken]] = {
        val tokenRequest = url"${keycloakConfig.tokenUrl}"
          .withQueryParam("grant_type", "password")
          .withQueryParam("client_id", keycloakConfig.clientId)
          .withQueryParam("client_secret", keycloakConfig.clientSecret)
          .withQueryParam("username", username)
          .withQueryParam("password", password)

        for {
          response <- httpClient.expect[TokenResponse](POST(tokenRequest))

          result = response match {
            case TokenResponse(accessToken, _, _) =>
              Right(accessToken)
            case TokenResponse.Error(error, description) =>
              Left(AuthenticationFailed(s"$error: $description"))
          }

        } yield result
      }

      def validateToken(accessToken: String): IO[Either[AuthError, UserInfo]] = {
        val userInfoRequest = url"${keycloakConfig.userInfoUrl}"
          .withHeaders("Authorization" -> s"Bearer $accessToken")

        for {
          response <- httpClient.expect[UserInfoResponse](GET(userInfoRequest))

          result = response match {
            case UserInfoResponse(userId, roles, permissions) =>
              Right(UserInfo(userId, roles, permissions))
            case UserInfoResponse.Error(error) =>
              Left(TokenInvalid(error))
          }

        } yield result
      }

      def refreshToken(refreshToken: String): IO[Either[AuthError, TokenPair]] = {
        val refreshRequest = url"${keycloakConfig.tokenUrl}"
          .withQueryParam("grant_type", "refresh_token")
          .withQueryParam("client_id", keycloakConfig.clientId)
          .withQueryParam("client_secret", keycloakConfig.clientSecret)
          .withQueryParam("refresh_token", refreshToken)

        for {
          response <- httpClient.expect[TokenResponse](POST(refreshRequest))

          result = response match {
            case TokenResponse(accessToken, refreshToken, _) =>
              Right(TokenPair(accessToken, refreshToken))
            case TokenResponse.Error(error, description) =>
              Left(TokenRefreshFailed(s"$error: $description"))
          }

        } yield result
      }
    }

    private def extractAuthorizationHeader(request: Request[IO]): IO[String] = {
      request.headers.get("Authorization".ci) match {
        case Some(header) if header.value.startsWith("Bearer ") =>
          IO.pure(header.value.substring(7))
        case _ =>
          IO.raiseError(MissingAuthorizationHeader)
      }
    }

    private def validateAccessToken(token: String): IO[TokenValidationResult] = {
      tokenValidator.validateToken(token)
    }
  }

  // Structures de données
  sealed trait CertificateRenewalResult
  object CertificateRenewalResult {
    case class Success(domain: String, certificate: X509Certificate, privateKey: PrivateKey) extends CertificateRenewalResult
    case class Failure(domain: String, error: String) extends CertificateRenewalResult
  }

  sealed trait CertificateValidationResult
  object CertificateValidationResult {
    case class Valid(clientId: String, permissions: Set[String]) extends CertificateValidationResult
    case object Expired extends CertificateValidationResult
    case class Invalid(reason: String) extends CertificateValidationResult
  }

  case class ClientCertificateInfo(clientId: String, permissions: Set[String])

  sealed trait TokenValidationResult
  object TokenValidationResult {
    case class Valid(userId: String, scopes: Set[String], clientId: String) extends TokenValidationResult
    case class Invalid(reason: String) extends TokenValidationResult
    case object Expired extends TokenValidationResult
  }

  case class KeycloakConfig(
    tokenUrl: String,
    userInfoUrl: String,
    clientId: String,
    clientSecret: String
  )

  sealed trait TokenResponse
  object TokenResponse {
    case class Success(accessToken: String, refreshToken: String, expiresIn: Int) extends TokenResponse
    case class Error(error: String, errorDescription: String) extends TokenResponse
  }

  sealed trait UserInfoResponse
  object UserInfoResponse {
    case class Success(userId: String, roles: Set[String], permissions: Set[String]) extends UserInfoResponse
    case class Error(error: String) extends UserInfoResponse
  }

  case class UserInfo(userId: String, roles: Set[String], permissions: Set[String])
  case class AccessToken(value: String, expiresAt: Instant)
  case class TokenPair(accessToken: AccessToken, refreshToken: String)

  sealed trait AuthError
  case class AuthenticationFailed(message: String) extends AuthError
  case class TokenInvalid(message: String) extends AuthError
  case class TokenRefreshFailed(message: String) extends AuthError
  case object MissingAuthorizationHeader extends AuthError

  // Interfaces
  trait AcmeClient {
    def requestCertificate(domain: String, callback: CertificateCallback): Unit
  }

  trait CertificateCallback {
    def onSuccess(certificate: X509Certificate, privateKey: PrivateKey): Unit
    def onFailure(error: Throwable): Unit
  }

  trait DomainService {
    def getActiveDomains(): IO[List[String]]
  }

  trait CertificateStore {
    def storeCertificate(domain: String, certificate: X509Certificate): IO[Unit]
    def getCertificate(domain: String): IO[Option[X509Certificate]]
  }

  trait CertificateRevocationChecker {
    def checkRevocation(certificate: X509Certificate): IO[Boolean]
  }

  trait AuthorizationService {
    def checkPermissions(userId: String, path: Path, method: Method): IO[AuthorizationResult]
  }

  case class AuthorizationResult(allowed: Boolean, reason: Option[String])

  trait TokenValidator {
    def validateToken(token: String): IO[TokenValidationResult]
  }

  trait UserService {
    def getUserById(userId: String): IO[Option[User]]
  }

  case class User(id: String, username: String, roles: Set[String])

  trait Http4sClient {
    def expect[T](request: Request[IO])(implicit decoder: EntityDecoder[IO, T]): IO[T]
  }
}
```

#### Gestion des secrets et HSM

```scala
// Gestion sécurisée des secrets avec HSM
object SecretManagement {

  // Service de gestion des secrets avec HSM
  class HSMSecretService(
    hsmClient: HSMClient,
    secretRepository: SecretRepository,
    auditLogger: AuditLogger
  ) {

    // Génération de clés dans le HSM
    def generateKey(keySpec: KeySpec): IO[HSMKeyReference] = {
      for {
        keyId <- IO.delay(UUID.randomUUID().toString)

        hsmKey <- hsmClient.generateKey(keySpec.toHSMSpec())

        keyReference = HSMKeyReference(
          id = keyId,
          hsmLabel = hsmKey.label,
          keyType = keySpec.keyType,
          algorithm = keySpec.algorithm,
          createdAt = Instant.now()
        )

        _ <- secretRepository.storeKeyReference(keyReference)

        _ <- auditLogger.logEvent(AuditEvent.KeyGenerated(keyId, keySpec.keyType))

      } yield keyReference
    }

    // Opérations cryptographiques dans le HSM
    def encryptData(keyId: String, data: Array[Byte]): IO[EncryptedData] = {
      for {
        keyRef <- secretRepository.getKeyReference(keyId)
          .flatMap(_.fold(IO.raiseError(KeyNotFound(keyId)))(IO.pure))

        encrypted <- hsmClient.encrypt(keyRef.hsmLabel, data)

        _ <- auditLogger.logEvent(AuditEvent.DataEncrypted(keyId, data.length))

      } yield EncryptedData(
        ciphertext = encrypted,
        keyId = keyId,
        algorithm = keyRef.algorithm,
        encryptedAt = Instant.now()
      )
    }

    def decryptData(keyId: String, encryptedData: EncryptedData): IO[Array[Byte]] = {
      for {
        keyRef <- secretRepository.getKeyReference(keyId)
          .flatMap(_.fold(IO.raiseError(KeyNotFound(keyId)))(IO.pure))

        decrypted <- hsmClient.decrypt(keyRef.hsmLabel, encryptedData.ciphertext)

        _ <- auditLogger.logEvent(AuditEvent.DataDecrypted(keyId, encryptedData.ciphertext.length))

      } yield decrypted
    }

    // Signature numérique
    def signData(keyId: String, data: Array[Byte], signatureAlgorithm: String): IO[DigitalSignature] = {
      for {
        keyRef <- secretRepository.getKeyReference(keyId)
          .flatMap(_.fold(IO.raiseError(KeyNotFound(keyId)))(IO.pure))

        signature <- hsmClient.sign(keyRef.hsmLabel, data, signatureAlgorithm)

        _ <- auditLogger.logEvent(AuditEvent.DataSigned(keyId, signatureAlgorithm))

      } yield DigitalSignature(
        signature = signature,
        keyId = keyId,
        algorithm = signatureAlgorithm,
        signedAt = Instant.now()
      )
    }

    // Rotation des clés
    def rotateKey(keyId: String): IO[KeyRotationResult] = {
      for {
        oldKeyRef <- secretRepository.getKeyReference(keyId)
          .flatMap(_.fold(IO.raiseError(KeyNotFound(keyId)))(IO.pure))

        // Générer une nouvelle clé
        newKeyRef <- generateKey(KeySpec(
          keyType = oldKeyRef.keyType,
          algorithm = oldKeyRef.algorithm,
          keySize = 256 // Même taille
        ))

        // Re-chiffrer les données avec la nouvelle clé
        reEncryptedCount <- reEncryptDataWithNewKey(oldKeyRef, newKeyRef)

        // Archiver l'ancienne clé
        _ <- secretRepository.archiveKey(oldKeyRef.id)

        // Mettre à jour la référence
        _ <- secretRepository.updateKeyReference(oldKeyRef.id, newKeyRef)

        _ <- auditLogger.logEvent(AuditEvent.KeyRotated(oldKeyRef.id, newKeyRef.id, reEncryptedCount))

      } yield KeyRotationResult(
        oldKeyId = oldKeyRef.id,
        newKeyId = newKeyRef.id,
        reEncryptedItems = reEncryptedCount,
        rotationTime = Instant.now()
      )
    }

    private def reEncryptDataWithNewKey(
      oldKey: HSMKeyReference,
      newKey: HSMKeyReference
    ): IO[Int] = {
      // Logique de re-chiffrement des données
      // Implémentation simplifiée
      IO.pure(42) // Nombre d'éléments re-chiffrés
    }
  }

  // Intégration avec AWS KMS
  class AWSKMSSecretService(
    kmsClient: KMSClient,
    secretRepository: SecretRepository,
    auditLogger: AuditLogger
  ) {

    def generateDataKey(keyId: String): IO[DataKeyPair] = {
      for {
        keySpec <- secretRepository.getKeyReference(keyId)
          .flatMap(_.fold(IO.raiseError(KeyNotFound(keyId)))(IO.pure))

        dataKeyRequest = GenerateDataKeyRequest.builder()
          .keyId(keyId)
          .keySpec(DataKeySpec.AES_256)
          .build()

        response <- IO.fromFuture(IO.delay(kmsClient.generateDataKey(dataKeyRequest)))

        dataKeyPair = DataKeyPair(
          plaintextKey = response.plaintext().asByteArray(),
          encryptedKey = response.ciphertextBlob().asByteArray(),
          keyId = keyId
        )

        _ <- auditLogger.logEvent(AuditEvent.DataKeyGenerated(keyId))

      } yield dataKeyPair
    }

    def encryptWithKMS(keyId: String, data: Array[Byte]): IO[EncryptedData] = {
      val encryptRequest = EncryptRequest.builder()
        .keyId(keyId)
        .plaintext(SdkBytes.fromByteArray(data))
        .build()

      for {
        response <- IO.fromFuture(IO.delay(kmsClient.encrypt(encryptRequest)))

        encryptedData = EncryptedData(
          ciphertext = response.ciphertextBlob().asByteArray(),
          keyId = keyId,
          algorithm = "AES-256-GCM",
          encryptedAt = Instant.now()
        )

        _ <- auditLogger.logEvent(AuditEvent.DataEncrypted(keyId, data.length))

      } yield encryptedData
    }

    def decryptWithKMS(encryptedData: EncryptedData): IO[Array[Byte]] = {
      val decryptRequest = DecryptRequest.builder()
        .ciphertextBlob(SdkBytes.fromByteArray(encryptedData.ciphertext))
        .build()

      for {
        response <- IO.fromFuture(IO.delay(kmsClient.decrypt(decryptRequest)))

        _ <- auditLogger.logEvent(AuditEvent.DataDecrypted(encryptedData.keyId, encryptedData.ciphertext.length))

      } yield response.plaintext().asByteArray()
    }

    def createKey(keyUsage: KeyUsage): IO[String] = {
      val createKeyRequest = CreateKeyRequest.builder()
        .description(s"Banking key for $keyUsage")
        .keyUsage(keyUsage)
        .keySpec(KeySpec.ECC_NIST_P256) // Pour la signature
        .build()

      for {
        response <- IO.fromFuture(IO.delay(kmsClient.createKey(createKeyRequest)))

        keyId = response.keyMetadata().keyId()

        _ <- auditLogger.logEvent(AuditEvent.KeyCreated(keyId, keyUsage.toString))

      } yield keyId
    }
  }

  // Gestion des mots de passe et PII
  class PIIManagementService(
    encryptionService: DataEncryptionService,
    piiRepository: PIIRepository,
    complianceChecker: ComplianceChecker
  ) {

    // Stockage sécurisé des données PII
    def storePII(piiData: PIIData): IO[PIIReference] = {
      for {
        // Vérification de conformité
        complianceResult <- complianceChecker.checkCompliance(piiData)

        _ <- complianceResult match {
          case ComplianceResult.Approved =>
            IO.unit
          case ComplianceResult.Rejected(reason) =>
            IO.raiseError(ComplianceViolation(reason))
        }

        // Chiffrement des données sensibles
        encryptedData <- encryptionService.encryptPII(piiData)

        // Stockage
        reference <- piiRepository.store(encryptedData)

        // Audit
        _ <- auditLogger.logEvent(AuditEvent.PIIDataStored(reference.id, piiData.dataType))

      } yield reference
    }

    // Récupération des données PII (avec contrôle d'accès)
    def retrievePII(
      referenceId: String,
      requester: User,
      purpose: AccessPurpose
    ): IO[Either[AccessDenied, PIIData]] = {

      for {
        // Vérification des permissions
        accessCheck <- checkAccessPermissions(requester, referenceId, purpose)

        result <- accessCheck match {
          case AccessResult.Granted =>
            for {
              encryptedData <- piiRepository.retrieve(referenceId)
                .flatMap(_.fold(IO.raiseError(PIINotFound(referenceId)))(IO.pure))

              piiData <- encryptionService.decryptPII(encryptedData)

              _ <- auditLogger.logEvent(AuditEvent.PIIDataAccessed(referenceId, requester.id, purpose.toString))

            } yield Right(piiData)

          case AccessResult.Denied(reason) =>
            IO.pure(Left(AccessDenied(reason)))
        }

      } yield result
    }

    // Masquage automatique des PII dans les logs
    def sanitizeLogData(logData: String): IO[String] = {
      IO.delay {
        // Patterns pour détecter les PII
        val patterns = Map(
          "email" -> """\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b""".r,
          "phone" -> """\b\d{3}[-.]?\d{3}[-.]?\d{4}\b""".r,
          "ssn" -> """\b\d{3}[-]?\d{2}[-]?\d{4}\b""".r,
          "credit_card" -> """\b\d{4}[- ]?\d{4}[- ]?\d{4}[- ]?\d{4}\b""".r
        )

        patterns.foldLeft(logData) { case (data, (piiType, pattern)) =>
          pattern.replaceAllIn(data, s"[$piiType-MASKED]")
        }
      }
    }

    private def checkAccessPermissions(
      user: User,
      referenceId: String,
      purpose: AccessPurpose
    ): IO[AccessResult] = {
      // Logique de vérification des permissions
      // Implémentation simplifiée
      IO.pure(AccessResult.Granted)
    }
  }

  // Structures de données
  case class HSMKeyReference(
    id: String,
    hsmLabel: String,
    keyType: String,
    algorithm: String,
    createdAt: Instant
  )

  case class KeySpec(
    keyType: String,
    algorithm: String,
    keySize: Int
  ) {
    def toHSMSpec(): HSMSpec = ???
  }

  case class EncryptedData(
    ciphertext: Array[Byte],
    keyId: String,
    algorithm: String,
    encryptedAt: Instant
  )

  case class DigitalSignature(
    signature: Array[Byte],
    keyId: String,
    algorithm: String,
    signedAt: Instant
  )

  case class KeyRotationResult(
    oldKeyId: String,
    newKeyId: String,
    reEncryptedItems: Int,
    rotationTime: Instant
  )

  case class DataKeyPair(
    plaintextKey: Array[Byte],
    encryptedKey: Array[Byte],
    keyId: String
  )

  case class PIIData(
    id: String,
    data: Map[String, String],
    dataType: String,
    retentionPolicy: RetentionPolicy
  )

  case class PIIReference(
    id: String,
    encryptionKeyId: String,
    createdAt: Instant
  )

  // Événements d'audit
  sealed trait AuditEvent
  object AuditEvent {
    case class KeyGenerated(keyId: String, keyType: String) extends AuditEvent
    case class DataEncrypted(keyId: String, dataSize: Int) extends AuditEvent
    case class DataDecrypted(keyId: String, dataSize: Int) extends AuditEvent
    case class DataSigned(keyId: String, algorithm: String) extends AuditEvent
    case class KeyRotated(oldKeyId: String, newKeyId: String, reEncryptedCount: Int) extends AuditEvent
    case class KeyCreated(keyId: String, keyUsage: String) extends AuditEvent
    case class DataKeyGenerated(keyId: String) extends AuditEvent
    case class PIIDataStored(referenceId: String, dataType: String) extends AuditEvent
    case class PIIDataAccessed(referenceId: String, userId: String, purpose: String) extends AuditEvent
  }

  enum AccessPurpose {
    case CustomerService, Compliance, FraudInvestigation, LegalRequest
  }

  enum AccessResult {
    case Granted
    case Denied(reason: String)
  }

  case class RetentionPolicy(maxAge: Duration, disposalMethod: DisposalMethod)

  enum DisposalMethod {
    case Delete, Archive, Anonymize
  }

  // Interfaces
  trait HSMClient {
    def generateKey(spec: HSMSpec): IO[HSMKey]
    def encrypt(keyLabel: String, data: Array[Byte]): IO[Array[Byte]]
    def decrypt(keyLabel: String, encryptedData: Array[Byte]): IO[Array[Byte]]
    def sign(keyLabel: String, data: Array[Byte], algorithm: String): IO[Array[Byte]]
  }

  case class HSMSpec(keyType: String, keySize: Int)
  case class HSMKey(label: String)

  trait SecretRepository {
    def storeKeyReference(keyRef: HSMKeyReference): IO[Unit]
    def getKeyReference(keyId: String): IO[Option[HSMKeyReference]]
    def archiveKey(keyId: String): IO[Unit]
    def updateKeyReference(oldKeyId: String, newKeyRef: HSMKeyReference): IO[Unit]
  }

  trait AuditLogger {
    def logEvent(event: AuditEvent): IO[Unit]
  }

  trait PIIRepository {
    def store(encryptedData: EncryptedData): IO[PIIReference]
    def retrieve(referenceId: String): IO[Option[EncryptedData]]
  }

  trait ComplianceChecker {
    def checkCompliance(piiData: PIIData): IO[ComplianceResult]
  }

  enum ComplianceResult {
    case Approved
    case Rejected(reason: String)
  }

  trait DataEncryptionService {
    def encryptPII(piiData: PIIData): IO[EncryptedData]
    def decryptPII(encryptedData: EncryptedData): IO[PIIData]
  }

  // Exceptions
  case class KeyNotFound(keyId: String) extends Exception(s"Key not found: $keyId")
  case class PIINotFound(referenceId: String) extends Exception(s"PII data not found: $referenceId")
  case class ComplianceViolation(reason: String) extends Exception(s"Compliance violation: $reason")
  case class AccessDenied(reason: String) extends Exception(s"Access denied: $reason")
}
```

Cette architecture complète de sécurité transforme les vulnérabilités potentielles en barrières impénétrables, garantissant que les données sensibles des clients bancaires restent protégées contre toutes les menaces. Le chiffrement, l'authentification et la gestion des secrets constituent les piliers fondamentaux de la confiance numérique dans le secteur bancaire.
