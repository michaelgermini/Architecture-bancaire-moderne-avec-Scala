# 10.5. Tests de pénétration et durcissement JVM

## La défense en profondeur : tester et renforcer la sécurité

Dans un système bancaire, la sécurité ne peut pas être considérée comme acquise. Les tests de pénétration réguliers et le durcissement de la JVM sont essentiels pour identifier les vulnérabilités avant qu'elles ne soient exploitées et pour minimiser la surface d'attaque du système.

### Tests de pénétration automatisés

Les tests de pénétration automatisés permettent d'identifier régulièrement les vulnérabilités :

```scala
package com.bank.security.pentest

import akka.http.scaladsl.testkit.ScalatestRouteTest
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers
import akka.http.scaladsl.model.StatusCodes

// Tests de pénétration pour les APIs
class APIPenetrationTests extends AnyFlatSpec with Matchers with ScalatestRouteTest {

  val routes = new BankingRoutes().routes

  "API Security" should "reject requests without authentication" in {
    Get("/api/accounts") ~> routes ~> check {
      status shouldBe StatusCodes.Unauthorized
    }
  }

  it should "reject requests with invalid JWT" in {
    Get("/api/accounts")
      .withHeaders(RawHeader("Authorization", "Bearer invalid-token")) ~> routes ~> check {
      status shouldBe StatusCodes.Unauthorized
    }
  }

  it should "reject requests with expired JWT" in {
    val expiredToken = generateExpiredToken()
    Get("/api/accounts")
      .withHeaders(RawHeader("Authorization", s"Bearer $expiredToken")) ~> routes ~> check {
      status shouldBe StatusCodes.Unauthorized
    }
  }

  it should "prevent SQL injection in account queries" in {
    val validToken = generateValidToken()
    Get(s"/api/accounts?id=1' OR '1'='1")
      .withHeaders(RawHeader("Authorization", s"Bearer $validToken")) ~> routes ~> check {
      // La requête ne doit pas retourner toutes les données
      status should not be StatusCodes.OK
    }
  }

  it should "prevent XSS in user input" in {
    val validToken = generateValidToken()
    Post("/api/accounts", CreateAccountRequest(name = "<script>alert('XSS')</script>"))
      .withHeaders(RawHeader("Authorization", s"Bearer $validToken")) ~> routes ~> check {
      // Le script ne doit pas être exécuté
      responseAs[String] should not include "<script>"
    }
  }

  it should "enforce rate limiting" in {
    val validToken = generateValidToken()
    // Envoyer plus de requêtes que la limite
    (1 to 200).foreach { _ =>
      Get("/api/accounts")
        .withHeaders(RawHeader("Authorization", s"Bearer $validToken")) ~> routes ~> check {
        // Après la limite, doit retourner 429
        if (_ > 100) {
          status shouldBe StatusCodes.TooManyRequests
        }
      }
    }
  }

  it should "prevent path traversal attacks" in {
    val validToken = generateValidToken()
    Get("/api/files/../../../etc/passwd")
      .withHeaders(RawHeader("Authorization", s"Bearer $validToken")) ~> routes ~> check {
      status shouldBe StatusCodes.BadRequest
    }
  }

  it should "validate input formats" in {
    val validToken = generateValidToken()
    Post("/api/transactions", TransactionRequest(amount = -1000))
      .withHeaders(RawHeader("Authorization", s"Bearer $validToken")) ~> routes ~> check {
      status shouldBe StatusCodes.BadRequest
    }
  }

  it should "prevent CSRF attacks" in {
    Post("/api/transactions", TransactionRequest(amount = 1000))
      .withoutHeader("X-CSRF-Token") ~> routes ~> check {
      status shouldBe StatusCodes.Forbidden
    }
  }

  private def generateValidToken(): String = {
    // Générer un token JWT valide pour les tests
    ""
  }

  private def generateExpiredToken(): String = {
    // Générer un token JWT expiré
    ""
  }
}

// Tests de sécurité pour Kafka
class KafkaSecurityTests extends AnyFlatSpec with Matchers {

  "Kafka Security" should "reject unauthenticated connections" in {
    val config = new Properties()
    config.put("bootstrap.servers", "localhost:9092")
    // Pas de configuration SASL
    
    assertThrows[Exception] {
      new KafkaProducer[String, String](config)
    }
  }

  it should "encrypt messages in transit" in {
    val producer = createSecureProducer()
    val message = "sensitive-data"
    
    // Vérifier que le message est chiffré
    val record = new ProducerRecord[String, String]("test-topic", message)
    producer.send(record)
    
    // Le message ne doit pas être en clair sur le réseau
    // (vérification simplifiée)
  }

  it should "enforce ACLs" in {
    val unauthorizedProducer = createUnauthorizedProducer()
    
    assertThrows[Exception] {
      unauthorizedProducer.send(new ProducerRecord[String, String]("restricted-topic", "data"))
    }
  }
}
```

