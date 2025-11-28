# 5.5. Optimisations de latence et performance JVM

## La course contre le temps : optimiser pour la microseconde

Dans les systèmes de trading haute fréquence, chaque microseconde compte. Une latence de quelques millisecondes peut faire la différence entre un profit et une perte, entre être le premier sur le marché ou être devancé par la concurrence. L'optimisation JVM pour ces systèmes nécessite une compréhension approfondie du fonctionnement interne de la machine virtuelle Java.

### Comprendre la latence dans les systèmes de trading

La latence totale d'un système de trading se compose de plusieurs composants :

1. **Latence réseau** : Temps de transmission des messages
2. **Latence de sérialisation** : Temps de conversion objet ↔ bytes
3. **Latence de traitement** : Temps d'exécution de l'algorithme
4. **Latence de garbage collection** : Pauses dues au GC
5. **Latence de synchronisation** : Attente sur les locks

```scala
// Mesure de latence avec des métriques précises
import java.lang.management.ManagementFactory
import javax.management.ObjectName

object LatencyMeasurement {
  
  case class LatencyMetrics(
    p50: Long,   // Médiane
    p95: Long,   // 95ème percentile
    p99: Long,   // 99ème percentile
    p999: Long, // 99.9ème percentile
    max: Long    // Maximum
  )

  class LatencyTracker {
    private val measurements = new java.util.concurrent.ConcurrentLinkedQueue[Long]()
    private val maxSamples = 100000

    def record(durationNanos: Long): Unit = {
      measurements.offer(durationNanos)
      if (measurements.size() > maxSamples) {
        measurements.poll()
      }
    }

    def getMetrics: LatencyMetrics = {
      val sorted = measurements.toArray(Array.ofDim[Long](measurements.size())).sorted
      if (sorted.isEmpty) {
        LatencyMetrics(0, 0, 0, 0, 0)
      } else {
        LatencyMetrics(
          p50 = sorted(sorted.length / 2),
          p95 = sorted((sorted.length * 0.95).toInt),
          p99 = sorted((sorted.length * 0.99).toInt),
          p999 = sorted((sorted.length * 0.999).toInt),
          max = sorted.last
        )
      }
    }
  }

  // Wrapper pour mesurer la latence d'une opération
  def measure[T](operation: => T): (T, Long) = {
    val start = System.nanoTime()
    val result = operation
    val duration = System.nanoTime() - start
    (result, duration)
  }
}
```

### Optimisation de la mémoire : réduire les allocations

Les allocations d'objets sont coûteuses et génèrent du travail pour le garbage collector :

```scala
// Éviter les allocations inutiles
object MemoryOptimization {
  
  // ❌ MAUVAIS : Crée de nouveaux objets à chaque appel
  def processOrderBad(order: Order): String = {
    val builder = new StringBuilder()
    builder.append("Order: ")
    builder.append(order.id.value)
    builder.append(" Price: ")
    builder.append(order.price.getOrElse(Price(BigDecimal(0))).value)
    builder.toString()
  }

  // ✅ BON : Réutilise des objets thread-local
  private val threadLocalBuilder = new ThreadLocal[StringBuilder] {
    override def initialValue(): StringBuilder = new StringBuilder(64)
  }

  def processOrderGood(order: Order): String = {
    val builder = threadLocalBuilder.get()
    builder.clear()
    builder.append("Order: ")
    builder.append(order.id.value)
    builder.append(" Price: ")
    builder.append(order.price.getOrElse(Price(BigDecimal(0))).value)
    builder.toString()
  }

  // ✅ ENCORE MIEUX : Utiliser des value classes pour éviter les allocations
  case class OrderId(value: String) extends AnyVal
  case class Price(value: BigDecimal) extends AnyVal
  
  // Les value classes sont éliminées à la compilation quand possible
  def processOrderOptimized(order: Order): String = {
    // Pas d'allocation pour OrderId et Price
    s"Order: ${order.id.value} Price: ${order.price.map(_.value).getOrElse(BigDecimal(0))}"
  }

  // Pool d'objets pour réutilisation
  class ObjectPool[T](factory: () => T, maxSize: Int = 100) {
    private val pool = new java.util.concurrent.ConcurrentLinkedQueue[T]()

    def acquire(): T = {
      val obj = pool.poll()
      if (obj != null) obj else factory()
    }

    def release(obj: T): Unit = {
      if (pool.size() < maxSize) {
        pool.offer(obj)
      }
    }
  }

  // Utilisation d'un pool pour les Execution
  val executionPool = new ObjectPool[Execution](
    () => Execution(OrderId(""), Quantity(BigDecimal(0)), Price(BigDecimal(0)), Instant.now()),
    maxSize = 1000
  )
}
```

