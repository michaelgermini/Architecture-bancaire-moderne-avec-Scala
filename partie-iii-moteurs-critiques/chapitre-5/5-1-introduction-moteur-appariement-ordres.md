# 5.1. Introduction au moteur d'appariement d'ordres

## Le cœur battant des marchés : quand les ordres deviennent transactions

Imaginez un instant le ballet frénétique d'une salle de marché où des milliers d'ordres d'achat et de vente se croisent à chaque seconde, donnant naissance aux transactions qui font vivre l'économie mondiale. Au centre de cette danse complexe se trouve le **moteur d'appariement d'ordres** : un système algorithmique sophistiqué qui transforme les intentions de négociation en transactions définitives.

Dans les marchés financiers modernes, ce moteur n'est pas seulement un composant technique : c'est le gardien de l'intégrité du marché, l'arbitre impartial qui applique les règles de priorité temporelle et de prix, garantissant que chaque ordre reçoit le traitement le plus favorable possible.

### Principes fondamentaux de l'appariement d'ordres

#### Types d'ordres et mécanismes d'appariement

```scala
// Modèle de données pour les ordres financiers
object OrderModel {

  // Types d'instruments
  sealed trait FinancialInstrument {
    def symbol: String
    def exchange: Exchange
  }

  case class Equity(symbol: String, exchange: Exchange, currency: Currency) extends FinancialInstrument
  case class Bond(symbol: String, exchange: Exchange, faceValue: BigDecimal) extends FinancialInstrument
  case class Derivative(symbol: String, exchange: Exchange, underlying: String) extends FinancialInstrument

  // Types d'ordres
  sealed trait OrderType {
    def timeInForce: TimeInForce
  }

  case class MarketOrder(
    side: Side,
    quantity: BigDecimal,
    timeInForce: TimeInForce = TimeInForce.DAY
  ) extends OrderType

  case class LimitOrder(
    side: Side,
    quantity: BigDecimal,
    price: BigDecimal,
    timeInForce: TimeInForce = TimeInForce.DAY
  ) extends OrderType

  case class StopOrder(
    side: Side,
    quantity: BigDecimal,
    stopPrice: BigDecimal,
    timeInForce: TimeInForce = TimeInForce.GTC
  ) extends OrderType

  case class StopLimitOrder(
    side: Side,
    quantity: BigDecimal,
    stopPrice: BigDecimal,
    limitPrice: BigDecimal,
    timeInForce: TimeInForce = TimeInForce.GTC
  ) extends OrderType

  // Durée de validité des ordres
  enum TimeInForce {
    case DAY, GTC, IOC, FOK, GTD
  }

  // Sens de l'ordre
  enum Side {
    case BUY, SELL
  }

  // État des ordres
  enum OrderStatus {
    case NEW, PARTIALLY_FILLED, FILLED, CANCELLED, EXPIRED, REJECTED
  }

  // Structure complète d'un ordre
  case class Order(
    id: OrderId,
    clientId: ClientId,
    instrument: FinancialInstrument,
    orderType: OrderType,
    status: OrderStatus = OrderStatus.NEW,
    timestamp: Instant = Instant.now(),
    filledQuantity: BigDecimal = 0,
    remainingQuantity: BigDecimal,
    averagePrice: Option[BigDecimal] = None,
    executions: List[Execution] = List.empty
  ) {

    def isActive: Boolean = status match {
      case OrderStatus.NEW | OrderStatus.PARTIALLY_FILLED => true
      case _ => false
    }

    def isCompleted: Boolean = status == OrderStatus.FILLED || status == OrderStatus.CANCELLED

    def fill(execution: Execution): Order = {
      val newFilledQuantity = filledQuantity + execution.quantity
      val newRemainingQuantity = remainingQuantity - execution.quantity
      val newAveragePrice = calculateAveragePrice(executions :+ execution)
      val newStatus = if (newRemainingQuantity <= 0) OrderStatus.FILLED else OrderStatus.PARTIALLY_FILLED

      copy(
        status = newStatus,
        filledQuantity = newFilledQuantity,
        remainingQuantity = newRemainingQuantity,
        averagePrice = Some(newAveragePrice),
        executions = executions :+ execution
      )
    }

    private def calculateAveragePrice(executions: List[Execution]): BigDecimal = {
      val totalValue = executions.map(e => e.price * e.quantity).sum
      val totalQuantity = executions.map(_.quantity).sum
      totalValue / totalQuantity
    }
  }

  // Exécution d'un ordre
  case class Execution(
    id: ExecutionId,
    timestamp: Instant,
    quantity: BigDecimal,
    price: BigDecimal,
    contraOrderId: OrderId,
    executionType: ExecutionType
  )

  enum ExecutionType {
    case MATCH, PARTIAL_FILL, COMPLETE_FILL
  }

  // Identifiants
  case class OrderId(value: String)
  case class ClientId(value: String)
  case class ExecutionId(value: String)
  case class Exchange(value: String)
  case class Currency(value: String)

  // Générateurs d'identifiants
  object OrderId {
    def generate(): OrderId = OrderId(java.util.UUID.randomUUID().toString)
  }

  object ExecutionId {
    def generate(): ExecutionId = ExecutionId(java.util.UUID.randomUUID().toString)
  }
}
```

