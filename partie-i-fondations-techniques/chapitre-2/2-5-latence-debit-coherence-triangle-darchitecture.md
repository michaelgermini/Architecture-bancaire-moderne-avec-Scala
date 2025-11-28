# 2.5. Latence, débit et cohérence — le triangle d'architecture

## Le triangle impossible : optimiser trois dimensions simultanément

Imaginez un instant un équilibriste sur un fil, jonglant avec trois balles représentant latence, débit et cohérence. Chaque balle a son propre rythme, sa propre trajectoire, et l'équilibriste doit les maintenir en l'air simultanément sans en laisser tomber une.

Dans l'architecture des systèmes bancaires, ce triangle représente le défi fondamental : comment maintenir une faible latence, un haut débit et une forte cohérence simultanément ? Toute optimisation d'une dimension se fait généralement au détriment des autres.

Scala et son écosystème permettent de naviguer dans ce triangle avec élégance, choisissant le bon compromis pour chaque contexte métier.

### Le triangle d'architecture : comprendre les contraintes

#### Latence : le temps de réponse

```scala
// Mesure de la latence dans les systèmes bancaires
case class LatencyMeasurement(
  operationId: OperationId,
  startTime: Instant,
  endTime: Instant,
  operationType: OperationType,
  percentiles: LatencyPercentiles
)

case class LatencyPercentiles(
  p50: Duration,  // Médiane : 50% des opérations
  p95: Duration,  // 95e percentile : seuil critique
  p99: Duration,  // 99e percentile : cas extrêmes
  max: Duration   // Latence maximale observée
)

// Service de monitoring de latence
class LatencyMonitor extends Actor {

  private var measurements = ListBuffer[LatencyMeasurement]()

  def receive: Receive = {
    case RecordLatency(operationId, startTime, operationType) =>
      val measurement = LatencyMeasurement(
        operationId,
        startTime,
        Instant.now(),
        operationType,
        LatencyPercentiles.empty
      )
      measurements += measurement
      updatePercentiles()

    case GetLatencyStats(operationType) =>
      val relevantMeasurements = measurements.filter(_.operationType == operationType)
      val stats = calculateLatencyStats(relevantMeasurements)
      sender() ! LatencyStatsResponse(stats)
  }

  private def updatePercentiles(): Unit = {
    // Calcul des percentiles en temps réel
    val latencies = measurements.map(_.latency).sorted
    val p50 = latencies(latencies.size / 2)
    val p95 = latencies((latencies.size * 0.95).toInt)
    val p99 = latencies((latencies.size * 0.99).toInt)
    // Mise à jour des métriques
  }
}
```

#### Débit : le volume de traitement

```scala
// Mesure du débit système
case class ThroughputMetrics(
  timeWindow: Duration,
  totalOperations: Long,
  successfulOperations: Long,
  failedOperations: Long,
  operationsPerSecond: Double,
  peakThroughput: Double
)

// Pipeline de traitement haute performance
val highThroughputPipeline: Flow[BankingOperation, OperationResult, NotUsed] = {

  Flow[BankingOperation]
    // Étape 1 : Validation parallèle (4 workers)
    .mapAsync(4)(validateOperation)

    // Étape 2 : Enrichissement des données (2 workers)
    .mapAsync(2)(enrichOperationData)

    // Étape 3 : Traitement métier (8 workers)
    .mapAsync(8)(processBusinessLogic)

    // Étape 4 : Persistance (4 workers)
    .mapAsync(4)(persistOperation)

    // Étape 5 : Notification (2 workers)
    .mapAsync(2)(sendNotifications)

    // Monitoring du débit
    .alsoTo(Sink.foreach(_ => recordThroughput()))
}

// Optimisation du débit avec bufferisation
val bufferedPipeline = highThroughputPipeline
  .buffer(1000, OverflowStrategy.backpressure)  // Buffer de 1000 éléments
  .throttle(1000, 1.second, 100, ThrottleMode.shaping)  // Limite à 1000 ops/sec
```

#### Cohérence : l'intégrité des données

