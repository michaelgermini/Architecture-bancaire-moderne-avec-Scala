# Annexe I — Standards et réglementations bancaires

## PSD2, Basel III, GDPR et implications techniques

Cette annexe présente les principales réglementations bancaires et leurs implications techniques pour les systèmes développés en Scala.

### PSD2 (Payment Services Directive 2)

#### Vue d'ensemble

La directive PSD2 régit les services de paiement dans l'Union européenne et impose l'ouverture des APIs bancaires aux tiers (TPP - Third Party Providers).

#### Exigences techniques principales

**1. APIs ouvertes et sécurisées**

```scala
package com.bank.psd2

import org.http4s.HttpRoutes
import org.http4s.dsl.Http4sDsl
import cats.effect.IO
import com.bank.security.{OAuth2Service, ConsentService}

// Endpoint pour l'accès aux comptes (AIS - Account Information Service)
class PSD2AccountRoutes(
  oauth2Service: OAuth2Service[IO],
  consentService: ConsentService[IO]
) {
  
  val dsl = Http4sDsl[IO]
  import dsl._
  
  val routes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case req @ GET -> Root / "v1" / "accounts" =>
      for {
        // Vérification du token OAuth2
        token <- extractBearerToken(req)
        clientId <- oauth2Service.validateToken(token)
        
        // Vérification du consentement
        consent <- consentService.getConsent(clientId)
        _ <- if (!consent.isValid) 
               IO.raiseError(new ConsentExpiredException)
             else IO.unit
        
        // Récupération des comptes
        accounts <- accountService.getAccounts(clientId)
        response <- Ok(accounts.asJson)
      } yield response
    
    case req @ GET -> Root / "v1" / "accounts" / accountId / "transactions" =>
      for {
        token <- extractBearerToken(req)
        clientId <- oauth2Service.validateToken(token)
        consent <- consentService.getConsent(clientId)
        
        // Vérification que le consentement inclut les transactions
        _ <- if (!consent.scopes.contains("transactions"))
               IO.raiseError(new InsufficientScopeException)
             else IO.unit
        
        transactions <- transactionService.getTransactions(accountId, clientId)
        response <- Ok(transactions.asJson)
      } yield response
  }
}
```

**2. Strong Customer Authentication (SCA)**

```scala
package com.bank.psd2.sca

import cats.effect.IO
import java.time.Instant

sealed trait AuthenticationFactor
object AuthenticationFactor {
  case object Knowledge extends AuthenticationFactor // Something you know (password)
  case object Possession extends AuthenticationFactor // Something you have (device)
  case object Inherence extends AuthenticationFactor // Something you are (biometric)
}

case class AuthenticationChallenge(
  challengeId: String,
  factors: List[AuthenticationFactor],
  expiresAt: Instant
)

class SCAService[F[_]: Sync] {
  
  def initiatePayment(
    paymentRequest: PaymentRequest,
    customerId: String
  ): F[AuthenticationChallenge] = {
    // PSD2 exige au moins 2 facteurs d'authentification
    val requiredFactors = List(
      AuthenticationFactor.Knowledge,
      AuthenticationFactor.Possession
    )
    
    val challenge = AuthenticationChallenge(
      challengeId = UUID.randomUUID().toString,
      factors = requiredFactors,
      expiresAt = Instant.now().plusSeconds(300) // 5 minutes
    )
    
    challengeService.createChallenge(challenge).as(challenge)
  }
  
  def validateSCA(
    challengeId: String,
    providedFactors: Map[AuthenticationFactor, String]
  ): F[Boolean] = {
    for {
      challenge <- challengeService.getChallenge(challengeId)
      isValid <- validateFactors(challenge.factors, providedFactors)
    } yield isValid
  }
  
  private def validateFactors(
    required: List[AuthenticationFactor],
    provided: Map[AuthenticationFactor, String]
  ): F[Boolean] = {
    val allPresent = required.forall(provided.contains)
    val allValid = required.forall { factor =>
      validateFactor(factor, provided(factor))
    }
    Sync[F].pure(allPresent && allValid)
  }
}
```

**3. Consentement et révocabilité**

