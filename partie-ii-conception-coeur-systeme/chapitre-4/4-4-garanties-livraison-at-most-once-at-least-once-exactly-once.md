# 4.4. Garanties de livraison : at-most-once, at-least-once, exactly-once

## La quadrature du cercle : quand la perfection rencontre la réalité distribuée

Imaginez un instant un service postal parfait : chaque lettre arrive exactement une fois, dans l'ordre, sans jamais se perdre. Dans le monde réel, nous devons choisir entre l'efficacité (livraison au moins une fois) et la précision (livraison au plus une fois). La livraison exactement une fois, ce Graal des systèmes distribués, n'est atteignable que dans des conditions très spécifiques.

Dans les systèmes bancaires, où une lettre perdue peut coûter des millions et une lettre dupliquée peut créer des incohérences catastrophiques, le choix des garanties de livraison devient une décision architecturale critique.

### Les trois niveaux de garanties

#### At-most-once : l'efficacité avant tout

```scala
// Livraison au plus une fois avec Akka
object AtMostOnceDelivery {

  class FireAndForgetActor extends Actor {

    def receive: Receive = {
      case ProcessTransaction(tx) =>
        // Traitement synchrone sans retry
        processTransaction(tx)
        // Pas de confirmation, pas de retry

      case ProcessOrder(order) =>
        // Envoi direct sans garantie
        marketService.submitOrder(order)
        // Si ça échoue, c'est perdu
    }

    private def processTransaction(tx: Transaction): Unit = {
      try {
        // Traitement rapide sans état persistant
        validateTransaction(tx)
        updateBalance(tx.accountId, tx.amount)
        logTransaction(tx)

        // Succès silencieux
      } catch {
        case e: Exception =>
          // Échec silencieux - la transaction est perdue
          logger.warn(s"Transaction failed and lost: $tx", e)
      }
    }
  }
}

// Avec Kafka : livraison au plus une fois
object KafkaAtMostOnce {

  val producerConfig = Map(
    "acks" -> "0",  // Pas d'attente d'accusé de réception
    "retries" -> "0", // Pas de retry
    "enable.idempotence" -> "false" // Pas d'idempotence
  )

  class AtMostOnceProducer(kafkaProducer: KafkaProducer[String, String]) {

    def sendEvent(event: BankingEvent): Unit = {
      try {
        val record = new ProducerRecord("events", event.id.toString, event.toJson)
        kafkaProducer.send(record) // Fire and forget
        // Si le réseau échoue, l'événement est perdu
      } catch {
        case e: Exception =>
          logger.warn(s"Event lost: $event", e)
      }
    }
  }
}
```

**Quand utiliser at-most-once :**
- Métriques et logs non critiques
- Données de monitoring
- Événements de télémétrie
- Cas où la perte est acceptable

#### At-least-once : la fiabilité avant tout

```scala
// Livraison au moins une fois avec retry
object AtLeastOnceDelivery {

  class ReliableActor(retryPolicy: RetryPolicy) extends Actor {

    def receive: Receive = {
      case ProcessPayment(payment) =>
        val senderRef = sender()
        processPaymentWithRetry(payment, senderRef)
    }

    private def processPaymentWithRetry(payment: Payment, replyTo: ActorRef): Unit = {
      implicit val ec = context.dispatcher

      val paymentFuture = retryPolicy.retry {
        processPayment(payment)
      }

      paymentFuture.onComplete {
        case Success(result) =>
          replyTo ! PaymentProcessed(result)
        case Failure(error) =>
          logger.error(s"Payment failed after retries: $payment", error)
          replyTo ! PaymentFailed(payment, error)
      }
    }

    private def processPayment(payment: Payment): Future[PaymentResult] = {
      for {
        validation <- validatePayment(payment)
        authorization <- authorizePayment(payment)
        settlement <- settlePayment(payment)
        confirmation <- confirmPayment(payment)
      } yield PaymentResult(payment.id, confirmation)
    }
  }
}

// Avec Kafka : livraison au moins une fois
object KafkaAtLeastOnce {

  val producerConfig = Map(
    "acks" -> "all",        // Attendre tous les replicas
    "retries" -> "10",      // Retry automatique
    "enable.idempotence" -> "false" // Pas d'idempotence
  )

  class AtLeastOnceProducer(kafkaProducer: KafkaProducer[String, String]) {

    def sendEvent(event: BankingEvent): Future[RecordMetadata] = {
      val record = new ProducerRecord("events", event.id.toString, event.toJson)

      // Retry automatique en cas d'échec
      kafkaProducer.send(record).toCompletableFuture.toScala
    }
  }

  // Consommateur avec commit manuel
  class AtLeastOnceConsumer(consumer: KafkaConsumer[String, String]) {

    def consumeAndProcess(): Unit = {
      val records = consumer.poll(Duration.ofMillis(100))

      records.forEach { record =>
        try {
          val event = parseEvent(record.value())
          processEvent(event)

          // Commit manuel après traitement réussi
          consumer.commitSync(Map(
            new TopicPartition(record.topic(), record.partition()) ->
            new OffsetAndMetadata(record.offset() + 1)
          ))
        } catch {
          case e: Exception =>
            logger.error(s"Failed to process record at offset ${record.offset()}", e)
            // Ne pas committer - le message sera retraité
        }
      }
    }
  }
}
```

