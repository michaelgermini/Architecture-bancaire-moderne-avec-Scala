# Annexe B — Modèles de schémas Kafka

## Schémas Avro pour les événements bancaires

### Événements de compte

```avro
{
  "type": "record",
  "name": "AccountEvent",
  "namespace": "com.bank.events",
  "fields": [
    {
      "name": "eventId",
      "type": "string",
      "doc": "Identifiant unique de l'événement"
    },
    {
      "name": "eventType",
      "type": {
        "type": "enum",
        "name": "AccountEventType",
        "symbols": ["ACCOUNT_OPENED", "ACCOUNT_CLOSED", "FUNDS_DEPOSITED", "FUNDS_WITHDRAWN"]
      }
    },
    {
      "name": "accountId",
      "type": "string",
      "doc": "Identifiant du compte"
    },
    {
      "name": "amount",
      "type": ["null", "decimal"],
      "doc": "Montant de l'opération (null pour ouverture/fermeture)"
    },
    {
      "name": "currency",
      "type": ["null", "string"],
      "doc": "Devise (null si non applicable)"
    },
    {
      "name": "timestamp",
      "type": "long",
      "logicalType": "timestamp-millis",
      "doc": "Horodatage de l'événement"
    },
    {
      "name": "correlationId",
      "type": ["null", "string"],
      "doc": "ID de corrélation pour le tracing distribué"
    }
  ]
}
```

### Événements de transaction

```avro
{
  "type": "record",
  "name": "TransactionEvent",
  "namespace": "com.bank.events",
  "fields": [
    {
      "name": "transactionId",
      "type": "string"
    },
    {
      "name": "transactionType",
      "type": {
        "type": "enum",
        "name": "TransactionType",
        "symbols": ["TRANSFER", "PAYMENT", "DEPOSIT", "WITHDRAWAL"]
      }
    },
    {
      "name": "fromAccount",
      "type": ["null", "string"],
      "doc": "Compte source (null pour dépôt)"
    },
    {
      "name": "toAccount",
      "type": ["null", "string"],
      "doc": "Compte destination (null pour retrait)"
    },
    {
      "name": "amount",
      "type": "decimal",
      "precision": 20,
      "scale": 2
    },
    {
      "name": "currency",
      "type": "string"
    },
    {
      "name": "status",
      "type": {
        "type": "enum",
        "name": "TransactionStatus",
        "symbols": ["INITIATED", "PROCESSING", "COMPLETED", "FAILED", "CANCELLED"]
      }
    },
    {
      "name": "timestamp",
      "type": "long",
      "logicalType": "timestamp-millis"
    },
    {
      "name": "metadata",
      "type": {
        "type": "map",
        "values": "string"
      },
      "doc": "Métadonnées supplémentaires"
    }
  ]
}
```

### Événements de marché

```avro
{
  "type": "record",
  "name": "MarketDataEvent",
  "namespace": "com.bank.market",
  "fields": [
    {
      "name": "instrument",
      "type": "string",
      "doc": "Symbole de l'instrument financier"
    },
    {
      "name": "eventType",
      "type": {
        "type": "enum",
        "name": "MarketEventType",
        "symbols": ["TRADE", "QUOTE", "BOOK_UPDATE"]
      }
    },
    {
      "name": "price",
      "type": "decimal",
      "precision": 15,
      "scale": 4
    },
    {
      "name": "quantity",
      "type": ["null", "decimal"],
      "precision": 20,
      "scale": 2
    },
    {
      "name": "bid",
      "type": ["null", "decimal"],
      "precision": 15,
      "scale": 4
    },
    {
      "name": "ask",
      "type": ["null", "decimal"],
      "precision": 15,
      "scale": 4
    },
    {
      "name": "timestamp",
      "type": "long",
      "logicalType": "timestamp-micros",
      "doc": "Horodatage en microsecondes pour la haute fréquence"
    },
    {
      "name": "exchange",
      "type": "string",
      "doc": "Code de la bourse/plateforme"
    }
  ]
}
```

### Événements de risque

```avro
{
  "type": "record",
  "name": "RiskEvent",
  "namespace": "com.bank.risk",
  "fields": [
    {
      "name": "portfolioId",
      "type": "string"
    },
    {
      "name": "riskType",
      "type": {
        "type": "enum",
        "name": "RiskType",
        "symbols": ["MARKET_RISK", "CREDIT_RISK", "LIQUIDITY_RISK", "OPERATIONAL_RISK"]
      }
    },
    {
      "name": "severity",
      "type": {
        "type": "enum",
        "name": "RiskSeverity",
        "symbols": ["LOW", "MEDIUM", "HIGH", "CRITICAL"]
      }
    },
    {
      "name": "value",
      "type": "decimal",
      "precision": 20,
      "scale": 4,
      "doc": "Valeur du risque (VaR, etc.)"
    },
    {
      "name": "threshold",
      "type": "decimal",
      "precision": 20,
      "scale": 4,
      "doc": "Seuil de déclenchement"
    },
    {
      "name": "breached",
      "type": "boolean",
      "doc": "Indique si le seuil est dépassé"
    },
    {
      "name": "timestamp",
      "type": "long",
      "logicalType": "timestamp-millis"
    },
    {
      "name": "details",
      "type": {
        "type": "map",
        "values": "string"
      },
      "doc": "Détails supplémentaires du calcul de risque"
    }
  ]
}
```

## Configuration Kafka Connect

### Source Connector PostgreSQL

