# 12.2. Garbage collectors (G1, ZGC)

## Analogie Pédagogique : Le Garbage Collector comme Éboueur Municipal

Imaginez une grande métropole financière comme New York ou Londres. Des millions de personnes génèrent des tonnes de déchets chaque jour. L'éboueur municipal doit :
- **Collecter efficacement** sans bloquer la circulation
- **Trier les déchets** (recyclables, organiques, dangereux)
- **Optimiser les tournées** pour minimiser les perturbations
- **S'adapter aux pics** (événements sportifs, jours fériés)

Dans vos applications Scala/JVM, le Garbage Collector joue exactement ce rôle :
- Il nettoie la mémoire des objets inutilisés
- Il optimise les pauses pour éviter les latences
- Il s'adapte aux patterns d'allocation de votre code bancaire
- Il évolue avec les nouvelles architectures (containers, cloud)

Choisir le mauvais GC est comme avoir un éboueur qui bloque tous les carrefours pendant des heures — votre système bancaire s'arrête.

## Évolution des Garbage Collectors dans la JVM

### Serial GC : Le Classique (pour applications simples)

```scala
// Configuration JVM pour Serial GC
// Utile pour développement ou applications mono-thread
val serialGCOptions = List(
  "-XX:+UseSerialGC",  // Force l'utilisation du Serial GC
  "-Xms1g",            // Heap initial
  "-Xmx4g"             // Heap maximum
)

// Caractéristiques du Serial GC :
// - Single-threaded
// - Stop-the-world complet
// - Simple et prévisible
// - Faible overhead mémoire
// - Idéal pour applications < 100 MB
```

### Parallel GC : Le Workhorse (par défaut avant Java 9)

```scala
// Configuration pour applications bancaires traditionnelles
val parallelGCOptions = List(
  "-XX:+UseParallelGC",        // Active Parallel GC
  "-XX:ParallelGCThreads=8",   // Nombre de threads GC (défaut = CPU cores)
  "-XX:GCTimeRatio=99",        // Ratio temps GC vs application (99 = 1% GC time)
  "-XX:MaxGCPauseMillis=200",  // Pause max souhaitée
  "-Xms4g",
  "-Xmx16g"
)

// Avantages pour la finance :
// - Throughput élevé
// - Prévisible pour batch processing
// - Bon pour applications CPU-bound
```

## G1 GC : Le Révolutionnaire (depuis Java 7, défaut depuis Java 9)

### Architecture G1 : Régions et Collections Incrémentielles

```scala
object G1Configuration {

  // Configuration optimale pour systèmes bancaires modernes
  val g1Options = List(
    "-XX:+UseG1GC",                    // Active G1
    "-XX:G1HeapRegionSize=16m",        // Taille des régions (1-32MB)
    "-XX:G1MixedGCCountTarget=8",      // Nombre de mixed GC avant full GC
    "-XX:G1HeapWastePercent=5",        // Waste acceptable avant mixed GC
    "-XX:G1MixedGCLiveThresholdPercent=85", // Seuil pour mixed GC
    "-XX:MaxGCPauseMillis=100",        // Pause max (G1 essaie de respecter)
    "-XX:G1ReservePercent=10",         // Réserve pour promotions
    "-XX:+UnlockExperimentalVMOptions",
    "-XX:G1MaxNewSizePercent=60",      // Max young gen (default 60%)
    "-XX:G1NewSizePercent=30"          // Initial young gen (default 5%)
  )

  // Métriques G1 importantes à monitorer
  case class G1Metrics(
    heapUsed: Long,
    heapCommitted: Long,
    regionsTotal: Int,
    regionsUsed: Int,
    edenRegions: Int,
    survivorRegions: Int,
    oldRegions: Int,
    humongousRegions: Int,
    collectionCount: Long,
    collectionTime: Long
  )

  class G1Monitor extends G1GCMonitor {

    def getDetailedMetrics(): IO[G1Metrics] = IO {
      val bean = ManagementFactory.getGarbageCollectorMXBeans
        .find(_.getName == "G1 Young Generation")
        .get

      G1Metrics(
        heapUsed = Runtime.getRuntime.totalMemory - Runtime.getRuntime.freeMemory,
        heapCommitted = Runtime.getRuntime.totalMemory,
        // ... autres métriques via JMX
      )
    }
  }
}
```

