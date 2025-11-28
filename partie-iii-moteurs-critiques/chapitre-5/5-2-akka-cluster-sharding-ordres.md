# 5.2. Akka Cluster et sharding des ordres

## Distribution des ordres : quand le cluster devient un cerveau collectif

Imaginez un instant un cerveau humain traitant des millions de décisions simultanément. Chaque neurone est spécialisé dans une tâche précise – reconnaître un visage, calculer une trajectoire, mémoriser un numéro – mais ils collaborent tous pour créer une intelligence supérieure. C'est exactement ce qu'Akka Cluster apporte aux systèmes de trading : une distribution intelligente des ordres où chaque nœud du cluster devient un spécialiste, mais où l'ensemble crée un système de trading cohérent et évolutif.

Dans les marchés financiers modernes, où les ordres arrivent à un rythme de millions par seconde, la capacité à distribuer cette charge de manière intelligente n'est pas un luxe – c'est une nécessité absolue.

### Les principes du sharding Akka

#### Pourquoi le sharding est essentiel

```scala
// Problème : concentration sur un seul nœud
class SingleNodeOrderProcessor extends Actor {
  // Tous les ordres arrivent ici - goulot d'étranglement !
  private var orderBook = OrderBook.empty

  def receive: Receive = {
    case order: Order =>
      // Un seul thread traite tout
      processOrder(order)
  }

  // Risques :
  // - Saturation CPU
  // - Mémoire limitée
  // - Point de défaillance unique
  // - Impossibilité de scale horizontalement
}
```

```scala
// Solution : distribution par sharding
object OrderSharding {

  // Fonction de hashage pour distribuer les ordres
  def extractEntityId: ShardRegion.ExtractEntityId = {
    case order: Order => (order.instrument.symbol, order)
    case msg @ ShardingEnvelope(instrument, _) => (instrument, msg)
  }

  // Fonction de sharding : détermine le shard
  def extractShardId: ShardRegion.ExtractShardId = {
    case Order(instrument, _, _) => (instrument.hashCode % numberOfShards).toString
    case ShardingEnvelope(instrument, _) => (instrument.hashCode % numberOfShards).toString
  }

  // Chaque instrument = un shard = un acteur spécialisé
  val numberOfShards = 100

  // Avantages :
  // - Distribution automatique de la charge
  // - Scale horizontal illimité
  // - Résilience : un nœud tombe, les autres continuent
  // - Cohérence : tous les ordres d'un instrument vont au même acteur
}
```

#### Mise en place du cluster Akka

```scala
// Configuration du cluster
object ClusterConfig {

  // Configuration pour le seed node
  val seedNodeConfig = ConfigFactory.parseString("""
    akka {
      actor {
        provider = "cluster"
        allow-java-serialization = off
      }
      cluster {
        seed-nodes = ["akka://trading-system@127.0.0.1:2551"]
        downing-provider-class = "akka.cluster.sbr.SplitBrainResolverProvider"
      }
      remote {
        artery {
          canonical.hostname = "127.0.0.1"
          canonical.port = 2551
        }
      }
    }
    """)

  // Configuration pour les autres nœuds
  def workerNodeConfig(port: Int) = ConfigFactory.parseString(s"""
    akka {
      actor.provider = "cluster"
      cluster.seed-nodes = ["akka://trading-system@127.0.0.1:2551"]
      remote.artery.canonical.port = $port
    }
    """)
}

// Démarrage du système de trading distribué
object TradingClusterBootstrap {

  def startCluster(): Unit = {
    // Nœud 1 : seed node
    val system1 = ActorSystem("trading-system", ClusterConfig.seedNodeConfig)
    startOrderSharding(system1)

    // Nœud 2 : worker node
    val system2 = ActorSystem("trading-system", ClusterConfig.workerNodeConfig(2552))
    startOrderSharding(system2)

    // Nœud 3 : worker node
    val system3 = ActorSystem("trading-system", ClusterConfig.workerNodeConfig(2553))
    startOrderSharding(system3)
  }

  private def startOrderSharding(system: ActorSystem): Unit = {
    ClusterSharding(system).start(
      typeName = "OrderBook",
      entityProps = Props[OrderBookActor](),
      settings = ClusterShardingSettings(system),
      extractEntityId = OrderSharding.extractEntityId,
      extractShardId = OrderSharding.extractShardId
    )
  }
}
```

