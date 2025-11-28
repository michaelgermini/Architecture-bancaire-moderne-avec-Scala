# Annexe Q — Optimisation JVM détaillée

## Tuning avancé de la JVM pour systèmes bancaires haute performance

Cette annexe présente les techniques avancées d'optimisation JVM pour atteindre les performances requises par les systèmes bancaires.

> ⚠️ **Attention** : Les optimisations JVM sont spécifiques à chaque application. Testez toujours les changements en environnement de staging avant la production.

### Formules de performance JVM

**Temps de pause GC (G1) :**
```
Pause Time ≈ (Live Data) / (Throughput × Parallelism)
```

**Throughput GC :**
```
Throughput = (Temps total - Temps GC) / Temps total × 100%
```

**Taille optimale du heap :**
```
Heap optimal = (Taille données actives × 2) + (Taille données temporaires)
```

**Taille des régions G1 :**
```
Region Size = Heap Size / (2^N) où N ∈ [0, 16]
Région recommandée : 1MB à 32MB
```

### Tableau de comparaison des Garbage Collectors

| GC | Latence Pause | Throughput | Mémoire | Cas d'usage |
|----|---------------|------------|---------|-------------|
| **G1** | 10-200ms | 90-95% | Modéré | Applications générales |
| **ZGC** | < 10ms | 90-95% | Élevé | Latence critique |
| **Shenandoah** | < 10ms | 90-95% | Élevé | Latence critique |
| **Parallel** | 100-1000ms | 95-98% | Faible | Batch processing |
| **Serial** | 50-500ms | 95-98% | Minimal | Applications simples |

> 💡 **Conseil** : Pour les systèmes bancaires haute fréquence, ZGC ou Shenandoah sont recommandés pour leurs pauses ultra-courtes (< 10ms).

### Configuration G1 GC optimisée

#### Configuration de base pour applications bancaires

```bash
# Configuration G1 optimisée pour latence faible
JVM_OPTS="-Xmx8g \
  -Xms8g \
  -XX:+UseG1GC \
  -XX:MaxGCPauseMillis=100 \
  -XX:G1HeapRegionSize=16m \
  -XX:G1NewSizePercent=30 \
  -XX:G1MaxNewSizePercent=40 \
  -XX:G1ReservePercent=10 \
  -XX:InitiatingHeapOccupancyPercent=45 \
  -XX:ConcGCThreads=4 \
  -XX:ParallelGCThreads=8 \
  -XX:G1MixedGCCountTarget=8 \
  -XX:G1MixedGCLiveThresholdPercent=85 \
  -XX:G1HeapWastePercent=5 \
  -XX:+G1UseAdaptiveIHOP \
  -XX:G1MixedGCCountTarget=8 \
  -XX:+PrintGCDetails \
  -XX:+PrintGCDateStamps \
  -Xloggc:/var/log/gc.log \
  -XX:+UseGCLogFileRotation \
  -XX:NumberOfGCLogFiles=10 \
  -XX:GCLogFileSize=10M"
```

#### Configuration ZGC pour latence ultra-faible

```bash
# ZGC pour applications nécessitant < 10ms de pause
JVM_OPTS="-Xmx16g \
  -Xms16g \
  -XX:+UseZGC \
  -XX:+UnlockExperimentalVMOptions \
  -XX:+UseTransparentHugePages \
  -XX:ZCollectionInterval=5 \
  -XX:ZUncommitDelay=300 \
  -Xlog:gc*:file=/var/log/zgc.log:time,tags:gc"
```

### Profiling et analyse de performance

#### Configuration JFR (Java Flight Recorder)

