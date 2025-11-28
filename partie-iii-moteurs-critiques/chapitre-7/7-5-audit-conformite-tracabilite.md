# 7.5. Audit, conformité et traçabilité

## La transparence absolue : garantir la conformité réglementaire

Dans les systèmes bancaires, l'audit et la conformité ne sont pas des fonctionnalités optionnelles mais des exigences légales et réglementaires absolues. Le ledger immuable avec Event Sourcing offre une base solide pour répondre à ces exigences, permettant une traçabilité complète de toutes les opérations financières.

### Système d'audit complet

Un système d'audit doit enregistrer toutes les actions significatives avec leur contexte complet :

```scala
package com.bank.ledger.audit

import java.time.Instant
import java.util.UUID

// Enregistrement d'audit
case class AuditLog(
  id: AuditLogId,
  timestamp: Instant,
  eventType: AuditEventType,
  entityType: String,
  entityId: String,
  userId: Option[UserId],
  sessionId: Option[SessionId],
  ipAddress: Option[String],
  userAgent: Option[String],
  action: String,
  beforeState: Option[String], // État avant l'action (JSON)
  afterState: Option[String],   // État après l'action (JSON)
  changes: Map[String, ChangeDetail],
  metadata: Map[String, String],
  complianceFlags: List[ComplianceFlag]
)

case class AuditLogId(value: String) extends AnyVal
case class UserId(value: String) extends AnyVal
case class SessionId(value: String) extends AnyVal

sealed trait AuditEventType
object AuditEventType {
  case object Create extends AuditEventType
  case object Read extends AuditEventType
  case object Update extends AuditEventType
  case object Delete extends AuditEventType
  case object Execute extends AuditEventType
  case object Authorize extends AuditEventType
  case object Reject extends AuditEventType
}

case class ChangeDetail(
  field: String,
  oldValue: Option[String],
  newValue: Option[String],
  changeType: ChangeType
)

sealed trait ChangeType
object ChangeType {
  case object Added extends ChangeType
  case object Modified extends ChangeType
  case object Removed extends ChangeType
}

sealed trait ComplianceFlag
object ComplianceFlag {
  case object GDPR extends ComplianceFlag
  case object SOX extends ComplianceFlag
  case object PCI_DSS extends ComplianceFlag
  case object MiFID_II extends ComplianceFlag
  case object AML extends ComplianceFlag // Anti-Money Laundering
  case object KYC extends ComplianceFlag // Know Your Customer
}

// Enregistreur d'audit
class AuditLogger(
  auditRepository: AuditRepository,
  complianceChecker: ComplianceChecker
) {

  def log(
    eventType: AuditEventType,
    entityType: String,
    entityId: String,
    action: String,
    beforeState: Option[Any],
    afterState: Option[Any],
    context: AuditContext
  ): Unit = {
    val changes = calculateChanges(beforeState, afterState)
    val complianceFlags = complianceChecker.checkCompliance(
      eventType,
      entityType,
      changes
    )

    val auditLog = AuditLog(
      id = AuditLogId(UUID.randomUUID().toString),
      timestamp = Instant.now(),
      eventType = eventType,
      entityType = entityType,
      entityId = entityId,
      userId = context.userId,
      sessionId = context.sessionId,
      ipAddress = context.ipAddress,
      userAgent = context.userAgent,
      action = action,
      beforeState = beforeState.map(serializeState),
      afterState = afterState.map(serializeState),
      changes = changes,
      metadata = context.metadata,
      complianceFlags = complianceFlags
    )

    auditRepository.save(auditLog)
  }

  private def calculateChanges(
    before: Option[Any],
    after: Option[Any]
  ): Map[String, ChangeDetail] = {
    (before, after) match {
      case (Some(b), Some(a)) =>
        // Comparaison des états pour identifier les changements
        compareStates(b, a)
      case (None, Some(a)) =>
        // Création
        extractFields(a).map { case (field, value) =>
          field -> ChangeDetail(field, None, Some(value.toString), ChangeType.Added)
        }.toMap
      case (Some(b), None) =>
        // Suppression
        extractFields(b).map { case (field, value) =>
          field -> ChangeDetail(field, Some(value.toString), None, ChangeType.Removed)
        }.toMap
      case (None, None) =>
        Map.empty
    }
  }

  private def compareStates(before: Any, after: Any): Map[String, ChangeDetail] = {
    val beforeFields = extractFields(before)
    val afterFields = extractFields(after)
    
    val allFields = (beforeFields.keys ++ afterFields.keys).toSet
    
    allFields.map { field =>
      val beforeValue = beforeFields.get(field)
      val afterValue = afterFields.get(field)
      
      if (beforeValue != afterValue) {
        field -> ChangeDetail(
          field,
          beforeValue.map(_.toString),
          afterValue.map(_.toString),
          ChangeType.Modified
        )
      } else {
        field -> ChangeDetail(field, beforeValue.map(_.toString), afterValue.map(_.toString), ChangeType.Modified)
      }
    }.filter(_._2.changeType == ChangeType.Modified).toMap
  }

  private def extractFields(obj: Any): Map[String, Any] = {
    // Utiliser la réflexion ou une bibliothèque de sérialisation
    // Simplifié ici
    Map.empty
  }

  private def serializeState(state: Any): String = {
    // Sérialisation JSON
    // Utiliser Circe ou autre
    ""
  }
}

case class AuditContext(
  userId: Option[UserId],
  sessionId: Option[SessionId],
  ipAddress: Option[String],
  userAgent: Option[String],
  metadata: Map[String, String] = Map.empty
)
```

