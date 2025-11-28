# 13.5. Simulation de pannes et reprise automatique

## Tester la résilience : préparer le système aux pires scénarios

Dans un système bancaire, les pannes sont inévitables. La simulation de pannes (chaos engineering) et la reprise automatique permettent de tester et d'améliorer la résilience du système, garantissant qu'il peut récupérer automatiquement des défaillances sans intervention manuelle.

### Simulation de pannes

Simuler différents types de pannes pour tester la résilience :

```scala
package com.bank.chaos.engineering

import cats.effect.IO
import cats.effect.Temporal
import java.time.{Duration, Instant}
import scala.concurrent.duration._
import scala.util.Random

// Types de pannes
sealed trait FailureType
object FailureType {
  case object NetworkPartition extends FailureType
  case object ServiceCrash extends FailureType
  case object HighLatency extends FailureType
  case object MemoryLeak extends FailureType
  case object CPUExhaustion extends FailureType
  case object DiskFull extends FailureType
  case object DatabaseFailure extends FailureType
  case object KafkaBrokerFailure extends FailureType
}

// Scénario de chaos
case class ChaosScenario(
  id: String,
  name: String,
  failureType: FailureType,
  target: String, // Service ou composant ciblé
  duration: Duration,
  probability: Double = 1.0, // Probabilité d'exécution
  recoveryTime: Duration
)

// Moteur de chaos
class ChaosEngine(
  failureInjector: FailureInjector,
  recoveryManager: RecoveryManager
) {

  // Exécuter un scénario de chaos
  def executeScenario(scenario: ChaosScenario): IO[ChaosResult] = {
    for {
      // Vérifier la probabilité
      shouldExecute <- IO(Random.nextDouble() < scenario.probability)
      
      result <- if (shouldExecute) {
        for {
          // Injecter la panne
          injectionResult <- injectFailure(scenario)
          
          // Attendre la durée de la panne
          _ <- Temporal[IO].sleep(scenario.duration)
          
          // Vérifier la récupération automatique
          recoveryResult <- checkRecovery(scenario)
          
          // Si pas de récupération automatique, déclencher manuellement
          finalResult <- if (!recoveryResult.autoRecovered) {
            triggerManualRecovery(scenario)
          } else {
            IO.pure(recoveryResult)
          }
          
        } yield ChaosResult(
          scenario = scenario,
          injectionSuccess = injectionResult.success,
          autoRecovery = finalResult.autoRecovered,
          recoveryTime = finalResult.recoveryTime,
          impact = assessImpact(scenario),
          timestamp = Instant.now()
        )
      } else {
        IO.pure(ChaosResult(
          scenario = scenario,
          injectionSuccess = false,
          autoRecovery = true,
          recoveryTime = Duration.ZERO,
          impact = Impact.None,
          timestamp = Instant.now()
        ))
      }
    } yield result
  }

  private def injectFailure(scenario: ChaosScenario): IO[InjectionResult] = {
    scenario.failureType match {
      case FailureType.NetworkPartition =>
        failureInjector.partitionNetwork(scenario.target)
      case FailureType.ServiceCrash =>
        failureInjector.crashService(scenario.target)
      case FailureType.HighLatency =>
        failureInjector.injectLatency(scenario.target, Duration.ofSeconds(5))
      case FailureType.MemoryLeak =>
        failureInjector.injectMemoryLeak(scenario.target)
      case FailureType.CPUExhaustion =>
        failureInjector.exhaustCPU(scenario.target)
      case FailureType.DiskFull =>
        failureInjector.fillDisk(scenario.target)
      case FailureType.DatabaseFailure =>
        failureInjector.failDatabase(scenario.target)
      case FailureType.KafkaBrokerFailure =>
        failureInjector.failKafkaBroker(scenario.target)
    }
  }

  private def checkRecovery(scenario: ChaosScenario): IO[RecoveryResult] = {
    recoveryManager.checkAutoRecovery(scenario.target).map { recovered =>
      RecoveryResult(
        autoRecovered = recovered,
        recoveryTime = if (recovered) Duration.ofSeconds(30) else Duration.ZERO
      )
    }
  }

  private def triggerManualRecovery(scenario: ChaosScenario): IO[RecoveryResult] = {
    recoveryManager.triggerRecovery(scenario.target).map { success =>
      RecoveryResult(
        autoRecovered = false,
        recoveryTime = Duration.ofMinutes(5)
      )
    }
  }

  private def assessImpact(scenario: ChaosScenario): Impact = {
    // Évaluer l'impact de la panne
    Impact.Medium // Simplifié
  }
}

case class ChaosResult(
  scenario: ChaosScenario,
  injectionSuccess: Boolean,
  autoRecovery: Boolean,
  recoveryTime: Duration,
  impact: Impact,
  timestamp: Instant
)

case class InjectionResult(
  success: Boolean,
  error: Option[String] = None
)

case class RecoveryResult(
  autoRecovered: Boolean,
  recoveryTime: Duration
)

sealed trait Impact
object Impact {
  case object None extends Impact
  case object Low extends Impact
  case object Medium extends Impact
  case object High extends Impact
  case object Critical extends Impact
}
```