```scala
package com.bank.performance.jfr

import jdk.jfr.{Event, Recording, RecordingState}
import java.time.Duration

class PerformanceProfiler {
  
  def startRecording(name: String): Recording = {
    val recording = new Recording()
    recording.setName(name)
    recording.setMaxAge(Duration.ofMinutes(10))
    recording.setMaxSize(100 * 1024 * 1024) // 100MB
    recording.start()
    recording
  }
  
  def stopAndDump(recording: Recording, outputPath: String): Unit = {
    recording.stop()
    recording.dump(outputPath)
    recording.close()
  }
}

// Custom JFR Events
class TransactionEvent extends Event {
  var transactionId: String = _
  var duration: Long = _
  var accountId: String = _
}

class DatabaseQueryEvent extends Event {
  var query: String = _
  var duration: Long = _
  var rowsAffected: Int = _
}

// Usage
class InstrumentedAccountService[F[_]: Sync](
  underlying: AccountService[F]
) extends AccountService[F] {
  
  override def deposit(accountId: AccountId, amount: Money): F[Either[String, Account]] = {
    val event = new TransactionEvent()
    event.begin()
    event.transactionId = UUID.randomUUID().toString
    event.accountId = accountId.value.toString
    
    underlying.deposit(accountId, amount).guarantee {
      Sync[F].delay {
        event.duration = System.nanoTime() - event.startTime
        event.commit()
      }
    }
  }
}
```

#### Configuration async-profiler

```bash
# Installation
wget https://github.com/jvm-profiling-tools/async-profiler/releases/download/v2.9/async-profiler-2.9-linux-x64.tar.gz
tar -xzf async-profiler-2.9-linux-x64.tar.gz

# Profiling CPU
java -jar app.jar -agentpath:./async-profiler/libasyncProfiler.so=start,event=cpu,file=profile.html

# Profiling mémoire
java -jar app.jar -agentpath:./async-profiler/libasyncProfiler.so=start,event=alloc,file=alloc.html

# Profiling lock contention
java -jar app.jar -agentpath:./async-profiler/libasyncProfiler.so=start,event=lock,file=lock.html
```

### Optimisation de la mémoire

> ✓ **Bonnes pratiques** : Configurez le heap avec une taille initiale égale à la taille maximale pour éviter les réallocations coûteuses au démarrage.

#### Formules de dimensionnement mémoire

**Taille du heap :**
```
Heap Size = (Live Objects × 2) + (Temporary Objects) + (GC Overhead)
GC Overhead ≈ 10-20% du heap
```

**Taille de la jeune génération (G1) :**
```
Young Gen Size = Heap Size × (G1NewSizePercent / 100)
Optimal: 30-40% du heap pour applications transactionnelles
```

**Taille du métaspace :**
```
Metaspace Size = (Nombre de classes × Taille moyenne classe) × 1.5
Taille moyenne classe ≈ 1-2KB
```

**Exemple de calcul :**
- Application avec 50,000 classes chargées
- Taille moyenne classe : 1.5KB
- Calcul : 50,000 × 1.5KB × 1.5 = 112.5MB
- Configuration recommandée : 256MB (avec marge de sécurité)

#### Configuration du heap

```bash
# Heap sizing adaptatif
# Formule: Xms = Xmx pour éviter les réallocations
JVM_OPTS="-Xms8g \
  -Xmx8g \
  -XX:+UseAdaptiveSizePolicy \
  -XX:MinHeapFreeRatio=20 \
  -XX:MaxHeapFreeRatio=40 \
  -XX:NewRatio=2 \
  -XX:SurvivorRatio=8"

# Métaspace pour éviter les ClassLoader leaks
# Calcul: (Classes × 1.5KB) × 1.5 + marge sécurité
JVM_OPTS="-XX:MetaspaceSize=256m \
  -XX:MaxMetaspaceSize=512m \
  -XX:+TraceClassLoading \
  -XX:+TraceClassUnloading"
```

> ⚠️ **Attention** : Un métaspace trop petit peut causer des Full GC fréquents. Surveillez les métriques de chargement de classes.

#### Gestion de la mémoire hors-heap