**Quand utiliser at-least-once :**
- Transactions financières (avec idempotence)
- Mise à jour d'état critique
- Événements métier importants
- Cas où les doublons sont gérables

#### Exactly-once : l'idéal inaccessible

```scala
// Livraison exactement une fois avec idempotence
object ExactlyOnceDelivery {

  // Clé d'idempotence basée sur le contenu métier
  case class IdempotencyKey(
    operationType: String,
    entityId: String,
    operationId: String
  ) {
    def toString: String = s"$operationType-$entityId-$operationId"
  }

  class IdempotentProcessor(idempotencyStore: IdempotencyStore) extends Actor {

    def receive: Receive = {
      case ProcessIdempotent(operation) =>
        val key = IdempotencyKey.fromOperation(operation)
        val senderRef = sender()

        // Vérification d'idempotence
        idempotencyStore.getResult(key).onComplete {
          case Success(Some(cachedResult)) =>
            // Résultat déjà calculé, retourner le cache
            senderRef ! cachedResult

          case Success(None) =>
            // Première fois, traiter l'opération
            processAndCache(operation, key, senderRef)

          case Failure(error) =>
            senderRef ! OperationFailed(operation, error)
        }
    }

    private def processAndCache(
      operation: BankingOperation,
      key: IdempotencyKey,
      replyTo: ActorRef
    ): Unit = {

      val resultFuture = processOperation(operation)

      resultFuture.onComplete {
        case Success(result) =>
          // Stocker le résultat pour l'idempotence
          idempotencyStore.storeResult(key, result).onComplete {
            case Success(_) => replyTo ! result
            case Failure(error) => replyTo ! OperationFailed(operation, error)
          }

        case Failure(error) =>
          replyTo ! OperationFailed(operation, error)
      }
    }
  }
}

// Avec Kafka : livraison exactement une fois
object KafkaExactlyOnce {

  val producerConfig = Map(
    "acks" -> "all",
    "retries" -> "10",
    "enable.idempotence" -> "true",  // Idempotence activée
    "transactional.id" -> "banking-producer-1" // ID transactionnel unique
  )

  class ExactlyOnceProducer(kafkaProducer: KafkaProducer[String, String]) {

    def sendEventsAtomically(events: List[BankingEvent]): Future[Unit] = {
      Future {
        kafkaProducer.beginTransaction()

        try {
          events.foreach { event =>
            val record = new ProducerRecord("events", event.id.toString, event.toJson)
            kafkaProducer.send(record)
          }

          kafkaProducer.commitTransaction()
        } catch {
          case e: Exception =>
            kafkaProducer.abortTransaction()
            throw e
        }
      }
    }
  }

  // Consommateur transactionnel
  class TransactionalConsumer(
    consumer: KafkaConsumer[String, String],
    producer: KafkaProducer[String, String]
  ) {

    def consumeTransformProduce(): Unit = {
      consumer.subscribe(List("input-topic"))

      while (true) {
        val records = consumer.poll(Duration.ofMillis(100))

        if (!records.isEmpty) {
          producer.beginTransaction()

          try {
            // Traiter et produire les résultats
            records.forEach { record =>
              val transformed = transformRecord(record)
              val outputRecord = new ProducerRecord("output-topic", transformed)
              producer.send(outputRecord)
            }

            // Commit transactionnel
            Map<TopicPartition, OffsetAndMetadata> offsets = Map(
              new TopicPartition("input-topic", 0) ->
              new OffsetAndMetadata(records.last().offset() + 1)
            )

            producer.sendOffsetsToTransaction(offsets, consumer.groupMetadata())
            producer.commitTransaction()

          } catch {
            case e: Exception =>
              producer.abortTransaction()
              throw e
          }
        }
      }
    }
  }
}
```

**Quand utiliser exactly-once :**
- États critiques sans tolérance aux doublons
- Opérations financières sensibles
- Mise à jour de soldes de compte
- Cas où les compensations sont impossibles

### Patterns de résilience et récupération

#### Pattern Circuit Breaker pour la gestion des pannes

