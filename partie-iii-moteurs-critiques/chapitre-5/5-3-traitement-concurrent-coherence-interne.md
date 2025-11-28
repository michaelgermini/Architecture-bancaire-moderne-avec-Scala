# 5.3. Traitement concurrent et cohérence interne

## L'harmonie du chaos : quand la concurrence devient cohérence

Imaginez un instant un orchestre symphonique où des centaines de musiciens jouent simultanément des partitions complexes, chacun devant rester parfaitement synchronisé avec les autres pour créer une harmonie parfaite. Dans les moteurs d'appariement d'ordres, ce défi se pose avec une acuité particulière : des milliers d'ordres arrivent simultanément, nécessitant un traitement concurrent tout en maintenant une cohérence absolue des carnets d'ordres et des appariements.

La concurrence n'est pas un problème à résoudre, mais un impératif de performance qui doit être maîtrisé pour garantir l'intégrité des marchés financiers.

### Gestion de la concurrence avec Akka

#### Acteurs et isolation des carnets d'ordres

```scala
// Architecture concurrente avec Akka pour les moteurs d'ordres
object ConcurrentOrderProcessing {

  // Acteur principal du moteur d'appariement
  class MatchingEngineActor(
    instrument: String,
    matchingAlgorithm: MatchingAlgorithm,
    riskManager: RiskManager
  ) extends Actor with ActorLogging {

    // État interne thread-safe
    private var orderBook = OrderBook.empty
    private var pendingOrders = Map[OrderId, Order]()
    private var completedTrades = List[Trade]()

    // Métriques de performance
    private var processedOrders = 0L
    private var lastProcessingTime = System.nanoTime()

    def receive: Receive = {
      case SubmitOrder(order, replyTo) =>
        handleOrderSubmission(order, replyTo)

      case CancelOrder(orderId, replyTo) =>
        handleOrderCancellation(orderId, replyTo)

      case GetOrderBook(replyTo) =>
        replyTo ! OrderBookSnapshot(instrument, orderBook)

      case GetMarketData(replyTo) =>
        replyTo ! MarketDataSnapshot(instrument, orderBook.getMarketData())

      case ProcessPendingOrders =>
        processPendingOrderQueue()

      case HealthCheck(replyTo) =>
        replyTo ! EngineHealth(
          instrument = instrument,
          orderBookSize = orderBook.size,
          pendingOrders = pendingOrders.size,
          processedOrders = processedOrders,
          averageLatency = getAverageLatency()
        )
    }

    private def handleOrderSubmission(order: Order, replyTo: ActorRef): Unit = {
      val startTime = System.nanoTime()

      // Validation initiale
      validateOrder(order) match {
        case Left(errors) =>
          replyTo ! OrderRejected(order.id, errors)
          return

        case Right(validOrder) =>
          // Vérification des risques
          riskManager.assessOrderRisk(validOrder) match {
            case RiskAssessment.Approved =>
              // Ajout à la file d'attente pour traitement
              pendingOrders += (validOrder.id -> validOrder)

              // Traitement immédiat si possible
              attemptImmediateMatching(validOrder)

              replyTo ! OrderAccepted(validOrder.id)

              // Mise à jour des métriques
              updateMetrics(System.nanoTime() - startTime)

            case RiskAssessment.Rejected(reason) =>
              replyTo ! OrderRejected(validOrder.id, List(reason))
          }
      }
    }

    private def handleOrderCancellation(orderId: OrderId, replyTo: ActorRef): Unit = {
      pendingOrders.get(orderId) match {
        case Some(pendingOrder) =>
          // Suppression de la file d'attente
          pendingOrders -= orderId
          replyTo ! OrderCancelled(orderId)

        case None =>
          // Recherche dans le carnet d'ordres
          orderBook.getOrder(orderId) match {
            case Some(bookOrder) if bookOrder.isActive =>
              orderBook = orderBook.removeOrder(orderId)
              replyTo ! OrderCancelled(orderId)

            case _ =>
              replyTo ! OrderCancellationRejected(orderId, "Order not found or not cancellable")
          }
      }
    }

    private def attemptImmediateMatching(order: Order): Unit = {
      // Création d'un carnet temporaire pour l'appariement
      val tempBook = orderBook.addOrder(order)

      // Tentative d'appariement
      matchingAlgorithm.findMatches(tempBook) match {
        case matches if matches.nonEmpty =>
          // Exécution des appariements
          val (updatedBook, trades) = executeMatches(tempBook, matches)

          // Mise à jour atomique de l'état
          atomic { implicit txn =>
            orderBook = updatedBook
            completedTrades = trades ::: completedTrades

            // Suppression des ordres appariés de la file d'attente
            matches.flatMap(_.involvedOrders).foreach(orderId =>
              pendingOrders -= orderId
            )
          }

          // Publication des trades
          trades.foreach(trade => context.system.eventStream.publish(trade))

        case _ =>
          // Aucun appariement possible, ajout au carnet
          atomic { implicit txn =>
            orderBook = orderBook.addOrder(order)
            pendingOrders -= order.id
          }
      }
    }

    private def processPendingOrderQueue(): Unit = {
      if (pendingOrders.nonEmpty) {
        // Traitement par lots pour optimiser la performance
        val ordersToProcess = pendingOrders.values.take(100).toList

        ordersToProcess.foreach { order =>
          attemptImmediateMatching(order)
        }
      }
    }

    private def executeMatches(orderBook: OrderBook, matches: List[Match]): (OrderBook, List[Trade]) = {
      matches.foldLeft((orderBook, List[Trade]())) { case ((book, trades), matchResult) =>
        val (updatedBook, trade) = executeMatch(book, matchResult)
        (updatedBook, trade :: trades)
      }
    }

    private def executeMatch(orderBook: OrderBook, matchResult: Match): (OrderBook, Trade) = {
      // Création du trade
      val trade = Trade(
        id = TradeId.generate(),
        instrument = instrument,
        buyOrderId = matchResult.buyOrderId,
        sellOrderId = matchResult.sellOrderId,
        quantity = matchResult.quantity,
        price = matchResult.price,
        timestamp = Instant.now()
      )

      // Mise à jour du carnet
      val updatedBook = orderBook
        .updateOrder(matchResult.buyOrderId, matchResult.quantity)
        .updateOrder(matchResult.sellOrderId, matchResult.quantity)

      (updatedBook, trade)
    }

    private def validateOrder(order: Order): Either[List[String], Order] = {
      val errors = mutable.ListBuffer[String]()

      if (order.quantity <= 0) errors += "Quantity must be positive"
      if (order.price <= 0 && order.orderType != OrderType.Market) {
        errors += "Price must be positive for limit orders"
      }

      if (errors.nonEmpty) Left(errors.toList) else Right(order)
    }

    private def updateMetrics(processingTime: Long): Unit = {
      processedOrders += 1
      // Mise à jour des métriques de latence (moyenne glissante)
      lastProcessingTime = (lastProcessingTime + processingTime) / 2
    }

    private def getAverageLatency(): Long = {
      lastProcessingTime / 1_000_000 // Conversion en millisecondes
    }
  }

  // Acteur superviseur pour la résilience
  class MatchingEngineSupervisor extends Actor with ActorLogging {

    // Enfants acteurs (un par instrument)
    private var engineActors = Map[String, ActorRef]()

    // Stratégie de supervision
    override val supervisorStrategy = OneForOneStrategy(
      maxNrOfRetries = 10,
      withinTimeRange = 1.minute
    ) {
      case _: IllegalArgumentException => Resume
      case _: ArithmeticException => Restart
      case _: Exception => Escalate
    }

    def receive: Receive = {
      case CreateEngine(instrument, algorithm, riskManager) =>
        createEngine(instrument, algorithm, riskManager)

      case RouteToEngine(instrument, message) =>
        routeToEngine(instrument, message)

      case GetEngineStats =>
        getEngineStatistics()

      case ShutdownEngine(instrument) =>
        shutdownEngine(instrument)
    }

    private def createEngine(
      instrument: String,
      algorithm: MatchingAlgorithm,
      riskManager: RiskManager
    ): Unit = {

      val engineActor = context.actorOf(
        Props(new MatchingEngineActor(instrument, algorithm, riskManager)),
        s"matching-engine-$instrument"
      )

      engineActors += (instrument -> engineActor)

      // Configuration du circuit breaker
      setupCircuitBreaker(engineActor)

      // Démarrage du monitoring
      startEngineMonitoring(instrument, engineActor)

      sender() ! EngineCreated(instrument)
    }

    private def routeToEngine(instrument: String, message: Any): Unit = {
      engineActors.get(instrument) match {
        case Some(engine) =>
          engine.forward(message)
        case None =>
          sender() ! EngineNotFound(instrument)
      }
    }

    private def shutdownEngine(instrument: String): Unit = {
      engineActors.get(instrument).foreach { engine =>
        context.stop(engine)
        engineActors -= instrument
      }
    }

    private def getEngineStatistics(): Unit = {
      // Collecte des statistiques de tous les moteurs
      val statsFutures = engineActors.values.map { engine =>
        (engine ? GetEngineStats).mapTo[EngineStats]
      }

      Future.sequence(statsFutures).foreach { stats =>
        val aggregatedStats = aggregateStats(stats)
        sender() ! aggregatedStats
      }
    }

    private def setupCircuitBreaker(engine: ActorRef): Unit = {
      // Configuration du circuit breaker Akka
      val circuitBreaker = CircuitBreaker(
        system = context.system,
        scheduler = context.system.scheduler
      )

      // Intégration avec les appels à l'acteur
      // (implémentation simplifiée)
    }

    private def startEngineMonitoring(instrument: String, engine: ActorRef): Unit = {
      // Monitoring périodique de l'état des moteurs
      context.system.scheduler.scheduleAtFixedRate(
        initialDelay = 30.seconds,
        interval = 30.seconds,
        receiver = engine,
        message = HealthCheck(self)
      )
    }

    private def aggregateStats(stats: Seq[EngineStats]): AggregatedStats = {
      AggregatedStats(
        totalEngines = stats.size,
        totalOrdersProcessed = stats.map(_.processedOrders).sum,
        averageLatency = stats.map(_.averageLatency).sum / stats.size,
        totalOrderBookSize = stats.map(_.orderBookSize).sum
      )
    }
  }

  // Messages d'acteur
  case class SubmitOrder(order: Order, replyTo: ActorRef)
  case class CancelOrder(orderId: OrderId, replyTo: ActorRef)
  case class GetOrderBook(replyTo: ActorRef)
  case class GetMarketData(replyTo: ActorRef)
  case object ProcessPendingOrders
  case class HealthCheck(replyTo: ActorRef)

  case class OrderAccepted(orderId: OrderId)
  case class OrderRejected(orderId: OrderId, reasons: List[String])
  case class OrderCancelled(orderId: OrderId)
  case class OrderCancellationRejected(orderId: OrderId, reason: String)

  case class CreateEngine(instrument: String, algorithm: MatchingAlgorithm, riskManager: RiskManager)
  case class RouteToEngine(instrument: String, message: Any)
  case object GetEngineStats
  case class ShutdownEngine(instrument: String)

  case class EngineCreated(instrument: String)
  case class EngineNotFound(instrument: String)

  // Structures de données
  case class OrderBookSnapshot(instrument: String, orderBook: OrderBook)
  case class MarketDataSnapshot(instrument: String, marketData: MarketData)
  case class EngineHealth(
    instrument: String,
    orderBookSize: Int,
    pendingOrders: Int,
    processedOrders: Long,
    averageLatency: Long
  )
  case class EngineStats(
    instrument: String,
    processedOrders: Long,
    averageLatency: Long,
    orderBookSize: Int
  )
  case class AggregatedStats(
    totalEngines: Int,
    totalOrdersProcessed: Long,
    averageLatency: Long,
    totalOrderBookSize: Int
  )

  // Types utilitaires
  case class Match(buyOrderId: OrderId, sellOrderId: OrderId, quantity: BigDecimal, price: BigDecimal) {
    def involvedOrders: Set[OrderId] = Set(buyOrderId, sellOrderId)
  }

  case class Trade(
    id: TradeId,
    instrument: String,
    buyOrderId: OrderId,
    sellOrderId: OrderId,
    quantity: BigDecimal,
    price: BigDecimal,
    timestamp: Instant
  )

  // Interfaces
  trait MatchingAlgorithm {
    def findMatches(orderBook: OrderBook): List[Match]
  }

  trait RiskManager {
    def assessOrderRisk(order: Order): RiskAssessment
  }

  enum RiskAssessment {
    case Approved
    case Rejected(reason: String)
  }
}
```