### Optimisation du garbage collector

Pour les systèmes à faible latence, le choix et la configuration du GC sont critiques :

```scala
// Configuration JVM optimisée pour faible latence
object GCOptimization {
  
  /*
   * Options JVM recommandées pour trading :
   * 
   * -XX:+UseG1GC                    # Utiliser G1 GC
   * -XX:MaxGCPauseMillis=10        # Objectif de pause max 10ms
   * -XX:G1HeapRegionSize=16m        # Taille des régions
   * -XX:InitiatingHeapOccupancyPercent=45  # Déclenchement du GC
   * 
   * OU pour latence encore plus faible :
   * 
   * -XX:+UseZGC                     # ZGC pour pauses < 1ms
   * -XX:+UnlockExperimentalVMOptions
   * -XX:+UseTransparentHugePages
   * 
   * OU pour latence ultra-faible :
   * 
   * -XX:+UseShenandoahGC            # Shenandoah GC
   * -XX:+UnlockExperimentalVMOptions
   */

  // Allocation hors-heap pour données critiques
  import sun.misc.Unsafe
  import java.nio.ByteBuffer

  class OffHeapOrderStorage(capacity: Int) {
    private val buffer = ByteBuffer.allocateDirect(capacity * 64) // 64 bytes par ordre
    
    def storeOrder(index: Int, order: Order): Unit = {
      val offset = index * 64
      buffer.putLong(offset, order.id.value.hashCode.toLong)
      buffer.putLong(offset + 8, order.quantity.value.toLong)
      buffer.putDouble(offset + 16, order.price.map(_.value.toDouble).getOrElse(0.0))
      // ... autres champs
    }

    def loadOrder(index: Int): Order = {
      val offset = index * 64
      val idHash = buffer.getLong(offset)
      val quantity = BigDecimal(buffer.getLong(offset + 8))
      val price = BigDecimal(buffer.getDouble(offset + 16))
      // Reconstruire l'ordre
      Order(
        id = OrderId(s"order-$idHash"),
        clientId = ClientId(""),
        instrumentId = InstrumentId(""),
        side = Side.Buy,
        quantity = Quantity(quantity),
        price = Some(Price(price)),
        timestamp = Instant.now()
      )
    }
  }

  // Allocation prévisible pour éviter les pauses GC
  class PreallocatedOrderBuffer(size: Int) {
    private val orders = new Array[Order](size)
    private var index = 0

    def add(order: Order): Unit = {
      if (index < orders.length) {
        orders(index) = order
        index += 1
      }
    }

    def clear(): Unit = {
      java.util.Arrays.fill(orders.asInstanceOf[Array[Object]], null)
      index = 0
    }
  }
}
```

### Optimisation de la sérialisation

La sérialisation est souvent un goulot d'étranglement majeur :

