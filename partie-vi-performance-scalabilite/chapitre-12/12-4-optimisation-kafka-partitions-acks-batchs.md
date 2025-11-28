# 12.4. Optimisation Kafka (partitions, acks, batchs)

## Maximiser le débit : optimiser Kafka pour les systèmes bancaires

Dans un système bancaire distribué, Kafka est souvent le goulot d'étranglement critique. L'optimisation de Kafka nécessite une compréhension approfondie des partitions, des garanties de livraison (acks), et du batching pour atteindre les performances requises tout en maintenant la fiabilité.

### Optimisation des partitions

Les partitions déterminent le parallélisme et le débit de Kafka :

```scala
package com.bank.kafka.optimization

import org.apache.kafka.clients.producer.{KafkaProducer, ProducerConfig, ProducerRecord}
import org.apache.kafka.clients.consumer.{KafkaConsumer, ConsumerConfig}
import org.apache.kafka.common.TopicPartition
import scala.collection.JavaConverters._

// Configuration optimisée pour les producteurs
class OptimizedKafkaProducerConfig(
  bootstrapServers: String,
  topic: String,
  partitionCount: Int = 10
) {

  def createProducerConfig(): Properties = {
    val props = new Properties()
    
    props.put(ProducerConfig.BOOTSTRAP_SERVERS_CONFIG, bootstrapServers)
    props.put(ProducerConfig.KEY_SERIALIZER_CLASS_CONFIG, "org.apache.kafka.common.serialization.StringSerializer")
    props.put(ProducerConfig.VALUE_SERIALIZER_CLASS_CONFIG, "org.apache.kafka.common.serialization.StringSerializer")
    
    // Optimisation du batching
    props.put(ProducerConfig.BATCH_SIZE_CONFIG, "32768") // 32 KB
    props.put(ProducerConfig.LINGER_MS_CONFIG, "10") // Attendre 10ms pour batch
    props.put(ProducerConfig.COMPRESSION_TYPE_CONFIG, "snappy") // Compression Snappy
    
    // Garanties de livraison
    props.put(ProducerConfig.ACKS_CONFIG, "1") // Attendre confirmation du leader
    props.put(ProducerConfig.RETRIES_CONFIG, "3")
    props.put(ProducerConfig.MAX_IN_FLIGHT_REQUESTS_PER_CONNECTION, "5")
    
    // Buffer et mémoire
    props.put(ProducerConfig.BUFFER_MEMORY_CONFIG, "67108864") // 64 MB
    props.put(ProducerConfig.MAX_REQUEST_SIZE_CONFIG, "1048576") // 1 MB
    
    // Timeouts
    props.put(ProducerConfig.REQUEST_TIMEOUT_MS_CONFIG, "30000")
    props.put(ProducerConfig.DELIVERY_TIMEOUT_MS_CONFIG, "120000")
    
    // Idempotence pour exactly-once
    props.put(ProducerConfig.ENABLE_IDEMPOTENCE_CONFIG, "true")
    
    props
  }

  // Stratégie de partitionnement personnalisée
  def createPartitioner(): CustomPartitioner = {
    new CustomPartitioner(partitionCount)
  }
}

// Partitioner personnalisé pour équilibrer la charge
class CustomPartitioner(partitionCount: Int) {
  
  def partition(key: String, value: Array[Byte], topic: String): Int = {
    // Partitionner par hash de la clé pour garantir l'ordre
    Math.abs(key.hashCode) % partitionCount
  }
  
  // Partitionner par timestamp pour les données temporelles
  def partitionByTime(timestamp: Long): Int = {
    val hourOfDay = (timestamp / 3600000) % 24
    (hourOfDay % partitionCount).toInt
  }
  
  // Partitionner par type de transaction pour isoler les charges
  def partitionByTransactionType(transactionType: String): Int = {
    transactionType match {
      case "HIGH_FREQUENCY" => 0 // Partitions dédiées pour HFT
      case "STANDARD" => 1 to (partitionCount / 2)
      case "BATCH" => (partitionCount / 2 + 1) to partitionCount
      case _ => Math.abs(transactionType.hashCode) % partitionCount
    }
  }
}

// Configuration optimisée pour les consommateurs
class OptimizedKafkaConsumerConfig(
  bootstrapServers: String,
  groupId: String,
  topic: String
) {

  def createConsumerConfig(): Properties = {
    val props = new Properties()
    
    props.put(ConsumerConfig.BOOTSTRAP_SERVERS_CONFIG, bootstrapServers)
    props.put(ConsumerConfig.GROUP_ID_CONFIG, groupId)
    props.put(ConsumerConfig.KEY_DESERIALIZER_CLASS_CONFIG, "org.apache.kafka.common.serialization.StringDeserializer")
    props.put(ConsumerConfig.VALUE_DESERIALIZER_CLASS_CONFIG, "org.apache.kafka.common.serialization.StringDeserializer")
    
    // Optimisation du fetch
    props.put(ConsumerConfig.FETCH_MIN_BYTES_CONFIG, "1024") // Minimum 1 KB
    props.put(ConsumerConfig.FETCH_MAX_WAIT_MS_CONFIG, "500") // Attendre max 500ms
    props.put(ConsumerConfig.MAX_PARTITION_FETCH_BYTES_CONFIG, "1048576") // 1 MB par partition
    
    // Commit et garanties
    props.put(ConsumerConfig.ENABLE_AUTO_COMMIT_CONFIG, "false") // Commit manuel pour contrôle
    props.put(ConsumerConfig.AUTO_OFFSET_RESET_CONFIG, "earliest")
    
    // Concurrence
    props.put(ConsumerConfig.MAX_POLL_RECORDS_CONFIG, "500") // Traiter jusqu'à 500 messages par poll
    props.put(ConsumerConfig.MAX_POLL_INTERVAL_MS_CONFIG, "300000") // 5 minutes
    
    // Session et heartbeat
    props.put(ConsumerConfig.SESSION_TIMEOUT_MS_CONFIG, "30000")
    props.put(ConsumerConfig.HEARTBEAT_INTERVAL_MS_CONFIG, "10000")
    
    props
  }
}
```