```scala
// Niveaux de cohérence dans les systèmes distribués
sealed trait ConsistencyLevel
case object StrongConsistency extends ConsistencyLevel     // ACID complet
case object EventualConsistency extends ConsistencyLevel  // BASE properties
case object CausalConsistency extends ConsistencyLevel    // Ordre causal préservé
case object ReadYourWrites extends ConsistencyLevel       // Lectures monotones

// Gestion de la cohérence par opération
case class ConsistencyRequirement(
  operationType: OperationType,
  requiredLevel: ConsistencyLevel,
  timeout: Duration,
  retryPolicy: RetryPolicy
)

object ConsistencyManager {

  def executeWithConsistency[F[_]: Async](
    operation: BankingOperation,
    requirement: ConsistencyRequirement
  )(implicit cluster: Cluster[F]): F[OperationResult] = {

    requirement.requiredLevel match {
      case StrongConsistency =>
        // Utilisation d'une transaction ACID
        executeInTransaction(operation, requirement.timeout)

      case EventualConsistency =>
        // Publication d'événement et cohérence à terme
        publishEvent(operation).map(_ => EventualResult(operation.id))

      case CausalConsistency =>
        // Préservation de l'ordre causal
        executeWithCausalOrdering(operation, requirement.timeout)

      case ReadYourWrites =>
        // Garantie de monotonie des lectures
        executeWithReadMonotonicity(operation, requirement.timeout)
    }
  }
}
```

### Stratégies d'optimisation du triangle

#### 1. Segmentation par criticité métier

```scala
// Différentes stratégies selon le type d'opération
object OperationSegmentation {

  def routeByCriticality(operation: BankingOperation): ProcessingStrategy = operation match {

    // Opérations critiques : forte cohérence, latence acceptable
    case critical: CriticalOperation =>
      ProcessingStrategy(
        consistencyLevel = StrongConsistency,
        maxLatency = 500.milliseconds,
        throughputTarget = 100.opsPerSecond,
        retryPolicy = ExponentialBackoff(maxRetries = 3)
      )

    // Opérations normales : cohérence éventuelle, faible latence
    case normal: NormalOperation =>
      ProcessingStrategy(
        consistencyLevel = EventualConsistency,
        maxLatency = 100.milliseconds,
        throughputTarget = 1000.opsPerSecond,
        retryPolicy = NoRetry
      )

    // Opérations analytiques : cohérence faible, haut débit
    case analytic: AnalyticOperation =>
      ProcessingStrategy(
        consistencyLevel = CausalConsistency,
        maxLatency = 1.second,
        throughputTarget = 10000.opsPerSecond,
        retryPolicy = ExponentialBackoff(maxRetries = 1)
      )
  }
}
```

#### 2. Cache hiérarchique intelligent

```scala
// Architecture de cache multi-niveaux
class HierarchicalCache extends Actor {

  // L1 : Cache en mémoire très rapide
  private val l1Cache = Caffeine.newBuilder()
    .maximumSize(10000)
    .expireAfterWrite(30, TimeUnit.SECONDS)
    .build[CacheKey, CacheValue]()

  // L2 : Cache distribué (Redis/ Hazelcast)
  private val l2Cache = DistributedCache.redis("redis://localhost:6379")

  // L3 : Cache sur disque pour les données froides
  private val l3Cache = FileBasedCache("/var/cache/banking")

  def receive: Receive = {
    case GetCachedValue(key) =>
      // Stratégie de lecture : L1 -> L2 -> L3 -> Source
      getFromL1(key).orElse(getFromL2(key)).orElse(getFromL3(key))
        .orElse(fetchFromSource(key))
        .foreach(value => sender() ! CachedValue(key, value))

    case InvalidateCache(key) =>
      // Invalidation en cascade
      l1Cache.invalidate(key)
      l2Cache.invalidate(key)
      l3Cache.invalidate(key)
  }

  private def getFromL1(key: CacheKey): Option[CacheValue] = Option(l1Cache.getIfPresent(key))
  private def getFromL2(key: CacheKey): Option[CacheValue] = l2Cache.get(key)
  private def getFromL3(key: CacheKey): Option[CacheValue] = l3Cache.get(key)

  private def fetchFromSource(key: CacheKey): Option[CacheValue] = {
    // Récupération depuis la source de données
    // Mise en cache automatique aux trois niveaux
    val value = database.get(key)
    value.foreach { v =>
      l1Cache.put(key, v)
      l2Cache.put(key, v)
      l3Cache.put(key, v)
    }
    value
  }
}
```

#### 3. Partitionnement intelligent