### Acteurs shardés pour les carnets d'ordres

#### Acteur OrderBook shardé

```scala
// Acteur représentant un carnet d'ordres pour un instrument
class OrderBookActor extends PersistentActor with ActorLogging {

  // Persistance pour la récupération
  override def persistenceId: String = s"order-book-${self.path.name}"

  // État du carnet d'ordres
  private var orderBook = OrderBook.empty

  // Métriques de performance
  private var ordersProcessed = 0L
  private var lastProcessedTimestamp = System.nanoTime()

  def receiveCommand: Receive = {
    case order: Order =>
      log.debug(s"Processing order for ${order.instrument}: $order")

      val originalSender = sender()
      val startTime = System.nanoTime()

      // Validation de l'ordre
      OrderValidator.validate(order) match {
        case ValidOrder(validOrder) =>
          // Traitement de l'ordre
          val (updatedBook, result) = processOrder(validOrder)

          // Persistance de l'événement
          persist(OrderProcessed(order, result, Instant.now())) { event =>
            orderBook = updatedBook
            ordersProcessed += 1

            // Métriques
            recordMetrics(startTime)

            // Réponse au client
            originalSender ! result
          }

        case InvalidOrder(reason) =>
          log.warning(s"Invalid order: $reason")
          originalSender ! OrderRejected(order.id, reason)
      }

    case GetOrderBookSnapshot =>
      sender() ! OrderBookSnapshot(orderBook, ordersProcessed)

    case GetOrderStatus(orderId) =>
      val status = orderBook.getOrderStatus(orderId)
      sender() ! status
  }

  private def processOrder(order: Order): (OrderBook, OrderResult) = {
    order match {
      case marketOrder: MarketOrder =>
        val (updatedBook, trades) = orderBook.matchMarketOrder(marketOrder)
        (updatedBook, OrderFilled(trades))

      case limitOrder: LimitOrder =>
        val (updatedBook, orderId) = orderBook.addLimitOrder(limitOrder)
        (updatedBook, OrderAccepted(orderId))

      case cancelOrder: CancelOrder =>
        val updatedBook = orderBook.cancelOrder(cancelOrder.orderId)
        (updatedBook, OrderCancelled)
    }
  }

  private def recordMetrics(startTime: Long): Unit = {
    val processingTime = System.nanoTime() - startTime
    val throughput = ordersProcessed.toDouble / ((System.nanoTime() - lastProcessedTimestamp) / 1e9)

    // Publication des métriques
    Metrics.orderProcessingTime.record(processingTime, TimeUnit.NANOSECONDS)
    Metrics.orderThroughput.record(throughput)
  }

  // Récupération depuis les événements persistés
  def receiveRecover: Receive = {
    case OrderProcessed(order, result, _) =>
      val (updatedBook, _) = processOrder(order)
      orderBook = updatedBook
      ordersProcessed += 1
  }
}
```

#### Routage intelligent des ordres

