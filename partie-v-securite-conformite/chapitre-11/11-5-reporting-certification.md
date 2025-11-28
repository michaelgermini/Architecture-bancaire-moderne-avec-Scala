# 11.5. Reporting et certification

## La preuve de conformité : démontrer l'excellence opérationnelle

Dans un système bancaire, la conformité ne se limite pas à respecter les réglementations : il faut aussi pouvoir le démontrer aux régulateurs, aux auditeurs et aux parties prenantes. Les rapports de conformité et les certifications fournissent cette preuve, transformant les processus opérationnels en garanties vérifiables.

### Génération de rapports de conformité

Les rapports de conformité documentent l'état de la conformité aux différentes réglementations :

```scala
package com.bank.compliance.reporting

import cats.effect.IO
import java.time.{Duration, Instant, LocalDate}
import io.circe.generic.auto._
import io.circe.syntax._

// Types de rapports de conformité
sealed trait ComplianceReportType
object ComplianceReportType {
  case object GDPR extends ComplianceReportType
  case object SOX extends ComplianceReportType
  case object PCI_DSS extends ComplianceReportType
  case object MiFID_II extends ComplianceReportType
  case object AML extends ComplianceReportType
  case object Basel_III extends ComplianceReportType
}

// Rapport de conformité générique
case class ComplianceReport(
  id: String,
  reportType: ComplianceReportType,
  period: DateRange,
  generatedAt: Instant,
  generatedBy: String,
  status: ComplianceStatus,
  findings: List[Finding],
  recommendations: List[Recommendation],
  attachments: List[Attachment]
)

sealed trait ComplianceStatus
object ComplianceStatus {
  case object Compliant extends ComplianceStatus
  case object NonCompliant extends ComplianceStatus
  case object PartiallyCompliant extends ComplianceStatus
  case object UnderReview extends ComplianceStatus
}

case class Finding(
  id: String,
  category: FindingCategory,
  severity: Severity,
  description: String,
  evidence: List[String],
  regulation: String,
  requirement: String
)

sealed trait FindingCategory
object FindingCategory {
  case object AccessControl extends FindingCategory
  case object DataProtection extends FindingCategory
  case object AuditTrail extends FindingCategory
  case object Encryption extends FindingCategory
  case object Retention extends FindingCategory
  case object IncidentResponse extends FindingCategory
}

sealed trait Severity
object Severity {
  case object Critical extends Severity
  case object High extends Severity
  case object Medium extends Severity
  case object Low extends Severity
}

case class Recommendation(
  id: String,
  findingId: String,
  description: String,
  priority: Priority,
  estimatedEffort: Duration,
  assignedTo: Option[String]
)

case class Attachment(
  id: String,
  name: String,
  contentType: String,
  content: Array[Byte]
)

case class DateRange(
  start: LocalDate,
  end: LocalDate
)

// Générateur de rapports de conformité
class ComplianceReportGenerator(
  auditService: AuditService,
  retentionService: RetentionService,
  accessControlService: AccessControlService,
  encryptionService: EncryptionService
) {

  // Générer un rapport GDPR
  def generateGDPRReport(period: DateRange): IO[ComplianceReport] = {
    for {
      // Vérifier la conformité GDPR
      dataRetention <- checkDataRetention()
      rightToErasure <- checkRightToErasure(period)
      dataProtection <- checkDataProtection()
      consentManagement <- checkConsentManagement()
      
      findings = List(dataRetention, rightToErasure, dataProtection, consentManagement).flatten
      status = determineStatus(findings)
      recommendations = generateRecommendations(findings)
      
    } yield ComplianceReport(
      id = s"gdpr-${period.start}-${period.end}",
      reportType = ComplianceReportType.GDPR,
      period = period,
      generatedAt = Instant.now(),
      generatedBy = "system",
      status = status,
      findings = findings,
      recommendations = recommendations,
      attachments = Nil
    )
  }

  // Générer un rapport SOX
  def generateSOXReport(period: DateRange): IO[ComplianceReport] = {
    for {
      // Vérifier la conformité SOX
      accessControls <- checkAccessControls()
      changeManagement <- checkChangeManagement(period)
      segregationOfDuties <- checkSegregationOfDuties()
      auditTrail <- checkAuditTrail(period)
      
      findings = List(accessControls, changeManagement, segregationOfDuties, auditTrail).flatten
      status = determineStatus(findings)
      recommendations = generateRecommendations(findings)
      
    } yield ComplianceReport(
      id = s"sox-${period.start}-${period.end}",
      reportType = ComplianceReportType.SOX,
      period = period,
      generatedAt = Instant.now(),
      generatedBy = "system",
      status = status,
      findings = findings,
      recommendations = recommendations,
      attachments = Nil
    )
  }

  // Générer un rapport PCI-DSS
  def generatePCIDSSReport(period: DateRange): IO[ComplianceReport] = {
    for {
      // Vérifier la conformité PCI-DSS
      networkSecurity <- checkNetworkSecurity()
      cardDataProtection <- checkCardDataProtection()
      accessControl <- checkAccessControl()
      monitoring <- checkMonitoring(period)
      vulnerabilityManagement <- checkVulnerabilityManagement()
      
      findings = List(
        networkSecurity, cardDataProtection, accessControl, 
        monitoring, vulnerabilityManagement
      ).flatten
      status = determineStatus(findings)
      recommendations = generateRecommendations(findings)
      
    } yield ComplianceReport(
      id = s"pci-dss-${period.start}-${period.end}",
      reportType = ComplianceReportType.PCI_DSS,
      period = period,
      generatedAt = Instant.now(),
      generatedBy = "system",
      status = status,
      findings = findings,
      recommendations = recommendations,
      attachments = Nil
    )
  }

  private def checkDataRetention(): IO[List[Finding]] = {
    IO {
      // Vérifier que les politiques de rétention sont respectées
      Nil // Simplifié
    }
  }

  private def checkRightToErasure(period: DateRange): IO[List[Finding]] = {
    IO {
      // Vérifier que les demandes d'effacement sont traitées dans les délais
      Nil // Simplifié
    }
  }

  private def checkDataProtection(): IO[List[Finding]] = {
    IO {
      // Vérifier le chiffrement des données
      Nil // Simplifié
    }
  }

  private def checkConsentManagement(): IO[List[Finding]] = {
    IO {
      // Vérifier la gestion des consentements
      Nil // Simplifié
    }
  }

  private def checkAccessControls(): IO[List[Finding]] = {
    IO {
      // Vérifier les contrôles d'accès
      Nil // Simplifié
    }
  }

  private def checkChangeManagement(period: DateRange): IO[List[Finding]] = {
    IO {
      // Vérifier la gestion des changements
      Nil // Simplifié
    }
  }

  private def checkSegregationOfDuties(): IO[List[Finding]] = {
    IO {
      // Vérifier la séparation des fonctions
      Nil // Simplifié
    }
  }

  private def checkAuditTrail(period: DateRange): IO[List[Finding]] = {
    IO {
      // Vérifier les journaux d'audit
      Nil // Simplifié
    }
  }

  private def checkNetworkSecurity(): IO[List[Finding]] = {
    IO {
      // Vérifier la sécurité réseau
      Nil // Simplifié
    }
  }

  private def checkCardDataProtection(): IO[List[Finding]] = {
    IO {
      // Vérifier la protection des données de carte
      Nil // Simplifié
    }
  }

  private def checkAccessControl(): IO[List[Finding]] = {
    IO {
      // Vérifier le contrôle d'accès
      Nil // Simplifié
    }
  }

  private def checkMonitoring(period: DateRange): IO[List[Finding]] = {
    IO {
      // Vérifier le monitoring
      Nil // Simplifié
    }
  }

  private def checkVulnerabilityManagement(): IO[List[Finding]] = {
    IO {
      // Vérifier la gestion des vulnérabilités
      Nil // Simplifié
    }
  }

  private def determineStatus(findings: List[Finding]): ComplianceStatus = {
    val criticalFindings = findings.count(_.severity == Severity.Critical)
    val highFindings = findings.count(_.severity == Severity.High)
    
    if (criticalFindings > 0) {
      ComplianceStatus.NonCompliant
    } else if (highFindings > 0) {
      ComplianceStatus.PartiallyCompliant
    } else if (findings.nonEmpty) {
      ComplianceStatus.PartiallyCompliant
    } else {
      ComplianceStatus.Compliant
    }
  }

  private def generateRecommendations(findings: List[Finding]): List[Recommendation] = {
    findings.map { finding =>
      Recommendation(
        id = s"rec-${finding.id}",
        findingId = finding.id,
        description = s"Address finding: ${finding.description}",
        priority = finding.severity match {
          case Severity.Critical => Priority.P0
          case Severity.High => Priority.P1
          case Severity.Medium => Priority.P2
          case Severity.Low => Priority.P3
        },
        estimatedEffort = Duration.ofDays(7),
        assignedTo = None
      )
    }
  }
}
```