### Optimisation des acks et garanties de livraison

Les acks déterminent le niveau de garantie de livraison :

```scala
package com.bank.kafka.guarantees

import org.apache.kafka.clients.producer.{KafkaProducer, ProducerRecord, RecordMetadata}
import org.apache.kafka.clients.consumer.{KafkaConsumer, ConsumerRecord}
import scala.concurrent.{Future, Promise}
import scala.util.{Success, Failure}

// Producteur avec différentes stratégies d'acks
class KafkaProducerWithGuarantees(
  producer: KafkaProducer[String, String],
  ackStrategy: AckStrategy
) {

  // At-most-once : acks=0 (pas de garantie)
  def sendAtMostOnce(record: ProducerRecord[String, String]): Future[Unit] = {
    val promise = Promise[Unit]()
    producer.send(record, (metadata: RecordMetadata, exception: Exception) => {
      if (exception != null) {
        promise.failure(exception)
      } else {
        promise.success(())
      }
    })
    promise.future
  }

  // At-least-once : acks=1 (garantie de livraison au leader)
  def sendAtLeastOnce(record: ProducerRecord[String, String]): Future[RecordMetadata] = {
    val promise = Promise[RecordMetadata]()
    producer.send(record, (metadata: RecordMetadata, exception: Exception) => {
      if (exception != null) {
        // Retry automatique
        retrySend(record, promise, retries = 3)
      } else {
        promise.success(metadata)
      }
    })
    promise.future
  }

  // Exactly-once : acks=all + idempotence + transactions
  def sendExactlyOnce(
    record: ProducerRecord[String, String],
    transactionalId: String
  ): Future[RecordMetadata] = {
    producer.beginTransaction()
    try {
      val promise = Promise[RecordMetadata]()
      producer.send(record, (metadata: RecordMetadata, exception: Exception) => {
        if (exception != null) {
          producer.abortTransaction()
          promise.failure(exception)
        } else {
          producer.commitTransaction()
          promise.success(metadata)
        }
      })
      promise.future
    } catch {
      case e: Exception =>
        producer.abortTransaction()
        Future.failed(e)
    }
  }

  private def retrySend(
    record: ProducerRecord[String, String],
    promise: Promise[RecordMetadata],
    retries: Int
  ): Unit = {
    if (retries > 0) {
      producer.send(record, (metadata: RecordMetadata, exception: Exception) => {
        if (exception != null) {
          retrySend(record, promise, retries - 1)
        } else {
          promise.success(metadata)
        }
      })
    } else {
      promise.failure(new Exception("Max retries exceeded"))
    }
  }
}

sealed trait AckStrategy
object AckStrategy {
  case object AtMostOnce extends AckStrategy // acks=0
  case object AtLeastOnce extends AckStrategy // acks=1
  case object ExactlyOnce extends AckStrategy // acks=all + transactions
}
```

