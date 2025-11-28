# 11.2. Politique de rétention et anonymisation

## La gestion du cycle de vie des données : conformité et protection

Dans un système bancaire, les données personnelles et financières doivent être gérées selon des politiques strictes de rétention et d'anonymisation pour se conformer aux réglementations comme le GDPR, la directive ePrivacy, et les exigences sectorielles. Ces politiques garantissent que les données ne sont conservées que le temps nécessaire et sont correctement anonymisées ou supprimées après expiration.

### Politique de rétention des données

Une politique de rétention définit combien de temps chaque type de données doit être conservé :

```scala
package com.bank.compliance.retention

import java.time.{Duration, Instant, LocalDate}
import cats.effect.IO
import cats.effect.Temporal
import scala.concurrent.duration._

// Types de données et leurs durées de rétention
sealed trait DataCategory {
  def retentionPeriod: Duration
  def legalBasis: String
}

object DataCategory {
  case object TransactionData extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(7) // Exigence légale pour les transactions
    def legalBasis: String = "Legal requirement for financial records"
  }

  case object CustomerPersonalData extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(5) // Après fermeture du compte
    def legalBasis: String = "GDPR Article 6(1)(b) - Contract performance"
  }

  case object MarketingData extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(3) // Consentement marketing
    def legalBasis: String = "GDPR Article 6(1)(a) - Consent"
  }

  case object AuditLogs extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(10) // Exigence réglementaire
    def legalBasis: String = "Regulatory compliance requirement"
  }

  case object KYCData extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(5) // Après fermeture du compte
    def legalBasis: String = "AML/KYC regulatory requirement"
  }

  case object CommunicationData extends DataCategory {
    def retentionPeriod: Duration = Duration.ofYears(2) // Communications clients
    def legalBasis: String = "Business necessity"
  }
}

// Politique de rétention
case class RetentionPolicy(
  dataCategory: DataCategory,
  retentionPeriod: Duration,
  retentionStartDate: Instant, // Date de début de rétention
  expirationDate: Instant,
  autoDelete: Boolean = true,
  anonymizeBeforeDelete: Boolean = true
) {
  def isExpired(now: Instant = Instant.now()): Boolean = {
    now.isAfter(expirationDate)
  }

  def daysUntilExpiration(now: Instant = Instant.now()): Long = {
    Duration.between(now, expirationDate).toDays
  }
}

// Gestionnaire de rétention
class RetentionManager(
  dataRepository: DataRepository,
  anonymizationService: AnonymizationService
) {

  // Appliquer la politique de rétention
  def applyRetentionPolicy(
    entityId: String,
    dataCategory: DataCategory,
    creationDate: Instant
  ): IO[RetentionPolicy] = {
    val expirationDate = creationDate.plus(dataCategory.retentionPeriod)
    
    val policy = RetentionPolicy(
      dataCategory = dataCategory,
      retentionPeriod = dataCategory.retentionPeriod,
      retentionStartDate = creationDate,
      expirationDate = expirationDate,
      autoDelete = true,
      anonymizeBeforeDelete = dataCategory != DataCategory.AuditLogs // Les logs d'audit ne sont pas anonymisés
    )

    dataRepository.saveRetentionPolicy(entityId, policy)
    IO.pure(policy)
  }

  // Vérifier et traiter les données expirées
  def processExpiredData(): IO[ProcessResult] = {
    for {
      expiredPolicies <- dataRepository.findExpiredPolicies(Instant.now())
      results <- expiredPolicies.traverse { policy =>
        processExpiredPolicy(policy)
      }
    } yield ProcessResult(
      processed = results.count(_.success),
      failed = results.count(!_.success),
      anonymized = results.count(_.anonymized),
      deleted = results.count(_.deleted)
    )
  }

  private def processExpiredPolicy(policy: RetentionPolicy): IO[ProcessResult] = {
    if (policy.anonymizeBeforeDelete) {
      anonymizeAndDelete(policy)
    } else {
      deleteDirectly(policy)
    }
  }

  private def anonymizeAndDelete(policy: RetentionPolicy): IO[ProcessResult] = {
    for {
      data <- dataRepository.findDataByPolicy(policy)
      anonymized <- anonymizationService.anonymize(data)
      _ <- dataRepository.updateData(anonymized)
      _ <- dataRepository.deleteData(policy.entityId)
      _ <- dataRepository.deleteRetentionPolicy(policy.entityId)
    } yield ProcessResult(success = true, anonymized = true, deleted = true)
  }

  private def deleteDirectly(policy: RetentionPolicy): IO[ProcessResult] = {
    for {
      _ <- dataRepository.deleteData(policy.entityId)
      _ <- dataRepository.deleteRetentionPolicy(policy.entityId)
    } yield ProcessResult(success = true, anonymized = false, deleted = true)
  }

  // Planifier la suppression automatique
  def scheduleAutomaticDeletion(): IO[Unit] = {
    // Exécuter quotidiennement
    Temporal[IO].sleep(1.day).flatMap { _ =>
      processExpiredData().flatMap { result =>
        // Logger les résultats
        IO.println(s"Retention processing completed: $result") >>
        scheduleAutomaticDeletion() // Réexécuter
      }
    }
  }
}

case class ProcessResult(
  success: Boolean,
  anonymized: Boolean = false,
  deleted: Boolean = false
)
```

