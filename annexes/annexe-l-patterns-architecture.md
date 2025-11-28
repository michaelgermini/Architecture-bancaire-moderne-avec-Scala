# Annexe L — Patterns d'architecture et design patterns

## Patterns spécifiques aux systèmes bancaires avec Scala

Cette annexe présente les patterns d'architecture et de design les plus pertinents pour les systèmes bancaires développés en Scala.

> 💡 **Conseil** : Le choix d'un pattern dépend des contraintes de votre système. Consultez le tableau de comparaison ci-dessous pour guider votre décision.

### Tableau de comparaison des patterns d'architecture

| Pattern | Latence | Débit | Cohérence | Complexité | Cas d'usage |
|---------|---------|-------|-----------|------------|-------------|
| **CQRS** | Faible | Élevé | Éventuelle | Élevée | Systèmes avec lectures/écritures asymétriques |
| **Event Sourcing** | Moyenne | Moyen | Forte | Très élevée | Audit complet, historique des événements |
| **Saga** | Moyenne | Moyen | Éventuelle | Moyenne | Transactions distribuées multi-services |
| **Circuit Breaker** | Faible | Élevé | - | Faible | Résilience aux pannes externes |
| **Bulkhead** | Faible | Élevé | - | Moyenne | Isolation des ressources critiques |
| **Tagless Final** | Faible | Élevé | - | Moyenne | Abstraction des effets, testabilité |

> ⚠️ **Attention** : Event Sourcing augmente significativement la complexité opérationnelle. Assurez-vous que les bénéfices (audit, historique) justifient cette complexité.

### Patterns d'architecture

#### 1. CQRS (Command Query Responsibility Segregation)

```scala
package com.bank.cqrs

import cats.effect.IO
import java.util.UUID

// Side Command (écriture)
sealed trait Command
case class DepositCommand(accountId: UUID, amount: BigDecimal) extends Command
case class WithdrawCommand(accountId: UUID, amount: BigDecimal) extends Command
case class TransferCommand(fromId: UUID, toId: UUID, amount: BigDecimal) extends Command

// Side Query (lecture)
sealed trait Query
case class GetAccountQuery(accountId: UUID) extends Query
case class GetAccountBalanceQuery(accountId: UUID) extends Query
case class ListAccountsQuery(customerId: UUID) extends Query

// Command Handler
class CommandHandler[F[_]: Sync](
  eventStore: EventStore[F],
  eventPublisher: EventPublisher[F]
) {
  def handle(command: Command): F[Either[String, Unit]] = command match {
    case DepositCommand(accountId, amount) =>
      for {
        events <- loadEvents(accountId)
        account = Account.replay(events)
        result <- account.deposit(Money(amount, CurrencyCode("EUR")))
        _ <- result match {
          case Right(updated) =>
            val event = FundsDeposited(accountId, amount)
            eventStore.append(accountId, event) *>
            eventPublisher.publish(event)
          case Left(error) => Sync[F].raiseError(new RuntimeException(error))
        }
      } yield Right(())
    
    case WithdrawCommand(accountId, amount) =>
      // Similar implementation
      ???
  }
}

// Query Handler (lecture optimisée)
class QueryHandler[F[_]: Sync](
  readModel: ReadModelRepository[F]
) {
  def handle(query: Query): F[Option[AccountView]] = query match {
    case GetAccountQuery(accountId) =>
      readModel.findById(accountId)
    
    case GetAccountBalanceQuery(accountId) =>
      readModel.getBalance(accountId)
    
    case ListAccountsQuery(customerId) =>
      readModel.findByCustomerId(customerId)
  }
}
```

#### 2. Event Sourcing

```scala
package com.bank.eventsourcing

import akka.persistence.typed.scaladsl.EventSourcedBehavior
import akka.persistence.typed.PersistenceId

sealed trait AccountEvent
case class AccountOpened(customerId: UUID, iban: String) extends AccountEvent
case class FundsDeposited(amount: BigDecimal) extends AccountEvent
case class FundsWithdrawn(amount: BigDecimal) extends AccountEvent
case class AccountSuspended(reason: String) extends AccountEvent

case class AccountState(
  accountId: UUID,
  customerId: UUID,
  balance: BigDecimal,
  status: AccountStatus,
  version: Long = 0
) {
  def applyEvent(event: AccountEvent): AccountState = event match {
    case AccountOpened(customerId, iban) =>
      copy(customerId = customerId, status = AccountStatus.Active)
    case FundsDeposited(amount) =>
      copy(balance = balance + amount, version = version + 1)
    case FundsWithdrawn(amount) =>
      copy(balance = balance - amount, version = version + 1)
    case AccountSuspended(reason) =>
      copy(status = AccountStatus.Suspended)
  }
}

object AccountAggregate {
  def apply(accountId: UUID): Behavior[Command] =
    EventSourcedBehavior[Command, AccountEvent, AccountState](
      persistenceId = PersistenceId.ofUniqueId(s"account-$accountId"),
      emptyState = AccountState(accountId, UUID.randomUUID(), 0, AccountStatus.Closed),
      commandHandler = commandHandler,
      eventHandler = (state, event) => state.applyEvent(event)
    )
}
```