### Optimisation du batching

Le batching améliore significativement le débit :

```scala
package com.bank.kafka.batching

import org.apache.kafka.clients.producer.{KafkaProducer, ProducerRecord}
import scala.collection.mutable
import scala.concurrent.duration._
import java.util.concurrent.{BlockingQueue, LinkedBlockingQueue, TimeUnit}

// Producteur avec batching optimisé
class BatchedKafkaProducer[K, V](
  producer: KafkaProducer[K, V],
  batchSize: Int = 100,
  batchTimeout: Duration = 100 milliseconds
) {

  private val messageQueue = new LinkedBlockingQueue[ProducerRecord[K, V]]()
  private val batchBuffer = mutable.ListBuffer[ProducerRecord[K, V]]()

  // Ajouter un message au batch
  def send(record: ProducerRecord[K, V]): Unit = {
    messageQueue.offer(record)
    checkAndFlush()
  }

  // Vérifier et envoyer le batch si nécessaire
  private def checkAndFlush(): Unit = {
    val batch = mutable.ListBuffer[ProducerRecord[K, V]]()
    messageQueue.drainTo(batch.asJava, batchSize)
    
    if (batch.nonEmpty) {
      sendBatch(batch.toList)
    }
  }

  // Envoyer un batch de messages
  private def sendBatch(records: List[ProducerRecord[K, V]]): Unit = {
    records.foreach { record =>
      producer.send(record)
    }
    producer.flush() // Forcer l'envoi
  }

  // Flush périodique pour les petits batches
  def startPeriodicFlush(): Unit = {
    val scheduler = new java.util.Timer()
    scheduler.scheduleAtFixedRate(
      new java.util.TimerTask {
        def run(): Unit = {
          val batch = mutable.ListBuffer[ProducerRecord[K, V]]()
          messageQueue.drainTo(batch.asJava)
          if (batch.nonEmpty) {
            sendBatch(batch.toList)
          }
        }
      },
      batchTimeout.toMillis,
      batchTimeout.toMillis
    )
  }
}

// Batching intelligent basé sur la taille et le temps
class IntelligentBatching[K, V](
  producer: KafkaProducer[K, V],
  maxBatchSize: Int = 100,
  maxBatchBytes: Int = 1048576, // 1 MB
  maxWaitTime: Duration = 100 milliseconds
) {

  private val batches = mutable.Map[String, BatchBuffer[K, V]]()

  def send(record: ProducerRecord[K, V]): Unit = {
    val topic = record.topic()
    val batch = batches.getOrElseUpdate(topic, new BatchBuffer[K, V](topic))
    
    batch.add(record)
    
    if (batch.shouldFlush(maxBatchSize, maxBatchBytes, maxWaitTime)) {
      flushBatch(topic)
    }
  }

  private def flushBatch(topic: String): Unit = {
    batches.get(topic).foreach { batch =>
      batch.records.foreach(producer.send)
      producer.flush()
      batches.remove(topic)
    }
  }

  def flushAll(): Unit = {
    batches.keys.foreach(flushBatch)
  }
}

class BatchBuffer[K, V](topic: String) {
  val records = mutable.ListBuffer[ProducerRecord[K, V]]()
  private val createdAt = System.currentTimeMillis()
  private var totalBytes = 0

  def add(record: ProducerRecord[K, V]): Unit = {
    records += record
    totalBytes += estimateSize(record)
  }

  def shouldFlush(
    maxSize: Int,
    maxBytes: Int,
    maxWait: Duration
  ): Boolean = {
    val sizeExceeded = records.size >= maxSize
    val bytesExceeded = totalBytes >= maxBytes
    val timeExceeded = (System.currentTimeMillis() - createdAt) >= maxWait.toMillis
    
    sizeExceeded || bytesExceeded || timeExceeded
  }

  private def estimateSize(record: ProducerRecord[K, V]): Int = {
    // Estimation simplifiée de la taille
    100 // bytes par message
  }
}
```

### Optimisation des consommateurs

Optimiser les consommateurs pour le traitement parallèle :