```scala
// Partitionnement basé sur l'entité métier
object EntityPartitioning {

  // Partitionnement par compte client
  def partitionByAccount(accountId: AccountId): PartitionId = {
    // Hashage consistant pour distribution équilibrée
    val hash = accountId.value.hashCode
    PartitionId(Math.abs(hash) % totalPartitions)
  }

  // Partitionnement par instrument financier
  def partitionByInstrument(instrument: Instrument): PartitionId = {
    instrument.market match {
      case EquityMarket => PartitionId(0)   // Actions
      case BondMarket => PartitionId(1)     // Obligations
      case DerivativeMarket => PartitionId(2) // Dérivés
      case ForexMarket => PartitionId(3)   // Devises
    }
  }

  // Partitionnement temporel pour les données historiques
  def partitionByTime(timestamp: Instant): PartitionId = {
    val year = timestamp.getYear
    val month = timestamp.getMonthValue
    PartitionId((year * 12 + month) % totalPartitions)
  }
}

// Routage intelligent des opérations
class OperationRouter extends Actor {

  private val partitionActors = createPartitionActors()

  def receive: Receive = {
    case operation: AccountOperation =>
      val partitionId = EntityPartitioning.partitionByAccount(operation.accountId)
      partitionActors(partitionId).forward(operation)

    case operation: TradingOperation =>
      val partitionId = EntityPartitioning.partitionByInstrument(operation.instrument)
      partitionActors(partitionId).forward(operation)

    case operation: HistoricalOperation =>
      val partitionId = EntityPartitioning.partitionByTime(operation.timestamp)
      partitionActors(partitionId).forward(operation)
  }
}
```

#### 4. Optimisation par batch et streaming

```scala
// Traitement par batch pour les opérations bulk
object BatchProcessing {

  def processAccountUpdates[F[_]: Async](
    updates: List[AccountUpdate]
  )(implicit batchDb: BatchDatabase[F]): F[BatchResult] = {

    // Regroupement par type d'opération
    val groupedUpdates = updates.groupBy(_.operationType)

    // Traitement en parallèle des groupes
    groupedUpdates.toList.parTraverse { case (opType, groupUpdates) =>
      processBatchGroup(opType, groupUpdates)
    }.map(BatchResult)
  }

  private def processBatchGroup[F[_]: Async](
    operationType: OperationType,
    updates: List[AccountUpdate]
  ): F[GroupResult] = {

    // Utilisation d'INSERT BULK ou UPDATE BATCH
    batchDb.executeBatch(updates).map { affectedRows =>
      GroupResult(operationType, updates.size, affectedRows)
    }
  }
}

// Streaming pour les données temps réel
object StreamProcessing {

  val realTimeDataPipeline: Flow[MarketData, EnrichedData, NotUsed] = {

    Flow[MarketData]
      // Fenêtrage temporel
      .groupedWithin(1000, 1.second)

      // Enrichissement parallèle
      .mapAsync(4)(enrichBatch)

      // Agrégation continue
      .statefulMapConcat(() => {
        var windowState = MarketWindow.empty
        batch => {
          windowState = windowState.update(batch)
          List(windowState.calculateMetrics())
        }
      })

      // Diffusion des résultats
      .alsoTo(Sink.foreach(metrics => publishMetrics(metrics)))
  }
}
```

### Monitoring et adaptation dynamique

#### Métriques temps réel du triangle

```scala
// Tableau de bord des métriques du triangle
case class TriangleMetrics(
  timestamp: Instant,
  latencyMetrics: LatencyMetrics,
  throughputMetrics: ThroughputMetrics,
  consistencyMetrics: ConsistencyMetrics,
  systemHealth: SystemHealth
)

class TriangleMonitor extends Actor {

  private var currentMetrics = TriangleMetrics.empty

  def receive: Receive = {
    case UpdateLatency(latency) =>
      currentMetrics = currentMetrics.copy(
        latencyMetrics = currentMetrics.latencyMetrics.record(latency)
      )

    case UpdateThroughput(throughput) =>
      currentMetrics = currentMetrics.copy(
        throughputMetrics = currentMetrics.throughputMetrics.record(throughput)
      )

    case UpdateConsistency(consistency) =>
      currentMetrics = currentMetrics.copy(
        consistencyMetrics = currentMetrics.consistencyMetrics.record(consistency)
      )

    case GetTriangleStatus =>
      // Évaluation globale du système
      val status = evaluateTriangleStatus(currentMetrics)
      sender() ! TriangleStatusResponse(status, currentMetrics)
  }

  private def evaluateTriangleStatus(metrics: TriangleMetrics): TriangleStatus = {
    val latencyOk = metrics.latencyMetrics.p95 < 500.milliseconds
    val throughputOk = metrics.throughputMetrics.operationsPerSecond > 1000
    val consistencyOk = metrics.consistencyMetrics.inconsistencyWindow < 30.seconds

    (latencyOk, throughputOk, consistencyOk) match {
      case (true, true, true) => TriangleStatus.Optimal
      case (true, true, false) => TriangleStatus.ConsistencyIssue
      case (true, false, true) => TriangleStatus.ThroughputIssue
      case (false, true, true) => TriangleStatus.LatencyIssue
      case _ => TriangleStatus.Degraded
    }
  }
}
```