```scala
package com.bank.performance.memory

import sun.misc.Unsafe
import java.lang.reflect.Field

class OffHeapCache[K, V](
  maxSize: Long
) {
  private val unsafe: Unsafe = {
    val field: Field = classOf[Unsafe].getDeclaredField("theUnsafe")
    field.setAccessible(true)
    field.get(null).asInstanceOf[Unsafe]
  }
  
  private var baseAddress: Long = unsafe.allocateMemory(maxSize)
  
  def put(key: K, value: V): Unit = {
    // Stockage hors-heap pour éviter le GC
    val keyBytes = serialize(key)
    val valueBytes = serialize(value)
    unsafe.putBytes(baseAddress, keyBytes)
    unsafe.putBytes(baseAddress + keyBytes.length, valueBytes)
  }
  
  def get(key: K): Option[V] = {
    // Lecture depuis la mémoire hors-heap
    val keyBytes = serialize(key)
    val storedKey = unsafe.getBytes(baseAddress, keyBytes.length)
    if (java.util.Arrays.equals(keyBytes, storedKey)) {
      val valueBytes = unsafe.getBytes(baseAddress + keyBytes.length, 1024)
      Some(deserialize(valueBytes))
    } else {
      None
    }
  }
  
  private def serialize(obj: Any): Array[Byte] = {
    // Sérialisation (simplifié)
    obj.toString.getBytes("UTF-8")
  }
  
  private def deserialize(bytes: Array[Byte]): V = {
    // Désérialisation (simplifié)
    new String(bytes, "UTF-8").asInstanceOf[V]
  }
  
  def cleanup(): Unit = {
    unsafe.freeMemory(baseAddress)
  }
}
```

### Optimisation de la compilation JIT

#### Configuration du compilateur C1/C2

```bash
# Optimisations du compilateur
JVM_OPTS="-XX:+TieredCompilation \
  -XX:TieredStopAtLevel=4 \
  -XX:CompileThreshold=10000 \
  -XX:+UseCompressedOops \
  -XX:+UseCompressedClassPointers \
  -XX:+UseStringDeduplication \
  -XX:+OptimizeStringConcat"
```

#### Profiling guidé par l'application

```scala
package com.bank.performance.jit

import java.lang.management.ManagementFactory
import javax.management.MBeanServer

class JITOptimizer {
  
  def compileHotMethods(): Unit = {
    val mbeanServer = ManagementFactory.getPlatformMBeanServer()
    val compiler = ManagementFactory.getCompilationMXBean()
    
    // Forcer la compilation des méthodes critiques
    val hotMethods = List(
      "com.bank.service.AccountService.deposit",
      "com.bank.service.AccountService.withdraw",
      "com.bank.persistence.AccountRepository.findById"
    )
    
    hotMethods.foreach { methodName =>
      // Compiler explicitement (simplifié)
      println(s"Compiling hot method: $methodName")
    }
  }
  
  def getCompilationStats(): Map[String, Long] = {
    val compiler = ManagementFactory.getCompilationMXBean()
    Map(
      "totalCompilationTime" -> compiler.getTotalCompilationTime,
      "isCompilationTimeMonitoringSupported" -> 
        (if (compiler.isCompilationTimeMonitoringSupported) 1L else 0L)
    )
  }
}
```

### Optimisation des threads

#### Configuration du thread pool

```scala
package com.bank.performance.threads

import java.util.concurrent.{Executors, ThreadPoolExecutor, TimeUnit}
import scala.concurrent.ExecutionContext

class OptimizedThreadPool(
  corePoolSize: Int = Runtime.getRuntime.availableProcessors(),
  maxPoolSize: Int = Runtime.getRuntime.availableProcessors() * 2,
  queueSize: Int = 1000
) {
  
  val executor: ThreadPoolExecutor = new ThreadPoolExecutor(
    corePoolSize,
    maxPoolSize,
    60L,
    TimeUnit.SECONDS,
    new java.util.concurrent.LinkedBlockingQueue[Runnable](queueSize),
    new java.util.concurrent.ThreadFactory {
      def newThread(r: Runnable): Thread = {
        val t = new Thread(r, s"banking-worker-${System.nanoTime()}")
        t.setDaemon(false)
        t.setPriority(Thread.NORM_PRIORITY)
        t
      }
    },
    new java.util.concurrent.ThreadPoolExecutor.CallerRunsPolicy()
  )
  
  val executionContext: ExecutionContext = ExecutionContext.fromExecutor(executor)
  
  def shutdown(): Unit = {
    executor.shutdown()
    executor.awaitTermination(30, TimeUnit.SECONDS)
  }
}
```

