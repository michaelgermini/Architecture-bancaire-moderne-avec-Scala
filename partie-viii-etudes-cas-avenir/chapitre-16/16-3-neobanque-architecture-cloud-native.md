# 16.3. Néobanque : architecture 100% Scala cloud-native

## La révolution bancaire : construire une banque moderne de zéro

Les néobanques représentent l'avenir de la banque : des institutions financières nées dans le cloud, construites avec des technologies modernes, sans le fardeau des systèmes legacy. Cette étude de cas explore comment une néobanque peut être construite entièrement en Scala avec une architecture cloud-native, offrant une expérience utilisateur exceptionnelle et une scalabilité illimitée.

### Architecture cloud-native complète

Architecture microservices cloud-native avec Scala :

```scala
package com.neobank.architecture

import akka.actor.typed.ActorSystem
import akka.http.scaladsl.server.Route
import akka.cluster.Cluster
import cats.effect.IO
import org.http4s.server.Router

// Architecture principale de la néobanque
class NeoBankArchitecture(
  actorSystem: ActorSystem[_],
  cluster: Cluster
) {

  // Services principaux
  val accountService = new AccountService(actorSystem)
  val cardService = new CardService(actorSystem)
  val paymentService = new PaymentService(actorSystem)
  val notificationService = new NotificationService(actorSystem)
  val analyticsService = new AnalyticsService(actorSystem)

  // API Gateway unifié
  val apiGateway = new APIGateway(
    accountService,
    cardService,
    paymentService,
    notificationService
  )

  // Initialiser tous les services
  def initialize(): IO[Unit] = {
    for {
      _ <- accountService.start()
      _ <- cardService.start()
      _ <- paymentService.start()
      _ <- notificationService.start()
      _ <- analyticsService.start()
      _ <- apiGateway.start()
    } yield ()
  }
}

// Service de comptes cloud-native
class AccountService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = {
    IO {
      // Démarrage du service avec Akka Cluster
      Cluster(actorSystem).join(Cluster(actorSystem).selfMember.address)
    }
  }
}

// Service de cartes
class CardService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
}

// Service de paiements
class PaymentService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
}

// Service de notifications
class NotificationService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
}

// Service d'analytics
class AnalyticsService(actorSystem: ActorSystem[_]) {
  def start(): IO[Unit] = IO.unit
}

// API Gateway
class APIGateway(
  accountService: AccountService,
  cardService: CardService,
  paymentService: PaymentService,
  notificationService: NotificationService
) {
  def start(): IO[Unit] = IO.unit
}
```

### Déploiement Kubernetes natif

Déploiement optimisé pour Kubernetes :

```scala
package com.neobank.deployment

import cats.effect.IO
import io.kubernetes.client.openapi.models._

// Configuration Kubernetes pour la néobanque
class KubernetesDeployment {

  // Déploiement du service de comptes
  def createAccountServiceDeployment(): V1Deployment = {
    new V1Deployment()
      .metadata(new V1ObjectMeta()
        .name("account-service")
        .namespace("neobank"))
      .spec(new V1DeploymentSpec()
        .replicas(3)
        .selector(new V1LabelSelector()
          .matchLabels(Map("app" -> "account-service").asJava))
        .template(new V1PodTemplateSpec()
          .metadata(new V1ObjectMeta()
            .labels(Map("app" -> "account-service").asJava))
          .spec(new V1PodSpec()
            .containers(List(
              new V1Container()
                .name("account-service")
                .image("neobank/account-service:latest")
                .ports(List(
                  new V1ContainerPort().containerPort(8080)
                ).asJava)
                .resources(new V1ResourceRequirements()
                  .requests(Map(
                    "memory" -> "512Mi",
                    "cpu" -> "500m"
                  ).asJava)
                  .limits(Map(
                    "memory" -> "1Gi",
                    "cpu" -> "1000m"
                  ).asJava))
            ).asJava))))
  }

  // Service Kubernetes
  def createAccountService(): V1Service = {
    new V1Service()
      .metadata(new V1ObjectMeta()
        .name("account-service")
        .namespace("neobank"))
      .spec(new V1ServiceSpec()
        .selector(Map("app" -> "account-service").asJava)
        .ports(List(
          new V1ServicePort()
            .port(80)
            .targetPort(new IntOrString(8080))
        ).asJava)
        .type("LoadBalancer"))
  }

  // Horizontal Pod Autoscaler
  def createHPA(): V1HorizontalPodAutoscaler = {
    new V1HorizontalPodAutoscaler()
      .metadata(new V1ObjectMeta()
        .name("account-service-hpa")
        .namespace("neobank"))
      .spec(new V1HorizontalPodAutoscalerSpec()
        .scaleTargetRef(new V2HorizontalPodAutoscalerSpec()
          .apiVersion("apps/v1")
          .kind("Deployment")
          .name("account-service"))
        .minReplicas(3)
        .maxReplicas(100)
        .metrics(List(
          new V2MetricSpec()
            .type("Resource")
            .resource(new V2ResourceMetricSource()
              .name("cpu")
              .target(new V2MetricTarget()
                .type("Utilization")
                .averageUtilization(70)))
        ).asJava))
  }
}
```