```scala
// Routeur d'ordres vers les shards appropriés
class OrderRouter(shardRegion: ActorRef) extends Actor with ActorLogging {

  // Cache des localisations de shard pour optimisation
  private val shardLocations = mutable.Map[String, ActorRef]()

  def receive: Receive = {
    case order: Order =>
      val instrument = order.instrument.symbol
      val envelope = ShardingEnvelope(instrument, order)

      log.debug(s"Routing order for $instrument to shard region")
      shardRegion ! envelope

    case ShardingEnvelope(instrument, msg) =>
      // Envoi direct au shard approprié
      shardRegion ! ShardingEnvelope(instrument, msg)

    case GetShardLocation(instrument) =>
      // Demande de localisation pour debugging
      sender() ! ShardLocation(instrument, shardLocations.get(instrument))
  }
}

// Client pour soumettre des ordres
class TradingClient(shardRegion: ActorRef) {

  def submitOrder(order: Order): Future[OrderResult] = {
    import akka.pattern.ask
    import scala.concurrent.duration._

    val envelope = ShardingEnvelope(order.instrument.symbol, order)
    (shardRegion ? envelope)(30.seconds).mapTo[OrderResult]
  }

  def getOrderBook(instrument: Instrument): Future[OrderBookSnapshot] = {
    val envelope = ShardingEnvelope(instrument.symbol, GetOrderBookSnapshot)
    (shardRegion ? envelope)(5.seconds).mapTo[OrderBookSnapshot]
  }

  def cancelOrder(orderId: OrderId, instrument: Instrument): Future[OrderResult] = {
    val cancel = CancelOrder(orderId)
    val envelope = ShardingEnvelope(instrument.symbol, cancel)
    (shardRegion ? envelope)(10.seconds).mapTo[OrderResult]
  }
}
```

### Gestion de la cohérence dans un cluster distribué

#### Problèmes de cohérence et solutions

```scala
// Problème : lectures sales (dirty reads)
object ConsistencyIssues {

  // Exemple de problème : ordre ajouté mais pas encore visible
  class InconsistentOrderBook extends Actor {

    private var localOrderBook = OrderBook.empty
    private var pendingUpdates = List[Order]()

    def receive: Receive = {
      case AddOrder(order) =>
        // Mise à jour locale immédiate
        localOrderBook = localOrderBook.addOrder(order)
        // Mais la persistance est asynchrone...
        persistOrderAsync(order)

      case GetOrderBook =>
        // Retourne l'état local potentiellement incohérent
        sender() ! localOrderBook // DIRTY READ !
    }

    private def persistOrderAsync(order: Order): Unit = {
      // Persistance asynchrone qui peut échouer
      Future {
        database.save(order)
      }.onComplete {
        case Success(_) => // OK
        case Failure(e) => // Incohérence ! L'ordre est dans le livre mais pas en DB
      }
    }
  }
}

// Solution : Event Sourcing avec CQRS
object ConsistentOrderBook {

  // Write Side : commandes avec Event Sourcing
  class OrderBookWriter extends PersistentActor {

    override def persistenceId: String = s"order-book-writer-${self.path.name}"

    private var state = OrderBookState.empty

    def receiveCommand: Receive = {
      case AddOrder(order) =>
        val event = OrderAdded(order, Instant.now())
        persist(event) { evt =>
          state = state.applyEvent(evt)
          // Publication vers Read Side
          context.system.eventStream.publish(evt)
        }

      case RemoveOrder(orderId) =>
        if (state.containsOrder(orderId)) {
          val event = OrderRemoved(orderId, Instant.now())
          persist(event) { evt =>
            state = state.applyEvent(evt)
            context.system.eventStream.publish(evt)
          }
        }
    }
  }

  // Read Side : projections pour les requêtes
  class OrderBookReader extends Actor {

    private var readModel = OrderBookReadModel.empty

    override def preStart(): Unit = {
      // Souscription aux événements
      context.system.eventStream.subscribe(self, classOf[OrderBookEvent])
    }

    def receive: Receive = {
      case GetOrderBook =>
        // Retourne toujours un état cohérent
        sender() ! readModel

      case event: OrderBookEvent =>
        // Mise à jour de la projection
        readModel = readModel.applyEvent(event)
    }
  }
}
```

#### Gestion des rebalances de cluster

