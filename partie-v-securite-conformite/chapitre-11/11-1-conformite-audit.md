# 11.1. Conformité et audit

## Le grand livre de la vérité : quand la transparence devient immuable

Imaginez un instant les archives d'un royaume antique, où chaque décret, chaque transaction, chaque jugement est consigné dans des registres inviolables, consultables par tous mais modifiables par personne. Dans les systèmes financiers modernes, la conformité et l'audit incarnent cette sagesse archivistique : un cadre réglementaire qui garantit non seulement la transparence mais aussi l'immuabilité des opérations financières.

La conformité transforme les systèmes d'information en témoins impartiaux, capables de prouver leur intégrité devant les régulateurs et les auditeurs, tout en maintenant une traçabilité parfaite de chaque opération.

### Audit trails et logging réglementaire

#### Système d'audit immutable

```scala
// Système d'audit immutable pour la conformité réglementaire
object RegulatoryAudit {

  // Types d'événements auditables
  sealed trait AuditEvent {
    def id: AuditEventId
    def timestamp: Instant
    def userId: Option[UserId]
    def sessionId: Option[SessionId]
    def operation: Operation
    def resource: Resource
    def result: OperationResult
    def metadata: Map[String, String]
    def hash: String
    def previousHash: String
  }

  case class UserLoginEvent(
    id: AuditEventId,
    timestamp: Instant,
    userId: UserId,
    sessionId: SessionId,
    ipAddress: String,
    userAgent: String,
    result: OperationResult,
    metadata: Map[String, String] = Map.empty,
    hash: String = "",
    previousHash: String = ""
  ) extends AuditEvent {
    val operation = Operation.LOGIN
    val resource = Resource.USER_SESSION
  }

  case class TradeExecutionEvent(
    id: AuditEventId,
    timestamp: Instant,
    userId: UserId,
    sessionId: SessionId,
    tradeId: TradeId,
    instrument: Instrument,
    quantity: BigDecimal,
    price: BigDecimal,
    result: OperationResult,
    metadata: Map[String, String] = Map.empty,
    hash: String = "",
    previousHash: String = ""
  ) extends AuditEvent {
    val operation = Operation.TRADE_EXECUTE
    val resource = Resource.FINANCIAL_INSTRUMENT
  }

  case class DataAccessEvent(
    id: AuditEventId,
    timestamp: Instant,
    userId: UserId,
    sessionId: SessionId,
    tableName: String,
    query: String,
    recordCount: Int,
    result: OperationResult,
    metadata: Map[String, String] = Map.empty,
    hash: String = "",
    previousHash: String = ""
  ) extends AuditEvent {
    val operation = Operation.DATA_ACCESS
    val resource = Resource.DATABASE
  }

  // Énumérations pour la classification
  enum Operation {
    case LOGIN, LOGOUT, TRADE_EXECUTE, TRADE_CANCEL, PORTFOLIO_VIEW,
         PORTFOLIO_MODIFY, REPORT_GENERATE, DATA_ACCESS, SYSTEM_CONFIG,
         USER_MANAGEMENT, COMPLIANCE_CHECK
  }

  enum Resource {
    case USER_SESSION, FINANCIAL_INSTRUMENT, PORTFOLIO, REPORT,
         DATABASE, SYSTEM_CONFIG, USER_PROFILE, COMPLIANCE_RULE
  }

  enum OperationResult {
    case SUCCESS, FAILURE, DENIED, TIMEOUT, ERROR
  }

  // Store d'audit immutable
  trait AuditStore[F[_]] {
    def append(event: AuditEvent): F[AuditResult]
    def getEvents(
      userId: Option[UserId] = None,
      operation: Option[Operation] = None,
      from: Instant,
      to: Instant,
      limit: Int = 1000
    ): F[List[AuditEvent]]
    def getEventById(id: AuditEventId): F[Option[AuditEvent]]
    def verifyIntegrity(): F[IntegrityStatus]
    def getAuditStats(from: Instant, to: Instant): F[AuditStats]
  }

  // Implémentation avec chaînage cryptographique
  class ImmutableAuditStore[F[_]: Async](
    eventStore: AppendOnlyLedger[IO],
    hashAlgorithm: String = "SHA-256"
  ) extends AuditStore[F] {

    private var lastHash = "0" * 64 // Hash initial

    override def append(event: AuditEvent): F[AuditResult] = {
      for {
        eventWithHash <- Async[F].pure(addHash(event))
        ledgerEntry = LedgerEntry.fromAuditEvent(eventWithHash)
        result <- eventStore.append(ledgerEntry).map(_ => AuditResult.Success(eventWithHash.id))
        _ <- Async[F].delay { lastHash = eventWithHash.hash }
      } yield result
    }

    override def getEvents(
      userId: Option[UserId],
      operation: Option[Operation],
      from: Instant,
      to: Instant,
      limit: Int
    ): F[List[AuditEvent]] = {
      // Récupération et filtrage des événements
      for {
        allEvents <- eventStore.readRange(Offset(1), Offset(Int.MaxValue))
        auditEvents = allEvents.flatMap(deserializeAuditEvent)
        filtered = auditEvents
          .filter(_.timestamp.isAfter(from))
          .filter(_.timestamp.isBefore(to))
          .filter(event => userId.forall(_ == event.userId.getOrElse(null)))
          .filter(event => operation.forall(_ == event.operation))
          .take(limit)
      } yield filtered
    }

    override def getEventById(id: AuditEventId): F[Option[AuditEvent]] = {
      for {
        allEvents <- eventStore.readRange(Offset(1), Offset(Int.MaxValue))
        auditEvents = allEvents.flatMap(deserializeAuditEvent)
        event = auditEvents.find(_.id == id)
      } yield event
    }

    override def verifyIntegrity(): F[IntegrityStatus] = {
      for {
        allEvents <- eventStore.readRange(Offset(1), Offset(Int.MaxValue))
        status <- verifyChainIntegrity(allEvents.flatMap(deserializeAuditEvent))
      } yield status
    }

    override def getAuditStats(from: Instant, to: Instant): F[AuditStats] = {
      for {
        events <- getEvents(None, None, from, to, Int.MaxValue)
        stats = calculateStats(events)
      } yield stats
    }

    private def addHash(event: AuditEvent): AuditEvent = {
      val eventData = serializeEvent(event)
      val combinedData = lastHash + eventData
      val currentHash = calculateHash(combinedData)

      event match {
        case e: UserLoginEvent => e.copy(hash = currentHash, previousHash = lastHash)
        case e: TradeExecutionEvent => e.copy(hash = currentHash, previousHash = lastHash)
        case e: DataAccessEvent => e.copy(hash = currentHash, previousHash = lastHash)
        case _ => event
      }
    }

    private def calculateHash(data: String): String = {
      val digest = MessageDigest.getInstance(hashAlgorithm)
      digest.digest(data.getBytes("UTF-8")).map("%02x".format(_)).mkString
    }

    private def serializeEvent(event: AuditEvent): String = {
      // Sérialisation JSON de l'événement
      event.asJson.noSpaces
    }

    private def deserializeAuditEvent(entry: LedgerEntry): Option[AuditEvent] = {
      try {
        val json = new String(entry.payload, "UTF-8")
        val eventType = parse(json).right.get.asObject.get("operation").get.asString.get

        eventType match {
          case "LOGIN" => Some(decode[UserLoginEvent](json).right.get)
          case "TRADE_EXECUTE" => Some(decode[TradeExecutionEvent](json).right.get)
          case "DATA_ACCESS" => Some(decode[DataAccessEvent](json).right.get)
          case _ => None
        }
      } catch {
        case _: Exception => None
      }
    }

    private def verifyChainIntegrity(events: List[AuditEvent]): F[IntegrityStatus] = {
      Async[F].delay {
        var previousHash = "0" * 64

        for ((event, index) <- events.zipWithIndex) {
          if (event.previousHash != previousHash) {
            return IntegrityStatus.Compromised(Offset(index + 1), s"Hash chain broken at event ${event.id}")
          }

          val expectedHash = calculateHash(previousHash + serializeEvent(event))
          if (event.hash != expectedHash) {
            return IntegrityStatus.Compromised(Offset(index + 1), s"Event hash mismatch for event ${event.id}")
          }

          previousHash = event.hash
        }

        IntegrityStatus.Valid
      }
    }

    private def calculateStats(events: List[AuditEvent]): AuditStats = {
      val totalEvents = events.size
      val successfulOperations = events.count(_.result == OperationResult.SUCCESS)
      val failedOperations = events.count(_.result == OperationResult.FAILURE)
      val operationCounts = events.groupBy(_.operation).mapValues(_.size)
      val userActivity = events.groupBy(_.userId).mapValues(_.size)
      val timeRange = if (events.nonEmpty) {
        Some(events.map(_.timestamp).min, events.map(_.timestamp).max)
      } else None

      AuditStats(
        totalEvents = totalEvents,
        successfulOperations = successfulOperations,
        failedOperations = failedOperations,
        operationDistribution = operationCounts,
        userActivity = userActivity,
        timeRange = timeRange
      )
    }
  }

  // Résultats et statistiques
  enum AuditResult {
    case Success(eventId: AuditEventId)
    case Failure(reason: String)
  }

  case class AuditStats(
    totalEvents: Int,
    successfulOperations: Int,
    failedOperations: Int,
    operationDistribution: Map[Operation, Int],
    userActivity: Map[Option[UserId], Int],
    timeRange: Option[(Instant, Instant)]
  )

  // Générateur d'événements d'audit
  class AuditEventGenerator(correlationContext: CorrelationContext) {

    def generateLoginEvent(
      userId: UserId,
      sessionId: SessionId,
      ipAddress: String,
      userAgent: String,
      success: Boolean
    ): UserLoginEvent = {
      UserLoginEvent(
        id = AuditEventId.generate(),
        timestamp = Instant.now(),
        userId = userId,
        sessionId = sessionId,
        ipAddress = ipAddress,
        userAgent = userAgent,
        result = if (success) OperationResult.SUCCESS else OperationResult.FAILURE,
        metadata = Map(
          "correlationId" -> correlationContext.traceId,
          "clientVersion" -> "1.0.0"
        )
      )
    }

    def generateTradeEvent(
      userId: UserId,
      sessionId: SessionId,
      trade: Trade,
      success: Boolean
    ): TradeExecutionEvent = {
      TradeExecutionEvent(
        id = AuditEventId.generate(),
        timestamp = Instant.now(),
        userId = userId,
        sessionId = sessionId,
        tradeId = trade.id,
        instrument = trade.instrument,
        quantity = trade.quantity,
        price = trade.price,
        result = if (success) OperationResult.SUCCESS else OperationResult.FAILURE,
        metadata = Map(
          "correlationId" -> correlationContext.traceId,
          "market" -> trade.market.toString,
          "orderType" -> trade.orderType.toString
        )
      )
    }

    def generateDataAccessEvent(
      userId: UserId,
      sessionId: SessionId,
      tableName: String,
      query: String,
      recordCount: Int,
      success: Boolean
    ): DataAccessEvent = {
      DataAccessEvent(
        id = AuditEventId.generate(),
        timestamp = Instant.now(),
        userId = userId,
        sessionId = sessionId,
        tableName = tableName,
        query = sanitizeQuery(query), // Suppression des données sensibles
        recordCount = recordCount,
        result = if (success) OperationResult.SUCCESS else OperationResult.FAILURE,
        metadata = Map(
          "correlationId" -> correlationContext.traceId,
          "accessType" -> "READ"
        )
      )
    }

    private def sanitizeQuery(query: String): String = {
      // Suppression des valeurs sensibles dans les requêtes
      query.replaceAll("'[^']*'", "'***'").replaceAll("\"[^\"]*\"", "\"***\"")
    }
  }

  // Classes utilitaires
  case class AuditEventId(value: String)
  object AuditEventId {
    def generate(): AuditEventId = AuditEventId(java.util.UUID.randomUUID().toString)
  }

  case class UserId(value: String)
  case class SessionId(value: String)
  case class TradeId(value: String)
}
```