```scala
import com.google.flatbuffers.FlatBufferBuilder

object SerializationOptimization {
  
  // Utiliser FlatBuffers pour sérialisation zéro-copy
  class FlatBufferOrderSerializer {
    def serialize(order: Order): Array[Byte] = {
      val builder = new FlatBufferBuilder(1024)
      
      val idOffset = builder.createString(order.id.value)
      val clientIdOffset = builder.createString(order.clientId.value)
      val instrumentIdOffset = builder.createString(order.instrumentId.value)
      
      val priceOffset = order.price.map(p => 
        com.bank.flatbuffers.Price.createPrice(builder, p.value.doubleValue())
      ).getOrElse(0)
      
      val orderOffset = com.bank.flatbuffers.Order.createOrder(
        builder,
        idOffset,
        clientIdOffset,
        instrumentIdOffset,
        order.side match {
          case Side.Buy => 0
          case Side.Sell => 1
        },
        order.quantity.value.doubleValue(),
        priceOffset,
        order.timestamp.toEpochMilli
      )
      
      builder.finish(orderOffset)
      builder.sizedByteArray()
    }

    def deserialize(bytes: Array[Byte]): Order = {
      val buffer = java.nio.ByteBuffer.wrap(bytes)
      val order = com.bank.flatbuffers.Order.getRootAsOrder(buffer)
      
      Order(
        id = OrderId(order.id()),
        clientId = ClientId(order.clientId()),
        instrumentId = InstrumentId(order.instrumentId()),
        side = if (order.side() == 0) Side.Buy else Side.Sell,
        quantity = Quantity(BigDecimal(order.quantity())),
        price = if (order.price() != null) Some(Price(BigDecimal(order.price().value()))) else None,
        timestamp = Instant.ofEpochMilli(order.timestamp())
      )
    }
  }

  // Sérialisation manuelle optimisée (plus rapide que les bibliothèques génériques)
  object ManualSerializer {
    def serializeOrder(order: Order): Array[Byte] = {
      val idBytes = order.id.value.getBytes("UTF-8")
      val clientIdBytes = order.clientId.value.getBytes("UTF-8")
      val instrumentIdBytes = order.instrumentId.value.getBytes("UTF-8")
      
      val totalSize = 4 + idBytes.length + 4 + clientIdBytes.length + 
                      4 + instrumentIdBytes.length + 1 + 8 + 8 + 1 + 8
      val buffer = new Array[Byte](totalSize)
      var offset = 0
      
      // ID
      putInt(buffer, offset, idBytes.length)
      offset += 4
      System.arraycopy(idBytes, 0, buffer, offset, idBytes.length)
      offset += idBytes.length
      
      // Client ID
      putInt(buffer, offset, clientIdBytes.length)
      offset += 4
      System.arraycopy(clientIdBytes, 0, buffer, offset, clientIdBytes.length)
      offset += clientIdBytes.length
      
      // Instrument ID
      putInt(buffer, offset, instrumentIdBytes.length)
      offset += 4
      System.arraycopy(instrumentIdBytes, 0, buffer, offset, instrumentIdBytes.length)
      offset += instrumentIdBytes.length
      
      // Side
      buffer(offset) = if (order.side == Side.Buy) 0 else 1
      offset += 1
      
      // Quantity
      putLong(buffer, offset, order.quantity.value.toLong)
      offset += 8
      
      // Price (optionnel)
      buffer(offset) = if (order.price.isDefined) 1 else 0
      offset += 1
      if (order.price.isDefined) {
        putDouble(buffer, offset, order.price.get.value.toDouble)
        offset += 8
      }
      
      // Timestamp
      putLong(buffer, offset, order.timestamp.toEpochMilli)
      
      buffer
    }

    private def putInt(buffer: Array[Byte], offset: Int, value: Int): Unit = {
      buffer(offset) = ((value >>> 24) & 0xFF).toByte
      buffer(offset + 1) = ((value >>> 16) & 0xFF).toByte
      buffer(offset + 2) = ((value >>> 8) & 0xFF).toByte
      buffer(offset + 3) = (value & 0xFF).toByte
    }

    private def putLong(buffer: Array[Byte], offset: Int, value: Long): Unit = {
      putInt(buffer, offset, ((value >>> 32) & 0xFFFFFFFF).toInt)
      putInt(buffer, offset + 4, (value & 0xFFFFFFFF).toInt)
    }

    private def putDouble(buffer: Array[Byte], offset: Int, value: Double): Unit = {
      putLong(buffer, offset, java.lang.Double.doubleToLongBits(value))
    }
  }
}
```

### Optimisation des structures de données

Les structures de données choisies impactent directement la performance :

```scala
object DataStructureOptimization {
  
  // Utiliser des structures de données optimisées pour la latence
  import it.unimi.dsi.fastutil.longs.Long2ObjectOpenHashMap
  import it.unimi.dsi.fastutil.objects.Object2LongOpenHashMap

  // HashMap optimisée pour les primitives
  class FastOrderBook {
    private val buyOrders = new Long2ObjectOpenHashMap[List[Order]](1024, 0.75f)
    private val sellOrders = new Long2ObjectOpenHashMap[List[Order]](1024, 0.75f)

    def addBuyOrder(price: Long, order: Order): Unit = {
      val existing = buyOrders.getOrDefault(price, Nil)
      buyOrders.put(price, order :: existing)
    }

    def addSellOrder(price: Long, order: Order): Unit = {
      val existing = sellOrders.getOrDefault(price, Nil)
      sellOrders.put(price, order :: existing)
    }
  }

  // Ring buffer lock-free pour les événements
  import org.jctools.queues.MpscArrayQueue

  class LockFreeEventQueue(capacity: Int) {
    private val queue = new MpscArrayQueue[OrderEvent](capacity)

    def offer(event: OrderEvent): Boolean = queue.offer(event)
    def poll(): OrderEvent = queue.poll()
  }

  // Structure de données spécialisée pour l'ordre book
  class OptimizedOrderBook {
    // Utiliser des arrays pour les prix les plus fréquents
    private val priceLevels = 10000 // 10000 niveaux de prix
    private val buyOrders = new Array[java.util.ArrayList[Order]](priceLevels)
    private val sellOrders = new Array[java.util.ArrayList[Order]](priceLevels)

    // Index pour trouver rapidement le meilleur prix
    private var bestBidIndex = -1
    private var bestAskIndex = -1

    def addOrder(order: Order): Unit = {
      val priceIndex = order.price.map(_.value.toInt).getOrElse(0)
      if (priceIndex >= 0 && priceIndex < priceLevels) {
        val book = if (order.side == Side.Buy) buyOrders else sellOrders
        if (book(priceIndex) == null) {
          book(priceIndex) = new java.util.ArrayList[Order](16)
        }
        book(priceIndex).add(order)
        
        // Mettre à jour les meilleurs prix
        updateBestPrices()
      }
    }

    private def updateBestPrices(): Unit = {
      // Trouver le meilleur bid (prix le plus élevé)
      var i = priceLevels - 1
      while (i >= 0 && (buyOrders(i) == null || buyOrders(i).isEmpty)) {
        i -= 1
      }
      bestBidIndex = i

      // Trouver le meilleur ask (prix le plus bas)
      i = 0
      while (i < priceLevels && (sellOrders(i) == null || sellOrders(i).isEmpty)) {
        i += 1
      }
      bestAskIndex = i
    }
  }
}
```