```scala
// Gestion des migrations de shards
class ShardRebalancingManager extends Actor with ActorLogging {

  private var shardMigrations = Map[ShardId, MigrationStatus]()

  def receive: Receive = {
    case ShardStarted(shardId) =>
      log.info(s"Shard $shardId started")
      shardMigrations += (shardId -> MigrationStatus.Started)

    case ShardReady(shardId) =>
      log.info(s"Shard $shardId ready for traffic")
      shardMigrations += (shardId -> MigrationStatus.Ready)

    case StartShardMigration(shardId, fromNode, toNode) =>
      log.info(s"Migrating shard $shardId from $fromNode to $toNode")
      shardMigrations += (shardId -> MigrationStatus.Migrating)

      // Arrêt du trafic vers l'ancien nœud
      gracefulShutdown(fromNode, shardId)

      // Transfert de l'état
      transferShardState(shardId, fromNode, toNode)

      // Redémarrage du trafic vers le nouveau nœud
      resumeTraffic(toNode, shardId)

    case ShardMigrationCompleted(shardId) =>
      log.info(s"Shard $shardId migration completed")
      shardMigrations += (shardId -> MigrationStatus.Completed)
  }

  private def gracefulShutdown(node: NodeId, shardId: ShardId): Unit = {
    // Arrêt progressif : finir les ordres en cours, rejeter les nouveaux
    // Buffer temporaire pour les nouveaux ordres
  }

  private def transferShardState(shardId: ShardId, fromNode: NodeId, toNode: NodeId): Unit = {
    // Transfert de l'état persisté (snapshots + événements récents)
    // Utilisation de Akka Persistence Query
  }
}
```

### Optimisations de performance

#### Cache distribué et local

```scala
// Cache multi-niveau pour les carnets d'ordres
class OrderBookCache extends Actor {

  // Cache L1 : local au nœud (Caffeine)
  private val localCache = Caffeine.newBuilder()
    .maximumSize(1000)
    .expireAfterWrite(30, TimeUnit.SECONDS)
    .build[String, OrderBookSnapshot]()

  // Cache L2 : distribué (Redis/ Hazelcast)
  private val distributedCache = DistributedCache.redis()

  def receive: Receive = {
    case GetCachedOrderBook(instrument) =>
      val key = s"orderbook:$instrument"

      // Stratégie cache : L1 -> L2 -> Source
      Option(localCache.getIfPresent(key)) match {
        case Some(snapshot) =>
          sender() ! snapshot

        case None =>
          distributedCache.get(key).foreach {
            case Some(snapshot) =>
              localCache.put(key, snapshot)
              sender() ! snapshot

            case None =>
              // Aller à la source (shard)
              fetchFromSource(instrument)
          }
      }

    case UpdateOrderBook(instrument, snapshot) =>
      val key = s"orderbook:$instrument"
      localCache.put(key, snapshot)
      distributedCache.put(key, snapshot)
  }

  private def fetchFromSource(instrument: Instrument): Unit = {
    // Requête au shard approprié
    val shardRegion = context.actorSelection("/user/order-books")
    val envelope = ShardingEnvelope(instrument.symbol, GetOrderBookSnapshot)
    shardRegion ! envelope
  }
}
```

#### Métriques et monitoring du cluster

```scala
// Métriques du sharding Akka
object ShardingMetrics {

  def registerMetrics(meterRegistry: MeterRegistry): Unit = {

    // Métriques de shard
    val activeShards = Gauge.builder("akka.sharding.active_shards")
      .description("Number of active shards")
      .register(meterRegistry)

    val entitiesPerShard = Histogram.builder("akka.sharding.entities_per_shard")
      .description("Number of entities per shard")
      .register(meterRegistry)

    // Métriques de migration
    val shardMigrations = Counter.builder("akka.sharding.migrations")
      .description("Number of shard migrations")
      .tag("status", "")
      .register(meterRegistry)

    val migrationDuration = Timer.builder("akka.sharding.migration_duration")
      .description("Time taken for shard migrations")
      .register(meterRegistry)

    // Métriques de messages
    val messagesPerSecond = Meter.builder("akka.sharding.messages_per_second")
      .description("Message throughput per shard")
      .register(meterRegistry)

    val messageProcessingTime = Timer.builder("akka.sharding.message_processing_time")
      .description("Time to process messages")
      .register(meterRegistry)
  }
}

// Dashboard de monitoring
object ClusterDashboard {

  def createDashboard(clusterMetrics: ClusterMetrics): String = {
    val unhealthyNodes = clusterMetrics.nodes.count(!_.healthy)

    s"""
    |Cluster Health Dashboard
    |========================
    |
    |Cluster Status: ${if (unhealthyNodes == 0) "HEALTHY" else "DEGRADED"}
    |Total Nodes: ${clusterMetrics.nodes.size}
    |Unhealthy Nodes: $unhealthyNodes
    |
    |Sharding Metrics:
    |  Active Shards: ${clusterMetrics.activeShards}
    |  Entities per Shard: ${clusterMetrics.avgEntitiesPerShard}
    |  Messages/sec: ${clusterMetrics.messagesPerSecond}
    |
    |Recent Events:
    |${clusterMetrics.recentEvents.take(10).mkString("\n")}
    |
    |Alerts:
    |${clusterMetrics.alerts.mkString("\n")}
    """.stripMargin
  }
}
```