```scala
package com.bank.psd2.consent

import java.time.Instant
import java.util.UUID

case class Consent(
  consentId: UUID,
  customerId: String,
  tppId: String, // Third Party Provider ID
  scopes: Set[String], // "accounts", "transactions", "payments"
  accounts: Set[String], // IBANs autorisés
  validUntil: Instant,
  status: ConsentStatus
)

sealed trait ConsentStatus
object ConsentStatus {
  case object Active extends ConsentStatus
  case object Revoked extends ConsentStatus
  case object Expired extends ConsentStatus
}

class ConsentService[F[_]: Sync](
  repository: ConsentRepository[F]
) {
  
  def createConsent(
    customerId: String,
    tppId: String,
    scopes: Set[String],
    accounts: Set[String],
    validUntil: Instant
  ): F[Consent] = {
    val consent = Consent(
      consentId = UUID.randomUUID(),
      customerId = customerId,
      tppId = tppId,
      scopes = scopes,
      accounts = accounts,
      validUntil = validUntil,
      status = ConsentStatus.Active
    )
    repository.save(consent)
  }
  
  def revokeConsent(consentId: UUID): F[Unit] = {
    for {
      consent <- repository.findById(consentId)
        .getOrElseF(Sync[F].raiseError(new ConsentNotFoundException))
      updated = consent.copy(status = ConsentStatus.Revoked)
      _ <- repository.update(updated)
    } yield ()
  }
  
  def validateConsent(
    consentId: UUID,
    requiredScope: String,
    accountId: String
  ): F[Boolean] = {
    for {
      consentOpt <- repository.findById(consentId)
      isValid <- consentOpt match {
        case None => Sync[F].pure(false)
        case Some(consent) =>
          val isActive = consent.status == ConsentStatus.Active
          val notExpired = Instant.now().isBefore(consent.validUntil)
          val hasScope = consent.scopes.contains(requiredScope)
          val hasAccount = consent.accounts.contains(accountId)
          
          Sync[F].pure(isActive && notExpired && hasScope && hasAccount)
      }
    } yield isValid
  }
}
```

### Basel III - Gestion du capital

> ⚠️ **Attention** : Les ratios de capital Basel III sont des exigences réglementaires critiques. Un non-respect peut entraîner des sanctions réglementaires et des restrictions d'activité.

#### Ratios de capital réglementaire

Les ratios Basel III mesurent la capacité d'une banque à absorber les pertes. Ils sont calculés selon des formules précises :

**Formules mathématiques principales :**

1. **Common Equity Tier 1 (CET1) Ratio** :
   ```
   CET1 Ratio = (CET1 Capital) / (Risk-Weighted Assets) ≥ 4.5%
   ```

2. **Tier 1 Capital Ratio** :
   ```
   Tier 1 Ratio = (Tier 1 Capital) / (Risk-Weighted Assets) ≥ 6.0%
   ```

3. **Total Capital Ratio** :
   ```
   Total Capital Ratio = (Tier 1 + Tier 2 Capital) / (Risk-Weighted Assets) ≥ 8.0%
   ```

4. **Leverage Ratio** :
   ```
   Leverage Ratio = (Tier 1 Capital) / (Total Exposure) ≥ 3.0%
   ```

**Exemple de calcul concret :**

Supposons une banque avec :
- CET1 Capital : 50 000 000 €
- Tier 1 Capital : 55 000 000 €
- Tier 2 Capital : 15 000 000 €
- Risk-Weighted Assets : 1 000 000 000 €
- Total Exposure : 1 500 000 000 €

Calculs :
```
CET1 Ratio = 50 000 000 / 1 000 000 000 = 5.0% ✓ (≥ 4.5%)
Tier 1 Ratio = 55 000 000 / 1 000 000 000 = 5.5% ✗ (< 6.0%)
Total Capital Ratio = (55 000 000 + 15 000 000) / 1 000 000 000 = 7.0% ✗ (< 8.0%)
Leverage Ratio = 55 000 000 / 1 500 000 000 = 3.67% ✓ (≥ 3.0%)
```

> 💡 **Conseil** : Maintenir un buffer de sécurité de 1-2% au-dessus des minimums réglementaires pour éviter les violations en cas de fluctuations.