#### Configuration JVM pour threads

```bash
# Optimisation des threads
JVM_OPTS="-XX:+UseThreadPriorities \
  -XX:ThreadPriorityPolicy=42 \
  -XX:+UseBiasedLocking \
  -XX:BiasedLockingStartupDelay=0"
```

### Monitoring de la performance

#### Métriques JVM avec Micrometer

```scala
package com.bank.performance.metrics

import io.micrometer.core.instrument.MeterRegistry
import io.micrometer.core.instrument.binder.jvm.{JvmMemoryMetrics, JvmGcMetrics, JvmThreadMetrics}

class JVMMetricsCollector(registry: MeterRegistry) {
  
  def registerJVMMetrics(): Unit = {
    new JvmMemoryMetrics().bindTo(registry)
    new JvmGcMetrics().bindTo(registry)
    new JvmThreadMetrics().bindTo(registry)
  }
  
  def getHeapUsage(): Double = {
    val runtime = Runtime.getRuntime()
    val used = runtime.totalMemory() - runtime.freeMemory()
    val max = runtime.maxMemory()
    used.toDouble / max.toDouble
  }
  
  def getGCStats(): Map[String, Long] = {
    val gcMXBeans = ManagementFactory.getGarbageCollectorMXBeans
    gcMXBeans.map { gc =>
      gc.getName -> gc.getCollectionCount
    }.toMap
  }
}
```

### Tableau de seuils d'alerte recommandés

| Métrique | Seuil Warning | Seuil Critical | Action |
|----------|---------------|----------------|--------|
| **Heap Usage** | > 75% | > 85% | Augmenter heap ou optimiser mémoire |
| **GC Pause Time** | > 100ms | > 200ms | Changer de GC ou optimiser |
| **GC Frequency** | > 1/min | > 5/min | Réduire allocation ou augmenter heap |
| **Metaspace Usage** | > 80% | > 90% | Augmenter métaspace |
| **Thread Count** | > 500 | > 1000 | Optimiser thread pools |
| **CPU Usage** | > 70% | > 85% | Profiler et optimiser |

### Formules de monitoring

**Taux d'utilisation du heap :**
```
Heap Usage % = (Used Heap / Max Heap) × 100
```

**Fréquence GC :**
```
GC Frequency = Nombre de GC / Période d'observation
```

**Temps moyen de pause GC :**
```
Avg GC Pause = Σ(Pause Time_i) / Nombre de GC
```

**Throughput effectif :**
```
Effective Throughput = (Temps total - Temps GC) / Temps total × 100%
```

### Checklist d'optimisation

#### Configuration de base
- [ ] Heap size configuré selon la charge attendue
- [ ] GC choisi selon les exigences de latence
- [ ] Métaspace configuré pour éviter les leaks
- [ ] Compilation JIT optimisée

> 💡 **Conseil** : Utilisez la formule `Heap = (Live Data × 2) + Overhead` pour dimensionner initialement, puis ajustez selon les métriques réelles.

#### Monitoring
- [ ] JFR activé pour le profiling
- [ ] Métriques GC collectées
- [ ] Métriques mémoire surveillées
- [ ] Alertes configurées sur les seuils critiques

#### Optimisations spécifiques
- [ ] Hot methods identifiées et optimisées
- [ ] Thread pools configurés correctement
- [ ] Mémoire hors-heap utilisée si nécessaire
- [ ] String deduplication activé

> ✓ **Bonnes pratiques** : Mesurez toujours avant et après optimisation. Les améliorations théoriques ne garantissent pas toujours des gains réels.

Cette configuration JVM optimisée permet d'atteindre les performances requises par les systèmes bancaires haute fréquence.