#### Archiving et retention réglementaire

```scala
// Système d'archivage et de rétention réglementaire
object RegulatoryArchiving {

  // Politiques de rétention par type de données
  case class RetentionPolicy(
    dataType: DataType,
    retentionPeriod: Duration,
    archiveTier: ArchiveTier,
    encryptionRequired: Boolean = true,
    immutable: Boolean = true
  )

  enum DataType {
    case TRADE_DATA, CUSTOMER_DATA, AUDIT_LOGS, FINANCIAL_REPORTS,
         COMMUNICATION_RECORDS, TRANSACTION_LOGS, COMPLIANCE_RECORDS
  }

  enum ArchiveTier {
    case HOT, WARM, COLD, DEEP_ARCHIVE
  }

  // Planificateur d'archivage automatique
  class AutomatedArchiver(
    policies: Map[DataType, RetentionPolicy],
    archiveStore: ArchiveStore,
    scheduler: Scheduler
  ) {

    def startAutomaticArchiving(): Unit = {
      // Archivage quotidien
      scheduler.scheduleDaily(() => performDailyArchiving())

      // Archivage mensuel
      scheduler.scheduleMonthly(() => performMonthlyArchiving())

      // Archivage annuel
      scheduler.scheduleYearly(() => performYearlyArchiving())
    }

    private def performDailyArchiving(): Unit = {
      val yesterday = LocalDate.now().minusDays(1)

      policies.foreach { case (dataType, policy) =>
        if (shouldArchive(dataType, yesterday, policy)) {
          archiveData(dataType, yesterday, policy)
        }
      }
    }

    private def performMonthlyArchiving(): Unit = {
      val lastMonth = YearMonth.now().minusMonths(1)

      // Archivage des données mensuelles (rapports, agrégats)
      archiveMonthlyReports(lastMonth)
    }

    private def performYearlyArchiving(): Unit = {
      val lastYear = Year.now().minusYears(1)

      // Archivage des données annuelles (audit annuel, rapports fiscaux)
      archiveYearlyData(lastYear)
    }

    private def shouldArchive(dataType: DataType, date: LocalDate, policy: RetentionPolicy): Boolean = {
      val age = Duration.between(date.atStartOfDay(), Instant.now())
      age.compareTo(policy.retentionPeriod) > 0
    }

    private def archiveData(dataType: DataType, date: LocalDate, policy: RetentionPolicy): Unit = {
      val data = retrieveDataForArchiving(dataType, date)

      if (data.nonEmpty) {
        val archivePackage = createArchivePackage(data, dataType, date, policy)
        val archiveId = archiveStore.store(archivePackage)

        // Vérification de l'intégrité après archivage
        verifyArchiveIntegrity(archiveId, archivePackage)

        // Suppression des données originales si nécessaire
        if (policy.archiveTier != ArchiveTier.HOT) {
          deleteOriginalData(dataType, date)
        }

        // Journalisation de l'archivage
        logArchivingOperation(archiveId, dataType, date, policy)
      }
    }

    private def retrieveDataForArchiving(dataType: DataType, date: LocalDate): List[ArchiveData] = {
      dataType match {
        case DataType.TRADE_DATA =>
          database.getTradesForDate(date).map(ArchiveData.fromTrade)
        case DataType.AUDIT_LOGS =>
          auditStore.getEvents(from = date.atStartOfDay(), to = date.atTime(23, 59, 59))
            .map(ArchiveData.fromAuditEvent)
        case DataType.FINANCIAL_REPORTS =>
          reportStore.getReportsForDate(date).map(ArchiveData.fromReport)
        case _ => List.empty
      }
    }

    private def createArchivePackage(
      data: List[ArchiveData],
      dataType: DataType,
      date: LocalDate,
      policy: RetentionPolicy
    ): ArchivePackage = {

      val content = if (policy.encryptionRequired) {
        encryptData(data)
      } else {
        serializeData(data)
      }

      val metadata = ArchiveMetadata(
        dataType = dataType,
        dateRange = DateRange(date, date),
        recordCount = data.size,
        checksum = calculateChecksum(content),
        createdAt = Instant.now(),
        retentionPolicy = policy,
        encryptionInfo = if (policy.encryptionRequired) Some(encryptionInfo) else None
      )

      ArchivePackage(
        id = ArchiveId.generate(),
        metadata = metadata,
        content = content,
        signatures = createDigitalSignatures(metadata, content)
      )
    }

    private def encryptData(data: List[ArchiveData]): Array[Byte] = {
      val serialized = serializeData(data)
      encryptionService.encrypt(serialized, getArchiveEncryptionKey())
    }

    private def serializeData(data: List[ArchiveData]): Array[Byte] = {
      // Sérialisation JSON ou binaire selon le type
      data.asJson.noSpaces.getBytes("UTF-8")
    }

    private def calculateChecksum(data: Array[Byte]): String = {
      val digest = MessageDigest.getInstance("SHA-256")
      digest.digest(data).map("%02x".format(_)).mkString
    }

    private def createDigitalSignatures(metadata: ArchiveMetadata, content: Array[Byte]): List[DigitalSignature] = {
      // Signature par l'autorité d'archivage
      val archiveAuthoritySignature = signingService.sign(content, archiveAuthorityKey)

      // Signature par l'autorité de conformité
      val complianceAuthoritySignature = signingService.sign(content, complianceAuthorityKey)

      List(
        DigitalSignature("ARCHIVE_AUTHORITY", archiveAuthoritySignature, Instant.now()),
        DigitalSignature("COMPLIANCE_AUTHORITY", complianceAuthoritySignature, Instant.now())
      )
    }

    private def verifyArchiveIntegrity(archiveId: ArchiveId, originalPackage: ArchivePackage): Unit = {
      val storedPackage = archiveStore.retrieve(archiveId)

      if (storedPackage.metadata.checksum != originalPackage.metadata.checksum) {
        throw new ArchiveIntegrityException(s"Archive integrity check failed for $archiveId")
      }

      // Vérification des signatures
      storedPackage.signatures.foreach { signature =>
        if (!signingService.verify(storedPackage.content, signature.signature, signature.signer)) {
          throw new ArchiveIntegrityException(s"Signature verification failed for ${signature.signer}")
        }
      }
    }

    private def deleteOriginalData(dataType: DataType, date: LocalDate): Unit = {
      // Suppression sécurisée des données originales
      // Avec journalisation de l'opération
      dataDeletionService.deleteData(dataType, date)
    }

    private def logArchivingOperation(
      archiveId: ArchiveId,
      dataType: DataType,
      date: LocalDate,
      policy: RetentionPolicy
    ): Unit = {
      auditLogger.logArchivingEvent(
        archiveId = archiveId,
        dataType = dataType,
        date = date,
        policy = policy,
        timestamp = Instant.now()
      )
    }

    private def archiveMonthlyReports(month: YearMonth): Unit = {
      // Archivage des rapports mensuels (reglementaires, financiers)
      val reports = reportStore.getMonthlyReports(month)
      val archivePackage = createArchivePackage(
        reports.map(ArchiveData.fromReport),
        DataType.FINANCIAL_REPORTS,
        month.atDay(1),
        policies(DataType.FINANCIAL_REPORTS)
      )
      archiveStore.store(archivePackage)
    }

    private def archiveYearlyData(year: Year): Unit = {
      // Archivage des données annuelles
      val yearlyData = auditStore.getEvents(
        from = year.atDay(1).atStartOfDay(),
        to = year.atMonth(12).atEndOfMonth().atTime(23, 59, 59)
      )
      val archivePackage = createArchivePackage(
        yearlyData.map(ArchiveData.fromAuditEvent),
        DataType.AUDIT_LOGS,
        year.atDay(1),
        policies(DataType.AUDIT_LOGS)
      )
      archiveStore.store(archivePackage)
    }
  }

  // Store d'archives sécurisé
  trait ArchiveStore {
    def store(archivePackage: ArchivePackage): ArchiveId
    def retrieve(archiveId: ArchiveId): ArchivePackage
    def listArchives(dataType: Option[DataType] = None, dateRange: Option[DateRange] = None): List[ArchiveMetadata]
    def deleteArchive(archiveId: ArchiveId): Unit
  }

  // Classes de données pour l'archivage
  case class ArchivePackage(
    id: ArchiveId,
    metadata: ArchiveMetadata,
    content: Array[Byte],
    signatures: List[DigitalSignature]
  )

  case class ArchiveMetadata(
    dataType: DataType,
    dateRange: DateRange,
    recordCount: Int,
    checksum: String,
    createdAt: Instant,
    retentionPolicy: RetentionPolicy,
    encryptionInfo: Option[EncryptionInfo]
  )

  case class DigitalSignature(
    signer: String,
    signature: String,
    timestamp: Instant
  )

  case class ArchiveId(value: String)
  object ArchiveId {
    def generate(): ArchiveId = ArchiveId(java.util.UUID.randomUUID().toString)
  }

  case class DateRange(start: LocalDate, end: LocalDate)
  case class EncryptionInfo(algorithm: String, keyId: String, iv: String)

  sealed trait ArchiveData
  object ArchiveData {
    case class TradeData(trade: Trade) extends ArchiveData
    case class AuditData(event: AuditEvent) extends ArchiveData
    case class ReportData(report: FinancialReport) extends ArchiveData

    def fromTrade(trade: Trade): ArchiveData = TradeData(trade)
    def fromAuditEvent(event: AuditEvent): ArchiveData = AuditData(event)
    def fromReport(report: FinancialReport): ArchiveData = ReportData(report)
  }

  // Services utilitaires (à implémenter)
  trait EncryptionService {
    def encrypt(data: Array[Byte], key: SecretKey): Array[Byte]
    def decrypt(data: Array[Byte], key: SecretKey): Array[Byte]
  }

  trait SigningService {
    def sign(data: Array[Byte], privateKey: PrivateKey): String
    def verify(data: Array[Byte], signature: String, publicKey: PublicKey): Boolean
  }

  trait Scheduler {
    def scheduleDaily(task: () => Unit): Unit
    def scheduleMonthly(task: () => Unit): Unit
    def scheduleYearly(task: () => Unit): Unit
  }
}
```

