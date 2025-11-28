# 13.4. Redondance et réplication multi-datacenter

## La disponibilité absolue : survivre à la perte d'un datacenter

Dans un système bancaire, la disponibilité n'est pas négociable. Un datacenter peut tomber à cause d'une panne électrique, d'une catastrophe naturelle, ou d'une attaque. La redondance et la réplication multi-datacenter garantissent que le système continue de fonctionner même en cas de perte complète d'un site, assurant une disponibilité de 99.999% (5 minutes d'indisponibilité par an).

### Architecture multi-datacenter

Une architecture multi-datacenter réplique les données et les services sur plusieurs sites géographiques :

```scala
package com.bank.infrastructure.multidc

import akka.actor.typed.{ActorRef, ActorSystem}
import akka.cluster.Cluster
import akka.cluster.sharding.typed.scaladsl.ClusterSharding
import cats.effect.IO
import java.time.Instant

// Configuration multi-datacenter
case class DataCenterConfig(
  id: String,
  name: String,
  region: String,
  endpoints: List[String],
  role: DataCenterRole,
  priority: Int // Priorité pour le failover
)

sealed trait DataCenterRole
object DataCenterRole {
  case object Primary extends DataCenterRole
  case object Secondary extends DataCenterRole
  case object Standby extends DataCenterRole
}

// Gestionnaire de datacenters
class MultiDataCenterManager(
  dataCenters: List[DataCenterConfig],
  cluster: Cluster
) {

  // Obtenir le datacenter actif
  def getActiveDataCenter(): Option[DataCenterConfig] = {
    dataCenters.find(_.role == DataCenterRole.Primary)
  }

  // Basculer vers un datacenter secondaire
  def failoverToSecondary(): IO[DataCenterConfig] = {
    val secondary = dataCenters
      .filter(_.role == DataCenterRole.Secondary)
      .sortBy(_.priority)
      .headOption
      .getOrElse(throw new NoSecondaryDataCenterException())
    
    IO {
      // Mettre à jour les rôles
      updateRoles(secondary)
      secondary
    }
  }

  // Vérifier la santé d'un datacenter
  def checkDataCenterHealth(dcId: String): IO[DataCenterHealth] = {
    val dc = dataCenters.find(_.id == dcId)
      .getOrElse(throw new DataCenterNotFoundException(dcId))
    
    IO {
      // Vérifier la connectivité et la latence
      val latency = measureLatency(dc)
      val reachable = latency < 1000 // Moins de 1 seconde
      
      DataCenterHealth(
        dataCenterId = dcId,
        status = if (reachable) HealthStatus.Healthy else HealthStatus.Unhealthy,
        latency = latency,
        lastChecked = Instant.now()
      )
    }
  }

  private def updateRoles(newPrimary: DataCenterConfig): Unit = {
    // Mettre à jour les rôles des datacenters
    // Simplifié ici
  }

  private def measureLatency(dc: DataCenterConfig): Long = {
    // Mesurer la latence vers le datacenter
    50 // millisecondes, simplifié
  }
}

case class DataCenterHealth(
  dataCenterId: String,
  status: HealthStatus,
  latency: Long,
  lastChecked: Instant
)

sealed trait HealthStatus
object HealthStatus {
  case object Healthy extends HealthStatus
  case object Unhealthy extends HealthStatus
  case object Degraded extends HealthStatus
}

class NoSecondaryDataCenterException extends Exception("No secondary datacenter available")
class DataCenterNotFoundException(id: String) extends Exception(s"Data center not found: $id")
```

### Réplication de données

La réplication garantit que les données sont disponibles sur plusieurs sites :