### Optimisation du threading et de la synchronisation

```scala
import java.util.concurrent.atomic.{AtomicLong, LongAdder}
import java.util.concurrent.locks.{ReentrantReadWriteLock, StampedLock}

object ThreadingOptimization {
  
  // Utiliser des structures lock-free
  class LockFreeCounter {
    private val counter = new LongAdder()

    def increment(): Unit = counter.increment()
    def get(): Long = counter.sum()
  }

  // StampedLock pour lecture optimisée
  class OptimizedOrderBookWithLock {
    private val lock = new StampedLock()
    private var orders = Map.empty[OrderId, Order]

    def read[T](f: Map[OrderId, Order] => T): T = {
      val stamp = lock.tryOptimisticRead()
      val result = f(orders)
      if (!lock.validate(stamp)) {
        // Fallback sur read lock
        val readStamp = lock.readLock()
        try {
          f(orders)
        } finally {
          lock.unlockRead(readStamp)
        }
      } else {
        result
      }
    }

    def write[T](f: Map[OrderId, Order] => Map[OrderId, Order]): T = {
      val stamp = lock.writeLock()
      try {
        orders = f(orders)
      } finally {
        lock.unlockWrite(stamp)
      }
    }
  }

  // Thread-local pour éviter la contention
  class ThreadLocalOrderProcessor {
    private val threadLocalBuffer = new ThreadLocal[java.util.ArrayList[Order]] {
      override def initialValue(): java.util.ArrayList[Order] = 
        new java.util.ArrayList[Order](64)
    }

    def processOrders(orders: List[Order]): Unit = {
      val buffer = threadLocalBuffer.get()
      buffer.clear()
      orders.foreach(buffer.add)
      // Traitement avec buffer thread-local
    }
  }
}
```

### Profiling et monitoring

```scala
import java.lang.management.{ManagementFactory, ThreadMXBean}

object ProfilingTools {
  
  val threadMXBean: ThreadMXBean = ManagementFactory.getThreadMXBean

  // Mesure du CPU time (plus précis que wall-clock time)
  def measureCpuTime[T](operation: => T): (T, Long) = {
    val threadId = Thread.currentThread().getId
    val startCpu = threadMXBean.getThreadCpuTime(threadId)
    val result = operation
    val endCpu = threadMXBean.getThreadCpuTime(threadId)
    (result, endCpu - startCpu)
  }

  // Allocation tracking
  def measureAllocations[T](operation: => T): (T, Long) = {
    val memoryMXBean = ManagementFactory.getMemoryMXBean
    memoryMXBean.gc()
    val before = memoryMXBean.getHeapMemoryUsage.getUsed
    
    val result = operation
    
    memoryMXBean.gc()
    val after = memoryMXBean.getHeapMemoryUsage.getUsed
    (result, after - before)
  }
}
```

### Bonnes pratiques pour l'optimisation

1. **Mesurer d'abord** : Ne jamais optimiser sans avoir mesuré
2. **Profilage continu** : Utiliser des outils comme async-profiler et JFR
3. **Allocation minimale** : Réduire les allocations dans les chemins critiques
4. **GC approprié** : Choisir le GC selon les contraintes de latence
5. **Structures de données** : Utiliser des structures optimisées (fastutil, JCTools)
6. **Lock-free** : Préférer les structures lock-free quand possible
7. **Sérialisation** : Utiliser des formats binaires efficaces (FlatBuffers, Protobuf)

L'optimisation de la latence dans les systèmes de trading est un art qui nécessite une compréhension approfondie de la JVM et des compromis entre performance, maintenabilité et sécurité.

