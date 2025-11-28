# 14.6. Stratégies de migration legacy

## La transformation progressive : moderniser sans interruption

Les systèmes bancaires hérités (legacy) représentent souvent des décennies d'investissement et de logique métier critique. Les migrer vers une architecture moderne nécessite une approche progressive et prudente, minimisant les risques tout en permettant l'évolution continue du système.

### Stratégies de migration

Différentes stratégies pour migrer les systèmes legacy :

```scala
package com.bank.migration.strategies

import cats.effect.IO
import java.time.Instant

// Stratégies de migration
sealed trait MigrationStrategy
object MigrationStrategy {
  case object StranglerFig extends MigrationStrategy // Envelopper progressivement
  case object ParallelRun extends MigrationStrategy // Exécution parallèle
  case object BigBang extends MigrationStrategy // Migration complète
  case object DatabaseFirst extends MigrationStrategy // Migrer la base d'abord
  case object APIFirst extends MigrationStrategy // Migrer les APIs d'abord
}

// Planificateur de migration
class MigrationPlanner(
  legacySystem: LegacySystem,
  targetSystem: ModernSystem
) {

  // Planifier une migration avec la stratégie Strangler Fig
  def planStranglerFigMigration(): IO[MigrationPlan] = {
    IO {
      MigrationPlan(
        strategy = MigrationStrategy.StranglerFig,
        phases = List(
          MigrationPhase(
            name = "Phase 1: API Gateway",
            description = "Introduire un API Gateway devant le système legacy",
            duration = Duration.ofMonths(3),
            steps = List(
              "Deploy API Gateway",
              "Route new requests to gateway",
              "Keep legacy system as backend"
            )
          ),
          MigrationPhase(
            name = "Phase 2: Extract Services",
            description = "Extraire progressivement les services",
            duration = Duration.ofMonths(6),
            steps = List(
              "Identify bounded contexts",
              "Extract first service",
              "Route requests to new service",
              "Monitor and validate"
            )
          ),
          MigrationPhase(
            name = "Phase 3: Complete Migration",
            description = "Migrer tous les services restants",
            duration = Duration.ofMonths(6),
            steps = List(
              "Migrate remaining services",
              "Decommission legacy system",
              "Complete migration"
            )
          )
        ),
        totalDuration = Duration.ofMonths(15)
      )
    }
  }

  // Planifier une migration avec exécution parallèle
  def planParallelRunMigration(): IO[MigrationPlan] = {
    IO {
      MigrationPlan(
        strategy = MigrationStrategy.ParallelRun,
        phases = List(
          MigrationPhase(
            name = "Phase 1: Parallel Setup",
            description = "Configurer les deux systèmes en parallèle",
            duration = Duration.ofMonths(2),
            steps = List(
              "Deploy modern system",
              "Configure data synchronization",
              "Setup monitoring"
            )
          ),
          MigrationPhase(
            name = "Phase 2: Parallel Execution",
            description = "Exécuter les deux systèmes en parallèle",
            duration = Duration.ofMonths(3),
            steps = List(
              "Route requests to both systems",
              "Compare outputs",
              "Fix discrepancies"
            )
          ),
          MigrationPhase(
            name = "Phase 3: Cutover",
            description = "Basculer vers le nouveau système",
            duration = Duration.ofDays(7),
            steps = List(
              "Stop legacy system",
              "Route all traffic to modern system",
              "Monitor closely"
            )
          )
        ),
        totalDuration = Duration.ofMonths(6)
      )
    }
  }
}

case class MigrationPlan(
  strategy: MigrationStrategy,
  phases: List[MigrationPhase],
  totalDuration: Duration
)

case class MigrationPhase(
  name: String,
  description: String,
  duration: Duration,
  steps: List[String]
)
```

### Pattern Strangler Fig

Implémentation du pattern Strangler Fig :