### Injecteur de pannes

Injecter différents types de pannes :

```scala
package com.bank.chaos.injection

import cats.effect.IO
import java.time.Duration
import scala.concurrent.duration._

// Injecteur de pannes
class FailureInjector(
  kubernetesClient: KubernetesClient,
  networkManager: NetworkManager
) {

  // Partitionner le réseau
  def partitionNetwork(service: String): IO[InjectionResult] = {
    IO {
      // Isoler le service du reste du réseau
      networkManager.isolateService(service)
      InjectionResult(success = true)
    }
  }

  // Planter un service
  def crashService(service: String): IO[InjectionResult] = {
    IO {
      // Tuer les pods du service
      kubernetesClient.deletePods(service)
      InjectionResult(success = true)
    }
  }

  // Injecter de la latence
  def injectLatency(service: String, latency: Duration): IO[InjectionResult] = {
    IO {
      // Ajouter de la latence réseau au service
      networkManager.addLatency(service, latency.toMillis.toInt)
      InjectionResult(success = true)
    }
  }

  // Injecter une fuite mémoire
  def injectMemoryLeak(service: String): IO[InjectionResult] = {
    IO {
      // Forcer une consommation mémoire excessive
      kubernetesClient.setMemoryLimit(service, "100Mi")
      InjectionResult(success = true)
    }
  }

  // Épuiser le CPU
  def exhaustCPU(service: String): IO[InjectionResult] = {
    IO {
      // Forcer une utilisation CPU à 100%
      kubernetesClient.setCPULimit(service, "100m")
      InjectionResult(success = true)
    }
  }

  // Remplir le disque
  def fillDisk(service: String): IO[InjectionResult] = {
    IO {
      // Remplir l'espace disque disponible
      kubernetesClient.fillDisk(service)
      InjectionResult(success = true)
    }
  }

  // Faire échouer une base de données
  def failDatabase(database: String): IO[InjectionResult] = {
    IO {
      // Simuler une panne de base de données
      kubernetesClient.restartPod(database)
      InjectionResult(success = true)
    }
  }

  // Faire échouer un broker Kafka
  def failKafkaBroker(broker: String): IO[InjectionResult] = {
    IO {
      // Arrêter un broker Kafka
      kubernetesClient.deletePod(broker)
      InjectionResult(success = true)
    }
  }

  // Restaurer l'état normal
  def restore(service: String): IO[Unit] = {
    IO {
      // Restaurer les ressources et la connectivité
      networkManager.restoreConnectivity(service)
      kubernetesClient.restoreResources(service)
    }
  }
}
```

### Gestionnaire de reprise

Gérer la reprise automatique après une panne :