```scala
package com.bank.basel3

import java.math.BigDecimal

case class CapitalRatios(
  tier1Capital: BigDecimal,
  tier2Capital: BigDecimal,
  riskWeightedAssets: BigDecimal,
  totalExposure: BigDecimal
) {
  // Common Equity Tier 1 (CET1) Ratio
  def cet1Ratio: BigDecimal = 
    tier1Capital / riskWeightedAssets
  
  // Tier 1 Capital Ratio
  def tier1Ratio: BigDecimal = 
    tier1Capital / riskWeightedAssets
  
  // Total Capital Ratio
  def totalCapitalRatio: BigDecimal = 
    (tier1Capital + tier2Capital) / riskWeightedAssets
  
  // Leverage Ratio
  def leverageRatio: BigDecimal =
    tier1Capital / totalExposure
  
  // Vérification de conformité (minimum requis avec buffer de sécurité)
  def isCompliant: Boolean = {
    val safetyBuffer = BigDecimal("0.01") // 1% de buffer
    
    cet1Ratio >= (BigDecimal("0.045") + safetyBuffer) && // 5.5% avec buffer
    tier1Ratio >= (BigDecimal("0.06") + safetyBuffer) &&  // 7% avec buffer
    totalCapitalRatio >= (BigDecimal("0.08") + safetyBuffer) && // 9% avec buffer
    leverageRatio >= BigDecimal("0.03") // 3% minimum
  }
  
  // Calcul du capital supplémentaire nécessaire pour être conforme
  def additionalCapitalRequired: Map[String, BigDecimal] = {
    val safetyBuffer = BigDecimal("0.01")
    Map(
      "cet1" -> (riskWeightedAssets * (BigDecimal("0.045") + safetyBuffer) - tier1Capital).max(BigDecimal.ZERO),
      "tier1" -> (riskWeightedAssets * (BigDecimal("0.06") + safetyBuffer) - tier1Capital).max(BigDecimal.ZERO),
      "total" -> (riskWeightedAssets * (BigDecimal("0.08") + safetyBuffer) - (tier1Capital + tier2Capital)).max(BigDecimal.ZERO)
    )
  }
}

class Basel3ComplianceService[F[_]: Sync] {
  
  def calculateCapitalRatios(
    portfolio: Portfolio
  ): F[CapitalRatios] = {
    for {
      tier1 <- calculateTier1Capital(portfolio)
      tier2 <- calculateTier2Capital(portfolio)
      rwa <- calculateRiskWeightedAssets(portfolio)
    } yield CapitalRatios(tier1, tier2, rwa)
  }
  
  private def calculateRiskWeightedAssets(
    portfolio: Portfolio
  ): F[BigDecimal] = {
    // Calcul selon les poids de risque Basel III
    
    // 1. Credit Risk (Risque de crédit)
    // Formule : RWA_credit = Σ(Exposure_i × RiskWeight_i)
    val creditRisk = portfolio.creditExposures.map { exposure =>
      exposure.amount * exposure.riskWeight
    }.sum
    
    // 2. Market Risk (Risque de marché)
    // Formule : RWA_market = VaR × Multiplicateur (12.5)
    // Le multiplicateur 12.5 correspond à l'inverse du ratio minimum (1/8% = 12.5)
    val marketRisk = portfolio.marketExposures.map { exposure =>
      exposure.varValue * BigDecimal("12.5") // Multiplicateur Basel III
    }.sum
    
    // 3. Operational Risk (Risque opérationnel)
    // Formule simplifiée : RWA_operational = Revenue × Beta × Alpha
    // Beta = 12% pour banques de détail, 15% pour banques d'investissement
    val operationalRisk = calculateOperationalRisk(portfolio)
    
    // RWA Total = Credit Risk + Market Risk + Operational Risk
    Sync[F].pure(creditRisk + marketRisk + operationalRisk)
  }
  
  private def calculateOperationalRisk(portfolio: Portfolio): BigDecimal = {
    // Méthode simplifiée : Basic Indicator Approach (BIA)
    // RWA = Average Annual Gross Income × 15%
    val averageGrossIncome = portfolio.averageAnnualGrossIncome
    averageGrossIncome * BigDecimal("0.15")
  }
  
  def generateComplianceReport(
    portfolio: Portfolio
  ): F[ComplianceReport] = {
    for {
      ratios <- calculateCapitalRatios(portfolio)
      report = ComplianceReport(
        ratios = ratios,
        isCompliant = ratios.isCompliant,
        recommendations = generateRecommendations(ratios)
      )
    } yield report
  }
}
```

### GDPR - Protection des données

#### Droits des personnes concernées