### Conformité réglementaire

Le système doit vérifier la conformité avec diverses réglementations :

```scala
package com.bank.ledger.compliance

import java.time.{Instant, Duration}
import scala.collection.mutable

// Vérificateur de conformité
class ComplianceChecker(
  gdprRules: GDPRComplianceRules,
  soxRules: SOXComplianceRules,
  amlRules: AMLComplianceRules,
  mifidRules: MiFIDComplianceRules
) {

  def checkCompliance(
    eventType: AuditEventType,
    entityType: String,
    changes: Map[String, ChangeDetail]
  ): List[ComplianceFlag] = {
    val flags = mutable.ListBuffer[ComplianceFlag]()

    // Vérification GDPR
    if (gdprRules.requiresGDPRLogging(entityType, changes)) {
      flags += ComplianceFlag.GDPR
    }

    // Vérification SOX
    if (soxRules.requiresSOXLogging(eventType, entityType)) {
      flags += ComplianceFlag.SOX
    }

    // Vérification AML
    if (amlRules.requiresAMLLogging(changes)) {
      flags += ComplianceFlag.AML
    }

    // Vérification MiFID II
    if (mifidRules.requiresMiFIDLogging(entityType, changes)) {
      flags += ComplianceFlag.MiFID_II
    }

    flags.toList
  }
}

// Règles GDPR
class GDPRComplianceRules {
  def requiresGDPRLogging(
    entityType: String,
    changes: Map[String, ChangeDetail]
  ): Boolean = {
    // Vérifier si des données personnelles sont modifiées
    val personalDataFields = Set("name", "email", "address", "phone", "ssn", "iban")
    changes.exists { case (field, _) =>
      personalDataFields.contains(field.toLowerCase)
    }
  }

  def checkDataRetention(accountId: String): Boolean = {
    // Vérifier la politique de rétention des données
    true
  }

  def checkRightToErasure(accountId: String): Boolean = {
    // Vérifier le droit à l'effacement
    true
  }
}

// Règles SOX (Sarbanes-Oxley)
class SOXComplianceRules {
  def requiresSOXLogging(
    eventType: AuditEventType,
    entityType: String
  ): Boolean = {
    // SOX exige l'audit de toutes les opérations financières significatives
    entityType match {
      case "Account" | "Transaction" | "Ledger" | "Portfolio" => true
      case _ => false
    }
  }

  def checkSegregationOfDuties(userId: UserId, action: String): Boolean = {
    // Vérifier la séparation des fonctions
    true
  }
}

// Règles AML (Anti-Money Laundering)
class AMLComplianceRules {
  def requiresAMLLogging(changes: Map[String, ChangeDetail]): Boolean = {
    // Vérifier les transactions suspectes
    changes.get("amount").exists { change =>
      change.newValue.exists { amount =>
        BigDecimal(amount) > 10000 // Seuil de déclaration
      }
    }
  }

  def checkSuspiciousActivity(transaction: Transaction): List[AMLFlag] = {
    val flags = mutable.ListBuffer[AMLFlag]()
    
    // Vérifier les montants élevés
    if (transaction.amount > 10000) {
      flags += AMLFlag.HighValueTransaction
    }
    
    // Vérifier les transactions fréquentes
    // Vérifier les patterns suspects
    // ...
    
    flags.toList
  }
}

sealed trait AMLFlag
object AMLFlag {
  case object HighValueTransaction extends AMLFlag
  case object UnusualPattern extends AMLFlag
  case object SanctionedCountry extends AMLFlag
  case object PEPTransaction extends AMLFlag // Politically Exposed Person
}

// Règles MiFID II
class MiFIDComplianceRules {
  def requiresMiFIDLogging(
    entityType: String,
    changes: Map[String, ChangeDetail]
  ): Boolean = {
    // MiFID II exige l'enregistrement de toutes les transactions d'instruments financiers
    entityType match {
      case "Order" | "Trade" | "Execution" => true
      case _ => false
    }
  }

  def recordTransaction(transaction: Transaction): Unit = {
    // Enregistrer la transaction selon les exigences MiFID II
  }
}
```