### Optimisations G1 pour Applications Financières

```scala
object G1Optimizations {

  // Configuration pour trading haute fréquence
  val highFrequencyTradingG1 = List(
    "-XX:+UseG1GC",
    "-XX:MaxGCPauseMillis=10",         // Pauses très courtes pour latence
    "-XX:G1HeapRegionSize=32m",        // Grandes régions pour réduire overhead
    "-XX:G1MixedGCCountTarget=16",     // Plus de mixed GC pour éviter full GC
    "-XX:G1HeapWastePercent=10",       // Plus de waste acceptable
    "-XX:+G1UseAdaptiveIHOP",          // IHOP adaptatif
    "-XX:G1AdaptiveIHOPNumInitialSamples=10"
  )

  // Configuration pour calcul de risque batch
  val riskCalculationG1 = List(
    "-XX:+UseG1GC",
    "-XX:MaxGCPauseMillis=500",        // Pauses plus longues acceptables
    "-XX:G1HeapRegionSize=16m",        // Régions standard
    "-XX:G1ConcGCThreads=4",           // Threads concurrent GC
    "-XX:G1PeriodicGCInterval=15m",    // GC périodique pour stabilité
    "-XX:G1PeriodicGCSystemLoadThreshold=0.8"  // Seuil de charge système
  )

  // Gestion des objets humongous (objets > 50% région)
  case class HumongousObjectHandler(
    regionSize: Int = 32 * 1024 * 1024,  // 32MB
    thresholdPercent: Int = 50
  ) {

    def isHumongous(size: Long): Boolean = {
      size > (regionSize * thresholdPercent / 100)
    }

    def optimizeForLargeObjects(): List[String] = {
      if (isHumongous(largeObjectSize)) {
        // Stratégies pour éviter les humongous objects
        List(
          "-XX:G1HeapRegionSize=32m",    // Grandes régions
          "-XX:+ResizeTLAB",             // TLAB adaptatif
          "-XX:TLABSize=4m",             // Grands TLAB
          "-XX:+UseCompressedOops"       // Pointeurs compressés
        )
      } else Nil
    }
  }
}
```

## ZGC : Le Nouveau Challenger (depuis Java 11, production ready Java 15+)

### ZGC : Pauses Sous-Millisecondes

```scala
object ZGCConfiguration {

  // Configuration ZGC pour ultra-low latency
  val zgcOptions = List(
    "-XX:+UseZGC",                    // Active ZGC
    "-XX:+ZGenerational",             // Mode générationnel (Java 21+)
    "-XX:ZAllocationSpikeTolerance=5", // Tolérance aux spikes d'allocation
    "-XX:ZCollectionInterval=5",       // Intervalle minimum entre GC (secondes)
    "-XX:ZFragmentationLimit=10",     // Limite fragmentation (percent)
    "-XX:ZMarkStackSpaceLimit=4g",    // Espace pour mark stack
    "-XX:ZProactive",                 // GC proactif
    "-XX:ZUncommitDelay=300",         // Délai avant uncommit (secondes)
    "-XX:ZUncommit",                  // Uncommit de mémoire inutilisée
    "-Xms2g",                         // Heap minimum
    "-Xmx32g"                         // Heap maximum (ZGC aime la mémoire)
  )

  // Métriques ZGC avancées
  case class ZGCMetrics(
    pauseCount: Long,
    pauseTimeTotal: Long,
    pauseTimeMax: Long,
    loadBarriers: Long,
    allocationStall: Long,
    relocationTime: Long,
    concurrentMarkTime: Long,
    concurrentResetTime: Long,
    concurrentSelectTime: Long
  )

  class ZGCAnalyzer extends ZGCMonitor {

    def analyzePerformance(): IO[ZGCPerformanceReport] = {
      for {
        metrics <- collectZGCMetrics()
        analysis <- analyzePausePatterns(metrics)
        recommendations <- generateOptimizationHints(metrics, analysis)
      } yield ZGCPerformanceReport(metrics, analysis, recommendations)
    }

    private def analyzePausePatterns(metrics: ZGCMetrics): IO[PauseAnalysis] = IO {
      val avgPause = metrics.pauseTimeTotal.toDouble / metrics.pauseCount
      val pauseDistribution = categorizePauses(metrics.pauseTimeMax, avgPause)

      PauseAnalysis(
        averagePauseMs = avgPause,
        maxPauseMs = metrics.pauseTimeMax,
        pauseDistribution = pauseDistribution,
        isWithinLatencyBudget = avgPause < 10.0  // Budget 10ms pour trading
      )
    }
  }
}
```