```scala
package com.bank.migration.strangler

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.Route
import cats.effect.IO

// API Gateway Strangler Fig
class StranglerFigGateway(
  legacySystem: LegacySystemAdapter,
  modernServices: Map[String, ModernService]
) {

  // Route qui décide entre legacy et moderne
  def route(request: ApiRequest): Route = {
    val serviceName = extractServiceName(request)
    
    modernServices.get(serviceName) match {
      case Some(modernService) =>
        // Route vers le service moderne
        routeToModernService(modernService, request)
      case None =>
        // Route vers le système legacy
        routeToLegacySystem(legacySystem, request)
    }
  }

  // Migrer progressivement un service
  def migrateService(serviceName: String): IO[Unit] = {
    for {
      // Créer le service moderne
      modernService <- createModernService(serviceName)
      
      // Enregistrer le service
      _ <- registerModernService(serviceName, modernService)
      
      // Basculer progressivement le trafic
      _ <- graduallyShiftTraffic(serviceName, modernService)
      
      // Vérifier que tout fonctionne
      _ <- validateMigration(serviceName)
      
      // Désactiver le service legacy
      _ <- deactivateLegacyService(serviceName)
      
    } yield ()
  }

  // Basculer progressivement le trafic
  private def graduallyShiftTraffic(
    serviceName: String,
    modernService: ModernService
  ): IO[Unit] = {
    // Commencer avec 1% du trafic
    setTrafficSplit(serviceName, 0.01)
    
    // Augmenter progressivement
    List(0.05, 0.10, 0.25, 0.50, 0.75, 0.90, 1.0).foreach { ratio =>
      Thread.sleep(Duration.ofDays(7).toMillis) // Attendre une semaine
      setTrafficSplit(serviceName, ratio)
      validateService(modernService)
    }
  }

  private def setTrafficSplit(serviceName: String, ratio: Double): Unit = {
    // Configurer le split de trafic
  }

  private def validateService(service: ModernService): IO[Boolean] = {
    IO {
      // Valider que le service fonctionne correctement
      true
    }
  }

  private def extractServiceName(request: ApiRequest): String = {
    request.path.split("/")(1)
  }

  private def routeToModernService(service: ModernService, request: ApiRequest): Route = {
    complete(service.handle(request))
  }

  private def routeToLegacySystem(legacy: LegacySystemAdapter, request: ApiRequest): Route = {
    complete(legacy.handle(request))
  }

  private def createModernService(serviceName: String): IO[ModernService] = {
    IO {
      // Créer le service moderne
      ModernService(serviceName)
    }
  }

  private def registerModernService(name: String, service: ModernService): IO[Unit] = {
    IO {
      modernServices += (name -> service)
    }
  }

  private def validateMigration(serviceName: String): IO[Boolean] = {
    IO {
      // Valider que la migration est réussie
      true
    }
  }

  private def deactivateLegacyService(serviceName: String): IO[Unit] = {
    IO {
      // Désactiver le service legacy
    }
  }
}

case class ApiRequest(
  path: String,
  method: String,
  headers: Map[String, String],
  body: Option[String]
)

case class ModernService(name: String) {
  def handle(request: ApiRequest): String = {
    s"Handled by modern service: $name"
  }
}
```

### Adapter le système legacy

Adapter le système legacy pour l'intégrer progressivement :