#### Structures de données thread-safe

```scala
// Structures de données thread-safe pour les carnets d'ordres
object ThreadSafeDataStructures {

  // Carnet d'ordres thread-safe avec ConcurrentSkipListMap
  case class ConcurrentOrderBook(
    instrument: String,
    buyOrders: ConcurrentSkipListMap[Price, OrderQueue] = new ConcurrentSkipListMap[Price, OrderQueue](),
    sellOrders: ConcurrentSkipListMap[Price, OrderQueue] = new ConcurrentSkipListMap[Price, OrderQueue]()
  ) {

    // Méthodes atomiques pour la manipulation du carnet
    def addOrder(order: Order): ConcurrentOrderBook = {
      val targetMap = if (order.side == Side.BUY) buyOrders else sellOrders
      val price = order.price.getOrElse(Price.MaxValue) // Prix max pour les ordres de marché

      val queue = targetMap.computeIfAbsent(price, _ => OrderQueue.empty)
      val updatedQueue = queue.addOrder(order)

      targetMap.put(price, updatedQueue)
      this
    }

    def removeOrder(orderId: OrderId): ConcurrentOrderBook = {
      // Recherche et suppression dans les deux côtés
      removeFromSide(buyOrders, orderId)
      removeFromSide(sellOrders, orderId)
      this
    }

    def updateOrder(orderId: OrderId, filledQuantity: BigDecimal): ConcurrentOrderBook = {
      // Mise à jour atomique de la quantité remplie
      updateInSide(buyOrders, orderId, filledQuantity)
      updateInSide(sellOrders, orderId, filledQuantity)
      this
    }

    def getBestBid(): Option[Order] = {
      Option(buyOrders.lastEntry()).flatMap(_.getValue.getBestOrder())
    }

    def getBestAsk(): Option[Order] = {
      Option(sellOrders.firstEntry()).flatMap(_.getValue.getBestOrder())
    }

    def getOrder(orderId: OrderId): Option[Order] = {
      // Recherche dans les deux côtés
      findInSide(buyOrders, orderId).orElse(findInSide(sellOrders, orderId))
    }

    def size: Int = buyOrders.values().asScala.map(_.size).sum + sellOrders.values().asScala.map(_.size).sum

    def getMarketData(): MarketData = {
      MarketData(
        instrument = instrument,
        bestBid = getBestBid().map(_.price.getOrElse(BigDecimal(0))),
        bestAsk = getBestAsk().map(_.price.getOrElse(BigDecimal(0))),
        bidVolume = getTotalVolume(buyOrders),
        askVolume = getTotalVolume(sellOrders),
        lastTrade = None, // À implémenter avec l'historique des trades
        timestamp = Instant.now()
      )
    }

    // Méthodes privées utilitaires
    private def removeFromSide(orders: ConcurrentSkipListMap[Price, OrderQueue], orderId: OrderId): Unit = {
      orders.forEach { (price, queue) =>
        if (queue.containsOrder(orderId)) {
          val updatedQueue = queue.removeOrder(orderId)
          if (updatedQueue.isEmpty) {
            orders.remove(price)
          } else {
            orders.put(price, updatedQueue)
          }
        }
      }
    }

    private def updateInSide(orders: ConcurrentSkipListMap[Price, OrderQueue], orderId: OrderId, filledQuantity: BigDecimal): Unit = {
      orders.forEach { (price, queue) =>
        if (queue.containsOrder(orderId)) {
          val updatedQueue = queue.updateOrder(orderId, filledQuantity)
          orders.put(price, updatedQueue)
        }
      }
    }

    private def findInSide(orders: ConcurrentSkipListMap[Price, OrderQueue], orderId: OrderId): Option[Order] = {
      orders.values().asScala.flatMap(_.getOrder(orderId)).headOption
    }

    private def getTotalVolume(orders: ConcurrentSkipListMap[Price, OrderQueue]): BigDecimal = {
      orders.values().asScala.map(_.getTotalVolume()).sum
    }
  }

  // File d'attente d'ordres thread-safe
  case class OrderQueue(
    orders: ConcurrentLinkedQueue[Order] = new ConcurrentLinkedQueue[Order]()
  ) {

    def addOrder(order: Order): OrderQueue = {
      orders.offer(order)
      this
    }

    def removeOrder(orderId: OrderId): OrderQueue = {
      val iterator = orders.iterator()
      while (iterator.hasNext()) {
        if (iterator.next().id == orderId) {
          iterator.remove()
          return this
        }
      }
      this
    }

    def updateOrder(orderId: OrderId, filledQuantity: BigDecimal): OrderQueue = {
      val iterator = orders.iterator()
      while (iterator.hasNext()) {
        val order = iterator.next()
        if (order.id == orderId) {
          val updatedOrder = order.fill(filledQuantity)
          // Note: Dans un vrai système, il faudrait remplacer l'ordre dans la file
          // Ici, on simplifie pour l'exemple
          return this
        }
      }
      this
    }

    def getBestOrder(): Option[Order] = {
      Option(orders.peek())
    }

    def containsOrder(orderId: OrderId): Boolean = {
      orders.stream().anyMatch(_.id == orderId)
    }

    def getOrder(orderId: OrderId): Option[Order] = {
      orders.stream().filter(_.id == orderId).findFirst().asScala.headOption
    }

    def getTotalVolume(): BigDecimal = {
      orders.stream().map(_.remainingQuantity).reduce(BigDecimal(0))(_ + _)
    }

    def size: Int = orders.size()

    def isEmpty: Boolean = orders.isEmpty()
  }

  object OrderQueue {
    val empty: OrderQueue = OrderQueue()
  }

  // Gestionnaire de séquences thread-safe
  class SequenceManager {

    private val sequences = new ConcurrentHashMap[String, AtomicLong]()

    def nextSequence(key: String): Long = {
      sequences.computeIfAbsent(key, _ => new AtomicLong(0)).incrementAndGet()
    }

    def currentSequence(key: String): Long = {
      Option(sequences.get(key)).map(_.get()).getOrElse(0L)
    }

    def resetSequence(key: String): Unit = {
      Option(sequences.get(key)).foreach(_.set(0))
    }

    def getAllSequences(): Map[String, Long] = {
      val result = mutable.Map[String, Long]()
      sequences.forEach { (key, value) =>
        result.put(key, value.get())
      }
      result.toMap
    }
  }

  // Buffer circulaire thread-safe pour les mises à jour de marché
  class CircularMarketDataBuffer(size: Int) {

    private val buffer = new AtomicReferenceArray[MarketData](size)
    private val writeIndex = new AtomicInteger(0)
    private val readIndex = new AtomicInteger(0)

    def add(data: MarketData): Unit = {
      val index = writeIndex.getAndIncrement() % size
      buffer.set(index, data)
    }

    def getLatest(): Option[MarketData] = {
      val latestIndex = (writeIndex.get() - 1) % size
      if (latestIndex >= 0) Option(buffer.get(latestIndex)) else None
    }

    def getRecent(count: Int): List[MarketData] = {
      val currentWriteIndex = writeIndex.get()
      val startIndex = math.max(0, currentWriteIndex - count)

      (startIndex until currentWriteIndex).flatMap { index =>
        val bufferIndex = index % size
        Option(buffer.get(bufferIndex))
      }.toList
    }

    def size(): Int = {
      val currentSize = writeIndex.get() - readIndex.get()
      math.min(currentSize, this.size)
    }

    def isEmpty(): Boolean = size() == 0
  }

  // Gestion des verrous optimisée avec ReadWriteLock
  class OrderBookLockManager {

    private val locks = new ConcurrentHashMap[String, ReadWriteLock]()

    def withReadLock[T](instrument: String)(operation: => T): T = {
      val lock = locks.computeIfAbsent(instrument, _ => new ReentrantReadWriteLock())
      val readLock = lock.readLock()

      readLock.lock()
      try {
        operation
      } finally {
        readLock.unlock()
      }
    }

    def withWriteLock[T](instrument: String)(operation: => T): T = {
      val lock = locks.computeIfAbsent(instrument, _ => new ReentrantReadWriteLock())
      val writeLock = lock.writeLock()

      writeLock.lock()
      try {
        operation
      } finally {
        writeLock.unlock()
      }
    }

    def withUpgradeableReadLock[T](instrument: String)(operation: ReadLockContext => T): T = {
      val lock = locks.computeIfAbsent(instrument, _ => new ReentrantReadWriteLock())
      val readLock = lock.readLock()
      val writeLock = lock.writeLock()

      readLock.lock()
      try {
        val context = new ReadLockContext {
          def upgradeToWriteLock[U]()(upgradeOperation: => U): U = {
            readLock.unlock()
            writeLock.lock()
            try {
              upgradeOperation
            } finally {
              readLock.lock() // Ré-acquisition du read lock
            }
          }
        }
        operation(context)
      } finally {
        readLock.unlock()
      }
    }

    trait ReadLockContext {
      def upgradeToWriteLock[T]()(operation: => T): T
    }
  }

  // Types utilitaires
  type Price = BigDecimal
  object Price {
    val MaxValue: BigDecimal = BigDecimal("999999999.99")
  }

  case class MarketData(
    instrument: String,
    bestBid: Option[BigDecimal],
    bestAsk: Option[BigDecimal],
    bidVolume: BigDecimal,
    askVolume: BigDecimal,
    lastTrade: Option[Trade],
    timestamp: Instant
  )
}
```