```scala
package com.bank.recovery.automatic

import cats.effect.IO
import cats.effect.Temporal
import java.time.{Duration, Instant}
import scala.concurrent.duration._

// Gestionnaire de reprise automatique
class RecoveryManager(
  healthChecker: HealthChecker,
  kubernetesClient: KubernetesClient,
  serviceRegistry: ServiceRegistry
) {

  // Vérifier la récupération automatique
  def checkAutoRecovery(service: String): IO[Boolean] = {
    for {
      health <- healthChecker.checkHealth(service)
      recovered = health.status == HealthStatus.Healthy
    } yield recovered
  }

  // Déclencher la reprise
  def triggerRecovery(service: String): IO[RecoveryResult] = {
    for {
      // Identifier le type de panne
      failureType <- identifyFailureType(service)
      
      // Appliquer la stratégie de reprise appropriée
      result <- failureType match {
        case FailureType.ServiceCrash =>
          recoverFromCrash(service)
        case FailureType.NetworkPartition =>
          recoverFromPartition(service)
        case FailureType.DatabaseFailure =>
          recoverFromDatabaseFailure(service)
        case _ =>
          recoverGeneric(service)
      }
      
      // Vérifier que la reprise a réussi
      verified <- verifyRecovery(service)
      
    } yield RecoveryResult(
      service = service,
      success = verified,
      recoveryTime = result.recoveryTime,
      strategy = result.strategy
    )
  }

  // Reprendre après un crash
  private def recoverFromCrash(service: String): IO[RecoveryStrategyResult] = {
    for {
      startTime <- IO(Instant.now())
      
      // Redémarrer le service
      _ <- kubernetesClient.restartService(service)
      
      // Attendre que le service soit prêt
      _ <- waitForServiceReady(service, maxWait = 5.minutes)
      
      endTime <- IO(Instant.now())
      recoveryTime = Duration.between(startTime, endTime)
      
    } yield RecoveryStrategyResult(
      strategy = "restart",
      recoveryTime = recoveryTime
    )
  }

  // Reprendre après une partition réseau
  private def recoverFromPartition(service: String): IO[RecoveryStrategyResult] = {
    for {
      startTime <- IO(Instant.now())
      
      // Restaurer la connectivité réseau
      _ <- networkManager.restoreConnectivity(service)
      
      // Vérifier la connectivité
      _ <- waitForConnectivity(service, maxWait = 2.minutes)
      
      endTime <- IO(Instant.now())
      recoveryTime = Duration.between(startTime, endTime)
      
    } yield RecoveryStrategyResult(
      strategy = "network_restore",
      recoveryTime = recoveryTime
    )
  }

  // Reprendre après une panne de base de données
  private def recoverFromDatabaseFailure(service: String): IO[RecoveryStrategyResult] = {
    for {
      startTime <- IO(Instant.now())
      
      // Basculer vers une réplique
      _ <- databaseManager.failoverToReplica(service)
      
      // Vérifier la connectivité à la nouvelle réplique
      _ <- waitForDatabaseReady(service, maxWait = 3.minutes)
      
      endTime <- IO(Instant.now())
      recoveryTime = Duration.between(startTime, endTime)
      
    } yield RecoveryStrategyResult(
      strategy = "database_failover",
      recoveryTime = recoveryTime
    )
  }

  // Reprise générique
  private def recoverGeneric(service: String): IO[RecoveryStrategyResult] = {
    for {
      startTime <- IO(Instant.now())
      
      // Redémarrer le service
      _ <- kubernetesClient.restartService(service)
      
      // Attendre la reprise
      _ <- waitForServiceReady(service, maxWait = 5.minutes)
      
      endTime <- IO(Instant.now())
      recoveryTime = Duration.between(startTime, endTime)
      
    } yield RecoveryStrategyResult(
      strategy = "generic_restart",
      recoveryTime = recoveryTime
    )
  }

  private def identifyFailureType(service: String): IO[FailureType] = {
    IO {
      // Identifier le type de panne en analysant les métriques
      FailureType.ServiceCrash // Simplifié
    }
  }

  private def waitForServiceReady(
    service: String,
    maxWait: Duration
  ): IO[Boolean] = {
    def check(remaining: Duration): IO[Boolean] = {
      if (remaining.isNegative) {
        IO.pure(false)
      } else {
        healthChecker.checkHealth(service).flatMap { health =>
          if (health.status == HealthStatus.Healthy) {
            IO.pure(true)
          } else {
            Temporal[IO].sleep(5.seconds) >> check(remaining.minusSeconds(5))
          }
        }
      }
    }
    check(maxWait)
  }

  private def waitForConnectivity(
    service: String,
    maxWait: Duration
  ): IO[Boolean] = {
    // Attendre la restauration de la connectivité
    waitForServiceReady(service, maxWait)
  }

  private def waitForDatabaseReady(
    service: String,
    maxWait: Duration
  ): IO[Boolean] = {
    // Attendre que la base de données soit prête
    waitForServiceReady(service, maxWait)
  }

  private def verifyRecovery(service: String): IO[Boolean] = {
    healthChecker.checkHealth(service).map(_.status == HealthStatus.Healthy)
  }
}

case class RecoveryResult(
  service: String,
  success: Boolean,
  recoveryTime: Duration,
  strategy: String
)

case class RecoveryStrategyResult(
  strategy: String,
  recoveryTime: Duration
)
```

### Tests de chaos automatisés

Exécuter des tests de chaos de manière automatisée :

```scala
package com.bank.chaos.automated

import cats.effect.IO
import cats.effect.Temporal
import java.time.{Duration, Instant}
import scala.concurrent.duration._

// Planificateur de tests de chaos
class ChaosTestScheduler(
  chaosEngine: ChaosEngine,
  scenarios: List[ChaosScenario]
) {

  // Exécuter tous les scénarios
  def runAllScenarios(): IO[List[ChaosResult]] = {
    scenarios.traverse(chaosEngine.executeScenario)
  }

  // Exécuter des scénarios selon un calendrier
  def scheduleChaosTests(): IO[Unit] = {
    def runLoop(): IO[Unit] = {
      for {
        // Sélectionner un scénario aléatoire
        scenario <- IO(scenarios(Random.nextInt(scenarios.size)))
        
        // Exécuter le scénario
        _ <- chaosEngine.executeScenario(scenario)
        
        // Attendre avant le prochain test
        _ <- Temporal[IO].sleep(1.hour)
        
        // Continuer la boucle
        _ <- runLoop()
      } yield ()
    }
    runLoop()
  }

  // Exécuter des scénarios pendant les heures creuses
  def runDuringLowTraffic(): IO[Unit] = {
    def checkAndRun(): IO[Unit] = {
      for {
        currentHour <- IO(java.time.LocalTime.now().getHour)
        
        _ <- if (currentHour >= 2 && currentHour <= 6) {
          // Heures creuses : exécuter les tests
          runAllScenarios()
        } else {
          IO.unit
        }
        
        _ <- Temporal[IO].sleep(1.hour)
        _ <- checkAndRun()
      } yield ()
    }
    checkAndRun()
  }
}
```

La simulation de pannes et la reprise automatique permettent de tester et d'améliorer continuellement la résilience d'un système bancaire, garantissant qu'il peut récupérer automatiquement des défaillances.