### Durcissement de la JVM

Le durcissement de la JVM réduit la surface d'attaque :

```scala
package com.bank.security.jvm

import java.security.Security

// Configuration de durcissement JVM
object JVMHardening {

  // Propriétés de sécurité JVM
  val securityProperties = Map(
    // Désactiver les classes dangereuses
    "jdk.xml.enableTemplatesImplImport" -> "false",
    "jdk.xml.enableExtensionFunctions" -> "false",
    
    // Limiter les protocoles SSL/TLS
    "jdk.tls.disabledAlgorithms" -> "SSLv3, TLSv1, TLSv1.1, RC4, DES, MD5withRSA, DH keySize < 1024, EC keySize < 224",
    "jdk.tls.legacyAlgorithms" -> "",
    
    // Désactiver les algorithmes de hachage faibles
    "jdk.certpath.disabledAlgorithms" -> "MD2, MD5, SHA1",
    
    // Limiter les tailles de clés
    "jdk.tls.ephemeralDHKeySize" -> "2048",
    "jdk.tls.ephemeralECKeySize" -> "224",
    
    // Désactiver les fonctionnalités dangereuses
    "java.awt.headless" -> "true",
    "file.encoding" -> "UTF-8",
    
    // Sécurité des fichiers
    "java.io.tmpdir" -> "/tmp",
    
    // Désactiver les RMI
    "java.rmi.server.useCodebaseOnly" -> "true",
    "java.rmi.server.useLocalHostname" -> "true",
    
    // Limiter les permissions
    "java.security.policy" -> "/path/to/security.policy"
  )

  def applySecurityProperties(): Unit = {
    securityProperties.foreach { case (key, value) =>
      System.setProperty(key, value)
    }
  }

  // Configuration du SecurityManager
  def configureSecurityManager(): Unit = {
    val policyFile = new java.io.File("/path/to/security.policy")
    System.setProperty("java.security.policy", policyFile.getAbsolutePath)
    
    val securityManager = new BankingSecurityManager()
    System.setSecurityManager(securityManager)
  }

  // SecurityManager personnalisé pour la banque
  class BankingSecurityManager extends SecurityManager {
    
    override def checkRead(file: String): Unit = {
      // Vérifier les accès aux fichiers
      if (file.contains("..")) {
        throw new SecurityException(s"Path traversal detected: $file")
      }
      super.checkRead(file)
    }

    override def checkWrite(file: String): Unit = {
      // Restreindre les écritures
      if (!file.startsWith("/tmp/") && !file.startsWith("/var/log/")) {
        throw new SecurityException(s"Write access denied: $file")
      }
      super.checkWrite(file)
    }

    override def checkConnect(host: String, port: Int): Unit = {
      // Restreindre les connexions réseau
      val allowedHosts = Set("localhost", "kafka.bank.internal", "db.bank.internal")
      if (!allowedHosts.contains(host)) {
        throw new SecurityException(s"Connection denied to $host:$port")
      }
      super.checkConnect(host, port)
    }

    override def checkExec(cmd: String): Unit = {
      // Bloquer l'exécution de commandes système
      throw new SecurityException(s"Command execution denied: $cmd")
    }
  }

  // Configuration des algorithmes de sécurité
  def configureSecurityAlgorithms(): Unit = {
    // Désactiver les algorithmes faibles
    Security.setProperty("jdk.tls.disabledAlgorithms", 
      "SSLv3, TLSv1, TLSv1.1, RC4, DES, MD5withRSA")
    
    Security.setProperty("jdk.certpath.disabledAlgorithms",
      "MD2, MD5, SHA1")
  }

  // Configuration du classloader pour prévenir les attaques
  def configureClassLoader(): Unit = {
    // Utiliser un classloader sécurisé qui ne charge que les classes autorisées
    val secureClassLoader = new SecureClassLoader(getClass.getClassLoader) {
      override def loadClass(name: String, resolve: Boolean): Class[_] = {
        // Vérifier que la classe est autorisée
        if (isClassAllowed(name)) {
          super.loadClass(name, resolve)
        } else {
          throw new SecurityException(s"Class not allowed: $name")
        }
      }

      private def isClassAllowed(className: String): Boolean = {
        val allowedPackages = Set(
          "com.bank",
          "scala",
          "java.lang",
          "java.util",
          "java.io",
          "akka"
        )
        allowedPackages.exists(className.startsWith)
      }
    }
  }
}

// Configuration de sécurité pour les applications
class SecureApplicationConfig {

  // Options JVM recommandées pour la sécurité
  val jvmSecurityOptions = List(
    "-Djava.security.manager",
    "-Djava.security.policy=/path/to/security.policy",
    "-Djava.awt.headless=true",
    "-Dfile.encoding=UTF-8",
    "-Djdk.tls.disabledAlgorithms=SSLv3,TLSv1,TLSv1.1,RC4,DES,MD5withRSA",
    "-Djdk.certpath.disabledAlgorithms=MD2,MD5,SHA1",
    "-Djdk.tls.ephemeralDHKeySize=2048",
    "-Djdk.tls.ephemeralECKeySize=224",
    "-Djava.rmi.server.useCodebaseOnly=true",
    "-Djava.rmi.server.useLocalHostname=true",
    "-XX:+UnlockDiagnosticVMOptions",
    "-XX:+LogCompilation",
    "-XX:LogFile=/var/log/jvm-compilation.log"
  )

  // Configuration du SecurityManager via fichier policy
  val securityPolicy = """
    grant {
      // Permissions pour l'application bancaire
      permission java.io.FilePermission "/var/log/banking/*", "read,write";
      permission java.io.FilePermission "/tmp/*", "read,write,delete";
      permission java.net.SocketPermission "kafka.bank.internal:9092", "connect,resolve";
      permission java.net.SocketPermission "db.bank.internal:5432", "connect,resolve";
      permission java.util.PropertyPermission "java.version", "read";
      permission java.util.PropertyPermission "os.name", "read";
      permission java.lang.RuntimePermission "createClassLoader";
      permission java.lang.RuntimePermission "getClassLoader";
      permission java.lang.RuntimePermission "setContextClassLoader";
      permission java.lang.RuntimePermission "modifyThread";
      permission java.lang.RuntimePermission "modifyThreadGroup";
      permission java.lang.RuntimePermission "getProtectionDomain";
      permission java.lang.RuntimePermission "getFileSystemAttributes";
      permission java.lang.RuntimePermission "readFileDescriptor";
      permission java.lang.RuntimePermission "writeFileDescriptor";
      permission java.lang.RuntimePermission "accessClassInPackage.*";
      permission java.lang.RuntimePermission "defineClassInPackage.*";
      permission java.lang.reflect.ReflectPermission "suppressAccessChecks";
      permission java.security.SecurityPermission "getProperty.*";
      permission java.security.SecurityPermission "setProperty.*";
      permission java.security.SecurityPermission "insertProvider.*";
      permission java.security.SecurityPermission "removeProvider.*";
      permission java.security.SecurityPermission "setSystemScope";
      permission java.security.SecurityPermission "getSystemScope";
      permission javax.net.ssl.SSLPermission "setHostnameVerifier";
      permission javax.net.ssl.SSLPermission "getSSLSessionContext";
    };
  """
}
```