```scala
// Circuit Breaker pour les garanties de livraison
object CircuitBreakerPattern {

  sealed trait CircuitState
  case object Closed extends CircuitState      // Fonctionnement normal
  case object Open extends CircuitState        // Circuit ouvert, rejette les appels
  case object HalfOpen extends CircuitState    // Test de récupération

  case class CircuitBreakerConfig(
    failureThreshold: Int = 5,
    recoveryTimeout: FiniteDuration = 60.seconds,
    successThreshold: Int = 3
  )

  class DeliveryCircuitBreaker(config: CircuitBreakerConfig) {

    private var state: CircuitState = Closed
    private var failureCount = 0
    private var successCount = 0
    private var lastFailureTime: Option[Instant] = None

    def call[T](operation: => Future[T])(implicit ec: ExecutionContext): Future[T] = {
      state match {
        case Closed =>
          operation.transform {
            case Success(result) =>
              failureCount = 0
              Success(result)

            case Failure(error) =>
              failureCount += 1
              if (failureCount >= config.failureThreshold) {
                state = Open
                lastFailureTime = Some(Instant.now())
              }
              Failure(error)
          }

        case Open =>
          if (shouldAttemptReset()) {
            state = HalfOpen
            successCount = 0
            call(operation)
          } else {
            Future.failed(CircuitBreakerOpenException())
          }

        case HalfOpen =>
          operation.transform {
            case Success(result) =>
              successCount += 1
              if (successCount >= config.successThreshold) {
                state = Closed
                failureCount = 0
              }
              Success(result)

            case Failure(error) =>
              state = Open
              lastFailureTime = Some(Instant.now())
              Failure(error)
          }
      }
    }

    private def shouldAttemptReset(): Boolean = {
      lastFailureTime.exists { failureTime =>
        Instant.now().isAfter(failureTime.plus(config.recoveryTimeout))
      }
    }
  }
}
```

#### Idempotence pour gérer les doublons

```scala
// Pattern d'idempotence pour les opérations financières
object IdempotencyPattern {

  case class IdempotencyToken(value: String) extends AnyVal

  case class IdempotentOperation(
    token: IdempotencyToken,
    operation: BankingOperation,
    timestamp: Instant = Instant.now()
  )

  class IdempotencyService[F[_]: Async](store: IdempotencyStore[F]) {

    def executeIdempotently[T](
      operation: IdempotentOperation
    )(computeResult: => F[T]): F[T] = {

      for {
        existingResult <- store.getResult(operation.token)

        result <- existingResult match {
          case Some(cached) =>
            // Résultat déjà calculé, retourner le cache
            Async[F].pure(cached.asInstanceOf[T])

          case None =>
            // Première exécution
            for {
              result <- computeResult
              _ <- store.storeResult(operation.token, result, operation.timestamp)
            } yield result
        }
      } yield result
    }
  }

  // Store d'idempotence avec TTL
  trait IdempotencyStore[F[_]] {
    def getResult(token: IdempotencyToken): F[Option[Any]]
    def storeResult(token: IdempotencyToken, result: Any, timestamp: Instant): F[Unit]
    def cleanupExpired(ttl: Duration): F[Unit]
  }

  // Implémentation Redis
  class RedisIdempotencyStore[F[_]: Async](redis: RedisClient) extends IdempotencyStore[F] {

    override def getResult(token: IdempotencyToken): F[Option[Any]] = {
      redis.get(token.value).map(_.map(deserializeResult))
    }

    override def storeResult(token: IdempotencyToken, result: Any, timestamp: Instant): F[Unit] = {
      val serialized = serializeResult(result)
      val ttl = calculateTtl(timestamp)

      redis.setex(token.value, ttl.toSeconds, serialized).void
    }

    private def calculateTtl(timestamp: Instant): Duration = {
      // TTL de 24h pour les opérations financières
      Duration.ofHours(24)
    }
  }
}
```

### Choix stratégiques selon les contextes métier

#### Matrice de décision pour les garanties

