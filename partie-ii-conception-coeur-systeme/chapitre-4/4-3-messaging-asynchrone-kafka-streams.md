# 4.3. Messaging asynchrone avec Kafka et Streams

## Le système nerveux de la finance : quand les messages deviennent le sang de l'organisation

Imaginez un instant le système nerveux humain. Des milliards de signaux électriques circulent instantanément entre le cerveau et les muscles, coordonnant des actions complexes sans que nous en soyons conscients. Dans les systèmes bancaires modernes, Kafka joue ce rôle de système nerveux : un bus de messages asynchrone qui connecte les services, propage les événements et maintient la cohérence à grande échelle.

Avec Scala et les Kafka Streams, ce système nerveux devient programmable, permettant de traiter les flux de données financières avec une élégance mathématique et une robustesse industrielle.

### Architecture de messaging avec Kafka

#### Flux de transaction bancaire avec Kafka

Voici le flux complet d'une transaction bancaire utilisant Kafka pour la communication asynchrone :

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant AccountService
    participant TransactionService
    participant Kafka
    participant RiskService
    participant DB
    
    Client->>API: POST /transactions
    API->>AccountService: Valider compte source
    AccountService->>DB: Vérifier solde
    DB-->>AccountService: Solde OK
    
    AccountService->>TransactionService: Créer transaction
    TransactionService->>DB: Enregistrer transaction (PENDING)
    TransactionService->>Kafka: Publier TransactionCreated
    
    Kafka->>RiskService: Consommer événement
    RiskService->>RiskService: Calculer risque
    RiskService->>Kafka: Publier RiskCalculated
    
    TransactionService->>DB: Mettre à jour solde compte source
    TransactionService->>DB: Mettre à jour solde compte destination
    TransactionService->>DB: Transaction COMPLETED
    
    TransactionService->>Kafka: Publier TransactionCompleted
    TransactionService-->>API: Réponse succès
    API-->>Client: Transaction réussie
```

> ⚠️ **Attention** : Dans un système réel, ces opérations doivent être atomiques ou utiliser le pattern Saga pour garantir la cohérence.

#### Topics et partitions : l'organisation des données

```scala
// Définition des topics Kafka pour un système bancaire
object KafkaTopics {

  // Topics métier
  val ACCOUNT_EVENTS = "banking.account.events"
  val TRANSFER_EVENTS = "banking.transfer.events"
  val MARKET_DATA = "banking.market.data"
  val TRADE_EVENTS = "banking.trade.events"
  val RISK_EVENTS = "banking.risk.events"

  // Topics techniques
  val AUDIT_LOG = "banking.audit.log"
  val DEAD_LETTER_QUEUE = "banking.dlq"
  val METRICS = "banking.metrics"

  // Topics par environnement
  def topicForEnvironment(topic: String, environment: String): String = {
    s"$topic.$environment"
  }
}

// Configuration des topics
object TopicConfigurations {

  val accountEventsConfig = Map(
    "cleanup.policy" -> "compact",  // Topic compacté pour les événements de compte
    "retention.ms" -> "604800000", // 7 jours de rétention
    "segment.ms" -> "86400000",    // Segments journaliers
    "min.compaction.lag.ms" -> "0" // Compactage immédiat
  )

  val marketDataConfig = Map(
    "cleanup.policy" -> "delete",  // Topic supprimé pour les données de marché
    "retention.ms" -> "3600000",   // 1 heure de rétention
    "segment.ms" -> "300000",      // Segments de 5 minutes
    "compression.type" -> "lz4"    // Compression rapide
  )