### Comparaison G1 vs ZGC pour Cas d'Usage Bancaires

```scala
object GCComparison {

  case class GCComparison(
    useCase: BankingUseCase,
    g1Config: List[String],
    zgcConfig: List[String],
    performanceExpectations: PerformanceProfile
  )

  object BankingGCProfiles {

    val orderMatching = GCComparison(
      useCase = BankingUseCase.OrderMatching,
      g1Config = List(
        "-XX:+UseG1GC",
        "-XX:MaxGCPauseMillis=5",     // Pauses ultra-courtes
        "-XX:G1HeapRegionSize=32m",
        "-XX:G1ConcGCThreads=8"
      ),
      zgcConfig = List(
        "-XX:+UseZGC",
        "-XX:ZAllocationSpikeTolerance=2", // Tolérance réduite
        "-XX:ZCollectionInterval=1"        // Collections plus fréquentes
      ),
      performanceExpectations = PerformanceProfile(
        targetLatency = 1.millisecond,
        acceptablePauses = 10.milliseconds,
        throughput = 1000000.ordersPerSecond
      )
    )

    val riskCalculation = GCComparison(
      useCase = BankingUseCase.RiskCalculation,
      g1Config = List(
        "-XX:+UseG1GC",
        "-XX:MaxGCPauseMillis=200",   // Pauses plus longues acceptables
        "-XX:G1PeriodicGCInterval=0", // Pas de GC périodique
        "-XX:G1AdaptiveIHOP"          // IHOP adaptatif
      ),
      zgcConfig = List(
        "-XX:+UseZGC",
        "-XX:ZAllocationSpikeTolerance=10", // Plus de tolérance
        "-XX:ZUncommitDelay=60"             // Uncommit plus rapide
      ),
      performanceExpectations = PerformanceProfile(
        targetLatency = 100.milliseconds,
        acceptablePauses = 500.milliseconds,
        throughput = 1000.calculationsPerSecond
      )
    )
  }

  // Sélecteur automatique de GC
  class GCSelector(workloadAnalyzer: WorkloadAnalyzer) {

    def recommendGC(applicationProfile: ApplicationProfile): IO[GCRecommendation] = {
      for {
        workload <- workloadAnalyzer.analyzeWorkload()
        heapAnalysis <- analyzeHeapRequirements(applicationProfile)
        latencyRequirements <- assessLatencyRequirements(applicationProfile)
        recommendation <- selectOptimalGC(workload, heapAnalysis, latencyRequirements)
      } yield recommendation
    }

    private def selectOptimalGC(
      workload: WorkloadProfile,
      heap: HeapAnalysis,
      latency: LatencyRequirements
    ): IO[GCRecommendation] = IO {

      if (latency.maxPauseMs < 10 && heap.sizeGB > 16) {
        // Ultra-low latency avec gros heap -> ZGC
        GCRecommendation(
          gc = GCType.ZGC,
          config = BankingGCProfiles.orderMatching.zgcConfig,
          rationale = "ZGC pour pauses < 1ms avec heap > 16GB"
        )
      } else if (workload.isBatchProcessing && latency.maxPauseMs < 200) {
        // Batch avec pauses modérées -> G1
        GCRecommendation(
          gc = GCType.G1,
          config = BankingGCProfiles.riskCalculation.g1Config,
          rationale = "G1 pour throughput élevé avec pauses contrôlées"
        )
      } else {
        // Défaut -> G1
        GCRecommendation(
          gc = GCType.G1,
          config = List("-XX:+UseG1GC", "-XX:MaxGCPauseMillis=100"),
          rationale = "G1 comme choix par défaut équilibré"
        )
      }
    }
  }
}
```