```scala
package com.bank.migration.adapters

import cats.effect.IO
import java.time.Instant

// Adaptateur pour le système legacy
class LegacySystemAdapter(
  legacyEndpoint: String,
  transformer: LegacyResponseTransformer
) {

  // Adapter une requête moderne vers le format legacy
  def handle(request: ApiRequest): IO[ApiResponse] = {
    for {
      // Transformer la requête en format legacy
      legacyRequest <- transformToLegacy(request)
      
      // Appeler le système legacy
      legacyResponse <- callLegacySystem(legacyRequest)
      
      // Transformer la réponse en format moderne
      modernResponse <- transformToModern(legacyResponse)
      
    } yield modernResponse
  }

  // Transformer une requête moderne en format legacy
  private def transformToLegacy(request: ApiRequest): IO[LegacyRequest] = {
    IO {
      LegacyRequest(
        endpoint = mapEndpoint(request.path),
        method = request.method,
        parameters = extractParameters(request),
        body = request.body
      )
    }
  }

  // Appeler le système legacy
  private def callLegacySystem(request: LegacyRequest): IO[LegacyResponse] = {
    IO {
      // Appel HTTP vers le système legacy
      LegacyResponse(
        statusCode = 200,
        body = "Legacy response",
        headers = Map.empty
      )
    }
  }

  // Transformer une réponse legacy en format moderne
  private def transformToModern(response: LegacyResponse): IO[ApiResponse] = {
    transformer.transform(response)
  }

  private def mapEndpoint(path: String): String = {
    // Mapper les endpoints modernes vers les endpoints legacy
    path.replace("/api/v1/", "/legacy/")
  }

  private def extractParameters(request: ApiRequest): Map[String, String] = {
    // Extraire les paramètres de la requête
    Map.empty
  }
}

case class LegacyRequest(
  endpoint: String,
  method: String,
  parameters: Map[String, String],
  body: Option[String]
)

case class LegacyResponse(
  statusCode: Int,
  body: String,
  headers: Map[String, String]
)

case class ApiResponse(
  statusCode: Int,
  body: String,
  headers: Map[String, String]
)

// Transformateur de réponses legacy
class LegacyResponseTransformer {
  def transform(legacyResponse: LegacyResponse): IO[ApiResponse] = {
    IO {
      ApiResponse(
        statusCode = legacyResponse.statusCode,
        body = transformBody(legacyResponse.body),
        headers = transformHeaders(legacyResponse.headers)
      )
    }
  }

  private def transformBody(body: String): String = {
    // Transformer le format du body (XML -> JSON, etc.)
    body
  }

  private def transformHeaders(headers: Map[String, String]): Map[String, String] = {
    // Transformer les headers
    headers
  }
}
```

### Synchronisation des données

Synchroniser les données entre legacy et moderne :

```scala
package com.bank.migration.sync

import cats.effect.IO
import cats.effect.Temporal
import java.time.Instant
import scala.concurrent.duration._

// Synchroniseur de données
class DataSynchronizer(
  legacyDatabase: LegacyDatabase,
  modernDatabase: ModernDatabase,
  changeDetector: ChangeDetector
) {

  // Synchroniser les données en temps réel
  def syncRealtime(): IO[Unit] = {
    def syncLoop(): IO[Unit] = {
      for {
        // Détecter les changements dans le legacy
        changes <- changeDetector.detectChanges(legacyDatabase)
        
        // Appliquer les changements au système moderne
        _ <- changes.traverse(applyChange)
        
        // Attendre avant la prochaine synchronisation
        _ <- Temporal[IO].sleep(1.second)
        _ <- syncLoop()
      } yield ()
    }
    syncLoop()
  }

  // Synchroniser les données par batch
  def syncBatch(): IO[SyncResult] = {
    for {
      // Extraire les données du legacy
      legacyData <- legacyDatabase.extractAll()
      
      // Transformer les données
      modernData <- transformData(legacyData)
      
      // Charger dans le système moderne
      _ <- modernDatabase.loadAll(modernData)
      
    } yield SyncResult(
      recordsSynced = modernData.size,
      syncedAt = Instant.now()
    )
  }

  // Appliquer un changement
  private def applyChange(change: DataChange): IO[Unit] = {
    change match {
      case DataChange.Insert(record) =>
        modernDatabase.insert(transformRecord(record))
      case DataChange.Update(id, record) =>
        modernDatabase.update(id, transformRecord(record))
      case DataChange.Delete(id) =>
        modernDatabase.delete(id)
    }
  }

  // Transformer les données legacy en format moderne
  private def transformData(legacyData: List[LegacyRecord]): IO[List[ModernRecord]] = {
    IO {
      legacyData.map(transformRecord)
    }
  }

  private def transformRecord(legacy: LegacyRecord): ModernRecord = {
    ModernRecord(
      id = legacy.id,
      data = transformFields(legacy.fields),
      createdAt = legacy.createdAt,
      updatedAt = legacy.updatedAt
    )
  }

  private def transformFields(fields: Map[String, Any]): Map[String, Any] = {
    // Transformer les champs legacy en format moderne
    fields
  }
}

case class DataChange(
  operation: ChangeOperation,
  record: LegacyRecord
)

sealed trait ChangeOperation
object ChangeOperation {
  case object Insert extends ChangeOperation
  case object Update extends ChangeOperation
  case object Delete extends ChangeOperation
}

case class LegacyRecord(
  id: String,
  fields: Map[String, Any],
  createdAt: Instant,
  updatedAt: Instant
)

case class ModernRecord(
  id: String,
  data: Map[String, Any],
  createdAt: Instant,
  updatedAt: Instant
)

case class SyncResult(
  recordsSynced: Int,
  syncedAt: Instant
)
```

