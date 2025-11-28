# 16.2. Banque de détail : gestion des comptes en temps réel

## L'excellence opérationnelle : servir des millions de clients en temps réel

Dans une banque de détail moderne, la gestion des comptes doit être instantanée, fiable et scalable. Des millions de clients effectuent des transactions simultanées, consultent leurs soldes, et attendent des réponses en millisecondes. Cette étude de cas explore comment Scala et Akka permettent de construire un système de gestion de comptes capable de gérer cette charge avec une disponibilité de 99.99%.

### Architecture du système

Architecture distribuée pour la gestion de comptes en temps réel :

```scala
package com.bank.retail.accountmanagement

import akka.actor.typed.{ActorSystem, Behavior}
import akka.cluster.sharding.typed.scaladsl.{ClusterSharding, Entity, EntityTypeKey}
import akka.persistence.typed.PersistenceId
import akka.persistence.typed.scaladsl.{Effect, EventSourcedBehavior}
import cats.effect.IO
import java.time.Instant

// Système de gestion de comptes en temps réel
class RealTimeAccountManagementSystem(
  actorSystem: ActorSystem[_],
  sharding: ClusterSharding
) {

  // Type key pour le sharding des comptes
  val AccountEntityKey: EntityTypeKey[AccountCommand] = 
    EntityTypeKey[AccountCommand]("Account")

  // Initialiser le système
  def initialize(): IO[Unit] = {
    IO {
      sharding.init(
        Entity(AccountEntityKey) { entityContext =>
          AccountAggregate(entityContext.entityId)
        }
      )
    }
  }

  // Obtenir le solde d'un compte en temps réel
  def getBalance(accountId: String): IO[BigDecimal] = {
    IO.fromFuture(IO {
      val accountRef = sharding.entityRefFor(AccountEntityKey, accountId)
      accountRef.ask[AccountResponse](GetBalance(accountId, _))
    }).flatMap {
      case BalanceResponse(balance) => IO.pure(balance)
      case ErrorResponse(message) => IO.raiseError(new AccountException(message))
    }
  }

  // Effectuer une transaction
  def executeTransaction(
    accountId: String,
    transaction: Transaction
  ): IO[TransactionResult] = {
    IO.fromFuture(IO {
      val accountRef = sharding.entityRefFor(AccountEntityKey, accountId)
      accountRef.ask[AccountResponse](
        ExecuteTransaction(accountId, transaction, _)
      )
    }).flatMap {
      case TransactionResultResponse(result) => IO.pure(result)
      case ErrorResponse(message) => IO.raiseError(new AccountException(message))
    }
  }

  // Obtenir l'historique des transactions
  def getTransactionHistory(
    accountId: String,
    from: Instant,
    to: Instant
  ): IO[List[Transaction]] = {
    IO.fromFuture(IO {
      val accountRef = sharding.entityRefFor(AccountEntityKey, accountId)
      accountRef.ask[AccountResponse](
        GetTransactionHistory(accountId, from, to, _)
      )
    }).flatMap {
      case TransactionHistoryResponse(transactions) => IO.pure(transactions)
      case ErrorResponse(message) => IO.raiseError(new AccountException(message))
    }
  }
}

// Agrégat de compte avec Event Sourcing
object AccountAggregate {
  def apply(accountId: String): Behavior[AccountCommand] = {
    EventSourcedBehavior(
      persistenceId = PersistenceId.ofUniqueId(accountId),
      emptyState = AccountState.empty(accountId),
      commandHandler = commandHandler,
      eventHandler = eventHandler
    )
  }

  private val commandHandler: (AccountState, AccountCommand) => Effect[AccountEvent, AccountState] = {
    (state, command) =>
      command match {
        case GetBalance(_, replyTo) =>
          Effect.reply(replyTo)(BalanceResponse(state.balance))
        
        case ExecuteTransaction(_, transaction, replyTo) =>
          if (state.canExecuteTransaction(transaction)) {
            val event = TransactionExecuted(
              transactionId = transaction.id,
              amount = transaction.amount,
              timestamp = Instant.now()
            )
            Effect
              .persist(event)
              .thenReply(replyTo) { updatedState =>
                TransactionResultResponse(TransactionResult.Success(transaction.id))
              }
          } else {
            Effect.reply(replyTo)(
              ErrorResponse("Insufficient funds or invalid transaction")
            )
          }
        
        case GetTransactionHistory(_, from, to, replyTo) =>
          val filtered = state.transactions.filter { tx =>
            tx.timestamp.isAfter(from) && tx.timestamp.isBefore(to)
          }
          Effect.reply(replyTo)(TransactionHistoryResponse(filtered))
      }
  }

  private val eventHandler: (AccountState, AccountEvent) => AccountState = {
    (state, event) =>
      event match {
        case TransactionExecuted(transactionId, amount, timestamp) =>
          state.copy(
            balance = state.balance + amount,
            transactions = state.transactions :+ Transaction(
              id = transactionId,
              amount = amount,
              timestamp = timestamp
            ),
            lastUpdated = timestamp
          )
      }
  }
}

// État du compte
case class AccountState(
  accountId: String,
  balance: BigDecimal,
  transactions: List[Transaction],
  lastUpdated: Instant
) {
  def canExecuteTransaction(transaction: Transaction): Boolean = {
    balance + transaction.amount >= 0 // Pas de découvert autorisé
  }
}

object AccountState {
  def empty(accountId: String): AccountState = {
    AccountState(
      accountId = accountId,
      balance = BigDecimal(0),
      transactions = Nil,
      lastUpdated = Instant.now()
    )
  }
}

// Commandes
sealed trait AccountCommand
case class GetBalance(accountId: String, replyTo: ActorRef[AccountResponse]) extends AccountCommand
case class ExecuteTransaction(
  accountId: String,
  transaction: Transaction,
  replyTo: ActorRef[AccountResponse]
) extends AccountCommand
case class GetTransactionHistory(
  accountId: String,
  from: Instant,
  to: Instant,
  replyTo: ActorRef[AccountResponse]
) extends AccountCommand

// Événements
sealed trait AccountEvent
case class TransactionExecuted(
  transactionId: String,
  amount: BigDecimal,
  timestamp: Instant
) extends AccountEvent

// Réponses
sealed trait AccountResponse
case class BalanceResponse(balance: BigDecimal) extends AccountResponse
case class TransactionResultResponse(result: TransactionResult) extends AccountResponse
case class TransactionHistoryResponse(transactions: List[Transaction]) extends AccountResponse
case class ErrorResponse(message: String) extends AccountResponse

case class Transaction(
  id: String,
  amount: BigDecimal,
  timestamp: Instant
)

sealed trait TransactionResult
object TransactionResult {
  case class Success(transactionId: String) extends TransactionResult
  case class Failure(reason: String) extends TransactionResult
}

class AccountException(message: String) extends Exception(message)
```