#### 3. Saga Pattern (Orchestration)

```scala
package com.bank.saga

import cats.effect.IO
import cats.syntax.all._

sealed trait SagaStep
case class TransferSaga(
  fromAccountId: UUID,
  toAccountId: UUID,
  amount: BigDecimal
) extends SagaStep {
  
  def execute: IO[Either[String, Unit]] = {
    for {
      // Step 1: Reserve funds in source account
      reserveResult <- reserveFunds(fromAccountId, amount)
      _ <- if (reserveResult.isLeft) IO.raiseError(new RuntimeException("Reservation failed"))
           else IO.unit
      
      // Step 2: Credit destination account
      creditResult <- creditAccount(toAccountId, amount)
      result <- creditResult match {
        case Left(error) =>
          // Compensate: release reservation
          releaseFunds(fromAccountId, amount).as(Left(error))
        case Right(_) =>
          // Step 3: Complete transfer
          completeTransfer(fromAccountId, amount).as(Right(()))
      }
    } yield result
  }
  
  private def reserveFunds(accountId: UUID, amount: BigDecimal): IO[Either[String, Unit]] = ???
  private def creditAccount(accountId: UUID, amount: BigDecimal): IO[Either[String, Unit]] = ???
  private def releaseFunds(accountId: UUID, amount: BigDecimal): IO[Unit] = ???
  private def completeTransfer(accountId: UUID, amount: BigDecimal): IO[Unit] = ???
}
```

#### 4. Circuit Breaker Pattern

> ✓ **Bonnes pratiques** : Configurez le circuit breaker avec des seuils adaptés à votre SLA. Un seuil trop bas peut déclencher des ouvertures prématurées, un seuil trop haut peut laisser passer trop d'erreurs.

**Formule de décision d'ouverture :**
```
Si (échecs consécutifs ≥ maxFailures) OU (taux d'échec > seuil) :
    État = OPEN
    Attendre resetTimeout
    État = HALF_OPEN (test)
    Si succès : État = CLOSED
    Sinon : État = OPEN
```

**Exemple de configuration selon le type de service :**

| Type de Service | maxFailures | resetTimeout | Seuil d'échec |
|-----------------|-------------|--------------|---------------|
| Service critique (paiements) | 3 | 30s | 5% |
| Service important (comptes) | 5 | 60s | 10% |
| Service secondaire (rapports) | 10 | 120s | 20% |

```scala
package com.bank.resilience

import cats.effect.IO
import cats.effect.Ref
import scala.concurrent.duration._

sealed trait CircuitState
case object Closed extends CircuitState
case object Open extends CircuitState
case object HalfOpen extends CircuitState

class CircuitBreaker[F[_]: Sync](
  maxFailures: Int = 5,
  timeout: FiniteDuration = 30.seconds,
  resetTimeout: FiniteDuration = 60.seconds,
  failureRateThreshold: Double = 0.5 // 50% de taux d'échec
) {
  
  private val stateRef: Ref[F, (CircuitState, Int, Long)] = 
    Ref.unsafe((Closed, 0, System.currentTimeMillis()))
  
  def protect[A](action: F[A]): F[Either[String, A]] = {
    stateRef.get.flatMap { case (state, failures, lastFailureTime) =>
      state match {
        case Closed =>
          executeWithFailureTracking(action, failures)
        
        case Open =>
          val now = System.currentTimeMillis()
          if (now - lastFailureTime > resetTimeout.toMillis) {
            // Transition to half-open
            stateRef.set((HalfOpen, 0, now)) *>
            executeWithFailureTracking(action, 0)
          } else {
            Sync[F].pure(Left("Circuit breaker is open"))
          }
        
        case HalfOpen =>
          executeWithFailureTracking(action, 0).flatMap {
            case Right(value) =>
              // Success: close the circuit
              stateRef.set((Closed, 0, System.currentTimeMillis())).as(Right(value))
            case Left(error) =>
              // Failure: open the circuit
              stateRef.set((Open, maxFailures, System.currentTimeMillis())).as(Left(error))
          }
      }
    }
  }
  
  private def executeWithFailureTracking[A](
    action: F[A],
    currentFailures: Int
  ): F[Either[String, A]] = {
    action.attempt.flatMap {
      case Right(value) =>
        stateRef.set((Closed, 0, System.currentTimeMillis())).as(Right(value))
      case Left(error) =>
        val newFailures = currentFailures + 1
        if (newFailures >= maxFailures) {
          stateRef.set((Open, maxFailures, System.currentTimeMillis()))
        } else {
          stateRef.set((Closed, newFailures, System.currentTimeMillis()))
        }
        Sync[F].pure(Left(error.getMessage))
    }
  }
}
```

#### 5. Bulkhead Pattern avancé

> 💡 **Conseil** : Le bulkhead pattern isole les ressources critiques pour éviter qu'une panne dans un domaine ne paralyse tout le système. C'est comme les compartiments étanches d'un navire.

**Stratégies de bulkhead** :