```scala
package com.bank.replication.multidc

import akka.persistence.typed.PersistenceId
import akka.persistence.typed.scaladsl.{ReplicatedEventSourcing, ReplicationContext}
import cats.effect.IO
import java.time.Instant

// Réplication avec Akka Persistence
class MultiDCReplication(
  primaryReplicaId: String,
  secondaryReplicaIds: List[String]
) {

  // Répliquer un événement vers tous les datacenters
  def replicateEvent(
    event: DomainEvent,
    persistenceId: PersistenceId
  ): IO[ReplicationResult] = {
    for {
      // Écrire sur le datacenter primaire
      primaryResult <- writeToPrimary(event, persistenceId)
      
      // Répliquer vers les datacenters secondaires
      secondaryResults <- secondaryReplicaIds.traverse { replicaId =>
        writeToSecondary(event, persistenceId, replicaId)
      }
      
      // Vérifier la cohérence
      consistency <- verifyConsistency(persistenceId, event)
      
    } yield ReplicationResult(
      primaryResult = primaryResult,
      secondaryResults = secondaryResults,
      consistent = consistency.isConsistent,
      replicationLag = calculateReplicationLag(secondaryResults)
    )
  }

  // Écrire sur le datacenter primaire
  private def writeToPrimary(
    event: DomainEvent,
    persistenceId: PersistenceId
  ): IO[WriteResult] = {
    IO {
      // Écrire avec quorum (majorité des réplicas)
      WriteResult(
        replicaId = primaryReplicaId,
        success = true,
        timestamp = Instant.now()
      )
    }
  }

  // Écrire sur un datacenter secondaire
  private def writeToSecondary(
    event: DomainEvent,
    persistenceId: PersistenceId,
    replicaId: String
  ): IO[WriteResult] = {
    IO {
      // Réplication asynchrone vers le secondaire
      WriteResult(
        replicaId = replicaId,
        success = true,
        timestamp = Instant.now()
      )
    }
  }

  // Vérifier la cohérence entre les réplicas
  private def verifyConsistency(
    persistenceId: PersistenceId,
    event: DomainEvent
  ): IO[ConsistencyCheck] = {
    IO {
      // Vérifier que tous les réplicas ont le même événement
      ConsistencyCheck(
        isConsistent = true,
        checkedAt = Instant.now()
      )
    }
  }

  private def calculateReplicationLag(results: List[WriteResult]): Duration = {
    if (results.nonEmpty) {
      val maxTimestamp = results.map(_.timestamp).max
      val minTimestamp = results.map(_.timestamp).min
      Duration.between(minTimestamp, maxTimestamp)
    } else {
      Duration.ZERO
    }
  }
}

case class ReplicationResult(
  primaryResult: WriteResult,
  secondaryResults: List[WriteResult],
  consistent: Boolean,
  replicationLag: Duration
)

case class WriteResult(
  replicaId: String,
  success: Boolean,
  timestamp: Instant
)

case class ConsistencyCheck(
  isConsistent: Boolean,
  checkedAt: Instant
)
```

### Failover automatique

Le failover automatique bascule vers un datacenter secondaire en cas de défaillance :

