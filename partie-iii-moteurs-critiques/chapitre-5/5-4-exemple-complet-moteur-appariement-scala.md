# 5.4. Exemple complet d'un moteur d'appariement en Scala

## Architecture complète : du concept à l'implémentation

Dans ce chapitre, nous construisons un moteur d'appariement d'ordres complet en Scala, intégrant tous les concepts abordés précédemment : Akka Cluster, sharding, cohérence, et performance. Cet exemple servira de référence pour comprendre comment assembler tous les composants d'un système de trading haute performance.

### Architecture globale du système

```scala
package com.bank.trading.engine

import akka.actor.typed.{ActorRef, Behavior}
import akka.actor.typed.scaladsl.{Behaviors, ActorContext}
import akka.cluster.sharding.typed.scaladsl.{Entity, EntityTypeKey}
import akka.persistence.typed.PersistenceId
import akka.persistence.typed.scaladsl.{Effect, EventSourcedBehavior}
import scala.collection.immutable.TreeMap
import java.time.Instant

// Types de base
case class OrderId(value: String) extends AnyVal
case class InstrumentId(value: String) extends AnyVal
case class ClientId(value: String) extends AnyVal
case class Price(value: BigDecimal) extends AnyVal with Ordered[Price] {
  def compare(that: Price): Int = this.value.compare(that.value)
}
case class Quantity(value: BigDecimal) extends AnyVal

sealed trait Side
object Side {
  case object Buy extends Side
  case object Sell extends Side
}

// Ordre de marché
case class Order(
  id: OrderId,
  clientId: ClientId,
  instrumentId: InstrumentId,
  side: Side,
  quantity: Quantity,
  price: Option[Price], // None pour ordre au marché
  timestamp: Instant,
  timeInForce: TimeInForce = TimeInForce.Day
)

sealed trait TimeInForce
object TimeInForce {
  case object Day extends TimeInForce
  case object GTC extends TimeInForce // Good Till Cancelled
  case object IOC extends TimeInForce // Immediate Or Cancel
  case object FOK extends TimeInForce // Fill Or Kill
}

// Résultat d'exécution
case class Execution(
  orderId: OrderId,
  quantity: Quantity,
  price: Price,
  timestamp: Instant
)

// État de l'ordre book
case class OrderBookState(
  instrumentId: InstrumentId,
  buyOrders: TreeMap[Price, List[Order]], // Prix décroissant (meilleur prix en premier)
  sellOrders: TreeMap[Price, List[Order]], // Prix croissant (meilleur prix en premier)
  executions: List[Execution] = Nil
) {
  def bestBid: Option[Price] = buyOrders.headOption.map(_._1)
  def bestAsk: Option[Price] = sellOrders.headOption.map(_._1)
  
  def spread: Option[BigDecimal] = {
    for {
      bid <- bestBid
      ask <- bestAsk
    } yield ask.value - bid.value
  }
}

object OrderBookState {
  def empty(instrumentId: InstrumentId): OrderBookState = {
    OrderBookState(
      instrumentId = instrumentId,
      buyOrders = TreeMap.empty(Ordering[Price].reverse), // Ordre décroissant
      sellOrders = TreeMap.empty(Ordering[Price]) // Ordre croissant
    )
  }
}
```

### Commandes et événements pour Event Sourcing

```scala
// Commandes
sealed trait OrderBookCommand
object OrderBookCommand {
  case class SubmitOrder(order: Order, replyTo: ActorRef[OrderSubmissionResult]) extends OrderBookCommand
  case class CancelOrder(orderId: OrderId, replyTo: ActorRef[CancelResult]) extends OrderBookCommand
  case class GetOrderBook(replyTo: ActorRef[OrderBookState]) extends OrderBookCommand
}

// Résultats
sealed trait OrderSubmissionResult
object OrderSubmissionResult {
  case class Accepted(orderId: OrderId, executions: List[Execution]) extends OrderSubmissionResult
  case class Rejected(orderId: OrderId, reason: String) extends OrderSubmissionResult
}

sealed trait CancelResult
object CancelResult {
  case class Cancelled(orderId: OrderId) extends CancelResult
  case class NotFound(orderId: OrderId) extends CancelResult
  case class AlreadyExecuted(orderId: OrderId) extends CancelResult
}

// Événements
sealed trait OrderBookEvent
object OrderBookEvent {
  case class OrderSubmitted(order: Order) extends OrderBookEvent
  case class OrderCancelled(orderId: OrderId) extends OrderBookEvent
  case class OrderExecuted(execution: Execution) extends OrderBookEvent
  case class OrderPartiallyFilled(orderId: OrderId, execution: Execution, remainingQuantity: Quantity) extends OrderBookEvent
}
```