| Type | Description | Cas d'usage |
|------|-------------|------------|
| **Thread Pool** | Pool dédié par domaine | Isolation CPU |
| **Connection Pool** | Pool de connexions séparé | Isolation DB |
| **Queue** | File d'attente dédiée | Isolation mémoire |
| **Circuit Breaker** | Circuit breaker par service | Isolation panne |

**Implémentation complète avec monitoring et priorités** :

```scala
package com.bank.resilience

import cats.effect.IO
import cats.effect.{Async, Ref, Resource, Semaphore}
import cats.effect.std.Queue
import cats.syntax.all._
import scala.concurrent.duration._

sealed trait TaskPriority
case object Critical extends TaskPriority
case object High extends TaskPriority
case object Normal extends TaskPriority
case object Low extends TaskPriority

case class BulkheadConfig(
  name: String,
  maxConcurrency: Int,
  maxQueueSize: Int,
  queueTimeout: FiniteDuration = 30.seconds,
  enablePriority: Boolean = true
)

class AdvancedBulkheadExecutor[F[_]: Async](
  config: BulkheadConfig
) {
  
  private val semaphore = Semaphore[F](config.maxConcurrency)
  private val queue = Queue.bounded[F, PrioritizedTask[F, _]](config.maxQueueSize)
  private val activeTasks = Ref.unsafe[F, Int](0)
  private val rejectedTasks = Ref.unsafe[F, Long](0)
  
  /**
   * Exécution avec priorité
   */
  def execute[A](
    task: F[A],
    priority: TaskPriority = Normal
  ): F[Either[BulkheadError, A]] = {
    val startTime = System.nanoTime()
    
    for {
      canEnqueue <- queue.tryOffer(PrioritizedTask(task, priority, startTime))
      result <- if (canEnqueue) {
        waitForCompletion(startTime)
      } else {
        rejectedTasks.update(_ + 1)
        Async[F].pure(Left(QueueFull(config.name)))
      }
    } yield result
  }
  
  /**
   * Exécution avec timeout sur la file d'attente
   */
  def executeWithTimeout[A](
    task: F[A],
    priority: TaskPriority = Normal,
    timeout: FiniteDuration = config.queueTimeout
  ): F[Either[BulkheadError, A]] = {
    Temporal[F].race(
      execute(task, priority),
      Temporal[F].sleep(timeout).as(Left(QueueTimeout(timeout)))
    ).map(_.merge)
  }
  
  /**
   * Worker avec gestion de priorité
   */
  private def worker: F[Unit] = {
    queue.take.flatMap { prioritizedTask =>
      semaphore.acquire.bracket { _ =>
        activeTasks.update(_ + 1)
        prioritizedTask.task.attempt.flatMap { result =>
          activeTasks.update(_ - 1)
          Async[F].pure(result)
        }
      } { _ =>
        semaphore.release
        activeTasks.update(_ - 1)
      }
    } >> worker
  }
  
  /**
   * Métriques du bulkhead
   */
  def getMetrics: F[BulkheadMetrics] = {
    for {
      active <- activeTasks.get
      rejected <- rejectedTasks.get
      queueSize <- queue.size
    } yield BulkheadMetrics(
      name = config.name,
      maxConcurrency = config.maxConcurrency,
      activeTasks = active,
      queueSize = queueSize,
      rejectedTasks = rejected,
      utilizationRate = active.toDouble / config.maxConcurrency
    )
  }
  
  /**
   * Bulkhead par domaine fonctionnel
   */
  class DomainBulkheadManager[F[_]: Async] {
    private val bulkheads = scala.collection.mutable.Map[String, AdvancedBulkheadExecutor[F]]()
    
    def getBulkhead(domain: String): AdvancedBulkheadExecutor[F] = {
      bulkheads.getOrElseUpdate(domain, {
        val config = BulkheadConfig(
          name = domain,
          maxConcurrency = getConcurrencyForDomain(domain),
          maxQueueSize = 1000
        )
        new AdvancedBulkheadExecutor[F](config)
      })
    }
    
    private def getConcurrencyForDomain(domain: String): Int = domain match {
      case "payment" => 50      // Critique, haute concurrence
      case "risk" => 20         // Calculs intensifs
      case "reporting" => 10    // Faible priorité
      case "analytics" => 5     // Batch processing
      case _ => 10
    }
  }
  
  def start: Resource[F, Unit] = {
    Resource.make(
      (1 to config.maxConcurrency).toList.traverse(_ => Async[F].start(worker))
    )(_ => Async[F].unit)
  }
}

case class PrioritizedTask[F[_], A](
  task: F[A],
  priority: TaskPriority,
  enqueueTime: Long
)

sealed trait BulkheadError
case class QueueFull(bulkheadName: String) extends BulkheadError
case class QueueTimeout(timeout: FiniteDuration) extends BulkheadError

case class BulkheadMetrics(
  name: String,
  maxConcurrency: Int,
  activeTasks: Int,
  queueSize: Int,
  rejectedTasks: Long,
  utilizationRate: Double
)

// Exemple d'utilisation
object BulkheadExample {
  def processPayment[F[_]: Async](
    bulkhead: AdvancedBulkheadExecutor[F],
    payment: Payment
  ): F[Either[BulkheadError, PaymentResult]] = {
    bulkhead.execute(
      paymentService.process(payment),
      priority = Critical
    )
  }
  
  def generateReport[F[_]: Async](
    bulkhead: AdvancedBulkheadExecutor[F],
    reportRequest: ReportRequest
  ): F[Either[BulkheadError, Report]] = {
    bulkhead.execute(
      reportingService.generate(reportRequest),
      priority = Low
    )
  }
}
```