#### Algorithmes d'appariement

```scala
// Algorithmes d'appariement d'ordres
object MatchingAlgorithms {

  // Interface commune pour les algorithmes d'appariement
  trait MatchingAlgorithm {
    def matchOrders(buyOrders: OrderBook, sellOrders: OrderBook): List[MatchResult]
    def name: String
  }

  // Résultat d'un appariement
  case class MatchResult(
    buyOrder: Order,
    sellOrder: Order,
    matchedQuantity: BigDecimal,
    matchedPrice: BigDecimal,
    timestamp: Instant = Instant.now()
  ) {
    require(matchedQuantity > 0, "Matched quantity must be positive")
    require(matchedPrice > 0, "Matched price must be positive")
  }

  // Algorithme Price-Time Priority (FIFO)
  class PriceTimePriorityMatching extends MatchingAlgorithm {

    def name: String = "Price-Time Priority (FIFO)"

    def matchOrders(buyOrders: OrderBook, sellOrders: OrderBook): List[MatchResult] = {
      val results = mutable.ListBuffer[MatchResult]()

      // Trie les ordres d'achat par prix décroissant (meilleur prix en premier)
      val sortedBuyOrders = buyOrders.orders
        .filter(_.orderType.isInstanceOf[LimitOrder])
        .map(order => (order, order.orderType.asInstanceOf[LimitOrder]))
        .sortBy { case (_, limitOrder) => (-limitOrder.price, order.timestamp) }

      // Trie les ordres de vente par prix croissant (meilleur prix en premier)
      val sortedSellOrders = sellOrders.orders
        .filter(_.orderType.isInstanceOf[LimitOrder])
        .map(order => (order, order.orderType.asInstanceOf[LimitOrder]))
        .sortBy { case (_, limitOrder) => (limitOrder.price, order.timestamp) }

      // Appariement itératif
      var buyIndex = 0
      var sellIndex = 0

      while (buyIndex < sortedBuyOrders.size && sellIndex < sortedSellOrders.size) {
        val (buyOrder, buyLimit) = sortedBuyOrders(buyIndex)
        val (sellOrder, sellLimit) = sortedSellOrders(sellIndex)

        // Vérifie si les prix sont compatibles
        if (buyLimit.price >= sellLimit.price && buyOrder.isActive && sellOrder.isActive) {

          // Calcule la quantité à apparier
          val matchQuantity = math.min(buyOrder.remainingQuantity, sellOrder.remainingQuantity)

          // Détermine le prix d'appariement
          val matchPrice = determineMatchPrice(buyLimit.price, sellLimit.price)

          // Crée le résultat d'appariement
          val result = MatchResult(buyOrder, sellOrder, matchQuantity, matchPrice)
          results += result

          // Met à jour les ordres
          val updatedBuyOrder = buyOrder.fill(Execution(
            id = ExecutionId.generate(),
            timestamp = Instant.now(),
            quantity = matchQuantity,
            price = matchPrice,
            contraOrderId = sellOrder.id,
            executionType = if (matchQuantity == buyOrder.remainingQuantity) ExecutionType.COMPLETE_FILL else ExecutionType.PARTIAL_FILL
          ))

          val updatedSellOrder = sellOrder.fill(Execution(
            id = ExecutionId.generate(),
            timestamp = Instant.now(),
            quantity = matchQuantity,
            price = matchPrice,
            contraOrderId = buyOrder.id,
            executionType = if (matchQuantity == sellOrder.remainingQuantity) ExecutionType.COMPLETE_FILL else ExecutionType.PARTIAL_FILL
          ))

          // Met à jour les carnets d'ordres
          buyOrders.updateOrder(updatedBuyOrder)
          sellOrders.updateOrder(updatedSellOrder)

          // Avance les indices si nécessaire
          if (updatedBuyOrder.isCompleted) buyIndex += 1
          if (updatedSellOrder.isCompleted) sellIndex += 1

        } else {
          // Pas de correspondance possible
          return results.toList
        }
      }

      results.toList
    }

    private def determineMatchPrice(buyPrice: BigDecimal, sellPrice: BigDecimal): BigDecimal = {
      // Prix d'appariement basé sur l'ordre chronologique
      // Pour les ordres de marché, utilise le prix opposé
      // Pour les ordres limites, utilise le prix de l'ordre le plus ancien
      buyPrice // Simplifié - en pratique, dépend de la logique de marché
    }
  }

  // Algorithme Pro-Rata (répartition proportionnelle)
  class ProRataMatching extends MatchingAlgorithm {

    def name: String = "Pro-Rata Matching"

    def matchOrders(buyOrders: OrderBook, sellOrders: OrderBook): List[MatchResult] = {
      // Trouve le prix d'équilibre
      val equilibriumPrice = findEquilibriumPrice(buyOrders, sellOrders)

      equilibriumPrice match {
        case Some(price) =>
          // Appariement proportionnel à ce prix
          performProRataMatching(buyOrders, sellOrders, price)
        case None =>
          List.empty
      }
    }

    private def findEquilibriumPrice(buyOrders: OrderBook, sellOrders: OrderBook): Option[BigDecimal] = {
      // Algorithme pour trouver le prix où l'offre et la demande s'équilibrent
      // Simplifié - en pratique, utilise des algorithmes plus sophistiqués
      val bestBid = buyOrders.getBestBid()
      val bestAsk = sellOrders.getBestAsk()

      (bestBid, bestAsk) match {
        case (Some(bid), Some(ask)) if bid >= ask =>
          Some((bid + ask) / 2) // Prix moyen
        case _ => None
      }
    }

    private def performProRataMatching(
      buyOrders: OrderBook,
      sellOrders: OrderBook,
      price: BigDecimal
    ): List[MatchResult] = {

      // Collecte tous les ordres éligibles
      val eligibleBuyOrders = buyOrders.orders.filter(order =>
        order.orderType match {
          case LimitOrder(_, _, orderPrice, _) => orderPrice >= price
          case MarketOrder(_, _) => true
          case _ => false
        }
      )

      val eligibleSellOrders = sellOrders.orders.filter(order =>
        order.orderType match {
          case LimitOrder(_, _, orderPrice, _) => orderPrice <= price
          case MarketOrder(_, _) => true
          case _ => false
        }
      )

      val totalBuyQuantity = eligibleBuyOrders.map(_.remainingQuantity).sum
      val totalSellQuantity = eligibleSellOrders.map(_.remainingQuantity).sum

      val matchQuantity = math.min(totalBuyQuantity, totalSellQuantity)

      if (matchQuantity <= 0) return List.empty

      // Répartition proportionnelle
      val buyAllocations = eligibleBuyOrders.map { order =>
        val allocation = (order.remainingQuantity / totalBuyQuantity) * matchQuantity
        (order, allocation)
      }

      val sellAllocations = eligibleSellOrders.map { order =>
        val allocation = (order.remainingQuantity / totalSellQuantity) * matchQuantity
        (order, allocation)
      }

      // Crée les résultats d'appariement
      val buySellPairs = buyAllocations.zip(sellAllocations)

      buySellPairs.flatMap { case ((buyOrder, buyQty), (sellOrder, sellQty)) =>
        val actualQty = math.min(buyQty, sellQty)
        if (actualQty > 0) {
          Some(MatchResult(buyOrder, sellOrder, actualQty, price))
        } else None
      }
    }
  }

  // Structure du carnet d'ordres
  case class OrderBook(orders: mutable.ListBuffer[Order] = mutable.ListBuffer.empty) {

    def addOrder(order: Order): Unit = {
      orders += order
    }

    def removeOrder(orderId: OrderId): Unit = {
      orders = orders.filterNot(_.id == orderId)
    }

    def updateOrder(updatedOrder: Order): Unit = {
      val index = orders.indexWhere(_.id == updatedOrder.id)
      if (index >= 0) {
        orders(index) = updatedOrder
      }
    }

    def getBestBid(): Option[BigDecimal] = {
      orders
        .filter(_.orderType.isInstanceOf[LimitOrder])
        .map(_.orderType.asInstanceOf[LimitOrder])
        .filter(_.side == Side.BUY)
        .map(_.price)
        .maxOption
    }

    def getBestAsk(): Option[BigDecimal] = {
      orders
        .filter(_.orderType.isInstanceOf[LimitOrder])
        .map(_.orderType.asInstanceOf[LimitOrder])
        .filter(_.side == Side.SELL)
        .map(_.price)
        .minOption
    }

    def getDepth(levels: Int = 10): List[(BigDecimal, BigDecimal)] = {
      // Agrégation par niveaux de prix
      orders
        .filter(_.orderType.isInstanceOf[LimitOrder])
        .map(order => (order.orderType.asInstanceOf[LimitOrder], order.remainingQuantity))
        .groupBy(_._1.price)
        .mapValues(_.map(_._2).sum)
        .toList
        .sortBy(_._1)
        .take(levels)
    }
  }
}
```