```scala
// Matrice de décision pour choisir les garanties appropriées
object DeliveryGuaranteeMatrix {

  case class ContextFactors(
    businessCriticality: Criticality,
    duplicateTolerance: Tolerance,
    performanceRequirements: Performance,
    dataConsistency: Consistency
  )

  sealed trait Criticality
  case object CoreBusiness extends Criticality      // Noyau métier (transferts, paiements)
  case object Supporting extends Criticality         // Fonctions support (reporting, analytics)
  case object Operational extends Criticality        // Opérations (logs, métriques)

  sealed trait Tolerance
  case object ZeroTolerance extends Tolerance        // Aucun doublon toléré
  case object LowTolerance extends Tolerance         // Doublons occasionnels acceptables
  case object HighTolerance extends Tolerance        // Doublons fréquents OK

  sealed trait Performance
  case object HighPerformance extends Performance    // Latence < 10ms
  case object MediumPerformance extends Performance  // Latence < 100ms
  case object StandardPerformance extends Performance // Latence < 1s

  sealed trait Consistency
  case object StrongConsistency extends Consistency  // ACID requis
  case object EventualConsistency extends Consistency // BASE acceptable

  def recommendGuarantee(factors: ContextFactors): DeliveryGuarantee = {
    (factors.businessCriticality, factors.duplicateTolerance, factors.performanceRequirements) match {

      // Noyau métier critique
      case (CoreBusiness, ZeroTolerance, HighPerformance) =>
        DeliveryGuarantee.ExactlyOnce

      case (CoreBusiness, ZeroTolerance, _) =>
        DeliveryGuarantee.AtLeastOnceWithIdempotency

      case (CoreBusiness, LowTolerance, _) =>
        DeliveryGuarantee.AtLeastOnceWithCompensation

      // Fonctions support
      case (Supporting, _, HighPerformance) =>
        DeliveryGuarantee.AtMostOnce

      case (Supporting, _, _) =>
        DeliveryGuarantee.AtLeastOnce

      // Opérations
      case (Operational, _, _) =>
        DeliveryGuarantee.AtMostOnce
    }
  }
}
```

### Monitoring des garanties de livraison

#### Métriques de livraison

```scala
// Métriques pour monitorer les garanties de livraison
object DeliveryMetrics {

  def registerDeliveryMetrics(meterRegistry: MeterRegistry): Unit = {

    // Taux de succès de livraison
    val deliverySuccessRate = Gauge.builder("delivery.success.rate")
      .description("Rate of successful deliveries")
      .tag("guarantee_type", "")
      .register(meterRegistry)

    // Taux de doublons détectés
    val duplicateRate = Counter.builder("delivery.duplicates.detected")
      .description("Number of duplicate deliveries detected")
      .tag("operation_type", "")
      .register(meterRegistry)

    // Taux de pertes détectées
    val lossRate = Counter.builder("delivery.losses.detected")
      .description("Number of delivery losses detected")
      .tag("operation_type", "")
      .register(meterRegistry)

    // Latence de livraison
    val deliveryLatency = Timer.builder("delivery.latency")
      .description("Time taken for delivery")
      .tag("guarantee_type", "")
      .register(meterRegistry)

    // Taux d'idempotence hits
    val idempotencyHitRate = Counter.builder("idempotency.cache.hits")
      .description("Number of idempotency cache hits")
      .tag("operation_type", "")
      .register(meterRegistry)
  }
}

// Dashboard de monitoring
object DeliveryDashboard {

  def createDashboard(metrics: DeliveryMetrics): String = {
    s"""
    |Delivery Guarantees Dashboard
    |============================
    |
    |At-Most-Once Success Rate: ${metrics.deliverySuccessRate("at_most_once")}%
    |At-Least-Once Success Rate: ${metrics.deliverySuccessRate("at_least_once")}%
    |Exactly-Once Success Rate: ${metrics.deliverySuccessRate("exactly_once")}%
    |
    |Duplicate Rate (At-Least-Once): ${metrics.duplicateRate("at_least_once")}
    |Loss Rate (At-Most-Once): ${metrics.lossRate("at_most_once")}
    |
    |Idempotency Cache Hit Rate: ${metrics.idempotencyHitRate("all")}
    |
    |Average Delivery Latency:
    |  At-Most-Once: ${metrics.deliveryLatency("at_most_once")}
    |  At-Least-Once: ${metrics.deliveryLatency("at_least_once")}
    |  Exactly-Once: ${metrics.deliveryLatency("exactly_once")}
    """.stripMargin
  }
}
```

### Conclusion : L'équilibre pragmatique

Les garanties de livraison ne sont pas une quête de perfection absolue, mais un choix stratégique basé sur :

- **La criticité métier** : Plus l'opération est importante, plus la garantie doit être forte
- **Les contraintes de performance** : Exactly-once a un coût en latence et débit
- **La tolérance aux anomalies** : Certains domaines acceptent mieux les doublons que d'autres

Dans les systèmes bancaires modernes, la combinaison d'at-least-once avec idempotence offre souvent le meilleur compromis : fiabilité élevée avec performance acceptable. Exactly-once reste le Graal pour les opérations les plus sensibles, tandis qu'at-most-once suffit pour les données non critiques.

Le choix des garanties devient ainsi un acte d'architecture équilibré entre la rigueur financière et les réalités des systèmes distribués.