```scala
package com.bank.gdpr

import java.time.Instant
import java.util.UUID

sealed trait DataSubjectRight
object DataSubjectRight {
  case object Access extends DataSubjectRight // Droit d'accès
  case object Rectification extends DataSubjectRight // Droit de rectification
  case object Erasure extends DataSubjectRight // Droit à l'effacement
  case object Portability extends DataSubjectRight // Droit à la portabilité
  case object Restriction extends DataSubjectRight // Droit à la limitation
  case object Objection extends DataSubjectRight // Droit d'opposition
}

case class DataSubjectRequest(
  requestId: UUID,
  customerId: String,
  right: DataSubjectRight,
  requestedAt: Instant,
  status: RequestStatus,
  completedAt: Option[Instant]
)

sealed trait RequestStatus
object RequestStatus {
  case object Pending extends RequestStatus
  case object InProgress extends RequestStatus
  case object Completed extends RequestStatus
  case object Rejected extends RequestStatus
}

class GDPRService[F[_]: Sync](
  dataRepository: CustomerDataRepository[F],
  auditService: AuditService[F]
) {
  
  // Droit d'accès (Article 15)
  def accessCustomerData(customerId: String): F[CustomerData] = {
    for {
      data <- dataRepository.findByCustomerId(customerId)
      _ <- auditService.logAccess(customerId, "GDPR_ACCESS_REQUEST")
    } yield data
  }
  
  // Droit à l'effacement (Article 17)
  def eraseCustomerData(customerId: String): F[Unit] = {
    for {
      // Vérification des obligations légales de conservation
      canErase <- checkLegalRetentionRequirements(customerId)
      _ <- if (!canErase)
             Sync[F].raiseError(new DataRetentionException(
               "Cannot erase data due to legal retention requirements"
             ))
           else
             for {
               // Anonymisation plutôt qu'effacement complet
               _ <- dataRepository.anonymize(customerId)
               _ <- auditService.logErasure(customerId, "GDPR_ERASURE_REQUEST")
             } yield ()
    } yield ()
  }
  
  // Droit à la portabilité (Article 20)
  def exportCustomerData(customerId: String): F[CustomerDataExport] = {
    for {
      data <- dataRepository.findByCustomerId(customerId)
      export = CustomerDataExport(
        customerId = customerId,
        accounts = data.accounts,
        transactions = data.transactions,
        personalInfo = data.personalInfo,
        exportedAt = Instant.now(),
        format = "JSON"
      )
      _ <- auditService.logExport(customerId, "GDPR_PORTABILITY_REQUEST")
    } yield export
  }
  
  // Droit de rectification (Article 16)
  def rectifyCustomerData(
    customerId: String,
    corrections: Map[String, String]
  ): F[Unit] = {
    for {
      currentData <- dataRepository.findByCustomerId(customerId)
      updatedData = applyCorrections(currentData, corrections)
      _ <- dataRepository.update(updatedData)
      _ <- auditService.logRectification(customerId, corrections)
    } yield ()
  }
  
  private def checkLegalRetentionRequirements(
    customerId: String
  ): F[Boolean] = {
    // Vérifier si des obligations légales empêchent l'effacement
    // Ex: transactions récentes, obligations fiscales, etc.
    Sync[F].pure(true) // Simplifié
  }
}
```

#### Anonymisation et pseudonymisation

```scala
package com.bank.gdpr.anonymization

import java.security.MessageDigest
import java.util.Base64

class DataAnonymizationService[F[_]: Sync] {
  
  // Pseudonymisation (réversible avec clé)
  def pseudonymize(data: String, key: String): F[String] = {
    val digest = MessageDigest.getInstance("SHA-256")
    val hash = digest.digest((data + key).getBytes("UTF-8"))
    val encoded = Base64.getEncoder.encodeToString(hash)
    Sync[F].pure(encoded.take(32)) // Limiter à 32 caractères
  }
  
  // Anonymisation (irréversible)
  def anonymize(data: String): F[String] = {
    val digest = MessageDigest.getInstance("SHA-256")
    val hash = digest.digest(data.getBytes("UTF-8"))
    val encoded = Base64.getEncoder.encodeToString(hash)
    Sync[F].pure(encoded.take(16)) // Hash tronqué
  }
  
  // Masquage partiel (ex: IBAN)
  def maskSensitiveData(data: String, pattern: String): F[String] = {
    val masked = pattern match {
      case "IBAN" => 
        // FR14 2004 1010 0505 0001 3M02 606 -> FR14 **** **** **** **** **** ***
        data.take(4) + " " + ("*" * (data.length - 4))
      case "EMAIL" =>
        // user@example.com -> u***@example.com
        val parts = data.split("@")
        if (parts.length == 2) {
          parts(0).take(1) + "***@" + parts(1)
        } else data
      case _ => data
    }
    Sync[F].pure(masked)
  }
}
```

### Audit et traçabilité

#### Journalisation conforme

