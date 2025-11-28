# Annexe G — Configuration monitoring et observabilité

## Prometheus, Grafana, OpenTelemetry et outils de supervision

Cette annexe présente les configurations complètes pour mettre en place un système de monitoring et d'observabilité pour les applications bancaires Scala.

> 💡 **Conseil** : Le monitoring efficace nécessite de définir des métriques business pertinentes, pas seulement des métriques techniques. Mesurez ce qui compte pour vos utilisateurs.

### Formules de calcul de métriques essentielles

**Taux d'erreur :**
```
Error Rate = (Nombre requêtes échouées) / (Nombre total requêtes) × 100%
```

**Latence P50, P95, P99 :**
```
P50 = Médiane des temps de réponse
P95 = 95ème percentile (95% des requêtes sont plus rapides)
P99 = 99ème percentile (99% des requêtes sont plus rapides)
```

**Throughput (débit) :**
```
Throughput = Nombre de requêtes / Période de temps
Exemple : 10,000 requêtes / 60 secondes = 166.67 req/s
```

**Disponibilité (SLA) :**
```
Disponibilité = (Temps total - Temps d'indisponibilité) / Temps total × 100%
Exemple : (365 jours - 0.5 jour) / 365 jours = 99.86%
```

**SLO (Service Level Objective) :**
```
SLO = Objectif de performance mesurable
Exemple : 99.9% des requêtes répondent en < 200ms
```

### Tableau de classification des métriques

| Type de Métrique | Exemple | Seuil Warning | Seuil Critical | Fréquence Collecte |
|------------------|---------|---------------|----------------|---------------------|
| **Latence P99** | `http_request_duration_seconds{quantile="0.99"}` | > 500ms | > 1000ms | 15s |
| **Taux d'erreur** | `rate(http_requests_total{status=~"5.."}[5m])` | > 1% | > 5% | 15s |
| **Throughput** | `rate(http_requests_total[5m])` | < 50 req/s | < 10 req/s | 15s |
| **Utilisation CPU** | `process_cpu_usage` | > 70% | > 85% | 15s |
| **Utilisation mémoire** | `jvm_memory_used_bytes / jvm_memory_max_bytes` | > 75% | > 85% | 15s |
| **GC Pause Time** | `jvm_gc_pause_seconds` | > 100ms | > 200ms | 15s |
| **Kafka Consumer Lag** | `kafka_consumer_lag_sum` | > 1000 | > 10000 | 30s |
| **DB Connection Pool** | `db_connections_active / db_connections_max` | > 80% | > 95% | 15s |

> ⚠️ **Attention** : Les seuils doivent être adaptés à votre contexte. Un taux d'erreur de 1% peut être acceptable pour un service de reporting mais critique pour un service de paiement.

### Configuration Prometheus

#### prometheus.yml pour applications bancaires

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  external_labels:
    cluster: 'banking-production'
    environment: 'production'

# Configuration des règles d'alerte
rule_files:
  - "/etc/prometheus/rules/*.yml"

# Configuration Alertmanager
alerting:
  alertmanagers:
    - static_configs:
        - targets:
          - alertmanager:9093

# Scraping des métriques applicatives
scrape_configs:
  # Métriques JVM
  - job_name: 'jvm-metrics'
    kubernetes_sd_configs:
      - role: pod
        namespaces:
          names:
            - banking-prod
    relabel_configs:
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_scrape]
        action: keep
        regex: true
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_port]
        action: replace
        target_label: __address__
        regex: ([^:]+)(?::\d+)?;(\d+)
        replacement: $1:$2
      - source_labels: [__meta_kubernetes_pod_name]
        action: replace
        target_label: pod
      - source_labels: [__meta_kubernetes_namespace]
        action: replace
        target_label: namespace

  # Métriques HTTP avec Micrometer
  - job_name: 'http-metrics'
    kubernetes_sd_configs:
      - role: pod
        namespaces:
          names:
            - banking-prod
    metrics_path: '/metrics'
    relabel_configs:
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_scrape]
        action: keep
        regex: true
      - source_labels: [__meta_kubernetes_pod_label_app]
        action: replace
        target_label: service

  # Métriques Kafka
  - job_name: 'kafka'
    static_configs:
      - targets:
          - kafka-exporter:9308
        labels:
          component: 'kafka'

  # Métriques PostgreSQL
  - job_name: 'postgres'
    static_configs:
      - targets:
          - postgres-exporter:9187
        labels:
          component: 'database'

  # Métriques Redis
  - job_name: 'redis'
    static_configs:
      - targets:
          - redis-exporter:9121
        labels:
          component: 'cache'