```scala
package com.bank.failover.multidc

import cats.effect.IO
import cats.effect.Temporal
import cats.effect.std.Queue
import java.time.{Duration, Instant}
import scala.concurrent.duration._

// Gestionnaire de failover
class FailoverManager(
  dataCenterManager: MultiDataCenterManager,
  healthChecker: HealthChecker,
  replicationManager: MultiDCReplication
)(implicit timer: Temporal[IO]) {

  private val failoverQueue = Queue.unbounded[IO, FailoverEvent].unsafeRunSync()

  // Surveiller la santé des datacenters
  def monitorDataCenters(): IO[Unit] = {
    def checkLoop(): IO[Unit] = {
      for {
        primary <- IO(dataCenterManager.getActiveDataCenter())
        _ <- primary match {
          case Some(dc) =>
            checkDataCenterHealth(dc).flatMap { health =>
              if (health.status == HealthStatus.Unhealthy) {
                triggerFailover(dc)
              } else {
                IO.unit
              }
            }
          case None =>
            IO.raiseError(new NoPrimaryDataCenterException())
        }
        _ <- Temporal[IO].sleep(10.seconds)
        _ <- checkLoop()
      } yield ()
    }
    checkLoop()
  }

  // Déclencher un failover
  def triggerFailover(failedDC: DataCenterConfig): IO[FailoverResult] = {
    for {
      // Vérifier qu'un failover n'est pas déjà en cours
      _ <- checkFailoverInProgress()
      
      // Sélectionner le datacenter de failover
      failoverDC <- selectFailoverDataCenter(failedDC)
      
      // Préparer le failover
      _ <- prepareFailover(failoverDC)
      
      // Basculer le trafic
      _ <- switchTraffic(failoverDC)
      
      // Vérifier que le failover a réussi
      result <- verifyFailover(failoverDC)
      
      // Enregistrer le failover
      _ <- recordFailover(failedDC, failoverDC, result)
      
    } yield result
  }

  private def checkDataCenterHealth(dc: DataCenterConfig): IO[DataCenterHealth] = {
    dataCenterManager.checkDataCenterHealth(dc.id)
  }

  private def checkFailoverInProgress(): IO[Unit] = {
    // Vérifier qu'aucun failover n'est en cours
    IO.unit
  }

  private def selectFailoverDataCenter(
    failedDC: DataCenterConfig
  ): IO[DataCenterConfig] = {
    IO {
      val candidates = dataCenterManager.dataCenters
        .filter(_.id != failedDC.id)
        .filter(_.role == DataCenterRole.Secondary)
        .sortBy(_.priority)
      
      candidates.headOption
        .getOrElse(throw new NoFailoverCandidateException())
    }
  }

  private def prepareFailover(dc: DataCenterConfig): IO[Unit] = {
    IO {
      // Préparer le datacenter pour devenir primaire
      // - Vérifier la réplication à jour
      // - Préparer les ressources
      // - Notifier les services
    }
  }

  private def switchTraffic(dc: DataCenterConfig): IO[Unit] = {
    IO {
      // Basculer le trafic vers le nouveau datacenter primaire
      // - Mettre à jour les DNS
      // - Mettre à jour les load balancers
      // - Notifier les clients
    }
  }

  private def verifyFailover(dc: DataCenterConfig): IO[FailoverResult] = {
    for {
      health <- checkDataCenterHealth(dc)
      success = health.status == HealthStatus.Healthy
    } yield FailoverResult(
      fromDataCenter = "primary",
      toDataCenter = dc.id,
      success = success,
      completedAt = Instant.now()
    )
  }

  private def recordFailover(
    from: DataCenterConfig,
    to: DataCenterConfig,
    result: FailoverResult
  ): IO[Unit] = {
    IO {
      // Enregistrer le failover pour audit
    }
  }
}

case class FailoverEvent(
  dataCenterId: String,
  reason: String,
  timestamp: Instant
)

case class FailoverResult(
  fromDataCenter: String,
  toDataCenter: String,
  success: Boolean,
  completedAt: Instant
)

class NoPrimaryDataCenterException extends Exception("No primary datacenter available")
class NoFailoverCandidateException extends Exception("No failover candidate available")
```

### Réplication synchrone vs asynchrone

Choisir entre réplication synchrone et asynchrone selon les besoins :