### Certification et attestation

Les certifications démontrent la conformité aux standards :

```scala
package com.bank.compliance.certification

import cats.effect.IO
import java.time.{Duration, Instant, LocalDate}

// Certification
case class Certification(
  id: String,
  standard: ComplianceStandard,
  version: String,
  issuedBy: String,
  issuedAt: Instant,
  expiresAt: Instant,
  status: CertificationStatus,
  scope: CertificationScope,
  evidence: List[Evidence],
  auditTrail: List[AuditEvent]
)

sealed trait ComplianceStandard
object ComplianceStandard {
  case object ISO27001 extends ComplianceStandard
  case object SOC2 extends ComplianceStandard
  case object PCI_DSS extends ComplianceStandard
  case object GDPR extends ComplianceStandard
}

sealed trait CertificationStatus
object CertificationStatus {
  case object Active extends CertificationStatus
  case object Expired extends CertificationStatus
  case object Revoked extends CertificationStatus
  case object Pending extends CertificationStatus
}

case class CertificationScope(
  systems: List[String],
  processes: List[String],
  locations: List[String]
)

case class Evidence(
  id: String,
  type: EvidenceType,
  description: String,
  document: String,
  collectedAt: Instant
)

sealed trait EvidenceType
object EvidenceType {
  case object Policy extends EvidenceType
  case object Procedure extends EvidenceType
  case object AuditReport extends EvidenceType
  case object TestResult extends EvidenceType
  case object TrainingRecord extends EvidenceType
}

case class AuditEvent(
  id: String,
  timestamp: Instant,
  event: String,
  performedBy: String,
  result: AuditResult
)

sealed trait AuditResult
object AuditResult {
  case object Pass extends AuditResult
  case object Fail extends AuditResult
  case object NonApplicable extends AuditResult
}

// Gestionnaire de certification
class CertificationManager(
  certificationRepository: CertificationRepository,
  auditService: AuditService
) {

  // Obtenir une certification
  def obtainCertification(
    standard: ComplianceStandard,
    scope: CertificationScope
  ): IO[Certification] = {
    for {
      // Préparer la documentation
      evidence <- collectEvidence(standard, scope)
      
      // Effectuer l'audit interne
      auditResult <- auditService.performInternalAudit(standard, scope)
      
      // Soumettre à l'organisme de certification
      certification <- submitForCertification(standard, scope, evidence, auditResult)
      
      // Enregistrer la certification
      _ <- certificationRepository.save(certification)
      
    } yield certification
  }

  // Renouveler une certification
  def renewCertification(certificationId: String): IO[Certification] = {
    for {
      currentCert <- certificationRepository.findById(certificationId)
        .flatMap(IO.fromOption(_)(new CertificationNotFoundException(certificationId)))
      
      // Vérifier que la certification est toujours valide
      _ <- if (currentCert.status != CertificationStatus.Active) {
        IO.raiseError(new CertificationExpiredException(certificationId))
      } else {
        IO.unit
      }
      
      // Collecter de nouvelles preuves
      evidence <- collectEvidence(currentCert.standard, currentCert.scope)
      
      // Effectuer un audit de renouvellement
      auditResult <- auditService.performRenewalAudit(currentCert)
      
      // Renouveler la certification
      renewedCert <- renewWithCertificationBody(currentCert, evidence, auditResult)
      
      // Mettre à jour la certification
      _ <- certificationRepository.update(renewedCert)
      
    } yield renewedCert
  }

  // Vérifier le statut d'une certification
  def checkCertificationStatus(certificationId: String): IO[CertificationStatus] = {
    certificationRepository.findById(certificationId)
      .flatMap(IO.fromOption(_)(new CertificationNotFoundException(certificationId)))
      .map { cert =>
        if (cert.expiresAt.isBefore(Instant.now())) {
          CertificationStatus.Expired
        } else {
          cert.status
        }
      }
  }

  private def collectEvidence(
    standard: ComplianceStandard,
    scope: CertificationScope
  ): IO[List[Evidence]] = {
    IO {
      // Collecter les preuves nécessaires pour la certification
      List(
        Evidence(
          id = "ev-1",
          type = EvidenceType.Policy,
          description = "Security Policy",
          document = "/documents/security-policy.pdf",
          collectedAt = Instant.now()
        ),
        Evidence(
          id = "ev-2",
          type = EvidenceType.Procedure,
          description = "Incident Response Procedure",
          document = "/documents/incident-response.pdf",
          collectedAt = Instant.now()
        )
      )
    }
  }

  private def submitForCertification(
    standard: ComplianceStandard,
    scope: CertificationScope,
    evidence: List[Evidence],
    auditResult: AuditResult
  ): IO[Certification] = {
    IO {
      // Soumettre à l'organisme de certification
      Certification(
        id = s"cert-${standard}-${Instant.now().toEpochMilli}",
        standard = standard,
        version = "1.0",
        issuedBy = "Certification Body",
        issuedAt = Instant.now(),
        expiresAt = Instant.now().plus(Duration.ofYears(1)),
        status = CertificationStatus.Pending,
        scope = scope,
        evidence = evidence,
        auditTrail = Nil
      )
    }
  }

  private def renewWithCertificationBody(
    currentCert: Certification,
    evidence: List[Evidence],
    auditResult: AuditResult
  ): IO[Certification] = {
    IO {
      currentCert.copy(
        issuedAt = Instant.now(),
        expiresAt = Instant.now().plus(Duration.ofYears(1)),
        evidence = evidence,
        status = CertificationStatus.Pending
      )
    }
  }
}

class CertificationNotFoundException(id: String) extends Exception(s"Certification not found: $id")
class CertificationExpiredException(id: String) extends Exception(s"Certification expired: $id")
```