```

#### Règles d'alerte Prometheus

```yaml
# alerts/banking-critical.yml
groups:
  - name: banking_critical
    interval: 30s
    rules:
      # Alerte haute latence
      # Formule : P99 = histogram_quantile(0.99, rate(bucket[5m]))
      # Seuil : > 1 seconde (1000ms) pour services critiques
      - alert: HighLatency
        expr: histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m])) > 1
        for: 5m
        labels:
          severity: critical
          component: api
        annotations:
          summary: "High latency detected"
          description: "P99 latency is {{ $value }}s for service {{ $labels.service }}"
          formula: "P99 = histogram_quantile(0.99, rate(bucket[5m]))"

      # Alerte taux d'erreur élevé
      # Formule : Taux d'erreur = (Requêtes 5xx / Total requêtes) × 100%
      # Seuil : > 5% pour services critiques, > 1% pour services standards
      - alert: HighErrorRate
        expr: rate(http_requests_total{status=~"5.."}[5m]) / rate(http_requests_total[5m]) > 0.05
        for: 5m
        labels:
          severity: critical
          component: api
        annotations:
          summary: "High error rate"
          description: "Error rate is {{ $value | humanizePercentage }} for {{ $labels.service }}"
          formula: "Error Rate = rate(5xx[5m]) / rate(total[5m])"
          
> ✓ **Bonnes pratiques** : Utilisez des fenêtres de temps adaptées (5m pour alertes, 1h pour SLO). Trop court = alertes bruyantes, trop long = détection tardive.

      # Alerte mémoire JVM
      - alert: HighJvmMemoryUsage
        expr: (jvm_memory_used_bytes{area="heap"} / jvm_memory_max_bytes{area="heap"}) > 0.85
        for: 10m
        labels:
          severity: warning
          component: jvm
        annotations:
          summary: "High JVM memory usage"
          description: "JVM heap usage is {{ $value | humanizePercentage }} for {{ $labels.pod }}"

      # Alerte GC pause
      - alert: LongGCPause
        expr: rate(jvm_gc_pause_seconds_sum[5m]) > 0.1
        for: 5m
        labels:
          severity: warning
          component: jvm
        annotations:
          summary: "Long GC pauses detected"
          description: "GC pause time is {{ $value }}s for {{ $labels.pod }}"

      # Alerte transactions échouées
      - alert: FailedTransactions
        expr: rate(banking_transactions_total{status="failed"}[5m]) > 10
        for: 5m
        labels:
          severity: critical
          component: transactions
        annotations:
          summary: "High transaction failure rate"
          description: "{{ $value }} failed transactions per second"

      # Alerte solde négatif
      - alert: NegativeBalance
        expr: banking_account_balance < 0
        labels:
          severity: critical
          component: accounts
        annotations:
          summary: "Account with negative balance"
          description: "Account {{ $labels.account_id }} has balance {{ $value }}"

      # Alerte Kafka lag
      - alert: HighKafkaLag
        expr: kafka_consumer_lag_sum > 10000
        for: 10m
        labels:
          severity: warning
          component: kafka
        annotations:
          summary: "High Kafka consumer lag"
          description: "Consumer lag is {{ $value }} messages for {{ $labels.topic }}"

  - name: banking_warning
    interval: 1m
    rules:
      # Alerte débit faible
      - alert: LowThroughput
        expr: rate(http_requests_total[5m]) < 10
        for: 15m
        labels:
          severity: warning
          component: api
        annotations:
          summary: "Low request throughput"
          description: "Only {{ $value }} requests/sec for {{ $labels.service }}"
```

### Intégration Micrometer dans Scala

```scala
package com.bank.monitoring

import io.micrometer.prometheus.{PrometheusConfig, PrometheusMeterRegistry}
import io.micrometer.core.instrument.{Counter, Timer, Gauge}
import cats.effect.{IO, Resource}
import cats.effect.unsafe.implicits.global

class MetricsCollector(registry: PrometheusMeterRegistry) {
  
  // Compteur de transactions
  private val transactionCounter = Counter.builder("banking_transactions_total")
    .description("Total number of banking transactions")
    .tag("status", "unknown")
    .register(registry)
  
  // Timer pour latence des requêtes HTTP
  private val httpRequestTimer = Timer.builder("http_request_duration_seconds")
    .description("HTTP request duration")
    .register(registry)
  
  // Gauge pour solde de compte
  def registerAccountBalance(accountId: String, balance: Double): Unit = {
    Gauge.builder("banking_account_balance")
      .description("Account balance")
      .tag("account_id", accountId)
      .register(registry, balance, (b: Double) => b)
  }
  
  def recordTransaction(status: String): Unit = {
    transactionCounter.increment(
      io.micrometer.core.instrument.Tags.of("status", status)
    )
  }
  