## Optimisations Avancées et Tuning

### Escape Analysis et Optimisations JVM

```scala
object AdvancedGCOptimizations {

  // Optimisations pour réduire la pression GC
  val gcPressureOptimizations = List(
    "-XX:+DoEscapeAnalysis",          // Analyse d'échappement
    "-XX:+EliminateAllocations",      // Élimination allocations
    "-XX:+UseTLAB",                   // Thread Local Allocation Buffers
    "-XX:ResizeTLAB",                 // TLAB adaptatifs
    "-XX:TLABSize=2m",                // Taille TLAB
    "-XX:+UseCompressedOops",         // Pointeurs compressés (heap < 32GB)
    "-XX:+UseCompressedClassPointers", // Pointeurs de classe compressés
    "-XX:ObjectAlignmentInBytes=8"    // Alignement objets
  )

  // Gestion mémoire Scala spécifique
  object ScalaMemoryOptimizations {

    // Optimisations pour collections Scala
    val collectionOpts = List(
      "-Dscala.collection.immutable.Vector.inline=true",  // Inline vectors
      "-XX:+UseStringDeduplication",     // Déduplication chaînes
      "-XX:StringDeduplicationAgeThreshold=3"  // Age min pour déduplication
    )

    // Gestion des closures et lambdas
    class ClosureOptimizer {

      def optimizeClosureAllocation(): List[String] = {
        List(
          "-XX:+UseCompressedOops",      // Pointeurs compressés aident
          "-XX:FreqInlineSize=325",      // Inline plus agressif
          "-XX:MaxInlineSize=35",        // Taille max inline
          "-XX:MaxTrivialSize=6"         // Taille trivial
        )
      }

      // Patterns pour réduire les allocations de closures
      def optimizeFunctionalCode(): IO[OptimizationResult] = {
        // Analyse du bytecode pour identifier les hotspots d'allocation
        // Suggestion de refactorings pour réduire les closures
        ???
      }
    }
  }
}
```

## Monitoring et Diagnostic des GC

### JMX et Métriques Détaillées

```scala
object GCMonitoring {

  import javax.management.{MBeanServer, ObjectName}
  import java.lang.management.{GarbageCollectorMXBean, MemoryMXBean}

  class GCPerformanceMonitor {

    private val mbeanServer = ManagementFactory.getPlatformMBeanServer

    def getGCPerformanceMetrics(): IO[GCPerformanceSnapshot] = IO {
      val gcBeans = ManagementFactory.getGarbageCollectorMXBeans
      val memoryBean = ManagementFactory.getMemoryMXBean

      val gcStats = gcBeans.map { bean =>
        GCStats(
          name = bean.getName,
          collectionCount = bean.getCollectionCount,
          collectionTime = bean.getCollectionTime,
          lastGcInfo = bean.getLastGcInfo
        )
      }

      val memoryStats = MemoryStats(
        heapUsed = memoryBean.getHeapMemoryUsage.getUsed,
        heapCommitted = memoryBean.getHeapMemoryUsage.getCommitted,
        heapMax = memoryBean.getHeapMemoryUsage.getMax,
        nonHeapUsed = memoryBean.getNonHeapMemoryUsage.getUsed
      )

      GCPerformanceSnapshot(gcStats, memoryStats, Instant.now())
    }

    def detectGCProblems(snapshot: GCPerformanceSnapshot): List[GCProblem] = {
      val problems = mutable.ListBuffer[GCProblem]()

      // Détection de GC trop fréquent
      snapshot.gcStats.foreach { stats =>
        val gcFrequency = stats.collectionCount.toDouble / (System.currentTimeMillis() / 1000.0 / 60.0) // par minute
        if (gcFrequency > 10) { // Plus de 10 GC par minute
          problems += GCProblem.FrequentGC(stats.name, gcFrequency)
        }

        // Détection de pauses longues
        val avgPause = if (stats.collectionCount > 0) stats.collectionTime.toDouble / stats.collectionCount else 0
        if (avgPause > 500) { // Pauses > 500ms
          problems += GCProblem.LongPauses(stats.name, avgPause)
        }
      }

      problems.toList
    }
  }

  // Intégration avec Micrometer pour métriques temps réel
  class GCMicrometerMetrics(registry: MeterRegistry) {

    private val gcPauseTimer = Timer.builder("jvm.gc.pause")
      .description("Time spent in GC pause")
      .tags("gc", "pause")
      .register(registry)

    private val heapUsedGauge = Gauge.builder("jvm.heap.used", () => Runtime.getRuntime.totalMemory - Runtime.getRuntime.freeMemory)
      .description("JVM heap used")
      .baseUnit("bytes")
      .register(registry)

    def recordGCPause(gcName: String, durationMs: Long): Unit = {
      gcPauseTimer.record(durationMs, TimeUnit.MILLISECONDS)
    }

    def updateHeapMetrics(): Unit = {
      // Automatiquement mis à jour via lambda
    }
  }
}
```