#### Gestion des ordres et règles de marché

```scala
// Gestion des ordres et règles de marché
object OrderManagement {

  // Moteur de gestion des ordres
  class OrderManagementEngine(
    orderBook: OrderBook,
    matchingAlgorithm: MatchingAlgorithm,
    riskManager: RiskManager,
    complianceChecker: ComplianceChecker
  ) extends Actor with ActorLogging {

    def receive: Receive = {
      case SubmitOrder(order) =>
        handleOrderSubmission(order)

      case CancelOrder(orderId) =>
        handleOrderCancellation(orderId)

      case ModifyOrder(orderId, modifications) =>
        handleOrderModification(orderId, modifications)

      case GetOrderBook =>
        sender() ! orderBook

      case GetOrderStatus(orderId) =>
        handleOrderStatusRequest(orderId)
    }

    private def handleOrderSubmission(order: Order): Unit = {
      // Validation préliminaire
      validateOrder(order) match {
        case Left(errors) =>
          sender() ! OrderRejected(order.id, errors)
          return

        case Right(validatedOrder) =>
          // Vérification de conformité
          complianceChecker.checkCompliance(validatedOrder) match {
            case ComplianceResult.Passed =>
              // Vérification des risques
              riskManager.assessOrderRisk(validatedOrder) match {
                case RiskAssessment.Approved =>
                  // Acceptation de l'ordre
                  orderBook.addOrder(validatedOrder)
                  sender() ! OrderAccepted(validatedOrder.id)

                  // Tentative d'appariement immédiat
                  attemptMatching(validatedOrder)

                case RiskAssessment.Rejected(reason) =>
                  sender() ! OrderRejected(validatedOrder.id, List(s"Risk check failed: $reason"))
              }

            case ComplianceResult.Rejected(reason) =>
              sender() ! OrderRejected(validatedOrder.id, List(s"Compliance check failed: $reason"))
          }
      }
    }

    private def validateOrder(order: Order): Either[List[String], Order] = {
      val errors = mutable.ListBuffer[String]()

      // Validation de la quantité
      if (order.remainingQuantity <= 0) {
        errors += "Order quantity must be positive"
      }

      // Validation du prix pour les ordres limites
      order.orderType match {
        case LimitOrder(_, _, price, _) if price <= 0 =>
          errors += "Limit price must be positive"

        case StopOrder(_, _, stopPrice, _) if stopPrice <= 0 =>
          errors += "Stop price must be positive"

        case StopLimitOrder(_, _, stopPrice, limitPrice, _) =>
          if (stopPrice <= 0) errors += "Stop price must be positive"
          if (limitPrice <= 0) errors += "Limit price must be positive"

        case _ => // Ordres de marché valides
      }

      // Validation de l'instrument
      if (!isValidInstrument(order.instrument)) {
        errors += "Invalid or inactive instrument"
      }

      // Validation du client
      if (!isValidClient(order.clientId)) {
        errors += "Invalid or suspended client"
      }

      if (errors.nonEmpty) Left(errors.toList) else Right(order)
    }

    private def handleOrderCancellation(orderId: OrderId): Unit = {
      orderBook.orders.find(_.id == orderId) match {
        case Some(order) if order.isActive =>
          // Vérification des permissions
          if (canCancelOrder(order, sender().path.name)) {
            orderBook.removeOrder(orderId)
            sender() ! OrderCancelled(orderId)
          } else {
            sender() ! OrderCancellationRejected(orderId, "Insufficient permissions")
          }

        case Some(_) =>
          sender() ! OrderCancellationRejected(orderId, "Order not active")

        case None =>
          sender() ! OrderCancellationRejected(orderId, "Order not found")
      }
    }

    private def handleOrderModification(orderId: OrderId, modifications: OrderModifications): Unit = {
      orderBook.orders.find(_.id == orderId) match {
        case Some(order) if order.isActive =>
          // Application des modifications
          val modifiedOrder = applyModifications(order, modifications)

          // Re-validation
          validateOrder(modifiedOrder) match {
            case Right(validOrder) =>
              orderBook.updateOrder(validOrder)
              sender() ! OrderModified(orderId)

            case Left(errors) =>
              sender() ! OrderModificationRejected(orderId, errors)
          }

        case _ =>
          sender() ! OrderModificationRejected(orderId, List("Order not found or not active"))
      }
    }

    private def attemptMatching(order: Order): Unit = {
      // Séparation des ordres par sens
      val buyOrders = OrderBook(orderBook.orders.filter(_.orderType.side == Side.BUY))
      val sellOrders = OrderBook(orderBook.orders.filter(_.orderType.side == Side.SELL))

      // Appariement selon l'algorithme configuré
      val matches = matchingAlgorithm.matchOrders(buyOrders, sellOrders)

      // Traitement des appariements
      matches.foreach { matchResult =>
        processMatch(matchResult)
      }
    }

    private def processMatch(matchResult: MatchResult): Unit = {
      // Création des exécutions
      val buyExecution = Execution(
        id = ExecutionId.generate(),
        timestamp = matchResult.timestamp,
        quantity = matchResult.matchedQuantity,
        price = matchResult.matchedPrice,
        contraOrderId = matchResult.sellOrder.id,
        executionType = ExecutionType.MATCH
      )

      val sellExecution = buyExecution.copy(contraOrderId = matchResult.buyOrder.id)

      // Mise à jour des ordres
      val updatedBuyOrder = matchResult.buyOrder.fill(buyExecution)
      val updatedSellOrder = matchResult.sellOrder.fill(sellExecution)

      orderBook.updateOrder(updatedBuyOrder)
      orderBook.updateOrder(updatedSellOrder)

      // Publication des exécutions
      publishExecution(buyExecution)
      publishExecution(sellExecution)

      // Journalisation
      logTrade(matchResult)
    }

    private def publishExecution(execution: Execution): Unit = {
      // Publication vers les feeds de marché
      context.system.eventStream.publish(execution)
    }

    private def logTrade(matchResult: MatchResult): Unit = {
      log.info(s"Trade executed: ${matchResult.matchedQuantity} @ ${matchResult.matchedPrice} " +
               s"between ${matchResult.buyOrder.id} and ${matchResult.sellOrder.id}")
    }

    // Méthodes utilitaires
    private def isValidInstrument(instrument: FinancialInstrument): Boolean = {
      // Vérification que l'instrument est actif et négociable
      true // Implémentation simplifiée
    }

    private def isValidClient(clientId: ClientId): Boolean = {
      // Vérification que le client est actif et autorisé
      true // Implémentation simplifiée
    }

    private def canCancelOrder(order: Order, requester: String): Boolean = {
      // Vérification des permissions de cancellation
      order.clientId.value == requester // Simplifié
    }

    private def applyModifications(order: Order, modifications: OrderModifications): Order = {
      // Application des modifications à l'ordre
      order // Implémentation simplifiée
    }

    private def handleOrderStatusRequest(orderId: OrderId): Unit = {
      orderBook.orders.find(_.id == orderId) match {
        case Some(order) =>
          sender() ! order
        case None =>
          sender() ! OrderNotFound(orderId)
      }
    }
  }

  // Interfaces et types pour les vérifications
  trait RiskManager {
    def assessOrderRisk(order: Order): RiskAssessment
  }

  trait ComplianceChecker {
    def checkCompliance(order: Order): ComplianceResult
  }

  enum RiskAssessment {
    case Approved
    case Rejected(reason: String)
  }

  enum ComplianceResult {
    case Passed
    case Rejected(reason: String)
  }

  // Messages d'acteur
  case class SubmitOrder(order: Order)
  case class CancelOrder(orderId: OrderId)
  case class ModifyOrder(orderId: OrderId, modifications: OrderModifications)
  case object GetOrderBook
  case class GetOrderStatus(orderId: OrderId)

  case class OrderAccepted(orderId: OrderId)
  case class OrderRejected(orderId: OrderId, reasons: List[String])
  case class OrderCancelled(orderId: OrderId)
  case class OrderCancellationRejected(orderId: OrderId, reason: String)
  case class OrderModified(orderId: OrderId)
  case class OrderModificationRejected(orderId: OrderId, reasons: List[String])
  case class OrderNotFound(orderId: OrderId)

  case class OrderModifications(
    quantity: Option[BigDecimal] = None,
    price: Option[BigDecimal] = None,
    timeInForce: Option[TimeInForce] = None
  )
}
```