### Traçabilité complète

La traçabilité permet de reconstruire l'historique complet d'une entité :

```scala
package com.bank.ledger.traceability

import java.time.Instant
import cats.effect.IO

// Trace complète d'une entité
case class EntityTrace(
  entityId: String,
  entityType: String,
  creationEvent: AuditLog,
  modificationEvents: List[AuditLog],
  currentState: String,
  stateHistory: List[StateSnapshot]
) {
  def getStateAt(timestamp: Instant): Option[String] = {
    stateHistory
      .filter(_.timestamp.isBefore(timestamp) || _.timestamp == timestamp)
      .sortBy(_.timestamp.toEpochMilli)
      .lastOption
      .map(_.state)
  }

  def getChangesBetween(from: Instant, to: Instant): List[AuditLog] = {
    modificationEvents.filter { log =>
      log.timestamp.isAfter(from) && log.timestamp.isBefore(to)
    }
  }
}

case class StateSnapshot(
  timestamp: Instant,
  state: String,
  version: Long
)

// Service de traçabilité
class TraceabilityService(
  auditRepository: AuditRepository,
  eventStore: EventStore
) {

  def traceEntity(entityId: String, entityType: String): IO[EntityTrace] = {
    for {
      // Récupérer tous les événements d'audit
      auditLogs <- auditRepository.findByEntity(entityId, entityType)
      
      // Séparer création et modifications
      creationEvent = auditLogs.find(_.eventType == AuditEventType.Create).get
      modificationEvents = auditLogs.filter(_.eventType == AuditEventType.Update)
      
      // Récupérer l'historique des états depuis Event Store
      events <- eventStore.getEvents(entityId)
      stateHistory = reconstructStateHistory(events)
      
      // État actuel
      currentState = stateHistory.lastOption.map(_.state).getOrElse("")
      
    } yield EntityTrace(
      entityId = entityId,
      entityType = entityType,
      creationEvent = creationEvent,
      modificationEvents = modificationEvents,
      currentState = currentState,
      stateHistory = stateHistory
    )
  }

  def reconstructStateHistory(events: List[DomainEvent]): List[StateSnapshot] = {
    events.foldLeft((List.empty[StateSnapshot], 0L)) { case ((snapshots, version), event) =>
      val newState = applyEvent(snapshots.lastOption.map(_.state).getOrElse(""), event)
      val snapshot = StateSnapshot(
        timestamp = event.occurredAt,
        state = newState,
        version = version + 1
      )
      (snapshots :+ snapshot, version + 1)
    }._1
  }

  private def applyEvent(currentState: String, event: DomainEvent): String = {
    // Appliquer l'événement pour reconstruire l'état
    // Simplifié ici
    currentState
  }
}
```

### Rapports d'audit

Les rapports d'audit permettent de répondre aux exigences réglementaires :