  val auditLogConfig = Map(
    "cleanup.policy" -> "delete",
    "retention.ms" -> "31536000000L", // 1 an de rétention
    "segment.ms" -> "604800000",      // Segments hebdomadaires
    "compression.type" -> "gzip"      // Compression maximale
  )
}
```

#### Producteurs d'événements

```scala
// Producteur d'événements bancaire
class BankingEventProducer[F[_]: Async](
  producer: KafkaProducer[String, String],
  config: ProducerConfig
) {

  def publishAccountEvent(event: AccountEvent): F[Unit] = {
    val record = new ProducerRecord[String, String](
      topic = KafkaTopics.ACCOUNT_EVENTS,
      key = event.accountId.value,  // Clé pour le partitionnement
      value = event.asJson.noSpaces // Valeur sérialisée
    )

    // Headers pour les métadonnées
    record.headers().add("event-type", event.getClass.getSimpleName.getBytes)
    record.headers().add("correlation-id", generateCorrelationId().getBytes)

    Async[F].fromFuture {
      Async[F].delay {
        producer.send(record).toCompletableFuture
      }
    }.void.handleErrorWith { error =>
      logger.error(s"Failed to publish account event: $event", error) *>
      sendToDeadLetterQueue(event, error)
    }
  }

  def publishTransferEvent(event: TransferEvent): F[Unit] = {
    val record = new ProducerRecord[String, String](
      topic = KafkaTopics.TRANSFER_EVENTS,
      key = event.transferId.value,
      value = event.asJson.noSpaces
    )

    // Headers pour le tracing distribué
    record.headers().add("transfer-type", event.transferType.toString.getBytes)
    record.headers().add("amount", event.amount.toString().getBytes)

    Async[F].fromFuture {
      Async[F].delay(producer.send(record).toCompletableFuture)
    }.void
  }

  def publishMarketData(data: MarketData): F[Unit] = {
    val record = new ProducerRecord[String, String](
      topic = KafkaTopics.MARKET_DATA,
      key = data.instrument.value,
      value = data.asJson.noSpaces
    )

    // Timestamp pour l'ordre temporel
    record.timestamp(data.timestamp.toEpochMilli)

    Async[F].fromFuture {
      Async[F].delay(producer.send(record).toCompletableFuture)
    }.void
  }

  private def sendToDeadLetterQueue(event: BankingEvent, error: Throwable): F[Unit] = {
    val dlqRecord = new ProducerRecord[String, String](
      topic = KafkaTopics.DEAD_LETTER_QUEUE,
      key = event.id.toString,
      value = DeadLetterEvent(event, error).asJson.noSpaces
    )

    Async[F].fromFuture {
      Async[F].delay(producer.send(dlqRecord).toCompletableFuture)
    }.void
  }
}
```

#### Consommateurs d'événements

```scala
// Consommateur d'événements avec fs2-kafka
class BankingEventConsumer[F[_]: Async](
  consumer: KafkaConsumer[String, String],
  eventProcessor: EventProcessor[F]
) {

  def consumeEvents: Stream[F, Unit] = {
    Stream.eval {
      Async[F].delay {
        consumer.subscribe(List(KafkaTopics.ACCOUNT_EVENTS, KafkaTopics.TRANSFER_EVENTS))
      }
    } *>
    Stream.repeatEval {
      Async[F].delay {
        val records = consumer.poll(Duration.ofMillis(100))
        records.asScala.toList
      }
    }.flatMap { records =>
      Stream.emits(records).mapAsync(4) { record =>
        processRecord(record)
      }
    }
  }

  private def processRecord(record: ConsumerRecord[String, String]): F[Unit] = {
    val eventType = record.headers().lastHeader("event-type").value().map(_.toChar).mkString

    val processingResult = eventType match {
      case "AccountOpened" =>
        io.circe.parser.decode[AccountOpened](record.value()).map(processAccountOpened)

      case "FundsDeposited" =>
        io.circe.parser.decode[FundsDeposited](record.value()).map(processFundsDeposited)

      case "TransferInitiated" =>
        io.circe.parser.decode[TransferInitiated](record.value()).map(processTransferInitiated)

      case _ =>
        Async[F].pure(logger.warn(s"Unknown event type: $eventType"))
    }

    processingResult.handleErrorWith { error =>
      logger.error(s"Failed to process record: ${record.key()}", error) *>
      sendToDeadLetterQueue(record, error)
    }
  }

  private def processAccountOpened(event: AccountOpened): F[Unit] = {
    eventProcessor.handleAccountOpened(event)
  }

  private def processFundsDeposited(event: FundsDeposited): F[Unit] = {
    eventProcessor.handleFundsDeposited(event)
  }

  private def processTransferInitiated(event: TransferInitiated): F[Unit] = {
    eventProcessor.handleTransferInitiated(event)
  }
}
```

### Kafka Streams : traitement temps réel des flux

#### Transformations de flux avec Kafka Streams

```scala
// Traitement des événements de compte avec Kafka Streams
object AccountEventProcessor {