> ⚠️ **Attention** : Surveillez le taux d'utilisation du bulkhead. Si > 80%, considérez augmenter la capacité ou optimiser les opérations.

> ✓ **Bonnes pratiques** :
> - Créer des bulkheads séparés par domaine fonctionnel
> - Utiliser des priorités pour les tâches critiques
> - Monitorer les métriques (utilisation, rejets, latence)
> - Ajuster dynamiquement la capacité selon la charge

#### 6. Retry Pattern avec exponential backoff détaillé

> 💡 **Conseil** : Le retry avec exponential backoff est essentiel pour gérer les pannes temporaires des services externes. Il évite de surcharger un service déjà en difficulté tout en permettant une récupération automatique.

**Stratégies de retry** :

| Stratégie | Formule | Avantages | Inconvénients |
|----------|---------|-----------|---------------|
| **Exponential** | delay = base × 2^attempt | Simple, efficace | Peut être trop agressif |
| **Linear** | delay = base × attempt | Prévisible | Peut être trop lent |
| **Fibonacci** | delay = base × F(attempt) | Équilibre | Plus complexe |
| **Jitter** | delay = base × 2^attempt + random | Évite thundering herd | Moins prévisible |

**Implémentation complète avec jitter et filtrage d'erreurs** :

```scala
package com.bank.resilience

import cats.effect.IO
import cats.effect.Ref
import cats.syntax.all._
import scala.concurrent.duration._
import scala.util.Random

sealed trait RetryStrategy
case object Exponential extends RetryStrategy
case object Linear extends RetryStrategy
case object Fibonacci extends RetryStrategy

case class RetryConfig(
  maxRetries: Int = 5,
  initialDelay: FiniteDuration = 100.millis,
  maxDelay: FiniteDuration = 30.seconds,
  strategy: RetryStrategy = Exponential,
  jitter: Boolean = true,
  retryableErrors: Throwable => Boolean = isRetryable
)

class AdvancedRetryPolicy[F[_]: Async](
  config: RetryConfig = RetryConfig()
) {
  
  private val random = new Random()
  
  /**
   * Retry avec exponential backoff et jitter
   * 
   * Exemple de délais avec base=100ms, max=30s, 5 tentatives :
   * Tentative 1 : 100ms (échec immédiat)
   * Tentative 2 : 200ms + jitter ±20ms = 180-220ms
   * Tentative 3 : 400ms + jitter ±40ms = 360-440ms
   * Tentative 4 : 800ms + jitter ±80ms = 720-880ms
   * Tentative 5 : 1600ms + jitter ±160ms = 1440-1760ms
   * Tentative 6 : 3200ms (capped à 30s max)
   */
  def retry[A](action: F[A]): F[Either[RetryError, A]] = {
    def attempt(remaining: Int, attemptNumber: Int): F[Either[RetryError, A]] = {
      action.attempt.flatMap {
        case Right(value) => 
          Sync[F].pure(Right(value))
          
        case Left(error) if !config.retryableErrors(error) =>
          Sync[F].pure(Left(NonRetryableError(error)))
          
        case Left(error) if remaining > 0 =>
          val delay = calculateDelay(attemptNumber)
          val jitteredDelay = if (config.jitter) addJitter(delay) else delay
          
          Async[F].sleep(jitteredDelay) >> attempt(remaining - 1, attemptNumber + 1)
          
        case Left(error) =>
          Sync[F].pure(Left(MaxRetriesExceeded(error, attemptNumber)))
      }
    }
    
    attempt(config.maxRetries, 1)
  }
  
  private def calculateDelay(attemptNumber: Int): FiniteDuration = {
    val baseDelay = config.strategy match {
      case Exponential =>
        val delayMs = config.initialDelay.toMillis * math.pow(2, attemptNumber - 1).toLong
        delayMs.millis
        
      case Linear =>
        val delayMs = config.initialDelay.toMillis * attemptNumber
        delayMs.millis
        
      case Fibonacci =>
        val fib = fibonacci(attemptNumber)
        (config.initialDelay.toMillis * fib).millis
    }
    
    baseDelay.min(config.maxDelay)
  }
  
  private def addJitter(delay: FiniteDuration): FiniteDuration = {
    val jitterAmount = delay.toMillis * 0.1 // 10% de jitter
    val jitter = random.nextLong(-jitterAmount.toLong, jitterAmount.toLong)
    (delay.toMillis + jitter).millis.max(1.milli)
  }
  
  private def fibonacci(n: Int): Long = {
    if (n <= 1) 1
    else {
      var a = 1L
      var b = 1L
      for (_ <- 2 to n) {
        val temp = a + b
        a = b
        b = temp
      }
      b
    }
  }
  
  /**
   * Retry avec métriques et logging
   */
  def retryWithMetrics[A](
    action: F[A],
    metrics: RetryMetrics[F]
  ): F[Either[RetryError, A]] = {
    val startTime = System.nanoTime()
    
    retry(action).flatTap {
      case Right(_) =>
        metrics.recordSuccess(System.nanoTime() - startTime)
      case Left(error) =>
        metrics.recordFailure(error)
    }
  }
}

// Filtrage des erreurs retryables
def isRetryable(error: Throwable): Boolean = error match {
  case _: java.net.ConnectException => true
  case _: java.net.SocketTimeoutException => true
  case _: java.util.concurrent.TimeoutException => true
  case _: javax.net.ssl.SSLException => true
  case e: java.io.IOException if e.getMessage.contains("Connection reset") => true
  case e: RuntimeException if e.getMessage.contains("503") => true
  case e: RuntimeException if e.getMessage.contains("429") => true // Rate limit
  case _ => false
}

sealed trait RetryError
case class NonRetryableError(cause: Throwable) extends RetryError
case class MaxRetriesExceeded(cause: Throwable, attempts: Int) extends RetryError

trait RetryMetrics[F[_]] {
  def recordSuccess(durationNanos: Long): F[Unit]
  def recordFailure(error: RetryError): F[Unit]
}

// Exemple d'utilisation
object RetryExample {
  def callExternalService[F[_]: Async](
    retryPolicy: AdvancedRetryPolicy[F]
  ): F[String] = {
    retryPolicy.retry(
      httpClient.get("https://api.external.com/data")
    ).flatMap {
      case Right(response) => Async[F].pure(response)
      case Left(error) => Async[F].raiseError(new RuntimeException(s"Failed after retries: $error"))
    }
  }
}
```