### Service d'anonymisation

L'anonymisation transforme les données personnelles en données anonymes :

```scala
package com.bank.compliance.anonymization

import cats.effect.IO
import java.security.MessageDigest
import java.util.UUID

// Service d'anonymisation
class AnonymizationService(
  hashingAlgorithm: String = "SHA-256"
) {

  // Anonymiser des données personnelles
  def anonymize(data: PersonalData): IO[AnonymizedData] = {
    IO {
      AnonymizedData(
        id = data.id,
        // Remplacer les noms par des identifiants anonymes
        firstName = hashValue(data.firstName),
        lastName = hashValue(data.lastName),
        email = hashEmail(data.email),
        phone = hashPhone(data.phone),
        address = anonymizeAddress(data.address),
        // Conserver les données non-personnelles
        accountNumber = data.accountNumber, // Peut être anonymisé selon les besoins
        transactionHistory = anonymizeTransactions(data.transactionHistory),
        anonymizedAt = Instant.now()
      )
    }
  }

  // Hacher une valeur (irréversible)
  private def hashValue(value: String): String = {
    val digest = MessageDigest.getInstance(hashingAlgorithm)
    val hash = digest.digest(value.getBytes("UTF-8"))
    hash.map("%02x".format(_)).mkString.take(16) // Prendre les 16 premiers caractères
  }

  // Anonymiser un email
  private def hashEmail(email: String): String = {
    val parts = email.split("@")
    if (parts.length == 2) {
      s"${hashValue(parts(0))}@${parts(1)}" // Conserver le domaine pour analyse
    } else {
      hashValue(email)
    }
  }

  // Anonymiser un numéro de téléphone
  private def hashPhone(phone: String): String = {
    // Conserver le format mais masquer les chiffres
    val digits = phone.filter(_.isDigit)
    if (digits.length >= 4) {
      s"***-***-${digits.takeRight(4)}" // Afficher seulement les 4 derniers chiffres
    } else {
      "***-***-****"
    }
  }

  // Anonymiser une adresse
  private def anonymizeAddress(address: Address): AnonymizedAddress = {
    AnonymizedAddress(
      street = hashValue(address.street),
      city = address.city, // Peut être conservé pour analyse géographique
      postalCode = hashValue(address.postalCode),
      country = address.country // Conservé pour conformité
    )
  }

  // Anonymiser l'historique des transactions
  private def anonymizeTransactions(
    transactions: List[Transaction]
  ): List[AnonymizedTransaction] = {
    transactions.map { tx =>
      AnonymizedTransaction(
        id = tx.id,
        amount = tx.amount, // Conservé pour analyse
        currency = tx.currency,
        timestamp = tx.timestamp,
        // Anonymiser les contreparties
        counterparty = hashValue(tx.counterparty),
        category = tx.category // Conservé pour analyse
      )
    }
  }

  // Pseudonymisation (réversible avec une clé)
  def pseudonymize(data: PersonalData, key: String): IO[PseudonymizedData] = {
    IO {
      PseudonymizedData(
        id = data.id,
        pseudonym = generatePseudonym(data.id, key),
        encryptedEmail = encryptValue(data.email, key),
        encryptedPhone = encryptValue(data.phone, key),
        // Conserver les données non-personnelles
        accountNumber = data.accountNumber,
        transactionHistory = data.transactionHistory
      )
    }
  }

  // Générer un pseudonyme déterministe
  private def generatePseudonym(id: String, key: String): String = {
    val input = s"$id:$key"
    hashValue(input)
  }

  // Chiffrer une valeur (réversible)
  private def encryptValue(value: String, key: String): String = {
    // Utiliser AES pour le chiffrement réversible
    // Simplifié ici
    hashValue(s"$value:$key")
  }

  // Vérifier si des données sont anonymisées
  def isAnonymized(data: Any): Boolean = {
    data match {
      case _: AnonymizedData => true
      case _: PseudonymizedData => true
      case _ => false
    }
  }
}

case class PersonalData(
  id: String,
  firstName: String,
  lastName: String,
  email: String,
  phone: String,
  address: Address,
  accountNumber: String,
  transactionHistory: List[Transaction]
)

case class AnonymizedData(
  id: String,
  firstName: String, // Hashé
  lastName: String, // Hashé
  email: String, // Hashé
  phone: String, // Masqué
  address: AnonymizedAddress,
  accountNumber: String,
  transactionHistory: List[AnonymizedTransaction],
  anonymizedAt: Instant
)

case class PseudonymizedData(
  id: String,
  pseudonym: String,
  encryptedEmail: String,
  encryptedPhone: String,
  accountNumber: String,
  transactionHistory: List[Transaction]
)

case class Address(
  street: String,
  city: String,
  postalCode: String,
  country: String
)

case class AnonymizedAddress(
  street: String, // Hashé
  city: String,
  postalCode: String, // Hashé
  country: String
)

case class Transaction(
  id: String,
  amount: BigDecimal,
  currency: String,
  timestamp: Instant,
  counterparty: String,
  category: String
)

case class AnonymizedTransaction(
  id: String,
  amount: BigDecimal,
  currency: String,
  timestamp: Instant,
  counterparty: String, // Hashé
  category: String
)
```