  def createAccountBalanceTopology(builder: StreamsBuilder): Unit = {

    // Source : événements de compte
    val accountEvents = builder.stream[String, String](KafkaTopics.ACCOUNT_EVENTS)
      .mapValues(deserializeAccountEvent)

    // Transformation : calcul des soldes
    val balanceUpdates = accountEvents
      .groupByKey() // Groupement par ID de compte
      .aggregate(
        () => AccountBalance.empty, // Initialisateur
        (accountId: String, event: AccountEvent, balance: AccountBalance) =>
          balance.applyEvent(event), // Fonction d'agrégation
        Materialized.as[String, AccountBalance, KeyValueStore[Bytes, Array[Byte]]]("account-balances")
          .withKeySerde(Serdes.String())
          .withValueSerde(accountBalanceSerde)
      )

    // Sink : publication des soldes mis à jour
    balanceUpdates.toStream
      .mapValues(balance => serializeBalanceUpdate(balance))
      .to(KafkaTopics.ACCOUNT_BALANCES)

    // Fenêtrage temporel : soldes par heure
    val hourlyBalances = accountEvents
      .groupByKey()
      .windowedBy(TimeWindows.of(Duration.ofHours(1)))
      .aggregate(
        () => AccountBalance.empty,
        (accountId: String, event: AccountEvent, balance: AccountBalance) =>
          balance.applyEvent(event)
      )
      .suppress(Suppressed.untilWindowCloses(BufferConfig.unbounded()))
      .toStream
      .map { (windowedKey, balance) =>
        val accountId = windowedKey.key()
        val windowStart = windowedKey.window().start()
        (s"$accountId-$windowStart", serializeHourlyBalance(balance))
      }
      .to(KafkaTopics.HOURLY_ACCOUNT_BALANCES)
  }

  // Sérialisation personnalisée
  private val accountBalanceSerde = Serdes.serdeFrom(
    new AccountBalanceSerializer,
    new AccountBalanceDeserializer
  )
}
```

#### Détection de fraude temps réel

```scala
// Pipeline de détection de fraude avec Kafka Streams
object FraudDetectionProcessor {

  def createFraudDetectionTopology(builder: StreamsBuilder): Unit = {

    // Source : transactions
    val transactions = builder.stream[String, String](KafkaTopics.TRANSFER_EVENTS)
      .filter((_, value) => value != null)
      .mapValues(deserializeTransferEvent)

    // Étape 1 : Enrichissement avec données client
    val enrichedTransactions = transactions
      .leftJoin(
        clientDataStore,
        (transfer: TransferEvent) => transfer.clientId,
        (transfer: TransferEvent, client: ClientData) =>
          EnrichedTransaction(transfer, client)
      )

    // Étape 2 : Agrégation par client et période
    val clientTransactionWindows = enrichedTransactions
      .groupBy((_, enriched) => enriched.clientId)
      .windowedBy(TimeWindows.of(Duration.ofHours(24)))
      .aggregate(
        () => ClientTransactionSummary.empty,
        (clientId: String, enriched: EnrichedTransaction, summary: ClientTransactionSummary) =>
          summary.addTransaction(enriched),
        Materialized.as[String, ClientTransactionSummary, WindowStore[Bytes, Array[Byte]]]("client-transactions-24h")
          .withKeySerde(Serdes.String())
          .withValueSerde(clientSummarySerde)
      )

    // Étape 3 : Application des règles de fraude
    val fraudAlerts = clientTransactionWindows
      .toStream
      .flatMapValues { (summary: ClientTransactionSummary) =>
        FraudRules.evaluate(summary).map(rule => FraudAlert(summary.clientId, rule))
      }

    // Étape 4 : Filtrage et publication des alertes
    fraudAlerts
      .filter((_, alert) => alert.severity >= FraudSeverity.Medium)
      .mapValues(serializeFraudAlert)
      .to(KafkaTopics.FRAUD_ALERTS)

    // Étape 5 : Mise à jour des scores de risque
    val riskScoreUpdates = clientTransactionWindows
      .toStream
      .mapValues(summary => RiskScorer.calculateScore(summary))
      .to(KafkaTopics.RISK_SCORES)
  }
}

// Règles de détection de fraude
object FraudRules {

  def evaluate(summary: ClientTransactionSummary): List[FraudRule] = {
    List(
      AmountVelocityRule.evaluate(summary),
      GeographicAnomalyRule.evaluate(summary),
      TimePatternRule.evaluate(summary),
      PeerGroupDeviationRule.evaluate(summary)
    ).flatten
  }
}

case class AmountVelocityRule() extends FraudRule {
  def evaluate(summary: ClientTransactionSummary): Option[FraudAlert] = {
    val hourlyVelocity = summary.totalAmount / 24.0
    if (hourlyVelocity > summary.clientProfile.maxHourlyVelocity) {
      Some(FraudAlert(
        ruleName = "AMOUNT_VELOCITY",
        severity = FraudSeverity.High,
        description = s"Unusual transaction velocity: $$$hourlyVelocity/hour"
      ))
    } else None
  }
}
```

#### Agrégations complexes avec KSQL

```sql
-- Requêtes KSQL pour l'analyse temps réel