### Dashboard de conformité

Un dashboard pour visualiser l'état de la conformité :

```scala
package com.bank.compliance.dashboard

import akka.http.scaladsl.server.Route
import akka.http.scaladsl.server.Directives._
import io.circe.generic.auto._
import io.circe.syntax._

class ComplianceDashboard(
  reportGenerator: ComplianceReportGenerator,
  certificationManager: CertificationManager
) {

  val routes: Route = {
    pathPrefix("api" / "compliance") {
      path("dashboard") {
        get {
          complete {
            for {
              gdprStatus <- getGDPRStatus()
              soxStatus <- getSOXStatus()
              pciStatus <- getPCIStatus()
              certifications <- getAllCertifications()
            } yield ComplianceDashboardResponse(
              gdpr = gdprStatus,
              sox = soxStatus,
              pci = pciStatus,
              certifications = certifications,
              overallStatus = calculateOverallStatus(gdprStatus, soxStatus, pciStatus)
            )
          }
        }
      } ~
      path("reports" / Segment) { reportType =>
        get {
          parameters("start".as[LocalDate], "end".as[LocalDate]) { (start, end) =>
            complete {
              val period = DateRange(start, end)
              reportType match {
                case "gdpr" => reportGenerator.generateGDPRReport(period)
                case "sox" => reportGenerator.generateSOXReport(period)
                case "pci-dss" => reportGenerator.generatePCIDSSReport(period)
                case _ => IO.raiseError(new IllegalArgumentException(s"Unknown report type: $reportType"))
              }
            }
          }
        }
      } ~
      path("certifications") {
        get {
          complete {
            certificationManager.getAllCertifications()
          }
        }
      }
    }
  }

  private def getGDPRStatus(): IO[ComplianceStatus] = {
    IO.pure(ComplianceStatus.Compliant)
  }

  private def getSOXStatus(): IO[ComplianceStatus] = {
    IO.pure(ComplianceStatus.Compliant)
  }

  private def getPCIStatus(): IO[ComplianceStatus] = {
    IO.pure(ComplianceStatus.Compliant)
  }

  private def getAllCertifications(): IO[List[Certification]] = {
    certificationManager.getAllCertifications()
  }

  private def calculateOverallStatus(
    gdpr: ComplianceStatus,
    sox: ComplianceStatus,
    pci: ComplianceStatus
  ): ComplianceStatus = {
    val statuses = List(gdpr, sox, pci)
    if (statuses.forall(_ == ComplianceStatus.Compliant)) {
      ComplianceStatus.Compliant
    } else if (statuses.contains(ComplianceStatus.NonCompliant)) {
      ComplianceStatus.NonCompliant
    } else {
      ComplianceStatus.PartiallyCompliant
    }
  }
}

case class ComplianceDashboardResponse(
  gdpr: ComplianceStatus,
  sox: ComplianceStatus,
  pci: ComplianceStatus,
  certifications: List[Certification],
  overallStatus: ComplianceStatus
)
```

Le reporting et la certification fournissent la preuve de conformité nécessaire pour démontrer l'excellence opérationnelle et la conformité réglementaire dans un système bancaire moderne.