  def recordHttpRequest(duration: Long, status: String, method: String): Unit = {
    httpRequestTimer.record(
      duration,
      java.util.concurrent.TimeUnit.MILLISECONDS,
      io.micrometer.core.instrument.Tags.of(
        "status", status,
        "method", method
      )
    )
  }
}

object MetricsCollector {
  def create: Resource[IO, MetricsCollector] = {
    Resource.make(
      IO.delay {
        val registry = new PrometheusMeterRegistry(PrometheusConfig.DEFAULT)
        new MetricsCollector(registry)
      }
    )(_ => IO.unit)
  }
}
```

### Configuration Grafana

#### Dashboard JSON pour monitoring bancaire

```json
{
  "dashboard": {
    "title": "Banking System Monitoring",
    "panels": [
      {
        "title": "Request Rate",
        "targets": [
          {
            "expr": "rate(http_requests_total[5m])",
            "legendFormat": "{{service}}"
          }
        ],
        "type": "graph"
      },
      {
        "title": "P99 Latency",
        "targets": [
          {
            "expr": "histogram_quantile(0.99, rate(http_request_duration_seconds_bucket[5m]))",
            "legendFormat": "{{service}}"
          }
        ],
        "type": "graph",
        "yaxes": [
          {
            "format": "s"
          }
        ]
      },
      {
        "title": "Error Rate",
        "targets": [
          {
            "expr": "rate(http_requests_total{status=~\"5..\"}[5m]) / rate(http_requests_total[5m])",
            "legendFormat": "{{service}}"
          }
        ],
        "type": "graph",
        "yaxes": [
          {
            "format": "percentunit"
          }
        ]
      },
      {
        "title": "JVM Heap Usage",
        "targets": [
          {
            "expr": "jvm_memory_used_bytes{area=\"heap\"} / jvm_memory_max_bytes{area=\"heap\"}",
            "legendFormat": "{{pod}}"
          }
        ],
        "type": "graph",
        "yaxes": [
          {
            "format": "percentunit"
          }
        ]
      },
      {
        "title": "Transaction Rate",
        "targets": [
          {
            "expr": "rate(banking_transactions_total[5m])",
            "legendFormat": "{{status}}"
          }
        ],
        "type": "graph"
      },
      {
        "title": "Kafka Consumer Lag",
        "targets": [
          {
            "expr": "kafka_consumer_lag_sum",
            "legendFormat": "{{topic}}"
          }
        ],
        "type": "graph"
      }
    ],
    "refresh": "30s",
    "time": {
      "from": "now-6h",
      "to": "now"
    }
  }
}
```

### OpenTelemetry avec Scala

```scala
package com.bank.tracing

import io.opentelemetry.api.OpenTelemetry
import io.opentelemetry.api.trace.{Span, Tracer}
import io.opentelemetry.api.trace.propagation.W3CTraceContextPropagator
import io.opentelemetry.context.propagation.ContextPropagators
import io.opentelemetry.exporter.jaeger.JaegerGrpcSpanExporter
import io.opentelemetry.sdk.OpenTelemetrySdk
import io.opentelemetry.sdk.trace.SdkTracerProvider
import io.opentelemetry.sdk.trace.export.BatchSpanProcessor
import cats.effect.IO

class TracingService(tracer: Tracer) {
  
  def trace[R](operationName: String)(block: Span => IO[R]): IO[R] = {
    val span = tracer.spanBuilder(operationName).startSpan()
    val scope = span.makeCurrent()
    
    try {
      block(span).guarantee(IO.delay(span.end()))
    } finally {
      scope.close()
    }
  }
  
  def addSpanAttribute(key: String, value: String)(implicit span: Span): Unit = {
    span.setAttribute(key, value)
  }
  
  def addSpanEvent(name: String)(implicit span: Span): Unit = {
    span.addEvent(name)
  }
}

object TracingService {
  def create(jaegerEndpoint: String): IO[TracingService] = IO.delay {
    val spanExporter = JaegerGrpcSpanExporter.builder()
      .setEndpoint(jaegerEndpoint)
      .build()
    
    val tracerProvider = SdkTracerProvider.builder()
      .addSpanProcessor(BatchSpanProcessor.builder(spanExporter).build())
      .build()
    
    val openTelemetry = OpenTelemetrySdk.builder()
      .setTracerProvider(tracerProvider)
      .setPropagators(ContextPropagators.create(W3CTraceContextPropagator.getInstance()))
      .build()
    
    val tracer = openTelemetry.getTracer("banking-service", "1.0.0")
    new TracingService(tracer)
  }
}
```

### Logging structuré avec Log4cats

```scala
package com.bank.logging

import org.typelevel.log4cats.Logger
import org.typelevel.log4cats.slf4j.Slf4jLogger
import cats.effect.IO
import io.circe.Json
import io.circe.syntax._

