# 12.5. Design patterns pour performance (bulkhead, circuit breaker)

## L'isolation et la résilience : protéger les performances du système

Dans un système bancaire distribué, un problème dans un service ne doit pas affecter les autres. Les patterns de bulkhead et circuit breaker permettent d'isoler les défaillances et de protéger les performances globales du système, garantissant qu'un service lent ou défaillant n'entraîne pas la dégradation de l'ensemble.

### Pattern Bulkhead

Le bulkhead isole les ressources pour éviter qu'un problème ne se propage :

```scala
package com.bank.resilience.bulkhead

import cats.effect.{IO, Resource}
import cats.effect.std.Semaphore
import scala.concurrent.ExecutionContext
import java.util.concurrent.{Executors, ThreadPoolExecutor, TimeUnit}

// Bulkhead pour isoler les ressources
class Bulkhead(
  name: String,
  maxConcurrency: Int,
  maxQueueSize: Int = 100
) {

  private val semaphore = Semaphore[IO](maxConcurrency).unsafeRunSync()
  private val executor = Executors.newFixedThreadPool(maxConcurrency)
    .asInstanceOf[ThreadPoolExecutor]

  // Exécuter une tâche dans le bulkhead
  def execute[A](task: IO[A]): IO[A] = {
    semaphore.acquire.bracket { _ =>
      IO.fromFuture(IO(task.unsafeRunSync()))(ExecutionContext.fromExecutor(executor))
    } { _ =>
      semaphore.release
    }
  }

  // Vérifier l'état du bulkhead
  def getStatus(): BulkheadStatus = {
    BulkheadStatus(
      name = name,
      maxConcurrency = maxConcurrency,
      currentConcurrency = maxConcurrency - semaphore.available.unsafeRunSync(),
      queueSize = executor.getQueue.size(),
      activeThreads = executor.getActiveCount
    )
  }
}

case class BulkheadStatus(
  name: String,
  maxConcurrency: Int,
  currentConcurrency: Int,
  queueSize: Int,
  activeThreads: Int
)

// Bulkhead par type de service
class ServiceBulkheads {
  
  // Bulkhead pour les services critiques
  val criticalServicesBulkhead = new Bulkhead(
    name = "critical-services",
    maxConcurrency = 50,
    maxQueueSize = 200
  )

  // Bulkhead pour les services standards
  val standardServicesBulkhead = new Bulkhead(
    name = "standard-services",
    maxConcurrency = 100,
    maxQueueSize = 500
  )

  // Bulkhead pour les services batch
  val batchServicesBulkhead = new Bulkhead(
    name = "batch-services",
    maxConcurrency = 10,
    maxQueueSize = 50
  )

  // Bulkhead pour les services externes
  val externalServicesBulkhead = new Bulkhead(
    name = "external-services",
    maxConcurrency = 20,
    maxQueueSize = 100
  )

  // Exécuter selon le type de service
  def execute[A](
    serviceType: ServiceType,
    task: IO[A]
  ): IO[A] = {
    serviceType match {
      case ServiceType.Critical => criticalServicesBulkhead.execute(task)
      case ServiceType.Standard => standardServicesBulkhead.execute(task)
      case ServiceType.Batch => batchServicesBulkhead.execute(task)
      case ServiceType.External => externalServicesBulkhead.execute(task)
    }
  }
}

sealed trait ServiceType
object ServiceType {
  case object Critical extends ServiceType
  case object Standard extends ServiceType
  case object Batch extends ServiceType
  case object External extends ServiceType
}
```

### Pattern Circuit Breaker

Le circuit breaker protège contre les appels répétés à un service défaillant :