```scala
package com.bank.kafka.consumer

import org.apache.kafka.clients.consumer.{KafkaConsumer, ConsumerRecord}
import org.apache.kafka.common.TopicPartition
import scala.collection.JavaConverters._
import scala.concurrent.{ExecutionContext, Future}

// Consommateur optimisé avec traitement parallèle
class OptimizedKafkaConsumer[K, V](
  consumer: KafkaConsumer[K, V],
  parallelism: Int = 10
)(implicit ec: ExecutionContext) {

  def consumeAndProcess(
    processor: ConsumerRecord[K, V] => Future[Unit]
  ): Future[Unit] = {
    Future {
      while (true) {
        val records = consumer.poll(java.time.Duration.ofMillis(100))
        
        if (!records.isEmpty) {
          // Traiter en parallèle
          val futures = records.asScala.map { record =>
            Future {
              processor(record).unsafeRunSync()
            }
          }
          
          // Attendre que tous les messages soient traités
          Future.sequence(futures).unsafeRunSync()
          
          // Commit après traitement réussi
          consumer.commitSync()
        }
      }
    }
  }

  // Consommation avec traitement par partition
  def consumeByPartition(
    processor: List[ConsumerRecord[K, V]] => Future[Unit]
  ): Future[Unit] = {
    Future {
      while (true) {
        val records = consumer.poll(java.time.Duration.ofMillis(100))
        
        if (!records.isEmpty) {
          // Grouper par partition
          val byPartition = records.asScala.groupBy(_.partition())
          
          // Traiter chaque partition en parallèle
          val futures = byPartition.map { case (partition, partitionRecords) =>
            Future {
              processor(partitionRecords.toList).unsafeRunSync()
            }
          }
          
          Future.sequence(futures).unsafeRunSync()
          consumer.commitSync()
        }
      }
    }
  }

  // Consommation avec backpressure
  def consumeWithBackpressure(
    processor: ConsumerRecord[K, V] => Future[Unit],
    maxInFlight: Int = 100
  ): Future[Unit] = {
    val semaphore = new java.util.concurrent.Semaphore(maxInFlight)
    
    Future {
      while (true) {
        val records = consumer.poll(java.time.Duration.ofMillis(100))
        
        records.asScala.foreach { record =>
          semaphore.acquire()
          
          Future {
            try {
              processor(record).unsafeRunSync()
            } finally {
              semaphore.release()
            }
          }
        }
        
        consumer.commitSync()
      }
    }
  }
}
```

### Monitoring et tuning

Surveiller et ajuster les performances Kafka :

```scala
package com.bank.kafka.monitoring

import org.apache.kafka.clients.admin.{AdminClient, AdminClientConfig}
import org.apache.kafka.common.MetricName
import scala.collection.JavaConverters._

// Moniteur de performance Kafka
class KafkaPerformanceMonitor(
  adminClient: AdminClient,
  producer: KafkaProducer[_, _],
  consumer: KafkaConsumer[_, _]
) {

  // Obtenir les métriques du producteur
  def getProducerMetrics(): Map[String, Double] = {
    producer.metrics().asScala.map { case (metricName, metric) =>
      metricName.name() -> metric.metricValue().asInstanceOf[Double]
    }.toMap
  }

  // Obtenir les métriques du consommateur
  def getConsumerMetrics(): Map[String, Double] = {
    consumer.metrics().asScala.map { case (metricName, metric) =>
      metricName.name() -> metric.metricValue().asInstanceOf[Double]
    }.toMap
  }

  // Analyser le lag des consommateurs
  def analyzeConsumerLag(groupId: String): Map[TopicPartition, Long] = {
    val consumerGroupDescription = adminClient.describeConsumerGroups(List(groupId).asJava)
      .all()
      .get()
      .get(groupId)
    
    // Calculer le lag pour chaque partition
    Map.empty // Simplifié
  }

  // Recommandations d'optimisation
  def getOptimizationRecommendations(): List[String] = {
    val recommendations = mutable.ListBuffer[String]()
    val metrics = getProducerMetrics()
    
    // Vérifier le taux de compression
    val compressionRatio = metrics.getOrElse("compression-rate", 1.0)
    if (compressionRatio < 0.5) {
      recommendations += "Consider enabling compression (snappy or lz4)"
    }
    
    // Vérifier le batch size
    val avgBatchSize = metrics.getOrElse("batch-size-avg", 0.0)
    if (avgBatchSize < 1000) {
      recommendations += s"Increase batch.size (current avg: $avgBatchSize)"
    }
    
    // Vérifier le throughput
    val recordsPerSecond = metrics.getOrElse("record-send-rate", 0.0)
    if (recordsPerSecond < 10000) {
      recommendations += "Consider increasing partitions or optimizing serialization"
    }
    
    recommendations.toList
  }
}
```

L'optimisation de Kafka est essentielle pour atteindre les performances requises dans un système bancaire, nécessitant un équilibre entre débit, latence et garanties de livraison.