class StructuredLogger[F[_]: Logger] {
  
  def logTransaction(
    transactionId: String,
    accountId: String,
    amount: BigDecimal,
    status: String
  ): F[Unit] = {
    val logData = Json.obj(
      "transaction_id" -> transactionId.asJson,
      "account_id" -> accountId.asJson,
      "amount" -> amount.asJson,
      "status" -> status.asJson,
      "event_type" -> "transaction".asJson
    )
    Logger[F].info(s"Transaction processed: ${logData.noSpaces}")
  }
  
  def logError(
    error: Throwable,
    context: Map[String, String]
  ): F[Unit] = {
    val logData = Json.obj(
      "error" -> error.getMessage.asJson,
      "error_type" -> error.getClass.getSimpleName.asJson,
      "context" -> context.asJson,
      "event_type" -> "error".asJson
    )
    Logger[F].error(error)(s"Error occurred: ${logData.noSpaces}")
  }
  
  def logAccountOperation(
    operation: String,
    accountId: String,
    details: Map[String, String]
  ): F[Unit] = {
    val logData = Json.obj(
      "operation" -> operation.asJson,
      "account_id" -> accountId.asJson,
      "details" -> details.asJson,
      "event_type" -> "account_operation".asJson
    )
    Logger[F].info(s"Account operation: ${logData.noSpaces}")
  }
}

object StructuredLogger {
  implicit val logger: Logger[IO] = Slf4jLogger.getLogger[IO]
  
  def apply[F[_]: Logger]: StructuredLogger[F] = new StructuredLogger[F]
}
```

### Health Checks avec http4s

```scala
package com.bank.health

import org.http4s.HttpRoutes
import org.http4s.dsl.Http4sDsl
import cats.effect.IO
import cats.implicits._
import io.circe.Json
import io.circe.syntax._

sealed trait HealthStatus
object HealthStatus {
  case object Healthy extends HealthStatus
  case object Unhealthy extends HealthStatus
  case object Degraded extends HealthStatus
}

case class HealthCheckResult(
  status: HealthStatus,
  checks: Map[String, Boolean],
  timestamp: Long
)

class HealthCheckService(
  dbHealth: IO[Boolean],
  kafkaHealth: IO[Boolean],
  redisHealth: IO[Boolean]
) {
  
  val dsl = Http4sDsl[IO]
  import dsl._
  
  def healthRoutes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case GET -> Root / "health" / "live" =>
      Ok(Json.obj("status" -> "alive".asJson))
    
    case GET -> Root / "health" / "ready" =>
      for {
        db <- dbHealth
        kafka <- kafkaHealth
        redis <- redisHealth
        
        allHealthy = db && kafka && redis
        status = if (allHealthy) "ready" else "not_ready"
        
        result = Json.obj(
          "status" -> status.asJson,
          "checks" -> Json.obj(
            "database" -> db.asJson,
            "kafka" -> kafka.asJson,
            "redis" -> redis.asJson
          )
        )
        
        response <- if (allHealthy) Ok(result) else ServiceUnavailable(result)
      } yield response
  }
}
```

### Configuration Alertmanager

```yaml
# alertmanager.yml
global:
  resolve_timeout: 5m
  slack_api_url: '${SLACK_WEBHOOK_URL}'

route:
  group_by: ['alertname', 'cluster', 'service']
  group_wait: 10s
  group_interval: 10s
  repeat_interval: 12h
  receiver: 'default'
  routes:
    - match:
        severity: critical
      receiver: 'critical-alerts'
      continue: true
    - match:
        severity: warning
      receiver: 'warning-alerts'

receivers:
  - name: 'default'
    slack_configs:
      - channel: '#banking-alerts'
        title: 'Banking System Alert'
        text: '{{ range .Alerts }}{{ .Annotations.description }}{{ end }}'
  
  - name: 'critical-alerts'
    slack_configs:
      - channel: '#banking-critical'
        title: '🚨 CRITICAL: {{ .GroupLabels.alertname }}'
        text: |
          {{ range .Alerts }}
          *Alert:* {{ .Labels.alertname }}
          *Service:* {{ .Labels.service }}
          *Description:* {{ .Annotations.description }}
          *Started:* {{ .StartsAt }}
          {{ end }}
    pagerduty_configs:
      - service_key: '${PAGERDUTY_SERVICE_KEY}'
        description: 'Critical alert in banking system'
  
  - name: 'warning-alerts'
    slack_configs:
      - channel: '#banking-warnings'
        title: '⚠️ WARNING: {{ .GroupLabels.alertname }}'
        text: '{{ range .Alerts }}{{ .Annotations.description }}{{ end }}'
```

Cette configuration complète permet de surveiller efficacement les applications bancaires Scala en production, avec alertes, métriques et traçage distribué.