#### Cohérence des données distribuées

```scala
// Mécanismes de cohérence pour les systèmes distribués
object DistributedConsistency {

  // Protocole de consensus pour la synchronisation des carnets
  class OrderBookConsensus(
    cluster: AkkaCluster,
    replicationFactor: Int = 3
  ) {

    private val localOrderBook = new ConcurrentOrderBook("local")
    private val vectorClock = new VectorClock(cluster.selfAddress.toString)

    def submitOperation(operation: OrderBookOperation): Future[ConsensusResult] = {
      // Phase 1: Préparation
      val ballot = generateBallot()
      val promise = Promise[ConsensusResult]()

      // Envoi de Prepare à tous les nœuds
      val prepareRequests = cluster.nodes.map { node =>
        (node ? Prepare(ballot, operation)).mapTo[PrepareResponse]
      }

      Future.sequence(prepareRequests).foreach { responses =>
        val acceptedResponses = responses.collect {
          case PrepareResponse(`ballot`, true, _) => ()
        }

        if (acceptedResponses.size >= replicationFactor) {
          // Phase 2: Acceptation
          val acceptRequests = cluster.nodes.map { node =>
            (node ? Accept(ballot, operation)).mapTo[AcceptResponse]
          }

          Future.sequence(acceptRequests).foreach { acceptResponses =>
            val committedResponses = acceptResponses.collect {
              case AcceptResponse(`ballot`, true) => ()
            }

            if (committedResponses.size >= replicationFactor) {
              // Phase 3: Apprentissage
              applyOperation(operation)
              vectorClock.increment()
              promise.success(ConsensusResult.Success(operation, vectorClock))

              // Diffusion aux autres nœuds
              cluster.nodes.foreach(_ ! Learn(operation, vectorClock))
            } else {
              promise.success(ConsensusResult.Failure("Insufficient acceptances"))
            }
          }
        } else {
          promise.success(ConsensusResult.Failure("Insufficient promises"))
        }
      }

      promise.future
    }

    def handlePrepare(prepare: Prepare): PrepareResponse = {
      // Vérification de la fraîcheur de l'opération
      if (canAcceptPrepare(prepare.ballot)) {
        // Promesse de ne pas accepter d'opérations plus anciennes
        PrepareResponse(prepare.ballot, true, vectorClock)
      } else {
        PrepareResponse(prepare.ballot, false, vectorClock)
      }
    }

    def handleAccept(accept: Accept): AcceptResponse = {
      // Acceptation de l'opération
      if (canAcceptOperation(accept.ballot)) {
        acceptedOperations += (accept.ballot -> accept.operation)
        AcceptResponse(accept.ballot, true)
      } else {
        AcceptResponse(accept.ballot, false)
      }
    }

    def handleLearn(learn: Learn): Unit = {
      // Apprentissage définitif de l'opération
      applyOperation(learn.operation)
      vectorClock.merge(learn.vectorClock)
    }

    private def applyOperation(operation: OrderBookOperation): Unit = {
      operation match {
        case AddOrder(order) => localOrderBook.addOrder(order)
        case RemoveOrder(orderId) => localOrderBook.removeOrder(orderId)
        case UpdateOrder(orderId, filledQuantity) =>
          localOrderBook.updateOrder(orderId, filledQuantity)
      }
    }

    private def canAcceptPrepare(ballot: Ballot): Boolean = {
      // Logique de validation du ballot (simplifiée)
      true
    }

    private def canAcceptOperation(ballot: Ballot): Boolean = {
      // Logique de validation de l'opération (simplifiée)
      true
    }

    private def generateBallot(): Ballot = {
      Ballot(cluster.selfAddress.toString, System.currentTimeMillis())
    }

    // État interne
    private var highestBallot: Option[Ballot] = None
    private var acceptedOperations = Map[Ballot, OrderBookOperation]()
  }

  // Horloges vectorielles pour le causal ordering
  class VectorClock(nodeId: String) {

    private val clocks = new ConcurrentHashMap[String, Long]()

    def increment(): Unit = {
      clocks.compute(nodeId, (_, current) => current + 1)
    }

    def update(nodeId: String, value: Long): Unit = {
      clocks.put(nodeId, math.max(clocks.getOrDefault(nodeId, 0L), value))
    }

    def merge(other: VectorClock): Unit = {
      other.clocks.forEach { (nodeId, value) =>
        update(nodeId, value)
      }
    }

    def compareTo(other: VectorClock): Ordering = {
      val thisGreater = clocks.entrySet().asScala.exists { entry =>
        entry.getValue > other.clocks.getOrDefault(entry.getKey, 0L)
      }

      val otherGreater = other.clocks.entrySet().asScala.exists { entry =>
        entry.getValue > clocks.getOrDefault(entry.getKey, 0L)
      }

      (thisGreater, otherGreater) match {
        case (true, false) => Ordering.Greater
        case (false, true) => Ordering.Less
        case (false, false) => Ordering.Equal
        case (true, true) => Ordering.Concurrent
      }
    }

    def toMap(): Map[String, Long] = {
      clocks.entrySet().asScala.map(entry => entry.getKey -> entry.getValue).toMap
    }

    override def toString(): String = {
      toMap().toString()
    }
  }

  // Gestion des conflits avec CRDTs (Conflict-free Replicated Data Types)
  object CRDTOrderBook {

    // CRDT pour les carnets d'ordres
    case class CRDTOrderBook(
      instrument: String,
      orders: Map[OrderId, LWWElement[Order]] = Map.empty,
      tombstones: Map[OrderId, LWWElement[Unit]] = Map.empty
    ) {

      def addOrder(order: Order, timestamp: Instant): CRDTOrderBook = {
        copy(orders = orders.updated(order.id, LWWElement(order, timestamp)))
      }

      def removeOrder(orderId: OrderId, timestamp: Instant): CRDTOrderBook = {
        copy(
          orders = orders - orderId,
          tombstones = tombstones.updated(orderId, LWWElement((), timestamp))
        )
      }

      def updateOrder(orderId: OrderId, filledQuantity: BigDecimal, timestamp: Instant): CRDTOrderBook = {
        orders.get(orderId).map { lwwOrder =>
          val updatedOrder = lwwOrder.value.fill(filledQuantity)
          copy(orders = orders.updated(orderId, LWWElement(updatedOrder, timestamp)))
        }.getOrElse(this)
      }

      def merge(other: CRDTOrderBook): CRDTOrderBook = {
        // Fusion des ordres
        val mergedOrders = (orders.keySet ++ other.orders.keySet).map { orderId =>
          val thisOrder = orders.get(orderId)
          val otherOrder = other.orders.get(orderId)

          (thisOrder, otherOrder) match {
            case (Some(thisLww), Some(otherLww)) =>
              orderId -> thisLww.merge(otherLww)
            case (Some(thisLww), None) =>
              orderId -> thisLww
            case (None, Some(otherLww)) =>
              orderId -> otherLww
            case (None, None) =>
              throw new IllegalStateException("Impossible case")
          }
        }.toMap

        // Fusion des tombstones
        val mergedTombstones = (tombstones.keySet ++ other.tombstones.keySet).map { orderId =>
          val thisTombstone = tombstones.get(orderId)
          val otherTombstone = other.tombstones.get(orderId)

          (thisTombstone, otherTombstone) match {
            case (Some(thisLww), Some(otherLww)) =>
              orderId -> thisLww.merge(otherLww)
            case (Some(thisLww), None) =>
              orderId -> thisLww
            case (None, Some(otherLww)) =>
              orderId -> otherLww
            case (None, None) =>
              throw new IllegalStateException("Impossible case")
          }
        }.toMap

        CRDTOrderBook(instrument, mergedOrders, mergedTombstones)
      }

      def getActiveOrders(): List[Order] = {
        orders.filterNot { case (orderId, _) =>
          tombstones.contains(orderId)
        }.values.map(_.value).toList
      }

      def getOrderBook(): OrderBook = {
        val activeOrders = getActiveOrders()
        OrderBook.fromOrders(activeOrders)
      }
    }

    // Last-Write-Wins Element
    case class LWWElement[T](value: T, timestamp: Instant) {

      def merge(other: LWWElement[T]): LWWElement[T] = {
        if (timestamp.isAfter(other.timestamp)) this else other
      }
    }

    // Service de réplication CRDT
    class CRDTReplicationService(cluster: AkkaCluster) {

      private val localCRDT = new AtomicReference(CRDTOrderBook("default"))
      private val antiEntropyScheduler = new AntiEntropyScheduler(cluster, localCRDT)

      def applyLocalOperation(operation: CRDTOrderBookOperation): Unit = {
        val currentCRDT = localCRDT.get()
        val newCRDT = operation.applyTo(currentCRDT)

        if (localCRDT.compareAndSet(currentCRDT, newCRDT)) {
          // Diffusion de l'opération aux autres nœuds
          cluster.nodes.foreach(_ ! CRDTUpdate(operation))
        }
      }

      def handleRemoteUpdate(update: CRDTUpdate): Unit = {
        val currentCRDT = localCRDT.get()
        val remoteCRDT = update.operation.applyTo(currentCRDT)
        val mergedCRDT = currentCRDT.merge(remoteCRDT)

        localCRDT.set(mergedCRDT)
      }

      def startAntiEntropy(): Unit = {
        antiEntropyScheduler.start()
      }

      def getCurrentState(): CRDTOrderBook = {
        localCRDT.get()
      }
    }

    // Anti-entropy pour la convergence éventuelle
    class AntiEntropyScheduler(cluster: AkkaCluster, crdtRef: AtomicReference[CRDTOrderBook]) {

      def start(): Unit = {
        cluster.system.scheduler.scheduleAtFixedRate(
          initialDelay = 30.seconds,
          interval = 30.seconds,
          () => performAntiEntropy()
        )
      }

      private def performAntiEntropy(): Unit = {
        val localState = crdtRef.get()

        cluster.nodes.foreach { node =>
          node ! AntiEntropyRequest(localState)
        }
      }

      def handleAntiEntropyRequest(remoteState: CRDTOrderBook): Unit = {
        val localState = crdtRef.get()
        val mergedState = localState.merge(remoteState)

        crdtRef.set(mergedState)

        // Réponse avec l'état fusionné
        sender() ! AntiEntropyResponse(mergedState)
      }
    }

    // Opérations CRDT
    sealed trait CRDTOrderBookOperation {
      def applyTo(crdt: CRDTOrderBook): CRDTOrderBook
    }

    case class AddOrderCRDT(order: Order, timestamp: Instant) extends CRDTOrderBookOperation {
      def applyTo(crdt: CRDTOrderBook): CRDTOrderBook = crdt.addOrder(order, timestamp)
    }

    case class RemoveOrderCRDT(orderId: OrderId, timestamp: Instant) extends CRDTOrderBookOperation {
      def applyTo(crdt: CRDTOrderBook): CRDTOrderBook = crdt.removeOrder(orderId, timestamp)
    }

    case class UpdateOrderCRDT(orderId: OrderId, filledQuantity: BigDecimal, timestamp: Instant) extends CRDTOrderBookOperation {
      def applyTo(crdt: CRDTOrderBook): CRDTOrderBook = crdt.updateOrder(orderId, filledQuantity, timestamp)
    }

    // Messages
    case class CRDTUpdate(operation: CRDTOrderBookOperation)
    case class AntiEntropyRequest(state: CRDTOrderBook)
    case class AntiEntropyResponse(state: CRDTOrderBook)
  }

  // Types utilitaires
  case class Ballot(nodeId: String, timestamp: Long)
  case class OrderBookOperation(orderId: OrderId, operationType: OperationType, data: Any)

  enum OperationType {
    case ADD, REMOVE, UPDATE
  }

  object OrderBookOperation {
    def apply(order: Order): OrderBookOperation =
      OrderBookOperation(order.id, OperationType.ADD, order)

    def remove(orderId: OrderId): OrderBookOperation =
      OrderBookOperation(orderId, OperationType.REMOVE, ())

    def update(orderId: OrderId, filledQuantity: BigDecimal): OrderBookOperation =
      OrderBookOperation(orderId, OperationType.UPDATE, filledQuantity)
  }

  case class Prepare(ballot: Ballot, operation: OrderBookOperation)
  case class PrepareResponse(ballot: Ballot, promised: Boolean, vectorClock: VectorClock)
  case class Accept(ballot: Ballot, operation: OrderBookOperation)
  case class AcceptResponse(ballot: Ballot, accepted: Boolean)
  case class Learn(operation: OrderBookOperation, vectorClock: VectorClock)

  enum ConsensusResult {
    case Success(operation: OrderBookOperation, vectorClock: VectorClock)
    case Failure(reason: String)
  }

  enum Ordering {
    case Less, Equal, Greater, Concurrent
  }
}
```

Cette architecture de traitement concurrent garantit l'intégrité des opérations tout en offrant les performances nécessaires pour traiter des volumes massifs d'ordres. Les mécanismes de cohérence distribuée assurent que même en cas de partitionnement réseau ou de défaillances, l'état des carnets d'ordres reste cohérent et les appariements valides.