> ⚠️ **Attention** : Ne jamais retry sur des erreurs 4xx (sauf 429 rate limit), car elles indiquent des erreurs client qui ne seront pas résolues par un retry.

> ✓ **Bonnes pratiques** :
> - Utiliser le jitter pour éviter le "thundering herd problem"
> - Filtrer les erreurs non-retryables (4xx sauf 429)
> - Limiter le nombre de tentatives (3-5 généralement suffisant)
> - Logger chaque tentative pour le debugging
> - Monitorer les métriques de retry (taux de succès, latence)

---

#### 7. Timeout Patterns

> 💡 **Conseil** : Les timeouts sont essentiels pour éviter qu'une opération bloquante ne paralyse tout le système. Utilisez des timeouts adaptés à chaque type d'opération.

**Stratégies de timeout** :

| Type d'opération | Timeout recommandé | Justification |
|------------------|-------------------|---------------|
| **API REST locale** | 1-2 secondes | Réseau interne rapide |
| **API REST externe** | 5-10 secondes | Réseau externe variable |
| **Requête DB simple** | 500ms-1s | DB locale rapide |
| **Requête DB complexe** | 5-10 secondes | Requêtes analytiques |
| **Calcul de risque** | 30-60 secondes | Calculs intensifs |
| **Streaming Kafka** | 30 secondes | Traitement par batch |

**Implémentation complète avec timeout adaptatif** :