#### Métriques et surveillance du moteur

```scala
// Métriques et surveillance du moteur d'appariement
object MatchingEngineMonitoring {

  // Métriques du moteur d'appariement
  case class MatchingEngineMetrics(
    totalOrdersProcessed: Long,
    ordersPerSecond: Double,
    averageMatchingLatency: Duration,
    matchRate: Double, // Pourcentage d'ordres appariés
    orderBookDepth: Int,
    activeOrders: Int,
    lastUpdateTime: Instant = Instant.now()
  )

  // Moniteur de performance
  class MatchingEngineMonitor(registry: MeterRegistry) {

    // Métriques Prometheus
    private val ordersProcessed = Counter.builder("matching_orders_total")
      .description("Total number of orders processed")
      .register(registry)

    private val ordersMatched = Counter.builder("matching_orders_matched")
      .description("Number of orders successfully matched")
      .register(registry)

    private val matchingLatency = Timer.builder("matching_latency")
      .description("Time taken to match orders")
      .register(registry)

    private val orderBookSize = Gauge.builder("orderbook_size")
      .description("Current size of the order book")
      .register(registry)

    private val activeConnections = Gauge.builder("matching_connections_active")
      .description("Number of active client connections")
      .register(registry)

    def recordOrderProcessed(orderType: String): Unit = {
      ordersProcessed.tags("order_type", orderType).increment()
    }

    def recordOrderMatched(matchResult: MatchResult): Unit = {
      ordersMatched
        .tags("instrument", matchResult.buyOrder.instrument.symbol)
        .increment()
    }

    def recordMatchingLatency(latencyMs: Long): Unit = {
      matchingLatency.record(latencyMs, TimeUnit.MILLISECONDS)
    }

    def updateOrderBookSize(size: Int): Unit = {
      orderBookSize.set(size.toDouble)
    }

    def updateActiveConnections(count: Int): Unit = {
      activeConnections.set(count.toDouble)
    }

    def getMetrics(): MatchingEngineMetrics = {
      val totalProcessed = ordersProcessed.count()
      val totalMatched = ordersMatched.count()
      val avgLatency = matchingLatency.mean(TimeUnit.MILLISECONDS)
      val matchRate = if (totalProcessed > 0) (totalMatched.toDouble / totalProcessed) * 100 else 0.0

      MatchingEngineMetrics(
        totalOrdersProcessed = totalProcessed,
        ordersPerSecond = calculateOrdersPerSecond(),
        averageMatchingLatency = Duration.ofMillis(avgLatency.toLong),
        matchRate = matchRate,
        orderBookDepth = orderBookSize.value().toInt,
        activeOrders = activeConnections.value().toInt
      )
    }

    private def calculateOrdersPerSecond(): Double = {
      // Calcul basé sur une fenêtre glissante
      val now = System.currentTimeMillis()
      val windowStart = now - 60000 // Dernière minute

      // Comptage des ordres dans la fenêtre (implémentation simplifiée)
      val ordersInWindow = ordersProcessed.count() // Approximation

      ordersInWindow / 60.0 // ordres par seconde
    }
  }

  // Alertes et seuils de performance
  class PerformanceAlerting(
    monitor: MatchingEngineMonitor,
    alertManager: AlertManager
  ) {

    private val thresholds = Map(
      "max_latency_ms" -> 100.0,
      "min_match_rate_percent" -> 95.0,
      "max_order_book_size" -> 10000.0
    )

    def checkPerformanceThresholds(): Unit = {
      val metrics = monitor.getMetrics()

      // Vérification de la latence
      if (metrics.averageMatchingLatency.toMillis > thresholds("max_latency_ms")) {
        alertManager.raiseAlert(Alert(
          severity = AlertSeverity.Warning,
          title = "High Matching Latency",
          description = s"Average matching latency is ${metrics.averageMatchingLatency.toMillis}ms",
          labels = Map("component" -> "matching-engine", "metric" -> "latency")
        ))
      }

      // Vérification du taux d'appariement
      if (metrics.matchRate < thresholds("min_match_rate_percent")) {
        alertManager.raiseAlert(Alert(
          severity = AlertSeverity.Critical,
          title = "Low Match Rate",
          description = f"Match rate dropped to ${metrics.matchRate}%.2f%%",
          labels = Map("component" -> "matching-engine", "metric" -> "match_rate")
        ))
      }

      // Vérification de la taille du carnet
      if (metrics.orderBookDepth > thresholds("max_order_book_size")) {
        alertManager.raiseAlert(Alert(
          severity = AlertSeverity.Warning,
          title = "Large Order Book",
          description = s"Order book size is ${metrics.orderBookDepth}",
          labels = Map("component" -> "matching-engine", "metric" -> "order_book_size")
        ))
      }
    }

    // Surveillance continue
    def startContinuousMonitoring(): Unit = {
      val scheduler = Executors.newScheduledThreadPool(1)
      scheduler.scheduleAtFixedRate(
        () => checkPerformanceThresholds(),
        0,
        30, // Vérification toutes les 30 secondes
        TimeUnit.SECONDS
      )
    }
  }

  // Journalisation des événements de trading
  class TradingEventLogger(auditStore: AuditStore[IO]) {

    def logOrderEvent(order: Order, eventType: OrderEventType): IO[Unit] = {
      val auditEvent = AuditEvent(
        id = AuditEventId.generate(),
        timestamp = Instant.now(),
        userId = Some(order.clientId.value),
        operation = Operation.ORDER_SUBMIT, // Adapté selon le type
        resource = Resource.ORDER,
        result = OperationResult.SUCCESS,
        metadata = Map(
          "order_id" -> order.id.value,
          "instrument" -> order.instrument.symbol,
          "quantity" -> order.remainingQuantity.toString(),
          "event_type" -> eventType.toString
        )
      )

      auditStore.append(auditEvent).map(_ => ())
    }

    def logMatchEvent(matchResult: MatchResult): IO[Unit] = {
      val auditEvent = AuditEvent(
        id = AuditEventId.generate(),
        timestamp = matchResult.timestamp,
        operation = Operation.ORDER_MATCH,
        resource = Resource.TRADE,
        result = OperationResult.SUCCESS,
        metadata = Map(
          "buy_order_id" -> matchResult.buyOrder.id.value,
          "sell_order_id" -> matchResult.sellOrder.id.value,
          "matched_quantity" -> matchResult.matchedQuantity.toString(),
          "matched_price" -> matchResult.matchedPrice.toString()
        )
      )

      auditStore.append(auditEvent).map(_ => ())
    }

    def logSystemEvent(eventType: SystemEventType, details: Map[String, String]): IO[Unit] = {
      val auditEvent = AuditEvent(
        id = AuditEventId.generate(),
        timestamp = Instant.now(),
        operation = Operation.SYSTEM_MAINTENANCE,
        resource = Resource.SYSTEM,
        result = OperationResult.SUCCESS,
        metadata = details + ("event_type" -> eventType.toString)
      )

      auditStore.append(auditEvent).map(_ => ())
    }
  }

  // Types d'événements
  enum OrderEventType {
    case SUBMITTED, ACCEPTED, REJECTED, CANCELLED, MODIFIED, EXPIRED
  }

  enum SystemEventType {
    case ENGINE_START, ENGINE_STOP, MARKET_OPEN, MARKET_CLOSE, CIRCUIT_BREAKER_TRIPPED
  }

  // Interfaces simplifiées
  trait AuditStore[F[_]] {
    def append(event: AuditEvent): F[AuditResult]
  }

  trait AlertManager {
    def raiseAlert(alert: Alert): Unit
  }

  case class Alert(
    severity: AlertSeverity,
    title: String,
    description: String,
    labels: Map[String, String]
  )

  enum AlertSeverity {
    case Info, Warning, Major, Critical
  }

  case class AuditEvent(
    id: AuditEventId,
    timestamp: Instant,
    userId: Option[String],
    operation: Operation,
    resource: Resource,
    result: OperationResult,
    metadata: Map[String, String]
  )

  case class AuditEventId(value: String)
  object AuditEventId {
    def generate(): AuditEventId = AuditEventId(java.util.UUID.randomUUID().toString)
  }

  enum Operation {
    case ORDER_SUBMIT, ORDER_CANCEL, ORDER_MODIFY, ORDER_MATCH, SYSTEM_MAINTENANCE
  }

  enum Resource {
    case ORDER, TRADE, SYSTEM
  }

  enum OperationResult {
    case SUCCESS, FAILURE, ERROR
  }

  enum AuditResult {
    case Success
    case Failure(reason: String)
  }
}
```

Cette architecture complète du moteur d'appariement d'ordres constitue le cœur des systèmes de trading modernes. Elle garantit l'intégrité des marchés en appliquant des règles strictes de priorité temporelle et de prix, tout en offrant les performances nécessaires pour traiter des millions d'ordres par seconde. Le chapitre suivant explorera l'implémentation concrète avec Akka Cluster pour la scalabilité.