```scala
package com.bank.resilience.circuitbreaker

import cats.effect.IO
import cats.effect.Ref
import cats.effect.Temporal
import java.time.Instant
import scala.concurrent.duration._

// États du circuit breaker
sealed trait CircuitState
object CircuitState {
  case object Closed extends CircuitState // Normal, les appels passent
  case object Open extends CircuitState // Service défaillant, les appels sont bloqués
  case object HalfOpen extends CircuitState // Test de récupération
}

// Circuit breaker
class CircuitBreaker(
  name: String,
  failureThreshold: Int = 5,
  successThreshold: Int = 2,
  timeout: Duration = 60 seconds,
  resetTimeout: Duration = 30 seconds
)(implicit timer: Temporal[IO]) {

  private val stateRef = Ref.of[IO, CircuitState](CircuitState.Closed).unsafeRunSync()
  private val failureCountRef = Ref.of[IO, Int](0).unsafeRunSync()
  private val successCountRef = Ref.of[IO, Int](0).unsafeRunSync()
  private val lastFailureTimeRef = Ref.of[IO, Option[Instant]](None).unsafeRunSync()

  // Exécuter une opération avec protection circuit breaker
  def execute[A](operation: IO[A]): IO[A] = {
    for {
      state <- stateRef.get
      result <- state match {
        case CircuitState.Closed =>
          executeWithMonitoring(operation)
        case CircuitState.Open =>
          checkResetTimeout().flatMap {
            case true => executeWithMonitoring(operation)
            case false => IO.raiseError(new CircuitBreakerOpenException(name))
          }
        case CircuitState.HalfOpen =>
          executeHalfOpen(operation)
      }
    } yield result
  }

  private def executeWithMonitoring[A](operation: IO[A]): IO[A] = {
    operation.attempt.flatMap {
      case Right(value) =>
        onSuccess()
        IO.pure(value)
      case Left(error) =>
        onFailure()
        IO.raiseError(error)
    }
  }

  private def executeHalfOpen[A](operation: IO[A]): IO[A] = {
    operation.attempt.flatMap {
      case Right(value) =>
        onHalfOpenSuccess()
        IO.pure(value)
      case Left(error) =>
        onHalfOpenFailure()
        IO.raiseError(error)
    }
  }

  private def onSuccess(): IO[Unit] = {
    for {
      _ <- failureCountRef.set(0)
      _ <- lastFailureTimeRef.set(None)
    } yield ()
  }

  private def onFailure(): IO[Unit] = {
    for {
      currentFailures <- failureCountRef.get
      newFailures = currentFailures + 1
      _ <- failureCountRef.set(newFailures)
      _ <- lastFailureTimeRef.set(Some(Instant.now()))
      
      // Ouvrir le circuit si le seuil est atteint
      _ <- if (newFailures >= failureThreshold) {
        stateRef.set(CircuitState.Open)
      } else {
        IO.unit
      }
    } yield ()
  }

  private def onHalfOpenSuccess(): IO[Unit] = {
    for {
      currentSuccess <- successCountRef.get
      newSuccess = currentSuccess + 1
      _ <- successCountRef.set(newSuccess)
      
      // Fermer le circuit si le seuil de succès est atteint
      _ <- if (newSuccess >= successThreshold) {
        stateRef.set(CircuitState.Closed) >>
        successCountRef.set(0)
      } else {
        IO.unit
      }
    } yield ()
  }

  private def onHalfOpenFailure(): IO[Unit] = {
    for {
      _ <- stateRef.set(CircuitState.Open)
      _ <- successCountRef.set(0)
      _ <- lastFailureTimeRef.set(Some(Instant.now()))
    } yield ()
  }

  private def checkResetTimeout(): IO[Boolean] = {
    for {
      lastFailure <- lastFailureTimeRef.get
      now = Instant.now()
      shouldReset = lastFailure.exists { failureTime =>
        Duration.between(failureTime, now).toSeconds >= resetTimeout.toSeconds
      }
      
      _ <- if (shouldReset) {
        stateRef.set(CircuitState.HalfOpen) >>
        successCountRef.set(0)
      } else {
        IO.unit
      }
    } yield shouldReset
  }

  def getState(): IO[CircuitState] = stateRef.get
  def getFailureCount(): IO[Int] = failureCountRef.get
}

class CircuitBreakerOpenException(serviceName: String) 
  extends Exception(s"Circuit breaker is open for service: $serviceName")

// Gestionnaire de circuit breakers
class CircuitBreakerManager {
  
  private val breakers = scala.collection.mutable.Map[String, CircuitBreaker]()

  def getOrCreate(name: String): CircuitBreaker = {
    breakers.getOrElseUpdate(name, new CircuitBreaker(name))
  }

  def getStatus(name: String): Option[CircuitBreakerStatus] = {
    breakers.get(name).map { breaker =>
      CircuitBreakerStatus(
        name = name,
        state = breaker.getState().unsafeRunSync(),
        failureCount = breaker.getFailureCount().unsafeRunSync()
      )
    }
  }

  def getAllStatuses(): Map[String, CircuitBreakerStatus] = {
    breakers.map { case (name, breaker) =>
      name -> CircuitBreakerStatus(
        name = name,
        state = breaker.getState().unsafeRunSync(),
        failureCount = breaker.getFailureCount().unsafeRunSync()
      )
    }.toMap
  }
}

case class CircuitBreakerStatus(
  name: String,
  state: CircuitState,
  failureCount: Int
)
```