```scala
package com.bank.resilience

import cats.effect.IO
import cats.effect.Temporal
import cats.effect.std.Semaphore
import cats.syntax.all._
import scala.concurrent.duration._

sealed trait TimeoutStrategy
case class FixedTimeout(duration: FiniteDuration) extends TimeoutStrategy
case class AdaptiveTimeout(
  initialTimeout: FiniteDuration,
  maxTimeout: FiniteDuration,
  backoffMultiplier: Double = 1.5
) extends TimeoutStrategy

class TimeoutManager[F[_]: Temporal](
  strategy: TimeoutStrategy = FixedTimeout(5.seconds)
) {
  
  /**
   * Timeout simple avec fallback
   */
  def withTimeout[A](
    action: F[A],
    timeout: FiniteDuration,
    fallback: F[A]
  ): F[A] = {
    Temporal[F].race(
      action,
      Temporal[F].sleep(timeout) >> fallback
    ).map {
      case Left(result) => result
      case Right(fallbackResult) => fallbackResult
    }
  }
  
  /**
   * Timeout avec gestion d'erreur
   */
  def timeout[A](
    action: F[A],
    timeout: FiniteDuration
  ): F[Either[TimeoutError, A]] = {
    Temporal[F].race(
      action.map(Right(_)),
      Temporal[F].sleep(timeout).as(Left(TimeoutExceeded(timeout)))
    ).map(_.merge)
  }
  
  /**
   * Timeout adaptatif basé sur l'historique
   */
  class AdaptiveTimeoutManager[F[_]: Temporal](
    initialTimeout: FiniteDuration,
    maxTimeout: FiniteDuration
  ) {
    private var currentTimeout = initialTimeout
    
    def executeWithAdaptiveTimeout[A](action: F[A]): F[Either[TimeoutError, A]] = {
      val startTime = System.nanoTime()
      
      timeout(action, currentTimeout).flatTap {
        case Right(_) =>
          val duration = (System.nanoTime() - startTime).nanos
          // Ajuster le timeout si l'opération était rapide
          if (duration < currentTimeout * 0.5) {
            currentTimeout = (currentTimeout * 0.9).max(initialTimeout)
          }
          
        case Left(_) =>
          // Augmenter le timeout si timeout atteint
          currentTimeout = (currentTimeout * 1.5).min(maxTimeout)
      }
    }
  }
  
  /**
   * Timeout par couches (cascade)
   * 
   * Exemple : Timeout court pour cache, moyen pour DB, long pour service externe
   */
  def layeredTimeout[A](
    cacheAction: F[Option[A]],
    dbAction: F[Option[A]],
    externalAction: F[A],
    cacheTimeout: FiniteDuration = 100.millis,
    dbTimeout: FiniteDuration = 1.second,
    externalTimeout: FiniteDuration = 5.seconds
  ): F[A] = {
    timeout(cacheAction, cacheTimeout).flatMap {
      case Right(Some(value)) => Temporal[F].pure(value)
      case Right(None) | Left(_) =>
        timeout(dbAction, dbTimeout).flatMap {
          case Right(Some(value)) => Temporal[F].pure(value)
          case Right(None) | Left(_) =>
            timeout(externalAction, externalTimeout).flatMap {
              case Right(value) => Temporal[F].pure(value)
              case Left(error) => Temporal[F].raiseError(new RuntimeException(s"All timeouts exceeded: $error"))
            }
        }
    }
  }
}

sealed trait TimeoutError
case class TimeoutExceeded(timeout: FiniteDuration) extends TimeoutError

// Exemple d'utilisation avec http4s
object TimeoutExample {
  import org.http4s.client.Client
  import org.http4s.Request
  
  def callWithTimeout[F[_]: Temporal](
    client: Client[F],
    request: Request[F],
    timeout: FiniteDuration = 5.seconds
  ): F[Either[TimeoutError, String]] = {
    val timeoutManager = new TimeoutManager[F]()
    
    timeoutManager.timeout(
      client.expect[String](request),
      timeout
    )
  }
}
```

> ✓ **Bonnes pratiques** :
> - Utiliser des timeouts adaptatifs pour les opérations variables
> - Implémenter des timeouts par couches (cache → DB → externe)
> - Logger les timeouts pour identifier les goulots d'étranglement
> - Monitorer le taux de timeouts par service

### Design Patterns fonctionnels

#### 1. Tagless Final

```scala
package com.bank.tagless

import cats.Monad

// Algebras (interfaces fonctionnelles)
trait AccountRepository[F[_]] {
  def findById(id: UUID): F[Option[Account]]
  def save(account: Account): F[Account]
}

trait EventPublisher[F[_]] {
  def publish(event: AccountEvent): F[Unit]
}

// Service avec effets abstraits
class AccountService[F[_]: Monad](
  repository: AccountRepository[F],
  eventPublisher: EventPublisher[F]
) {
  def deposit(accountId: UUID, amount: BigDecimal): F[Either[String, Account]] = {
    for {
      accountOpt <- repository.findById(accountId)
      result <- accountOpt match {
        case None => Monad[F].pure(Left("Account not found"))
        case Some(account) =>
          account.deposit(Money(amount, CurrencyCode("EUR"))) match {
            case Left(error) => Monad[F].pure(Left(error))
            case Right(updated) =>
              for {
                saved <- repository.save(updated)
                _ <- eventPublisher.publish(FundsDeposited(accountId, amount))
              } yield Right(saved)
          }
      }
    } yield result
  }
}

// Implémentations concrètes
class DoobieAccountRepository[F[_]: Async](transactor: Transactor[F])
  extends AccountRepository[F] {
  // Implementation...
}

class KafkaEventPublisher[F[_]: Async](producer: KafkaProducer[F])
  extends EventPublisher[F] {
  // Implementation...
}
```

#### 2. Free Monad pour DSL

```scala
package com.bank.free

import cats.free.Free
import cats.free.Free.liftF

sealed trait AccountOperation[A]
case class FindAccount(id: UUID) extends AccountOperation[Option[Account]]
case class SaveAccount(account: Account) extends AccountOperation[Account]
case class PublishEvent(event: AccountEvent) extends AccountOperation[Unit]

type AccountProgram[A] = Free[AccountOperation, A]

object AccountDSL {
  def findAccount(id: UUID): AccountProgram[Option[Account]] =
    liftF(FindAccount(id))
  
  def saveAccount(account: Account): AccountProgram[Account] =
    liftF(SaveAccount(account))
  
  def publishEvent(event: AccountEvent): AccountProgram[Unit] =
    liftF(PublishEvent(event))
}

// Interpréteur
class AccountInterpreter[F[_]: Monad](
  repository: AccountRepository[F],
  eventPublisher: EventPublisher[F]
) extends (AccountOperation ~> F) {
  
  def apply[A](op: AccountOperation[A]): F[A] = op match {
    case FindAccount(id) => repository.findById(id)
    case SaveAccount(account) => repository.save(account)
    case PublishEvent(event) => eventPublisher.publish(event)
  }
}

// Usage
val program: AccountProgram[Either[String, Account]] = for {
  accountOpt <- AccountDSL.findAccount(accountId)
  account <- accountOpt match {
    case None => Free.pure(Left("Not found"))
    case Some(acc) => 
      AccountDSL.saveAccount(acc).map(Right(_))
  }
  _ <- AccountDSL.publishEvent(AccountUpdated(accountId))
} yield account

val interpreter = new AccountInterpreter(repository, eventPublisher)
val result = program.foldMap(interpreter)
```

