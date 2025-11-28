# 17.2. Cloud, serverless et multi-runtime Scala

## L'évolution vers le cloud : Scala dans l'ère serverless

L'avenir de Scala dans la finance passe par le cloud et le serverless. Les architectures serverless offrent une scalabilité automatique, une facturation à l'usage, et une réduction de la complexité opérationnelle. Cette section explore comment Scala s'adapte à ces nouveaux paradigmes et les opportunités qu'ils offrent pour les systèmes bancaires.

### Scala sur AWS Lambda

Déploiement de fonctions Scala sur AWS Lambda :

```scala
package com.bank.serverless.aws

import com.amazonaws.services.lambda.runtime.{Context, RequestHandler}
import cats.effect.IO
import cats.effect.unsafe.implicits.global

// Handler Lambda pour traitement de transactions
class TransactionProcessorLambda
  extends RequestHandler[TransactionRequest, TransactionResponse] {

  override def handleRequest(
    input: TransactionRequest,
    context: Context
  ): TransactionResponse = {
    processTransaction(input).unsafeRunSync()
  }

  private def processTransaction(
    request: TransactionRequest
  ): IO[TransactionResponse] = {
    for {
      // Valider la transaction
      _ <- validateTransaction(request)
      
      // Traiter la transaction
      result <- executeTransaction(request)
      
      // Publier l'événement
      _ <- publishEvent(result)
      
    } yield TransactionResponse(
      transactionId = result.id,
      status = "success",
      processedAt = Instant.now()
    )
  }

  private def validateTransaction(request: TransactionRequest): IO[Unit] = {
    IO {
      if (request.amount <= 0) {
        throw new IllegalArgumentException("Invalid amount")
      }
    }
  }

  private def executeTransaction(
    request: TransactionRequest
  ): IO[TransactionResult] = {
    IO {
      TransactionResult(
        id = java.util.UUID.randomUUID().toString,
        amount = request.amount,
        status = "completed"
      )
    }
  }

  private def publishEvent(result: TransactionResult): IO[Unit] = {
    IO {
      // Publier vers EventBridge ou SNS
    }
  }
}

case class TransactionRequest(
  accountId: String,
  amount: BigDecimal,
  currency: String
)

case class TransactionResponse(
  transactionId: String,
  status: String,
  processedAt: Instant
)

case class TransactionResult(
  id: String,
  amount: BigDecimal,
  status: String
)
```

### Scala sur Azure Functions

Déploiement sur Azure Functions :

```scala
package com.bank.serverless.azure

import com.microsoft.azure.functions.{
  HttpRequestMessage,
  HttpResponseMessage,
  HttpStatus
}
import cats.effect.IO

// Azure Function pour API bancaire
class BankingAPIFunction {

  def handleRequest(
    request: HttpRequestMessage[Option[String]]
  ): HttpResponseMessage = {
    val result = processRequest(request).unsafeRunSync()
    
    request.createResponseBuilder(HttpStatus.OK)
      .body(result)
      .build()
  }

  private def processRequest(
    request: HttpRequestMessage[Option[String]]
  ): IO[String] = {
    val path = request.getUri.getPath
    
    path match {
      case "/api/accounts" => getAccounts()
      case "/api/transactions" => getTransactions()
      case _ => IO.pure("Not found")
    }
  }

  private def getAccounts(): IO[String] = {
    IO {
      """{"accounts": []}"""
    }
  }

  private def getTransactions(): IO[String] = {
    IO {
      """{"transactions": []}"""
    }
  }
}
```

### Scala sur Google Cloud Functions

Déploiement sur Google Cloud Functions :