## Futures Directions et Évolutions

### Shenandoah GC et autres expérimentaux

```scala
object FutureGCs {

  // Configuration Shenandoah (experimental)
  val shenandoahOpts = List(
    "-XX:+UseShenandoahGC",
    "-XX:ShenandoahGCHeuristics=adaptive",  // Heuristiques adaptatives
    "-XX:ShenandoahMinFreeThreshold=10",    // Seuil min espace libre
    "-XX:ShenandoahMaxFreeThreshold=20",    // Seuil max espace libre
    "-XX:ShenandoahAllocSpikeFactor=5"      // Facteur spike allocation
  )

  // Dragonwell GC (Alibaba, basé sur OpenJDK)
  val dragonwellOpts = List(
    "-XX:+UseWisp2",      // Fibers légers
    "-XX:+UseNUMA",       // Optimisations NUMA
    "-XX:+UseFMA",        // Fused Multiply-Add
    "-XX:+UseWispMonitor" // Monitors optimisés
  )
}
```

## Recommandations Pratiques pour Architectes

### Choix du GC par Type d'Application

1. **Trading Haute Fréquence** :
   - ZGC avec pauses < 1ms
   - G1 comme fallback
   - Focus : latence prévisible

2. **Calcul de Risque Temps Réel** :
   - G1 avec pauses 50-100ms
   - ZGC pour très gros heaps
   - Focus : throughput + latence équilibrés

3. **Batch Processing Financier** :
   - Parallel GC ou G1
   - Focus : throughput maximal
   - Pauses longues acceptables

4. **APIs et Microservices** :
   - G1 par défaut
   - ZGC pour exigences strictes
   - Focus : faible latence, haute disponibilité

### Métriques à Surveiller

```scala
object KeyGCMetrics {

  val criticalMetrics = List(
    "jvm.gc.pause.seconds.max",      // Pause max
    "jvm.gc.pause.seconds.mean",     // Pause moyenne
    "jvm.gc.collections.count",      // Nombre de collections
    "jvm.heap.used",                 // Heap utilisé
    "jvm.heap.committed",            // Heap committé
    "jvm.gc.overhead.percent"        // Overhead GC
  )

  val alertingThresholds = Map(
    "maxPauseMs" -> 100.0,           // Alerte si > 100ms
    "gcOverheadPercent" -> 10.0,     // Alerte si > 10%
    "heapUtilizationPercent" -> 90.0 // Alerte si > 90%
  )
}
```

Le choix et le tuning du Garbage Collector est un art qui demande compréhension profonde des patterns d'allocation de votre application Scala. Commencez toujours par mesurer, puis optimisez itérativement.