### Monitoring de conformité réglementaire

```scala
// Système de monitoring de conformité réglementaire
object ComplianceMonitoring {

  // Règles de conformité
  case class ComplianceRule(
    id: RuleId,
    name: String,
    description: String,
    regulation: Regulation,
    category: ComplianceCategory,
    severity: Severity,
    evaluationLogic: EvaluationLogic,
    remediationActions: List[RemediationAction],
    active: Boolean = true
  )

  enum Regulation {
    case GDPR, PSD2, SOX, BASEL_III, MiFID_II, Dodd_Frank
  }

  enum ComplianceCategory {
    case DATA_PROTECTION, FINANCIAL_REPORTING, RISK_MANAGEMENT,
         TRANSACTION_MONITORING, AUDIT_TRAILS, ACCESS_CONTROL
  }

  enum Severity {
    case LOW, MEDIUM, HIGH, CRITICAL
  }

  case class EvaluationLogic(
    query: String,  // Requête PromQL ou SQL
    threshold: Threshold,
    evaluationWindow: Duration,
    triggerCondition: TriggerCondition
  )

  enum TriggerCondition {
    case ABOVE_THRESHOLD, BELOW_THRESHOLD, EQUALS, NOT_EQUALS, CUSTOM
  }

  case class RemediationAction(
    actionType: ActionType,
    description: String,
    automatic: Boolean = false,
    notificationRecipients: List[String] = List.empty
  )

  enum ActionType {
    case ALERT, BLOCK_OPERATION, REQUIRE_APPROVAL, LOG_VIOLATION,
         INITIATE_REVIEW, ESCALATE_TO_COMPLIANCE_OFFICER
  }

  // Moteur de surveillance de conformité
  class ComplianceEngine(
    rules: List[ComplianceRule],
    metricsRegistry: MeterRegistry,
    alertManager: AlertManager,
    auditLogger: AuditLogger
  ) {

    private val violationCounter = Counter.builder("compliance_violations_total")
      .description("Total number of compliance violations")
      .tag("rule_id", "")
      .tag("regulation", "")
      .tag("severity", "")
      .register(metricsRegistry)

    def evaluateCompliance(): Unit = {
      rules.filter(_.active).foreach { rule =>
        evaluateRule(rule).foreach { violation =>
          handleViolation(violation)
        }
      }
    }

    private def evaluateRule(rule: ComplianceRule): Option[ComplianceViolation] = {
      val evaluationResult = executeEvaluationLogic(rule.evaluationLogic)

      if (checkTriggerCondition(evaluationResult, rule.evaluationLogic)) {
        Some(ComplianceViolation(
          id = ViolationId.generate(),
          ruleId = rule.id,
          timestamp = Instant.now(),
          evaluationResult = evaluationResult,
          severity = rule.severity,
          description = generateViolationDescription(rule, evaluationResult)
        ))
      } else {
        None
      }
    }

    private def executeEvaluationLogic(logic: EvaluationLogic): EvaluationResult = {
      // Exécution de la logique d'évaluation (PromQL, SQL, etc.)
      logic.query match {
        case query if query.startsWith("SELECT") =>
          // Requête SQL
          executeSQLQuery(query, logic.evaluationWindow)
        case query if query.contains("rate(") || query.contains("histogram_quantile") =>
          // Requête PromQL
          executePromQLQuery(query, logic.evaluationWindow)
        case _ =>
          // Logique personnalisée
          executeCustomLogic(logic)
      }
    }

    private def checkTriggerCondition(result: EvaluationResult, logic: EvaluationLogic): Boolean = {
      logic.triggerCondition match {
        case TriggerCondition.ABOVE_THRESHOLD =>
          compareWithThreshold(result.value, logic.threshold, _ > _)
        case TriggerCondition.BELOW_THRESHOLD =>
          compareWithThreshold(result.value, logic.threshold, _ < _)
        case TriggerCondition.EQUALS =>
          compareWithThreshold(result.value, logic.threshold, _ == _)
        case TriggerCondition.NOT_EQUALS =>
          compareWithThreshold(result.value, logic.threshold, _ != _)
        case TriggerCondition.CUSTOM =>
          evaluateCustomCondition(result, logic)
      }
    }

    private def compareWithThreshold(
      value: BigDecimal,
      threshold: Threshold,
      comparator: (BigDecimal, BigDecimal) => Boolean
    ): Boolean = {
      threshold match {
        case NumericThreshold(thresholdValue) => comparator(value, thresholdValue)
        case PercentageThreshold(percentage, baseline) =>
          val thresholdValue = baseline * percentage / 100
          comparator(value, thresholdValue)
        case RangeThreshold(min, max) => value < min || value > max
      }
    }

    private def handleViolation(violation: ComplianceViolation): Unit = {
      // Journalisation de la violation
      auditLogger.logComplianceViolation(violation)

      // Mise à jour des métriques
      violationCounter
        .tags("rule_id", violation.ruleId.value, "regulation", "GDPR", "severity", violation.severity.toString)
        .increment()

      // Exécution des actions correctives
      val rule = rules.find(_.id == violation.ruleId).get
      executeRemediationActions(rule.remediationActions, violation)
    }

    private def executeRemediationActions(actions: List[RemediationAction], violation: ComplianceViolation): Unit = {
      actions.foreach { action =>
        if (action.automatic) {
          executeAutomaticAction(action, violation)
        } else {
          createManualActionTask(action, violation)
        }

        // Notification des destinataires
        if (action.notificationRecipients.nonEmpty) {
          sendNotification(action, violation)
        }
      }
    }

    private def executeAutomaticAction(action: RemediationAction, violation: ComplianceViolation): Unit = {
      action.actionType match {
        case ActionType.ALERT =>
          alertManager.raiseAlert(createComplianceAlert(violation))
        case ActionType.BLOCK_OPERATION =>
          operationBlocker.blockOperation(violation.ruleId)
        case ActionType.LOG_VIOLATION =>
          auditLogger.logDetailedViolation(violation)
        case ActionType.REQUIRE_APPROVAL =>
          approvalWorkflow.createApprovalRequest(violation)
        case ActionType.ESCALATE_TO_COMPLIANCE_OFFICER =>
          complianceEscalation.escalate(violation)
        case ActionType.INITIATE_REVIEW =>
          complianceReview.initiateReview(violation)
      }
    }

    private def createManualActionTask(action: RemediationAction, violation: ComplianceViolation): Unit = {
      // Création d'une tâche manuelle dans le système de workflow
      taskManager.createTask(
        title = s"Compliance Action Required: ${action.description}",
        description = s"Violation: ${violation.description}",
        assignee = action.notificationRecipients.headOption.getOrElse("compliance_officer"),
        priority = mapSeverityToPriority(violation.severity),
        dueDate = Instant.now().plus(Duration.ofDays(1))
      )
    }

    private def sendNotification(action: RemediationAction, violation: ComplianceViolation): Unit = {
      val notification = Notification(
        recipients = action.notificationRecipients,
        subject = s"Compliance Violation: ${violation.ruleId.value}",
        body = s"""
          |Compliance violation detected:
          |
          |Rule: ${violation.ruleId.value}
          |Severity: ${violation.severity}
          |Description: ${violation.description}
          |Timestamp: ${violation.timestamp}
          |
          |Required Action: ${action.description}
          |
          |Please review and take appropriate measures.
        """.stripMargin,
        priority = mapSeverityToPriority(violation.severity)
      )

      notificationService.send(notification)
    }

    private def generateViolationDescription(rule: ComplianceRule, result: EvaluationResult): String = {
      s"Compliance rule '${rule.name}' violated. ${rule.description}. " +
      s"Evaluation result: ${result.value} (threshold: ${rule.evaluationLogic.threshold})"
    }

    private def createComplianceAlert(violation: ComplianceViolation): Alert = {
      Alert(
        id = AlertId.generate(),
        ruleName = s"Compliance Rule ${violation.ruleId.value}",
        severity = mapSeverityToAlertSeverity(violation.severity),
        description = violation.description,
        timestamp = violation.timestamp,
        labels = Map("violation_id" -> violation.id.value, "rule_id" -> violation.ruleId.value),
        annotations = Map("regulation" -> "GDPR", "category" -> "DATA_PROTECTION")
      )
    }

    // Méthodes utilitaires
    private def executeSQLQuery(query: String, window: Duration): EvaluationResult = {
      // Exécution de requête SQL pour évaluation de conformité
      val result = database.executeQuery(query).asInstanceOf[BigDecimal]
      EvaluationResult(result, "SQL", Instant.now())
    }

    private def executePromQLQuery(query: String, window: Duration): EvaluationResult = {
      // Exécution de requête PromQL
      val result = prometheusClient.query(query).asInstanceOf[BigDecimal]
      EvaluationResult(result, "PromQL", Instant.now())
    }

    private def executeCustomLogic(logic: EvaluationLogic): EvaluationResult = {
      // Logique d'évaluation personnalisée
      EvaluationResult(BigDecimal(0), "Custom", Instant.now())
    }

    private def evaluateCustomCondition(result: EvaluationResult, logic: EvaluationLogic): Boolean = {
      // Évaluation de condition personnalisée
      false // Implémentation spécifique
    }

    private def mapSeverityToPriority(severity: Severity): Priority = {
      severity match {
        case Severity.LOW => Priority.LOW
        case Severity.MEDIUM => Priority.MEDIUM
        case Severity.HIGH => Priority.HIGH
        case Severity.CRITICAL => Priority.URGENT
      }
    }

    private def mapSeverityToAlertSeverity(severity: Severity): AlertSeverity = {
      severity match {
        case Severity.LOW => AlertSeverity.Info
        case Severity.MEDIUM => AlertSeverity.Warning
        case Severity.HIGH => AlertSeverity.Major
        case Severity.CRITICAL => AlertSeverity.Critical
      }
    }
  }

  // Classes de données
  case class ComplianceViolation(
    id: ViolationId,
    ruleId: RuleId,
    timestamp: Instant,
    evaluationResult: EvaluationResult,
    severity: Severity,
    description: String
  )

  case class EvaluationResult(
    value: BigDecimal,
    source: String,
    timestamp: Instant
  )

  sealed trait Threshold
  case class NumericThreshold(value: BigDecimal) extends Threshold
  case class PercentageThreshold(percentage: BigDecimal, baseline: BigDecimal) extends Threshold
  case class RangeThreshold(min: BigDecimal, max: BigDecimal) extends Threshold

  case class ViolationId(value: String)
  object ViolationId {
    def generate(): ViolationId = ViolationId(java.util.UUID.randomUUID().toString)
  }

  case class RuleId(value: String)

  // Services externes (interfaces à implémenter)
  trait Database { def executeQuery(query: String): Any }
  trait PrometheusClient { def query(query: String): Any }
  trait AlertManager { def raiseAlert(alert: Alert): Unit }
  trait AuditLogger {
    def logComplianceViolation(violation: ComplianceViolation): Unit
    def logDetailedViolation(violation: ComplianceViolation): Unit
  }
  trait OperationBlocker { def blockOperation(ruleId: RuleId): Unit }
  trait ApprovalWorkflow { def createApprovalRequest(violation: ComplianceViolation): Unit }
  trait ComplianceEscalation { def escalate(violation: ComplianceViolation): Unit }
  trait ComplianceReview { def initiateReview(violation: ComplianceViolation): Unit }
  trait TaskManager { def createTask(title: String, description: String, assignee: String, priority: Priority, dueDate: Instant): Unit }
  trait NotificationService { def send(notification: Notification): Unit }

  enum Priority { case LOW, MEDIUM, HIGH, URGENT }

  case class Notification(
    recipients: List[String],
    subject: String,
    body: String,
    priority: Priority
  )
}
```

Cette architecture de conformité et d'audit transforme les systèmes financiers en gardiens impartiaux de la transparence, capables de prouver leur intégrité devant les régulateurs et de maintenir une traçabilité parfaite de toutes les opérations, garantissant ainsi la confiance des marchés et des institutions. Les chapitres suivants exploreront les aspects de performance et de résilience de ces systèmes critiques.