```scala
package com.bank.serverless.gcp

import com.google.cloud.functions.{HttpFunction, HttpRequest, HttpResponse}
import cats.effect.IO

// Google Cloud Function pour traitement bancaire
class BankingCloudFunction extends HttpFunction {

  override def service(request: HttpRequest, response: HttpResponse): Unit = {
    val result = handleRequest(request).unsafeRunSync()
    response.getWriter.write(result)
  }

  private def handleRequest(request: HttpRequest): IO[String] = {
    val method = request.getMethod
    val path = request.getPath
    
    (method, path) match {
      case ("GET", "/health") => healthCheck()
      case ("POST", "/process") => processRequest(request)
      case _ => IO.pure("Not found")
    }
  }

  private def healthCheck(): IO[String] = {
    IO.pure("""{"status": "healthy"}""")
  }

  private def processRequest(request: HttpRequest): IO[String] = {
    IO {
      """{"result": "processed"}"""
    }
  }
}
```

### Architecture multi-runtime

Architecture permettant d'exécuter Scala sur différents runtimes :

```scala
package com.bank.multiruntime

import cats.effect.IO

// Abstraction pour runtime multi-cloud
trait RuntimeAdapter {
  def execute[T](operation: IO[T]): T
  def getEnvironment(): RuntimeEnvironment
}

// Adapter pour AWS Lambda
class AWSLambdaAdapter extends RuntimeAdapter {
  override def execute[T](operation: IO[T]): T = {
    operation.unsafeRunSync()
  }

  override def getEnvironment(): RuntimeEnvironment = {
    RuntimeEnvironment.AWS
  }
}

// Adapter pour Azure Functions
class AzureFunctionsAdapter extends RuntimeAdapter {
  override def execute[T](operation: IO[T]): T = {
    operation.unsafeRunSync()
  }

  override def getEnvironment(): RuntimeEnvironment = {
    RuntimeEnvironment.Azure
  }
}

// Adapter pour Google Cloud Functions
class GCPFunctionsAdapter extends RuntimeAdapter {
  override def execute[T](operation: IO[T]): T = {
    operation.unsafeRunSync()
  }

  override def getEnvironment(): RuntimeEnvironment = {
    RuntimeEnvironment.GCP
  }
}

// Service bancaire portable
class PortableBankingService(runtime: RuntimeAdapter) {

  def processTransaction(
    request: TransactionRequest
  ): TransactionResponse = {
    runtime.execute {
      for {
        validated <- validate(request)
        result <- execute(validated)
      } yield TransactionResponse(result.id, "success")
    }
  }

  private def validate(request: TransactionRequest): IO[TransactionRequest] = {
    IO.pure(request)
  }

  private def execute(request: TransactionRequest): IO[TransactionResult] = {
    IO {
      TransactionResult(
        id = java.util.UUID.randomUUID().toString,
        amount = request.amount
      )
    }
  }
}

sealed trait RuntimeEnvironment
object RuntimeEnvironment {
  case object AWS extends RuntimeEnvironment
  case object Azure extends RuntimeEnvironment
  case object GCP extends RuntimeEnvironment
  case object Kubernetes extends RuntimeEnvironment
}
```

### Avantages du serverless pour la banque

**Avantages** :
- **Scalabilité automatique** : Gère les pics de charge sans intervention
- **Coût optimisé** : Pay-as-you-go, pas de coûts fixes
- **Simplicité opérationnelle** : Pas de gestion d'infrastructure
- **Time-to-market** : Déploiement rapide de nouvelles fonctionnalités

**Cas d'usage bancaires** :
- Traitement de transactions par lots
- APIs événementielles
- Traitement de fichiers (relevés, rapports)
- Notifications en temps réel
- Analytics et reporting

### Défis et solutions

**Défis du serverless** :
- Cold starts (démarrage à froid)
- Limitations de mémoire et CPU
- Timeout des fonctions
- Debugging complexe

**Solutions** :
- Utiliser des runtimes optimisés (GraalVM Native Image)
- Préchauffer les fonctions critiques
- Utiliser des architectures hybrides (serverless + containers)
- Investir dans l'observabilité

L'avenir de Scala dans le cloud et le serverless est prometteur, offrant de nouvelles opportunités pour construire des systèmes bancaires plus agiles et économiques.