#### 3. Reader Monad pour dépendances

```scala
package com.bank.reader

import cats.data.Reader
import cats.Monad

case class AppConfig(
  databaseUrl: String,
  kafkaBootstrapServers: String,
  redisHost: String
)

case class AppDependencies(
  accountRepository: AccountRepository[IO],
  eventPublisher: EventPublisher[IO],
  cache: Cache[IO]
)

type App[A] = Reader[AppDependencies, A]

class AccountServiceReader {
  def deposit(accountId: UUID, amount: BigDecimal): App[Either[String, Account]] =
    Reader { deps =>
      // Use deps.accountRepository, deps.eventPublisher, etc.
      ???
    }
}
```

### Patterns de performance

> 💡 **Conseil** : La performance est souvent un compromis entre mémoire et CPU. Mesurez avant d'optimiser et utilisez des métriques pour valider les améliorations.

#### Tableau de stratégies de cache

| Stratégie | Hit Rate | Latence | Mémoire | Complexité | Cas d'usage |
|-----------|----------|---------|---------|-------------|-------------|
| **TTL Cache** | Moyen | Faible | Faible | Faible | Données avec expiration naturelle |
| **LRU Cache** | Élevé | Faible | Moyen | Moyenne | Données fréquemment accédées |
| **Write-Through** | Élevé | Moyenne | Moyen | Moyenne | Cohérence forte requise |
| **Write-Back** | Élevé | Faible | Faible | Élevée | Performance maximale |
| **Distributed Cache** | Élevé | Moyenne | Faible | Très élevée | Multi-instances |

#### 1. Caching avec TTL

```scala
package com.bank.cache

import cats.effect.IO
import cats.effect.Ref
import scala.concurrent.duration._

class TTLCache[K, V](
  ttl: FiniteDuration
) {
  private case class CachedValue(value: V, expiresAt: Long)
  
  private val cache: Ref[IO, Map[K, CachedValue]] = Ref.unsafe(Map.empty)
  
  def get(key: K): IO[Option[V]] = {
    cache.get.map { map =>
      map.get(key).filter(_.expiresAt > System.currentTimeMillis()).map(_.value)
    }
  }
  
  def put(key: K, value: V): IO[Unit] = {
    val expiresAt = System.currentTimeMillis() + ttl.toMillis
    cache.update(_ + (key -> CachedValue(value, expiresAt)))
  }
  
  def invalidate(key: K): IO[Unit] = {
    cache.update(_ - key)
  }
}
```

#### 2. Batch Processing

> ⚠️ **Attention** : Le dimensionnement du batch est critique. Un batch trop petit augmente la surcharge, un batch trop grand peut causer des timeouts et une consommation mémoire excessive.

**Formule d'optimisation de la taille de batch :**
```
Taille optimale = min(
    Mémoire disponible / Taille moyenne item,
    Throughput cible / Taux d'arrivée,
    Latence max acceptable / Temps traitement unitaire
)
```

**Exemple de calcul :**
- Mémoire disponible : 1GB = 1,073,741,824 bytes
- Taille moyenne item : 1KB = 1,024 bytes
- Throughput cible : 10,000 items/sec
- Taux d'arrivée : 5,000 items/sec
- Latence max : 100ms
- Temps traitement : 10ms/item

```
Taille max mémoire = 1,073,741,824 / 1,024 = 1,048,576 items
Taille max débit = 10,000 / 5,000 = 2 items (trop petit!)
Taille max latence = 100 / 10 = 10 items

Taille optimale = min(1,048,576, 2, 10) = 10 items
```

> 💡 **Conseil** : Ajustez dynamiquement la taille du batch selon la charge. Utilisez des métriques pour monitorer le throughput et la latence.

```scala
package com.bank.batch

import cats.effect.IO
import fs2.Stream

class BatchProcessor[A, B](
  initialBatchSize: Int = 100,
  batchTimeout: FiniteDuration = 1.second,
  maxBatchSize: Int = 1000,
  minBatchSize: Int = 10
) {
  
  private var currentBatchSize = initialBatchSize
  
  def processBatch(items: List[A]): IO[List[B]] = {
    // Process batch et mesurer le temps
    val start = System.nanoTime()
    val result = processItems(items)
    val duration = (System.nanoTime() - start) / 1_000_000 // ms
    
    // Ajuster dynamiquement la taille du batch
    adjustBatchSize(items.size, duration)
    
    result
  }
  
  private def adjustBatchSize(processedSize: Int, durationMs: Long): Unit = {
    val throughput = processedSize.toDouble / (durationMs / 1000.0)
    
    // Si throughput élevé et latence acceptable, augmenter le batch
    if (throughput > 1000 && durationMs < 50 && currentBatchSize < maxBatchSize) {
      currentBatchSize = Math.min(currentBatchSize * 2, maxBatchSize)
    }
    // Si latence trop élevée, réduire le batch
    else if (durationMs > 200 && currentBatchSize > minBatchSize) {
      currentBatchSize = Math.max(currentBatchSize / 2, minBatchSize)
    }
  }
  
  def processStream(stream: Stream[IO, A]): Stream[IO, B] = {
    stream
      .groupWithin(currentBatchSize, batchTimeout)
      .evalMap { chunk =>
        processBatch(chunk.toList)
      }
      .flatMap(Stream.emits)
  }
  
  private def processItems(items: List[A]): IO[List[B]] = {
    // Implémentation du traitement
    ???
  }
}
```