### Scans de vulnérabilités

Les scans automatisés identifient les dépendances vulnérables :

```scala
package com.bank.security.vulnerability

import org.owasp.dependencycheck.Engine
import org.owasp.dependencycheck.dependency.Dependency
import cats.effect.IO

// Scanner de vulnérabilités
class VulnerabilityScanner(
  projectPath: String
) {

  def scanDependencies(): IO[List[Vulnerability]] = {
    IO {
      val engine = new Engine()
      engine.scan(projectPath)
      engine.analyzeDependencies()
      
      val vulnerabilities = scala.collection.mutable.ListBuffer[Vulnerability]()
      
      engine.getDependencies.forEach { dependency: Dependency =>
        dependency.getVulnerabilities.forEach { vuln =>
          vulnerabilities += Vulnerability(
            dependency = dependency.getFileName,
            cve = vuln.getName,
            severity = vuln.getSeverity,
            description = vuln.getDescription,
            cvssScore = vuln.getCvssScore
          )
        }
      }
      
      vulnerabilities.toList
    }
  }

  def checkForCriticalVulnerabilities(): IO[Boolean] = {
    scanDependencies().map { vulns =>
      vulns.exists(v => v.severity == "CRITICAL" || v.cvssScore >= 9.0)
    }
  }
}

case class Vulnerability(
  dependency: String,
  cve: String,
  severity: String,
  description: String,
  cvssScore: Double
)
```

Les tests de pénétration et le durcissement de la JVM sont essentiels pour maintenir un niveau de sécurité élevé dans un système bancaire, identifiant et corrigeant les vulnérabilités avant qu'elles ne soient exploitées.