-- 1. Soldes de compte en temps réel
CREATE TABLE account_balances AS
SELECT account_id,
       LATEST_BY_OFFSET(balance) as current_balance,
       LATEST_BY_OFFSET(last_updated) as last_updated
FROM account_events
GROUP BY account_id
EMIT CHANGES;

-- 2. Agrégation des transactions par heure
CREATE TABLE hourly_transaction_summary AS
SELECT client_id,
       WINDOWSTART as window_start,
       COUNT(*) as transaction_count,
       SUM(amount) as total_amount,
       AVG(amount) as avg_amount
FROM transfer_events
WINDOW TUMBLING (SIZE 1 HOUR)
GROUP BY client_id
EMIT CHANGES;

-- 3. Détection d'anomalies
CREATE STREAM transaction_anomalies AS
SELECT t.client_id,
       t.amount,
       t.timestamp,
       c.avg_amount as client_avg,
       CASE WHEN ABS(t.amount - c.avg_amount) / c.avg_amount > 0.5
            THEN 'HIGH_DEVIATION' ELSE 'NORMAL' END as anomaly_type
FROM transfer_events t
LEFT JOIN client_hourly_stats c ON t.client_id = c.client_id
WHERE ABS(t.amount - c.avg_amount) / c.avg_amount > 0.5
EMIT CHANGES;
```

### Gestion des streams avec Akka Streams

#### Intégration Akka Streams / Kafka

```scala
// Source Kafka avec Akka Streams
object KafkaAkkaIntegration {

  def createKafkaSource(
    consumerSettings: ConsumerSettings[String, String],
    topics: List[String]
  ): Source[CommittableMessage[String, String], Consumer.Control] = {

    Consumer.committableSource(
      consumerSettings,
      Subscriptions.topics(topics: _*)
    )
  }

  // Pipeline de traitement avec Akka Streams
  def createTransactionProcessingPipeline(
    kafkaSource: Source[CommittableMessage[String, String], Consumer.Control]
  ): RunnableGraph[NotUsed] = {

    kafkaSource
      .map { msg =>
        // Désérialisation
        val transfer = deserializeTransferEvent(msg.record.value())
        (transfer, msg.committableOffset)
      }
      .filter { case (transfer, _) =>
        // Filtrage des transferts valides
        transfer.amount > 0 && transfer.status == TransferStatus.Pending
      }
      .groupedWithin(100, 1.second) // Micro-batch
      .mapAsync(4) { batch =>
        // Traitement en parallèle
        processBatch(batch.map(_._1))
          .map(results => (results, batch.map(_._2)))
      }
      .mapAsync(1) { case (results, offsets) =>
        // Validation métier
        validateBatch(results).map(validated => (validated, offsets))
      }
      .mapAsync(2) { case (validated, offsets) =>
        // Persistance
        persistBatch(validated).map(_ => offsets)
      }
      .mapConcat(identity) // Aplatissement des offsets
      .batch(1000, List(_))(_ :+ _) // Batch de commits
      .mapAsync(1) { offsets =>
        // Commit atomique des offsets
        Committer.commitBatch(offsets)
      }
      .to(Sink.ignore)
  }
}
```

#### Gestion des erreurs et résilience

```scala
// Gestion d'erreurs dans les streams Kafka
object StreamErrorHandling {

  def resilientKafkaStream(
    kafkaSource: Source[CommittableMessage[String, String], Consumer.Control]
  ): Source[ProcessingResult, NotUsed] = {

    kafkaSource
      .map(deserializeMessage)
      .divertTo(deadLetterSink, isPoisonPill) // Messages empoisonnés
      .map(processMessage)
      .divertTo(retrySink, isRetryableError) // Erreurs temporaires
      .recoverWithRetries(3, {
        case e: Exception =>
          logger.error("Stream processing failed, restarting", e)
          resilientKafkaStream(kafkaSource) // Redémarrage gracieux
      })
      .withAttributes(
        ActorAttributes.supervisionStrategy {
          case _: DeserializationException => Supervision.Stop
          case _: ProcessingException => Supervision.Restart
          case _ => Supervision.Resume
        }
      )
  }

  private def isPoisonPill(msg: Either[DeserializationError, BankMessage]): Boolean = {
    msg.isLeft
  }

  private def isRetryableError(result: ProcessingResult): Boolean = {
    result match {
      case ProcessingFailure(error) => error.isInstanceOf[TemporaryFailure]
      case _ => false
    }
  }