### Intégration cloud-native

Services cloud natifs intégrés :

```scala
package com.neobank.cloud

import cats.effect.IO
import software.amazon.awssdk.services.s3.S3Client
import software.amazon.awssdk.services.dynamodb.DynamoDbClient

// Intégrations cloud-native
class CloudNativeIntegrations(
  s3Client: S3Client,
  dynamoDbClient: DynamoDbClient
) {

  // Stockage d'objets pour les documents
  def storeDocument(
    accountId: String,
    documentType: String,
    content: Array[Byte]
  ): IO[String] = {
    IO {
      val key = s"documents/$accountId/$documentType/${java.util.UUID.randomUUID()}"
      s3Client.putObject { builder =>
        builder.bucket("neobank-documents").key(key).build()
      }
      key
    }
  }

  // Base de données NoSQL pour les métadonnées
  def storeAccountMetadata(
    accountId: String,
    metadata: Map[String, String]
  ): IO[Unit] = {
    IO {
      dynamoDbClient.putItem { builder =>
        builder
          .tableName("account-metadata")
          .item(Map(
            "accountId" -> AttributeValue.builder().s(accountId).build(),
            "metadata" -> AttributeValue.builder().m(
              metadata.map { case (k, v) =>
                k -> AttributeValue.builder().s(v).build()
              }.asJava
            ).build()
          ).asJava)
      }
    }
  }
}
```

### Observabilité cloud-native

Observabilité complète avec les outils cloud :

```scala
package com.neobank.observability

import cats.effect.IO
import io.opentelemetry.api.trace.Tracer
import io.micrometer.cloudwatch2.CloudWatchMeterRegistry

// Observabilité cloud-native
class CloudNativeObservability(
  tracer: Tracer,
  cloudWatchRegistry: CloudWatchMeterRegistry
) {

  // Tracing distribué avec OpenTelemetry
  def traceOperation[T](
    operationName: String
  )(operation: IO[T]): IO[T] = {
    val span = tracer.spanBuilder(operationName).startSpan()
    val scope = span.makeCurrent()
    
    operation.attempt.flatMap {
      case Right(result) =>
        IO {
          span.setStatus(StatusCode.OK)
          span.end()
          scope.close()
          result
        }
      case Left(error) =>
        IO {
          span.setStatus(StatusCode.ERROR, error.getMessage)
          span.recordException(error)
          span.end()
          scope.close()
          throw error
        }
    }
  }

  // Métriques CloudWatch
  def recordMetric(
    name: String,
    value: Double,
    tags: Map[String, String]
  ): IO[Unit] = {
    IO {
      cloudWatchRegistry.counter(name, tags.keys.toArray, tags.values.toArray)
        .increment(value)
    }
  }
}
```

### Résultats et avantages

**Avantages de l'architecture cloud-native** :
- **Scalabilité** : Scale automatique de 0 à des millions d'utilisateurs
- **Coûts** : Pay-as-you-go, pas d'investissement initial
- **Rapidité** : Déploiement en minutes, pas en mois
- **Fiabilité** : Disponibilité de 99.99% garantie par le cloud
- **Innovation** : Accès aux dernières technologies cloud

**Métriques de performance** :
- Temps de démarrage : < 30 secondes
- Latence API : < 50ms (p95)
- Throughput : 1M+ requêtes/seconde
- Coût par transaction : < 0.001€

Cette architecture cloud-native permet à une néobanque de démarrer rapidement, de scaler facilement, et d'innover continuellement sans les contraintes des systèmes legacy.