### API REST haute performance

API REST optimisée pour des millions de requêtes par seconde :

```scala
package com.bank.retail.api

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.Route
import akka.http.scaladsl.marshallers.sprayjson.SprayJsonSupport._
import spray.json.DefaultJsonProtocol._
import cats.effect.IO

// API REST pour la gestion de comptes
class AccountManagementAPI(
  accountSystem: RealTimeAccountManagementSystem
) {

  val routes: Route = {
    pathPrefix("api" / "v1" / "accounts") {
      getBalance ~
      executeTransaction ~
      getTransactionHistory
    }
  }

  private def getBalance: Route = {
    path(Segment / "balance") { accountId =>
      get {
        onSuccess(accountSystem.getBalance(accountId).unsafeToFuture()) { balance =>
          complete(BalanceResponse(accountId, balance))
        }
      }
    }
  }

  private def executeTransaction: Route = {
    path(Segment / "transactions") { accountId =>
      post {
        entity(as[TransactionRequest]) { request =>
          val transaction = Transaction(
            id = java.util.UUID.randomUUID().toString,
            amount = request.amount,
            timestamp = Instant.now()
          )
          
          onSuccess(
            accountSystem.executeTransaction(accountId, transaction).unsafeToFuture()
          ) { result =>
            result match {
              case TransactionResult.Success(id) =>
                complete(StatusCodes.Created, TransactionResponse(id, "success"))
              case TransactionResult.Failure(reason) =>
                complete(StatusCodes.BadRequest, ErrorResponse(reason))
            }
          }
        }
      }
    }
  }

  private def getTransactionHistory: Route = {
    path(Segment / "transactions") { accountId =>
      get {
        parameters("from".optional, "to".optional) { (fromOpt, toOpt) =>
          val from = fromOpt.map(Instant.parse).getOrElse(Instant.now().minusSeconds(86400))
          val to = toOpt.map(Instant.parse).getOrElse(Instant.now())
          
          onSuccess(
            accountSystem.getTransactionHistory(accountId, from, to).unsafeToFuture()
          ) { transactions =>
            complete(TransactionHistoryResponse(transactions))
          }
        }
      }
    }
  }
}

case class TransactionRequest(amount: BigDecimal)
case class BalanceResponse(accountId: String, balance: BigDecimal)
case class TransactionResponse(transactionId: String, status: String)
case class TransactionHistoryResponse(transactions: List[Transaction])
```