```json
{
  "name": "postgres-account-events-source",
  "config": {
    "connector.class": "io.debezium.connector.postgresql.PostgresConnector",
    "database.hostname": "postgres-host",
    "database.port": "5432",
    "database.user": "debezium",
    "database.password": "dbz_password",
    "database.dbname": "banking",
    "database.server.name": "banking-db",
    "table.whitelist": "public.account_events",
    "plugin.name": "pgoutput",
    "key.converter": "org.apache.kafka.connect.json.JsonConverter",
    "key.converter.schemas.enable": false,
    "value.converter": "org.apache.kafka.connect.json.JsonConverter",
    "value.converter.schemas.enable": false,
    "transforms": "unwrap",
    "transforms.unwrap.type": "io.debezium.transforms.ExtractNewRecordState",
    "transforms.unwrap.drop.tombstones": false,
    "topic.prefix": "banking"
  }
}
```

### Sink Connector Elasticsearch

```json
{
  "name": "elasticsearch-account-events-sink",
  "config": {
    "connector.class": "io.confluent.connect.elasticsearch.ElasticsearchSinkConnector",
    "topics": "banking.public.account_events",
    "connection.url": "http://elasticsearch:9200",
    "type.name": "_doc",
    "key.ignore": true,
    "schema.ignore": true,
    "behavior.on.malformed.documents": "warn",
    "drop.invalid.message": true,
    "compact.map.entries": true,
    "transforms": "extractKey",
    "transforms.extractKey.type": "org.apache.kafka.connect.transforms.ExtractField$Key",
    "transforms.extractKey.field": "id"
  }
}
```

## Topics et partitions

### Configuration recommandée

```bash
# Création des topics avec configuration optimisée
kafka-topics --create --topic banking.account.events \
  --bootstrap-server localhost:9092 \
  --partitions 12 \
  --replication-factor 3 \
  --config cleanup.policy=compact \
  --config retention.ms=604800000 \
  --config segment.ms=86400000

kafka-topics --create --topic banking.transaction.events \
  --bootstrap-server localhost:9092 \
  --partitions 24 \
  --replication-factor 3 \
  --config cleanup.policy=delete \
  --config retention.ms=2592000000 \
  --config segment.ms=86400000

kafka-topics --create --topic banking.market.data \
  --bootstrap-server localhost:9092 \
  --partitions 48 \
  --replication-factor 3 \
  --config cleanup.policy=delete \
  --config retention.ms=3600000 \
  --config segment.ms=300000
```

## Sérialisation avec Scala

### Codec Avro personnalisé

```scala
import com.sksamuel.avro4s._
import org.apache.avro.Schema

object AvroCodecs {

  // Codec pour AccountEvent
  implicit val accountEventCodec: AvroSchema[AccountEvent] = AvroSchema[AccountEvent]

  // Codec pour TransactionEvent
  implicit val transactionEventCodec: AvroSchema[TransactionEvent] = AvroSchema[TransactionEvent]

  // Sérialiseur générique
  class AvroSerializer[T >: Null](implicit schema: AvroSchema[T]) {
    private val avroSchema = AvroSchema[T].schema

    def serialize(event: T): Array[Byte] = {
      val output = new ByteArrayOutputStream()
      val avro = AvroOutputStream.data[T].to(output).build(avroSchema)
      avro.write(event)
      avro.close()
      output.toByteArray
    }
  }

  // Désérialiseur générique
  class AvroDeserializer[T >: Null](implicit schema: AvroSchema[T]) {
    private val avroSchema = AvroSchema[T].schema

    def deserialize(bytes: Array[Byte]): T = {
      val input = new ByteArrayInputStream(bytes)
      val avro = AvroInputStream.data[T].from(input).build(avroSchema)
      val result = avro.iterator.next()
      avro.close()
      result
    }
  }

  // Instances pour les événements courants
  val accountEventSerializer = new AvroSerializer[AccountEvent]
  val accountEventDeserializer = new AvroDeserializer[AccountEvent]

  val transactionEventSerializer = new AvroSerializer[TransactionEvent]
  val transactionEventDeserializer = new AvroDeserializer[TransactionEvent]
}
```

### Intégration avec Kafka Streams

```scala
import org.apache.kafka.streams.scala._
import org.apache.kafka.streams.scala.kstream._

object BankingStreams {

  def createTopology(builder: StreamsBuilder): Unit = {

    // Source des événements de compte
    val accountEvents: KStream[String, AccountEvent] = builder
      .stream[String, Array[Byte]]("banking.account.events")
      .mapValues(AvroCodecs.accountEventDeserializer.deserialize)

    // Source des événements de transaction
    val transactionEvents: KStream[String, TransactionEvent] = builder
      .stream[String, Array[Byte]]("banking.transaction.events")
      .mapValues(AvroCodecs.transactionEventDeserializer.deserialize)

    // Jointure temps réel compte-transaction
    val enrichedTransactions = transactionEvents
      .leftJoin(accountEvents)(
        (transaction, account) => EnrichedTransaction(transaction, account),
        JoinWindows.of(Duration.ofMinutes(5))
      )

    // Agrégation par compte
    val accountSummary = enrichedTransactions
      .groupBy((key, enriched) => enriched.accountId)
      .aggregate(AccountSummary.empty)(
        (accountId, enriched, summary) => summary.update(enriched)
      )

    // Publication des résumés
    accountSummary.toStream.to("banking.account.summary")
  }
}
```