### Validation et rollback

Valider la migration et permettre le rollback :

```scala
package com.bank.migration.validation

import cats.effect.IO
import java.time.Instant

// Validateur de migration
class MigrationValidator(
  legacySystem: LegacySystem,
  modernSystem: ModernSystem
) {

  // Valider une migration
  def validateMigration(serviceName: String): IO[ValidationResult] = {
    for {
      // Comparer les résultats
      comparison <- compareResults(serviceName)
      
      // Vérifier les performances
      performance <- checkPerformance(serviceName)
      
      // Vérifier la conformité
      compliance <- checkCompliance(serviceName)
      
    } yield ValidationResult(
      passed = comparison.matches && performance.meetsSLO && compliance.compliant,
      comparison = comparison,
      performance = performance,
      compliance = compliance,
      validatedAt = Instant.now()
    )
  }

  // Comparer les résultats entre legacy et moderne
  private def compareResults(serviceName: String): IO[ResultComparison] = {
    IO {
      // Exécuter les mêmes requêtes sur les deux systèmes
      // Comparer les résultats
      ResultComparison(
        matches = true,
        differences = Nil,
        matchRate = 1.0
      )
    }
  }

  // Vérifier les performances
  private def checkPerformance(serviceName: String): IO[PerformanceCheck] = {
    IO {
      PerformanceCheck(
        meetsSLO = true,
        averageLatency = 100, // millisecondes
        throughput = 1000, // requêtes/seconde
        errorRate = 0.001
      )
    }
  }

  // Vérifier la conformité
  private def checkCompliance(serviceName: String): IO[ComplianceCheck] = {
    IO {
      ComplianceCheck(
        compliant = true,
        issues = Nil
      )
    }
  }
}

case class ValidationResult(
  passed: Boolean,
  comparison: ResultComparison,
  performance: PerformanceCheck,
  compliance: ComplianceCheck,
  validatedAt: Instant
)

case class ResultComparison(
  matches: Boolean,
  differences: List[String],
  matchRate: Double
)

case class PerformanceCheck(
  meetsSLO: Boolean,
  averageLatency: Long,
  throughput: Double,
  errorRate: Double
)

case class ComplianceCheck(
  compliant: Boolean,
  issues: List[String]
)

// Gestionnaire de rollback
class RollbackManager(
  legacySystem: LegacySystem,
  modernSystem: ModernSystem
) {

  // Effectuer un rollback
  def rollback(serviceName: String): IO[RollbackResult] = {
    for {
      // Arrêter le service moderne
      _ <- modernSystem.stopService(serviceName)
      
      // Réactiver le service legacy
      _ <- legacySystem.activateService(serviceName)
      
      // Vérifier que le rollback a réussi
      _ <- validateRollback(serviceName)
      
    } yield RollbackResult(
      serviceName = serviceName,
      rolledBackAt = Instant.now(),
      success = true
    )
  }

  private def validateRollback(serviceName: String): IO[Boolean] = {
    IO {
      // Vérifier que le service legacy fonctionne
      true
    }
  }
}

case class RollbackResult(
  serviceName: String,
  rolledBackAt: Instant,
  success: Boolean
)
```

Les stratégies de migration legacy permettent de moderniser progressivement les systèmes bancaires sans interruption, minimisant les risques tout en permettant l'évolution continue.