### Gestion des pannes et reprise

#### Split-brain protection

```scala
// Configuration pour éviter le split-brain
object SplitBrainProtection {

  val splitBrainConfig = ConfigFactory.parseString("""
    akka.cluster {
      downing-provider-class = "akka.cluster.sbr.SplitBrainResolverProvider"

      split-brain-resolver {
        active-strategy = "keep-majority"
        keep-majority {
          role = "trading-node"
        }

        # Alternative strategies:
        # static-quorum {}
        # keep-oldest {}
        # down-all {}
      }
    }
    """)

  // Stratégies de résolution du split-brain :
  // - keep-majority : garde la majorité des nœuds
  // - static-quorum : nécessite un quorum minimum
  // - keep-oldest : garde les nœuds les plus anciens
  // - down-all : arrête tout en cas de split
}
```

#### Reprise automatique des acteurs

```scala
// Supervision et reprise des acteurs shardés
class OrderBookSupervisor extends Actor with ActorLogging {

  override def supervisorStrategy: SupervisorStrategy = {
    OneForOneStrategy(
      maxNrOfRetries = 10,
      withinTimeRange = 1.minute
    ) {
      case _: PersistenceException =>
        log.warning("Persistence failure, restarting actor")
        SupervisorStrategy.Restart

      case _: IllegalStateException =>
        log.error("Illegal state, stopping actor")
        SupervisorStrategy.Stop

      case _: Exception =>
        log.warning("Unexpected error, resuming actor")
        SupervisorStrategy.Resume
    }
  }

  def receive: Receive = {
    case props: Props =>
      // Création d'acteurs supervisés
      val actor = context.actorOf(props)
      sender() ! actor
  }
}

// Reprise depuis snapshot + événements
class ResilientOrderBookActor extends PersistentActor with Snapshotter {

  override def persistenceId: String = s"resilient-order-book-${self.path.name}"

  private var state = OrderBookState.empty
  private var eventsSinceSnapshot = 0

  override def preStart(): Unit = {
    // Récupération du dernier snapshot
    loadSnapshot()
  }

  def receiveCommand: Receive = {
    case order: Order =>
      val event = OrderReceived(order, Instant.now())
      persist(event) { evt =>
        state = state.applyEvent(evt)
        eventsSinceSnapshot += 1

        // Snapshot périodique
        if (eventsSinceSnapshot >= 100) {
          saveSnapshot(state)
          eventsSinceSnapshot = 0
        }

        sender() ! OrderProcessed
      }
  }

  def receiveRecover: Receive = {
    case SnapshotOffer(metadata, snapshot: OrderBookState) =>
      state = snapshot
      eventsSinceSnapshot = 0

    case event: OrderBookEvent =>
      state = state.applyEvent(event)
  }
}
```

Cette architecture de sharding permet aux systèmes de trading de distribuer des millions d'ordres par seconde tout en maintenant cohérence et résilience. Le prochain chapitre explorera l'exemple complet d'un moteur d'appariement en Scala.