#### Adaptation automatique

```scala
// Adaptation automatique des paramètres système
class AdaptiveOptimizer extends Actor {

  def receive: Receive = {
    case TriangleStatus.Degraded(latency, throughput, consistency) =>
      // Analyse de la cause racine
      val rootCause = identifyBottleneck(latency, throughput, consistency)

      // Application de contre-mesures
      applyOptimization(rootCause)

    case OptimizeForLatency =>
      // Priorité à la latence : réduire la cohérence
      switchToEventualConsistency()
      enableAggressiveCaching()
      scaleOutProcessingNodes()

    case OptimizeForThroughput =>
      // Priorité au débit : traitement par batch
      enableBatchProcessing()
      increaseBufferSizes()
      addProcessingWorkers()

    case OptimizeForConsistency =>
      // Priorité à la cohérence : transactions ACID
      enableStrongConsistency()
      reducePartitioning()
      addSynchronizationPoints()
  }

  private def identifyBottleneck(latency: Boolean, throughput: Boolean, consistency: Boolean)
      : BottleneckType = {
    // Logique d'identification basée sur les métriques
    if (!latency) BottleneckType.LatencyBound
    else if (!throughput) BottleneckType.ThroughputBound
    else if (!consistency) BottleneckType.ConsistencyBound
    else BottleneckType.Balanced
  }
}
```

### Cas d'usage bancaires concrets

#### Trading haute fréquence

```scala
// Optimisation pour le trading HFT
object HFTOptimization {

  val hftPipeline: Flow[Order, Execution, NotUsed] = {

    Flow[Order]
      // Validation ultra-rapide (priorité latence)
      .map(validateOrderFast)

      // Matching algorithm optimisé (priorité débit)
      .mapAsync(1)(matchOrder)  // Séquentiel pour cohérence

      // Exécution atomique (priorité cohérence)
      .mapAsync(1)(executeTrade)

      // Cible : < 10μs latence, > 100k orders/sec
  }
}
```

#### Reporting réglementaire

```scala
// Optimisation pour le reporting
object ReportingOptimization {

  val reportingPipeline: Flow[Transaction, Report, NotUsed] = {

    Flow[Transaction]
      // Collecte par batch (priorité débit)
      .groupedWithin(10000, 1.minute)

      // Validation complète (priorité cohérence)
      .mapAsync(4)(validateBatch)

      // Agrégation (priorité débit)
      .map(aggregateBatch)

      // Persistance (priorité cohérence)
      .mapAsync(2)(persistReport)
  }
}
```

### Conclusion : Maîtriser le triangle

Le triangle latence-débit-cohérence n'est pas une contrainte insoluble ; c'est un espace de conception où chaque système bancaire trouve son équilibre optimal.

Scala permet de naviguer dans ce triangle avec sophistication :
- **Akka** pour l'évolutivité et la faible latence
- **Akka Streams** pour le traitement haute performance
- **Event Sourcing** pour la cohérence temporelle
- **CQRS** pour l'optimisation des lectures/écritures

Le secret réside dans la segmentation : ne pas appliquer la même stratégie à tous les cas d'usage. Les opérations critiques nécessitent une forte cohérence, les analyses haute fréquence privilégient la latence, les rapports réglementaires optimisent le débit.

Dans les chapitres suivants, nous verrons comment ces principes s'appliquent aux moteurs critiques : les systèmes d'ordres, les calculateurs de risque et les mécanismes de règlement, où le triangle d'architecture atteint sa complexité maximale.