### Combinaison Bulkhead + Circuit Breaker

Combiner les deux patterns pour une résilience maximale :

```scala
package com.bank.resilience.combined

import cats.effect.IO
import com.bank.resilience.bulkhead.{Bulkhead, ServiceBulkheads}
import com.bank.resilience.circuitbreaker.{CircuitBreaker, CircuitBreakerManager}

// Service résilient combinant bulkhead et circuit breaker
class ResilientService(
  serviceName: String,
  bulkhead: Bulkhead,
  circuitBreaker: CircuitBreaker
) {

  def call[A](operation: IO[A]): IO[A] = {
    // D'abord vérifier le circuit breaker
    circuitBreaker.execute(
      // Puis exécuter dans le bulkhead
      bulkhead.execute(operation)
    )
  }

  def callWithFallback[A](
    operation: IO[A],
    fallback: IO[A]
  ): IO[A] = {
    call(operation).handleErrorWith { _ =>
      fallback
    }
  }

  def callWithRetry[A](
    operation: IO[A],
    maxRetries: Int = 3,
    delay: Duration = 1 second
  ): IO[A] = {
    def retry(remaining: Int): IO[A] = {
      call(operation).handleErrorWith { error =>
        if (remaining > 0) {
          IO.sleep(delay) >> retry(remaining - 1)
        } else {
          IO.raiseError(error)
        }
      }
    }
    retry(maxRetries)
  }
}

// Factory pour créer des services résilients
class ResilientServiceFactory(
  bulkheads: ServiceBulkheads,
  circuitBreakers: CircuitBreakerManager
) {

  def createService(
    serviceName: String,
    serviceType: ServiceType,
    failureThreshold: Int = 5
  ): ResilientService = {
    val bulkhead = serviceType match {
      case ServiceType.Critical => bulkheads.criticalServicesBulkhead
      case ServiceType.Standard => bulkheads.standardServicesBulkhead
      case ServiceType.Batch => bulkheads.batchServicesBulkhead
      case ServiceType.External => bulkheads.externalServicesBulkhead
    }
    
    val circuitBreaker = circuitBreakers.getOrCreate(serviceName)
    
    new ResilientService(serviceName, bulkhead, circuitBreaker)
  }
}
```

### Monitoring et métriques

Surveiller les bulkheads et circuit breakers :

```scala
package com.bank.resilience.monitoring

import cats.effect.IO
import io.micrometer.core.instrument.MeterRegistry

// Métriques pour la résilience
class ResilienceMetrics(
  registry: MeterRegistry,
  bulkheads: ServiceBulkheads,
  circuitBreakers: CircuitBreakerManager
) {

  def recordBulkheadMetrics(): IO[Unit] = {
    IO {
      val status = bulkheads.criticalServicesBulkhead.getStatus()
      registry.gauge("bulkhead.concurrency", status.currentConcurrency)
      registry.gauge("bulkhead.queue.size", status.queueSize)
      registry.gauge("bulkhead.active.threads", status.activeThreads)
    }
  }

  def recordCircuitBreakerMetrics(): IO[Unit] = {
    IO {
      circuitBreakers.getAllStatuses().foreach { case (name, status) =>
        val stateValue = status.state match {
          case CircuitState.Closed => 0
          case CircuitState.Open => 1
          case CircuitState.HalfOpen => 2
        }
        registry.gauge("circuitbreaker.state", stateValue, "service", name)
        registry.gauge("circuitbreaker.failures", status.failureCount, "service", name)
      }
    }
  }

  def startMonitoring(): IO[Unit] = {
    // Enregistrer les métriques périodiquement
    IO.unit // Simplifié
  }
}
```

Les patterns de bulkhead et circuit breaker sont essentiels pour maintenir les performances et la résilience dans un système bancaire distribué, isolant les défaillances et protégeant les services critiques.