### Gestion du droit à l'effacement (GDPR)

Le droit à l'effacement permet aux utilisateurs de demander la suppression de leurs données :

```scala
package com.bank.compliance.gdpr

import cats.effect.IO
import java.time.Instant

// Gestionnaire du droit à l'effacement
class RightToErasureManager(
  dataRepository: DataRepository,
  retentionManager: RetentionManager,
  anonymizationService: AnonymizationService
) {

  // Traiter une demande d'effacement
  def processErasureRequest(request: ErasureRequest): IO[ErasureResult] = {
    for {
      // Vérifier l'identité du demandeur
      _ <- verifyIdentity(request)
      
      // Vérifier les exceptions légales
      exceptions <- checkLegalExceptions(request.userId)
      
      if (exceptions.isEmpty) {
        // Procéder à l'effacement
        result <- performErasure(request.userId)
      } else {
        // Partiel ou refus selon les exceptions
        result <- handleExceptions(request.userId, exceptions)
      }
      
      // Confirmer l'effacement
      _ <- sendConfirmation(request.userId, result)
      
    } yield result
  }

  private def verifyIdentity(request: ErasureRequest): IO[Unit] = {
    // Vérifier l'identité du demandeur
    // Simplifié ici
    IO.unit
  }

  private def checkLegalExceptions(userId: String): IO[List[LegalException]] = {
    IO {
      val exceptions = scala.collection.mutable.ListBuffer[LegalException]()
      
      // Vérifier les transactions en cours
      if (hasActiveTransactions(userId)) {
        exceptions += LegalException.ActiveTransactions
      }
      
      // Vérifier les obligations légales
      if (hasLegalObligations(userId)) {
        exceptions += LegalException.LegalObligations
      }
      
      // Vérifier les réclamations en cours
      if (hasPendingClaims(userId)) {
        exceptions += LegalException.PendingClaims
      }
      
      exceptions.toList
    }
  }

  private def performErasure(userId: String): IO[ErasureResult] = {
    for {
      // Anonymiser les données personnelles
      personalData <- dataRepository.findPersonalData(userId)
      anonymizedData <- anonymizationService.anonymize(personalData)
      _ <- dataRepository.updateData(anonymizedData)
      
      // Supprimer les données non-essentielles
      _ <- dataRepository.deleteNonEssentialData(userId)
      
      // Marquer le compte comme effacé
      _ <- dataRepository.markAsErased(userId)
      
      // Enregistrer l'effacement
      _ <- dataRepository.recordErasure(userId, Instant.now())
      
    } yield ErasureResult(
      userId = userId,
      status = ErasureStatus.Completed,
      anonymizedData = true,
      deletedData = true,
      exceptions = Nil
    )
  }

  private def handleExceptions(
    userId: String,
    exceptions: List[LegalException]
  ): IO[ErasureResult] = {
    // Anonymiser ce qui peut l'être malgré les exceptions
    for {
      personalData <- dataRepository.findPersonalData(userId)
      anonymizedData <- anonymizationService.anonymize(personalData)
      _ <- dataRepository.updateData(anonymizedData)
      
      // Supprimer seulement les données non-soumis aux exceptions
      _ <- dataRepository.deleteNonEssentialData(userId)
      
    } yield ErasureResult(
      userId = userId,
      status = ErasureStatus.Partial,
      anonymizedData = true,
      deletedData = true,
      exceptions = exceptions
    )
  }

  private def hasActiveTransactions(userId: String): Boolean = {
    // Vérifier s'il y a des transactions en cours
    false // Simplifié
  }

  private def hasLegalObligations(userId: String): Boolean = {
    // Vérifier les obligations légales (ex: conservation des données fiscales)
    true // Simplifié
  }

  private def hasPendingClaims(userId: String): Boolean = {
    // Vérifier les réclamations en cours
    false // Simplifié
  }

  private def sendConfirmation(
    userId: String,
    result: ErasureResult
  ): IO[Unit] = {
    // Envoyer une confirmation à l'utilisateur
    IO.unit
  }
}

case class ErasureRequest(
  userId: String,
  requestedAt: Instant,
  reason: Option[String] = None
)

case class ErasureResult(
  userId: String,
  status: ErasureStatus,
  anonymizedData: Boolean,
  deletedData: Boolean,
  exceptions: List[LegalException]
)

sealed trait ErasureStatus
object ErasureStatus {
  case object Completed extends ErasureStatus
  case object Partial extends ErasureStatus
  case object Denied extends ErasureStatus
}

sealed trait LegalException
object LegalException {
  case object ActiveTransactions extends LegalException
  case object LegalObligations extends LegalException
  case object PendingClaims extends LegalException
  case object PublicInterest extends LegalException
}
```