```scala
package com.bank.ledger.reporting

import java.time.{Instant, LocalDate}
import cats.effect.IO

// Rapport d'audit
case class AuditReport(
  reportId: String,
  period: DateRange,
  entityType: Option[String],
  eventTypes: List[AuditEventType],
  totalEvents: Long,
  eventsByType: Map[AuditEventType, Long],
  eventsByUser: Map[UserId, Long],
  complianceSummary: ComplianceSummary,
  anomalies: List[AuditAnomaly],
  generatedAt: Instant
)

case class DateRange(from: LocalDate, to: LocalDate)
case class ComplianceSummary(
  gdprEvents: Long,
  soxEvents: Long,
  amlEvents: Long,
  mifidEvents: Long
)

case class AuditAnomaly(
  anomalyType: AnomalyType,
  description: String,
  severity: Severity,
  affectedEntities: List[String],
  detectedAt: Instant
)

sealed trait AnomalyType
object AnomalyType {
  case object UnauthorizedAccess extends AnomalyType
  case object UnusualActivity extends AnomalyType
  case object DataModification extends AnomalyType
  case object ComplianceViolation extends AnomalyType
}

sealed trait Severity
object Severity {
  case object Low extends Severity
  case object Medium extends Severity
  case object High extends Severity
  case object Critical extends Severity
}

// Générateur de rapports
class AuditReportGenerator(
  auditRepository: AuditRepository,
  anomalyDetector: AnomalyDetector
) {

  def generateReport(
    period: DateRange,
    entityType: Option[String] = None,
    eventTypes: List[AuditEventType] = Nil
  ): IO[AuditReport] = {
    for {
      // Récupérer les événements
      events <- auditRepository.findByPeriod(period.from, period.to, entityType, eventTypes)
      
      // Statistiques
      totalEvents = events.size
      eventsByType = events.groupBy(_.eventType).mapValues(_.size)
      eventsByUser = events.groupBy(_.userId.getOrElse(UserId("SYSTEM"))).mapValues(_.size)
      
      // Résumé de conformité
      complianceSummary = ComplianceSummary(
        gdprEvents = events.count(_.complianceFlags.contains(ComplianceFlag.GDPR)),
        soxEvents = events.count(_.complianceFlags.contains(ComplianceFlag.SOX)),
        amlEvents = events.count(_.complianceFlags.contains(ComplianceFlag.AML)),
        mifidEvents = events.count(_.complianceFlags.contains(ComplianceFlag.MiFID_II))
      )
      
      // Détection d'anomalies
      anomalies <- anomalyDetector.detectAnomalies(events)
      
    } yield AuditReport(
      reportId = java.util.UUID.randomUUID().toString,
      period = period,
      entityType = entityType,
      eventTypes = eventTypes,
      totalEvents = totalEvents,
      eventsByType = eventsByType,
      eventsByUser = eventsByUser,
      complianceSummary = complianceSummary,
      anomalies = anomalies,
      generatedAt = Instant.now()
    )
  }
}

// Détecteur d'anomalies dans les logs d'audit
class AnomalyDetector {
  def detectAnomalies(events: List[AuditLog]): IO[List[AuditAnomaly]] = {
    val anomalies = mutable.ListBuffer[AuditAnomaly]()
    
    // Détecter les accès non autorisés
    val unauthorizedAccess = detectUnauthorizedAccess(events)
    anomalies ++= unauthorizedAccess
    
    // Détecter les activités inhabituelles
    val unusualActivity = detectUnusualActivity(events)
    anomalies ++= unusualActivity
    
    // Détecter les violations de conformité
    val complianceViolations = detectComplianceViolations(events)
    anomalies ++= complianceViolations
    
    IO.pure(anomalies.toList)
  }

  private def detectUnauthorizedAccess(events: List[AuditLog]): List[AuditAnomaly] = {
    // Logique de détection
    Nil
  }

  private def detectUnusualActivity(events: List[AuditLog]): List[AuditAnomaly] = {
    // Détecter les patterns inhabituels
    Nil
  }

  private def detectComplianceViolations(events: List[AuditLog]): List[AuditAnomaly] = {
    // Détecter les violations de conformité
    Nil
  }
}
```

L'audit, la conformité et la traçabilité sont des composants essentiels d'un système bancaire moderne, garantissant que toutes les opérations sont enregistrées, vérifiées et conformes aux réglementations en vigueur.