  private val deadLetterSink = Sink.foreach[Either[DeserializationError, BankMessage]] { msg =>
    logger.warn(s"Sending to DLQ: $msg")
    // Envoi vers topic DLQ
  }

  private val retrySink = Sink.foreach[ProcessingResult] { result =>
    logger.info(s"Scheduling retry for: $result")
    // Logique de retry avec backoff
  }
}
```

### Monitoring et observabilité

#### Métriques Kafka

```scala
// Métriques des streams Kafka
object KafkaMetrics {

  def registerMetrics(meterRegistry: MeterRegistry): Unit = {

    // Métriques des producteurs
    val producerRecordsSent = Counter.builder("kafka.producer.records.sent")
      .description("Number of records sent to Kafka")
      .tag("topic", "")
      .register(meterRegistry)

    val producerErrors = Counter.builder("kafka.producer.errors")
      .description("Number of producer errors")
      .tag("error_type", "")
      .register(meterRegistry)

    // Métriques des consommateurs
    val consumerRecordsReceived = Counter.builder("kafka.consumer.records.received")
      .description("Number of records received from Kafka")
      .tag("topic", "")
      .register(meterRegistry)

    val consumerLag = Gauge.builder("kafka.consumer.lag")
      .description("Consumer lag in records")
      .tag("topic", "")
      .tag("partition", "")
      .register(meterRegistry)

    // Métriques des streams
    val streamProcessingTime = Timer.builder("kafka.stream.processing.time")
      .description("Time taken to process stream records")
      .tag("operation", "")
      .register(meterRegistry)

    val streamErrors = Counter.builder("kafka.stream.errors")
      .description("Number of stream processing errors")
      .tag("error_type", "")
      .register(meterRegistry)
  }
}

// Instrumentation des streams
object StreamInstrumentation {

  def instrumentedFlow[In, Out](
    flow: Flow[In, Out, NotUsed],
    operationName: String,
    metrics: KafkaMetrics
  ): Flow[In, Out, NotUsed] = {

    Flow[In].map { in =>
      val startTime = System.nanoTime()
      (in, startTime)
    }
    .via(flow)
    .map { out =>
      val processingTime = System.nanoTime() - out._2
      metrics.streamProcessingTime
        .tags("operation", operationName)
        .record(processingTime, TimeUnit.NANOSECONDS)
      out._1
    }
  }
}
```

### Séquencement et ordre des événements

#### Garantie d'ordre avec Kafka

```scala
// Gestion de l'ordre des événements
object EventOrdering {

  // Partitionnement par entité pour garantir l'ordre
  def partitionByEntity(entityId: String, numPartitions: Int): Int = {
    Math.abs(entityId.hashCode) % numPartitions
  }

  // Séquencement des événements de compte
  class AccountEventSequencer {

    private val sequenceNumbers = mutable.Map[String, Long]()

    def sequenceEvent(event: AccountEvent): SequencedEvent = {
      val currentSeq = sequenceNumbers.getOrElse(event.accountId, 0L)
      val nextSeq = currentSeq + 1

      sequenceNumbers(event.accountId) = nextSeq

      SequencedEvent(event, nextSeq)
    }

    def validateSequence(event: SequencedEvent): Boolean = {
      val expectedSeq = sequenceNumbers.get(event.event.accountId).map(_ + 1).getOrElse(1L)
      event.sequenceNumber == expectedSeq
    }
  }

  // Traitement séquentiel avec Akka Streams
  def sequentialProcessingFlow: Flow[SequencedEvent, ProcessingResult, NotUsed] = {
    Flow[SequencedEvent]
      .groupBy(Int.MaxValue, _.event.accountId) // Un groupe par compte
      .fold(ProcessingState.empty) { (state, sequencedEvent) =>
        if (state.lastSequence + 1 == sequencedEvent.sequenceNumber) {
          // Séquence valide, traitement
          val result = processEvent(sequencedEvent.event)
          ProcessingState(
            lastSequence = sequencedEvent.sequenceNumber,
            results = state.results :+ result
          )
        } else {
          // Séquence rompue, gestion d'erreur
          ProcessingState(
            lastSequence = state.lastSequence,
            results = state.results :+ SequenceError(sequencedEvent)
          )
        }
      }
      .mergeSubstreams
      .mapConcat(_.results)
  }
}
```

Cette architecture de messaging permet aux systèmes bancaires de traiter des volumes massifs d'événements tout en maintenant cohérence, performance et résilience.