```scala
package com.bank.audit

import java.time.Instant
import java.util.UUID

case class AuditLog(
  logId: UUID,
  timestamp: Instant,
  userId: String,
  action: String,
  resource: String,
  resourceId: String,
  result: AuditResult,
  ipAddress: String,
  userAgent: String,
  metadata: Map[String, String]
)

sealed trait AuditResult
object AuditResult {
  case object Success extends AuditResult
  case object Failure extends AuditResult
  case object Denied extends AuditResult
}

class AuditService[F[_]: Sync](
  repository: AuditRepository[F]
) {
  
  def logAccess(
    userId: String,
    resource: String,
    resourceId: String,
    ipAddress: String,
    userAgent: String
  ): F[Unit] = {
    val log = AuditLog(
      logId = UUID.randomUUID(),
      timestamp = Instant.now(),
      userId = userId,
      action = "ACCESS",
      resource = resource,
      resourceId = resourceId,
      result = AuditResult.Success,
      ipAddress = ipAddress,
      userAgent = userAgent,
      metadata = Map.empty
    )
    repository.save(log)
  }
  
  def logModification(
    userId: String,
    resource: String,
    resourceId: String,
    changes: Map[String, String],
    ipAddress: String
  ): F[Unit] = {
    val log = AuditLog(
      logId = UUID.randomUUID(),
      timestamp = Instant.now(),
      userId = userId,
      action = "MODIFY",
      resource = resource,
      resourceId = resourceId,
      result = AuditResult.Success,
      ipAddress = ipAddress,
      userAgent = "",
      metadata = changes
    )
    repository.save(log)
  }
  
  def queryAuditLogs(
    userId: Option[String],
    resource: Option[String],
    startDate: Instant,
    endDate: Instant
  ): F[List[AuditLog]] = {
    repository.findByCriteria(userId, resource, startDate, endDate)
  }
}
```

### Tableaux de classification

#### Classification des risques selon Basel III

| Type de Risque | Méthode de Calcul | Poids de Risque | Exemple |
|----------------|-------------------|-----------------|---------|
| **Crédit - État souverain** | Standardized Approach | 0% (AAA-AA) à 150% (CCC-) | Obligation d'État française : 0% |
| **Crédit - Entreprise** | Standardized Approach | 20% (AAA-AA) à 150% (CCC-) | Entreprise AAA : 20% |
| **Crédit - Particulier** | Standardized Approach | 35% (hypothèque) à 75% (autre) | Prêt immobilier : 35% |
| **Crédit - Non-performant** | Standardized Approach | 100% à 150% | Créance douteuse : 150% |
| **Marché** | VaR × 12.5 | Multiplicateur fixe | VaR 10M€ → RWA 125M€ |
| **Opérationnel** | BIA (15% du revenu) | 15% | Revenu 100M€ → RWA 15M€ |

#### Poids de risque par notation crédit (Standardized Approach)

| Notation | Poids de Risque | Exemple d'Exposition |
|----------|-----------------|----------------------|
| AAA à AA- | 20% | Obligations d'entreprises de premier rang |
| A+ à A- | 50% | Obligations d'entreprises solides |
| BBB+ à BBB- | 100% | Obligations d'entreprises moyennes |
| BB+ à BB- | 100% | Obligations spéculatives |
| B+ et inférieur | 150% | Obligations très risquées |
| Non noté | 100% | Expositions sans notation |

> ✓ **Bonnes pratiques** : Utiliser des poids de risque conservateurs pour les expositions non notées et maintenir une diversification du portefeuille.

### Checklist de conformité

#### PSD2

- [ ] APIs ouvertes sécurisées avec OAuth2
- [ ] Strong Customer Authentication (SCA) implémenté
- [ ] Gestion des consentements avec révocabilité
- [ ] Rate limiting et quotas par TPP
- [ ] Monitoring des accès tiers
- [ ] Documentation API conforme (OpenAPI)

> ⚠️ **Attention** : Les violations PSD2 peuvent entraîner des amendes jusqu'à 4% du chiffre d'affaires annuel ou 20M€, le montant le plus élevé étant retenu.

#### Basel III

- [ ] Calcul automatique des ratios de capital
- [ ] Reporting réglementaire automatisé
- [ ] Alertes en cas de non-conformité
- [ ] Historique des calculs de capital
- [ ] Validation des poids de risque

#### GDPR

- [ ] Droit d'accès aux données personnelles
- [ ] Droit à l'effacement (avec vérification des obligations légales)
- [ ] Droit à la portabilité (export JSON/XML)
- [ ] Droit de rectification
- [ ] Anonymisation/pseudonymisation des données
- [ ] Journalisation des accès et modifications
- [ ] Politique de rétention configurable
- [ ] Consentement explicite pour le traitement

Ces implémentations techniques permettent de répondre aux exigences réglementaires tout en maintenant la performance et la sécurité des systèmes bancaires.