### Reporting de conformité

Le reporting permet de démontrer la conformité aux régulateurs :

```scala
package com.bank.compliance.reporting

import cats.effect.IO
import java.time.{Duration, Instant, LocalDate}

// Générateur de rapports de conformité
class ComplianceReporter(
  retentionManager: RetentionManager,
  erasureManager: RightToErasureManager,
  dataRepository: DataRepository
) {

  // Rapport de rétention des données
  def generateRetentionReport(period: DateRange): IO[RetentionReport] = {
    for {
      policies <- dataRepository.findAllRetentionPolicies()
      expired <- dataRepository.findExpiredPolicies(period.end)
      processed <- dataRepository.findProcessedPolicies(period)
      
    } yield RetentionReport(
      period = period,
      totalPolicies = policies.size,
      activePolicies = policies.count(!_.isExpired()),
      expiredPolicies = expired.size,
      processedPolicies = processed.size,
      averageRetentionPeriod = calculateAverageRetention(policies),
      complianceRate = calculateComplianceRate(policies, processed)
    )
  }

  // Rapport d'effacement GDPR
  def generateErasureReport(period: DateRange): IO[ErasureReport] = {
    for {
      requests <- dataRepository.findErasureRequests(period)
      completed <- requests.filter(_.status == ErasureStatus.Completed)
      partial <- requests.filter(_.status == ErasureStatus.Partial)
      denied <- requests.filter(_.status == ErasureStatus.Denied)
      
    } yield ErasureReport(
      period = period,
      totalRequests = requests.size,
      completedRequests = completed.size,
      partialRequests = partial.size,
      deniedRequests = denied.size,
      averageProcessingTime = calculateAverageProcessingTime(requests),
      commonExceptions = findCommonExceptions(requests)
    )
  }

  private def calculateAverageRetention(policies: List[RetentionPolicy]): Duration = {
    if (policies.nonEmpty) {
      val totalDays = policies.map(_.retentionPeriod.toDays).sum
      Duration.ofDays(totalDays / policies.size)
    } else {
      Duration.ZERO
    }
  }

  private def calculateComplianceRate(
    policies: List[RetentionPolicy],
    processed: List[RetentionPolicy]
  ): Double = {
    val expired = policies.filter(_.isExpired())
    if (expired.nonEmpty) {
      processed.size.toDouble / expired.size
    } else {
      1.0
    }
  }

  private def calculateAverageProcessingTime(requests: List[ErasureRequest]): Duration = {
    // Calculer le temps moyen de traitement
    Duration.ofDays(30) // Simplifié
  }

  private def findCommonExceptions(requests: List[ErasureRequest]): Map[LegalException, Int] = {
    // Trouver les exceptions les plus communes
    Map.empty // Simplifié
  }
}

case class RetentionReport(
  period: DateRange,
  totalPolicies: Int,
  activePolicies: Int,
  expiredPolicies: Int,
  processedPolicies: Int,
  averageRetentionPeriod: Duration,
  complianceRate: Double
)

case class ErasureReport(
  period: DateRange,
  totalRequests: Int,
  completedRequests: Int,
  partialRequests: Int,
  deniedRequests: Int,
  averageProcessingTime: Duration,
  commonExceptions: Map[LegalException, Int]
)

case class DateRange(
  start: LocalDate,
  end: LocalDate
)
```

Les politiques de rétention et d'anonymisation sont essentielles pour garantir la conformité réglementaire et protéger la vie privée des clients dans un système bancaire moderne.