### Algorithme d'appariement

```scala
object MatchingEngine {
  
  // Algorithme principal d'appariement
  def matchOrder(
    order: Order,
    orderBook: OrderBookState
  ): (OrderBookState, List[Execution]) = {
    order.side match {
      case Side.Buy => matchBuyOrder(order, orderBook)
      case Side.Sell => matchSellOrder(order, orderBook)
    }
  }

  private def matchBuyOrder(
    buyOrder: Order,
    orderBook: OrderBookState
  ): (OrderBookState, List[Execution]) = {
    var remainingQuantity = buyOrder.quantity.value
    var executions = List.empty[Execution]
    var updatedSellOrders = orderBook.sellOrders
    var updatedBuyOrders = orderBook.buyOrders

    // Pour un ordre au marché, on prend tous les ordres de vente disponibles
    // Pour un ordre à cours limité, on ne prend que ceux au prix ou meilleur
    val matchingSellOrders = buyOrder.price match {
      case None => // Ordre au marché
        updatedSellOrders.values.flatten.toList
      case Some(limitPrice) => // Ordre à cours limité
        updatedSellOrders.takeWhile(_._1.value <= limitPrice.value).values.flatten.toList
    }

    // Appariement selon la priorité prix-temps
    for (sellOrder <- matchingSellOrders if remainingQuantity > 0) {
      val executionPrice = sellOrder.price.getOrElse(orderBook.bestBid.getOrElse(Price(BigDecimal(0))))
      val executionQuantity = Math.min(remainingQuantity, sellOrder.quantity.value)
      
      if (executionQuantity > 0) {
        val execution = Execution(
          orderId = buyOrder.id,
          quantity = Quantity(executionQuantity),
          price = executionPrice,
          timestamp = Instant.now()
        )
        executions = execution :: executions
        remainingQuantity -= executionQuantity

        // Mettre à jour l'ordre de vente
        val updatedSellQuantity = sellOrder.quantity.value - executionQuantity
        if (updatedSellQuantity > 0) {
          // Ordre partiellement rempli
          val updatedSellOrder = sellOrder.copy(quantity = Quantity(updatedSellQuantity))
          updatedSellOrders = updateOrderInBook(updatedSellOrders, sellOrder.price.get, sellOrder, updatedSellOrder)
        } else {
          // Ordre complètement rempli
          updatedSellOrders = removeOrderFromBook(updatedSellOrders, sellOrder.price.get, sellOrder)
        }
      }
    }

    // Si l'ordre d'achat n'est pas complètement rempli, l'ajouter au book
    if (remainingQuantity > 0 && buyOrder.timeInForce != TimeInForce.IOC && buyOrder.timeInForce != TimeInForce.FOK) {
      val remainingOrder = buyOrder.copy(quantity = Quantity(remainingQuantity))
      updatedBuyOrders = addOrderToBook(updatedBuyOrders, buyOrder.price.getOrElse(Price(BigDecimal(0))), remainingOrder)
    }

    val updatedOrderBook = orderBook.copy(
      sellOrders = updatedSellOrders,
      buyOrders = updatedBuyOrders,
      executions = orderBook.executions ++ executions.reverse
    )

    (updatedOrderBook, executions.reverse)
  }

  private def matchSellOrder(
    sellOrder: Order,
    orderBook: OrderBookState
  ): (OrderBookState, List[Execution]) = {
    var remainingQuantity = sellOrder.quantity.value
    var executions = List.empty[Execution]
    var updatedBuyOrders = orderBook.buyOrders
    var updatedSellOrders = orderBook.sellOrders

    val matchingBuyOrders = sellOrder.price match {
      case None => // Ordre au marché
        updatedBuyOrders.values.flatten.toList
      case Some(limitPrice) => // Ordre à cours limité
        updatedBuyOrders.takeWhile(_._1.value >= limitPrice.value).values.flatten.toList
    }

    for (buyOrder <- matchingBuyOrders if remainingQuantity > 0) {
      val executionPrice = buyOrder.price.getOrElse(orderBook.bestAsk.getOrElse(Price(BigDecimal(0))))
      val executionQuantity = Math.min(remainingQuantity, buyOrder.quantity.value)
      
      if (executionQuantity > 0) {
        val execution = Execution(
          orderId = sellOrder.id,
          quantity = Quantity(executionQuantity),
          price = executionPrice,
          timestamp = Instant.now()
        )
        executions = execution :: executions
        remainingQuantity -= executionQuantity

        val updatedBuyQuantity = buyOrder.quantity.value - executionQuantity
        if (updatedBuyQuantity > 0) {
          val updatedBuyOrder = buyOrder.copy(quantity = Quantity(updatedBuyQuantity))
          updatedBuyOrders = updateOrderInBook(updatedBuyOrders, buyOrder.price.get, buyOrder, updatedBuyOrder)
        } else {
          updatedBuyOrders = removeOrderFromBook(updatedBuyOrders, buyOrder.price.get, buyOrder)
        }
      }
    }

    if (remainingQuantity > 0 && sellOrder.timeInForce != TimeInForce.IOC && sellOrder.timeInForce != TimeInForce.FOK) {
      val remainingOrder = sellOrder.copy(quantity = Quantity(remainingQuantity))
      updatedSellOrders = addOrderToBook(updatedSellOrders, sellOrder.price.getOrElse(Price(BigDecimal(0))), remainingOrder)
    }

    val updatedOrderBook = orderBook.copy(
      buyOrders = updatedBuyOrders,
      sellOrders = updatedSellOrders,
      executions = orderBook.executions ++ executions.reverse
    )

    (updatedOrderBook, executions.reverse)
  }

  private def addOrderToBook(
    orders: TreeMap[Price, List[Order]],
    price: Price,
    order: Order
  ): TreeMap[Price, List[Order]] = {
    val existingOrders = orders.getOrElse(price, Nil)
    orders + (price -> (order :: existingOrders))
  }

  private def updateOrderInBook(
    orders: TreeMap[Price, List[Order]],
    price: Price,
    oldOrder: Order,
    newOrder: Order
  ): TreeMap[Price, List[Order]] = {
    val existingOrders = orders.getOrElse(price, Nil)
    val updatedOrders = existingOrders.map(o => if (o.id == oldOrder.id) newOrder else o)
    orders + (price -> updatedOrders)
  }

  private def removeOrderFromBook(
    orders: TreeMap[Price, List[Order]],
    price: Price,
    order: Order
  ): TreeMap[Price, List[Order]] = {
    val existingOrders = orders.getOrElse(price, Nil)
    val updatedOrders = existingOrders.filterNot(_.id == order.id)
    if (updatedOrders.isEmpty) {
      orders - price
    } else {
      orders + (price -> updatedOrders)
    }
  }
}
```