```scala
package com.bank.replication.strategy

import cats.effect.IO
import java.time.Instant

// Stratégie de réplication
sealed trait ReplicationStrategy
object ReplicationStrategy {
  case object Synchronous extends ReplicationStrategy // Attendre confirmation de tous les réplicas
  case object Asynchronous extends ReplicationStrategy // Répliquer en arrière-plan
  case object Quorum extends ReplicationStrategy // Attendre confirmation de la majorité
}

// Réplicateur avec stratégie configurable
class ConfigurableReplicator(
  strategy: ReplicationStrategy,
  replicaCount: Int
) {

  def replicate(
    event: DomainEvent,
    replicas: List[Replica]
  ): IO[ReplicationResult] = {
    strategy match {
      case ReplicationStrategy.Synchronous =>
        replicateSynchronous(event, replicas)
      case ReplicationStrategy.Asynchronous =>
        replicateAsynchronous(event, replicas)
      case ReplicationStrategy.Quorum =>
        replicateQuorum(event, replicas)
    }
  }

  // Réplication synchrone : attendre tous les réplicas
  private def replicateSynchronous(
    event: DomainEvent,
    replicas: List[Replica]
  ): IO[ReplicationResult] = {
    replicas.traverse(_.write(event)).map { results =>
      val allSuccess = results.forall(_.success)
      ReplicationResult(
        success = allSuccess,
        replicaCount = results.size,
        latency = calculateLatency(results)
      )
    }
  }

  // Réplication asynchrone : ne pas attendre
  private def replicateAsynchronous(
    event: DomainEvent,
    replicas: List[Replica]
  ): IO[ReplicationResult] = {
    // Écrire sur le primaire immédiatement
    val primaryResult = replicas.head.write(event).unsafeRunSync()
    
    // Répliquer vers les secondaires en arrière-plan
    replicas.tail.foreach { replica =>
      replica.write(event).unsafeRunAsync(_ => ())
    }
    
    IO.pure(ReplicationResult(
      success = primaryResult.success,
      replicaCount = 1, // Seulement le primaire confirmé
      latency = Duration.ZERO
    ))
  }

  // Réplication quorum : attendre la majorité
  private def replicateQuorum(
    event: DomainEvent,
    replicas: List[Replica]
  ): IO[ReplicationResult] = {
    val quorumSize = (replicas.size / 2) + 1
    
    replicas.traverse(_.write(event)).map { results =>
      val successCount = results.count(_.success)
      val quorumReached = successCount >= quorumSize
      
      ReplicationResult(
        success = quorumReached,
        replicaCount = successCount,
        latency = calculateLatency(results.take(quorumSize))
      )
    }
  }

  private def calculateLatency(results: List[WriteResult]): Duration = {
    if (results.nonEmpty) {
      val maxTimestamp = results.map(_.timestamp).max
      val minTimestamp = results.map(_.timestamp).min
      Duration.between(minTimestamp, maxTimestamp)
    } else {
      Duration.ZERO
    }
  }
}

case class Replica(
  id: String,
  dataCenterId: String,
  endpoint: String
) {
  def write(event: DomainEvent): IO[WriteResult] = {
    IO {
      // Écrire sur le replica
      WriteResult(
        replicaId = id,
        success = true,
        timestamp = Instant.now()
      )
    }
  }
}

case class ReplicationResult(
  success: Boolean,
  replicaCount: Int,
  latency: Duration
)
```

### Monitoring multi-datacenter

Surveiller l'état de tous les datacenters :

```scala
package com.bank.monitoring.multidc

import cats.effect.IO
import io.micrometer.core.instrument.MeterRegistry
import java.time.Instant

// Moniteur multi-datacenter
class MultiDataCenterMonitor(
  dataCenterManager: MultiDataCenterManager,
  registry: MeterRegistry
) {

  // Surveiller la santé de tous les datacenters
  def monitorAllDataCenters(): IO[Unit] = {
    dataCenterManager.dataCenters.traverse_ { dc =>
      for {
        health <- dataCenterManager.checkDataCenterHealth(dc.id)
        _ <- recordMetrics(dc.id, health)
        _ <- checkAlerts(dc.id, health)
      } yield ()
    }
  }

  // Enregistrer les métriques
  private def recordMetrics(
    dcId: String,
    health: DataCenterHealth
  ): IO[Unit] = {
    IO {
      registry.gauge("datacenter.latency", health.latency, "datacenter", dcId)
      registry.gauge("datacenter.status", 
        health.status match {
          case HealthStatus.Healthy => 1
          case HealthStatus.Unhealthy => 0
          case HealthStatus.Degraded => 0.5
        },
        "datacenter", dcId
      )
    }
  }

  // Vérifier les alertes
  private def checkAlerts(
    dcId: String,
    health: DataCenterHealth
  ): IO[Unit] = {
    if (health.status == HealthStatus.Unhealthy) {
      IO {
        // Alerter en cas de datacenter défaillant
        alertManager.sendAlert(
          Alert(
            severity = AlertSeverity.Critical,
            message = s"Data center $dcId is unhealthy",
            timestamp = Instant.now()
          )
        )
      }
    } else {
      IO.unit
    }
  }
}
```

La redondance et la réplication multi-datacenter sont essentielles pour garantir une disponibilité maximale dans un système bancaire, permettant de survivre à la perte d'un datacenter entier.