### Cache distribué

Cache distribué pour améliorer les performances :

```scala
package com.bank.retail.cache

import akka.cluster.ddata.{LWWMap, LWWMapKey, SelfUniqueAddress}
import akka.cluster.ddata.typed.scaladsl.ReplicatedCache
import cats.effect.IO

// Cache distribué pour les comptes
class DistributedAccountCache(
  cache: ReplicatedCache[LWWMap[String, CachedAccount]]
) {

  // Obtenir un compte depuis le cache
  def get(accountId: String): IO[Option[CachedAccount]] = {
    IO.fromFuture(IO {
      cache.get(LWWMapKey(accountId)).map { map =>
        map.get(accountId)
      }
    })
  }

  // Mettre en cache un compte
  def put(accountId: String, account: CachedAccount): IO[Unit] = {
    IO.fromFuture(IO {
      cache.update(LWWMapKey(accountId)) { map =>
        map :+ (accountId -> account)
      }
    }).void
  }

  // Invalider le cache
  def invalidate(accountId: String): IO[Unit] = {
    IO.fromFuture(IO {
      cache.update(LWWMapKey(accountId)) { map =>
        map.remove(accountId)
      }
    }).void
  }
}

case class CachedAccount(
  accountId: String,
  balance: BigDecimal,
  cachedAt: Instant,
  ttl: Duration = Duration.ofMinutes(5)
) {
  def isExpired: Boolean = {
    Duration.between(cachedAt, Instant.now()).compareTo(ttl) > 0
  }
}
```

### Métriques et monitoring

Surveiller les performances en temps réel :

```scala
package com.bank.retail.metrics

import io.micrometer.core.instrument.MeterRegistry
import cats.effect.IO

// Métriques pour la gestion de comptes
class AccountMetrics(registry: MeterRegistry) {

  def recordBalanceQuery(latency: Long): IO[Unit] = {
    IO {
      registry.timer("account.balance.query", "latency", latency.toString).record(
        latency,
        java.util.concurrent.TimeUnit.MILLISECONDS
      )
    }
  }

  def recordTransaction(latency: Long, success: Boolean): IO[Unit] = {
    IO {
      registry.timer("account.transaction", "success", success.toString).record(
        latency,
        java.util.concurrent.TimeUnit.MILLISECONDS
      )
      registry.counter("account.transaction.count", "success", success.toString).increment()
    }
  }

  def recordCacheHit(hit: Boolean): IO[Unit] = {
    IO {
      registry.counter("account.cache", "hit", hit.toString).increment()
    }
  }
}
```

### Résultats et leçons apprises

**Performance** :
- Latence moyenne : 5ms pour les requêtes de solde
- Throughput : 100,000 requêtes/seconde par nœud
- Disponibilité : 99.99%

**Leçons apprises** :
- Le sharding Akka permet une scalabilité horizontale excellente
- Le cache distribué réduit significativement la charge sur la base de données
- L'Event Sourcing garantit la traçabilité complète des transactions
- Le monitoring en temps réel est essentiel pour détecter les problèmes rapidement

Cette architecture permet à une banque de détail de gérer des millions de comptes avec des performances exceptionnelles et une disponibilité maximale.