---

#### 8. Health Check Patterns

> 💡 **Conseil** : Les health checks permettent de détecter rapidement les problèmes et de prendre des décisions automatiques (circuit breaker, load balancer, etc.).

**Types de health checks** :

| Type | Description | Fréquence | Cas d'usage |
|------|-------------|-----------|------------|
| **Liveness** | Service est-il vivant ? | 10-30s | Redémarrage automatique |
| **Readiness** | Service est-il prêt ? | 5-10s | Load balancing |
| **Startup** | Service a-t-il démarré ? | 1-5s | Déploiement Kubernetes |
| **Deep** | Vérification complète | 60s+ | Monitoring proactif |

**Implémentation complète avec http4s** :

```scala
package com.bank.health

import cats.effect.IO
import cats.effect.Ref
import cats.effect.Temporal
import org.http4s.HttpRoutes
import org.http4s.dsl.io._
import org.http4s.circe.CirceEntityCodec._
import io.circe.generic.auto._
import scala.concurrent.duration._

sealed trait HealthStatus
case object Healthy extends HealthStatus
case object Degraded extends HealthStatus
case object Unhealthy extends HealthStatus

case class HealthCheckResult(
  status: HealthStatus,
  component: String,
  message: Option[String] = None,
  timestamp: Long = System.currentTimeMillis(),
  details: Map[String, Any] = Map.empty
)

case class AggregateHealthResult(
  overall: HealthStatus,
  checks: List[HealthCheckResult],
  timestamp: Long = System.currentTimeMillis()
)

trait HealthCheck[F[_]] {
  def check(): F[HealthCheckResult]
  def name: String
}

class DatabaseHealthCheck[F[_]: Temporal](
  dbClient: DatabaseClient[F]
) extends HealthCheck[F] {
  
  def name: String = "database"
  
  def check(): F[HealthCheckResult] = {
    val startTime = System.nanoTime()
    
    dbClient.ping().timeout(2.seconds).attempt.map {
      case Right(_) =>
        val latency = (System.nanoTime() - startTime).nanos
        HealthCheckResult(
          status = if (latency < 100.millis) Healthy else Degraded,
          component = name,
          details = Map("latency_ms" -> latency.toMillis)
        )
        
      case Left(error) =>
        HealthCheckResult(
          status = Unhealthy,
          component = name,
          message = Some(error.getMessage)
        )
    }
  }
}

class HealthCheckService[F[_]: Temporal](
  checks: List[HealthCheck[F]]
) {
  
  def checkAll(): F[AggregateHealthResult] = {
    checks.parTraverse(_.check()).map { results =>
      val overall = determineOverallStatus(results)
      AggregateHealthResult(overall, results)
    }
  }
  
  def liveness(): F[HealthCheckResult] = {
    HealthCheckResult(
      status = Healthy,
      component = "liveness",
      message = Some("Service is alive")
    ).pure[F]
  }
  
  def readiness(): F[AggregateHealthResult] = {
    val criticalChecks = checks.filter(_.name match {
      case "database" | "cache" => true
      case _ => false
    })
    
    criticalChecks.parTraverse(_.check()).map { results =>
      val overall = determineOverallStatus(results)
      AggregateHealthResult(overall, results)
    }
  }
  
  private def determineOverallStatus(results: List[HealthCheckResult]): HealthStatus = {
    if (results.exists(_.status == Unhealthy)) Unhealthy
    else if (results.exists(_.status == Degraded)) Degraded
    else Healthy
  }
  
  def routes: HttpRoutes[F] = {
    HttpRoutes.of[F] {
      case GET -> Root / "health" =>
        checkAll().flatMap(result => Ok(result))
        
      case GET -> Root / "health" / "liveness" =>
        liveness().flatMap(result => Ok(result))
        
      case GET -> Root / "health" / "readiness" =>
        readiness().flatMap(result => Ok(result))
    }
  }
}
```

> ✓ **Bonnes pratiques** :
> - Implémenter des health checks légers pour liveness (< 100ms)
> - Vérifier les dépendances critiques pour readiness
> - Utiliser un cache pour éviter la surcharge
> - Exposer les métriques de health dans Prometheus
> - Configurer des alertes sur les health checks

---

Ces patterns d'architecture et de design sont essentiels pour construire des systèmes bancaires robustes, performants et maintenables avec Scala.