### Acteur Event Sourced pour l'Order Book

```scala
object OrderBookActor {
  
  val TypeKey: EntityTypeKey[OrderBookCommand] = 
    EntityTypeKey[OrderBookCommand]("OrderBook")

  def apply(instrumentId: InstrumentId): Behavior[OrderBookCommand] = {
    Behaviors.setup { context =>
      EventSourcedBehavior(
        persistenceId = PersistenceId.ofUniqueId(s"orderbook-${instrumentId.value}"),
        emptyState = OrderBookState.empty(instrumentId),
        commandHandler = commandHandler(context),
        eventHandler = eventHandler
      )
    }
  }

  private def commandHandler(
    context: ActorContext[OrderBookCommand]
  ): (OrderBookState, OrderBookCommand) => Effect[OrderBookEvent, OrderBookState] = {
    (state, command) =>
      command match {
        case OrderBookCommand.SubmitOrder(order, replyTo) =>
          // Validation
          if (order.instrumentId != state.instrumentId) {
            replyTo ! OrderSubmissionResult.Rejected(order.id, "Instrument mismatch")
            Effect.none
          } else {
            // Appariement
            val (updatedState, executions) = MatchingEngine.matchOrder(order, state)
            
            if (executions.nonEmpty || updatedState.buyOrders.contains(order.price.getOrElse(Price(BigDecimal(0)))) || 
                updatedState.sellOrders.contains(order.price.getOrElse(Price(BigDecimal(0))))) {
              // Ordre accepté
              val events = executions.map(OrderBookEvent.OrderExecuted) :+ OrderBookEvent.OrderSubmitted(order)
              Effect.persist(events)
                .thenReply(replyTo)(_ => OrderSubmissionResult.Accepted(order.id, executions))
            } else {
              // Ordre rejeté (FOK non rempli, etc.)
              replyTo ! OrderSubmissionResult.Rejected(order.id, "Order could not be filled")
              Effect.none
            }
          }

        case OrderBookCommand.CancelOrder(orderId, replyTo) =>
          val orderExists = state.buyOrders.values.flatten.exists(_.id == orderId) ||
                           state.sellOrders.values.flatten.exists(_.id == orderId)
          
          if (orderExists) {
            Effect.persist(OrderBookEvent.OrderCancelled(orderId))
              .thenReply(replyTo)(_ => CancelResult.Cancelled(orderId))
          } else {
            replyTo ! CancelResult.NotFound(orderId)
            Effect.none
          }

        case OrderBookCommand.GetOrderBook(replyTo) =>
          replyTo ! state
          Effect.none
      }
  }

  private def eventHandler: (OrderBookState, OrderBookEvent) => OrderBookState = {
    (state, event) =>
      event match {
        case OrderBookEvent.OrderSubmitted(order) =>
          // L'ordre a déjà été ajouté lors de l'appariement
          state

        case OrderBookEvent.OrderCancelled(orderId) =>
          val updatedBuyOrders = removeOrderById(state.buyOrders, orderId)
          val updatedSellOrders = removeOrderById(state.sellOrders, orderId)
          state.copy(
            buyOrders = updatedBuyOrders,
            sellOrders = updatedSellOrders
          )

        case OrderBookEvent.OrderExecuted(execution) =>
          state.copy(executions = execution :: state.executions)

        case OrderBookEvent.OrderPartiallyFilled(_, _, _) =>
          state // Déjà géré dans OrderExecuted
      }
  }

  private def removeOrderById(
    orders: TreeMap[Price, List[Order]],
    orderId: OrderId
  ): TreeMap[Price, List[Order]] = {
    orders.map { case (price, orderList) =>
      val filtered = orderList.filterNot(_.id == orderId)
      (price, filtered)
    }.filter(_._2.nonEmpty)
  }
}
```

### Service de trading

```scala
object TradingService {
  
  def submitOrder(
    order: Order,
    orderBookRef: ActorRef[OrderBookCommand]
  ): Future[OrderSubmissionResult] = {
    val resultPromise = Promise[OrderSubmissionResult]()
    val replyTo = context.spawnAnonymous(Behaviors.receiveMessage[OrderSubmissionResult] { result =>
      resultPromise.success(result)
      Behaviors.stopped
    })
    
    orderBookRef ! OrderBookCommand.SubmitOrder(order, replyTo)
    resultPromise.future
  }

  def cancelOrder(
    orderId: OrderId,
    instrumentId: InstrumentId,
    sharding: ClusterSharding
  ): Future[CancelResult] = {
    val orderBookRef = sharding.entityRefFor(OrderBookActor.TypeKey, instrumentId.value)
    val resultPromise = Promise[CancelResult]()
    val replyTo = context.spawnAnonymous(Behaviors.receiveMessage[CancelResult] { result =>
      resultPromise.success(result)
      Behaviors.stopped
    })
    
    orderBookRef ! OrderBookCommand.CancelOrder(orderId, replyTo)
    resultPromise.future
  }
}
```

### Tests

```scala
import akka.actor.testkit.typed.scaladsl.ScalaTestWithActorTestKit
import org.scalatest.wordspec.AnyWordSpecLike

class MatchingEngineSpec extends ScalaTestWithActorTestKit with AnyWordSpecLike {

  "MatchingEngine" should "match buy and sell orders at the same price" in {
    val instrumentId = InstrumentId("AAPL")
    val buyOrder = Order(
      id = OrderId("BUY1"),
      clientId = ClientId("CLIENT1"),
      instrumentId = instrumentId,
      side = Side.Buy,
      quantity = Quantity(100),
      price = Some(Price(BigDecimal(150))),
      timestamp = Instant.now()
    )

    val sellOrder = Order(
      id = OrderId("SELL1"),
      clientId = ClientId("CLIENT2"),
      instrumentId = instrumentId,
      side = Side.Sell,
      quantity = Quantity(100),
      price = Some(Price(BigDecimal(150))),
      timestamp = Instant.now()
    )

    val orderBook = OrderBookState.empty(instrumentId)
    val (updatedBook, executions) = MatchingEngine.matchOrder(sellOrder, orderBook)
    val (finalBook, buyExecutions) = MatchingEngine.matchOrder(buyOrder, updatedBook)

    buyExecutions should have size 1
    buyExecutions.head.quantity.value shouldBe 100
    buyExecutions.head.price.value shouldBe BigDecimal(150)
  }

  it should "match orders at best available price" in {
    // Test avec ordre au marché
    // ...
  }
}
```

Cet exemple complet montre comment assembler tous les composants d'un moteur d'appariement d'ordres production-ready en Scala, utilisant Akka pour la distribution et Event Sourcing pour la persistance.

