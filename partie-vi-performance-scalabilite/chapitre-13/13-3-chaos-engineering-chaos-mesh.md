# 13.3. Chaos engineering avec Chaos Mesh

## Analogie Pédagogique : Chaos Engineering comme Entraînement d'Urgence Aérien

Imaginez un pilote de ligne qui s'entraîne régulièrement aux situations d'urgence :
- **Perte de moteurs** : Simuler une panne moteur en vol
- **Défaillances électroniques** : Couper artificiellement les instruments
- **Conditions météo extrêmes** : Piloter dans des turbulences simulées
- **Pannes multiples** : Combiner plusieurs défaillances simultanément

Dans vos systèmes bancaires, le Chaos Engineering joue exactement ce rôle :
- **Injection de pannes** : Simuler des défaillances réseau, CPU, mémoire
- **Tests de résilience** : Vérifier que le système se rétablit automatiquement
- **Découverte de faiblesses** : Identifier les points uniques de défaillance
- **Amélioration continue** : Renforcer la robustesse du système

Sans Chaos Engineering, votre système bancaire est comme un avion qui n'a jamais été testé en conditions réelles — il peut voler parfaitement... jusqu'à la première tempête.

## Principes du Chaos Engineering

### Les Expérimentations Contrôlées

```scala
object ChaosEngineeringPrinciples {

  // Principe fondamental : Expérimentations dans des limites sûres
  case class ChaosExperiment(
    name: String,
    scope: ExperimentScope,
    hypothesis: String,
    method: ChaosMethod,
    safetyLimits: SafetyLimits,
    duration: FiniteDuration,
    rollbackStrategy: RollbackStrategy
  )

  case class ExperimentScope(
    targetServices: List[String],
    environment: Environment,
    timeWindow: TimeWindow,
    blastRadius: BlastRadius
  )

  case class SafetyLimits(
    maxConcurrentFailures: Int = 3,
    maxDuration: FiniteDuration = 30.minutes,
    mustNotAffect: List[BusinessMetric] = List(
      BusinessMetric.TransactionSuccessRate(0.999),
      BusinessMetric.CustomerFacingLatency(500.milliseconds)
    )
  )

  // Hypothèses testées
  object BankingHypotheses {

    val networkLatencyHypothesis = ChaosExperiment(
      name = "Network Latency Resilience",
      scope = ExperimentScope(
        targetServices = List("payment-service", "fraud-detection"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(WorkHours),
        blastRadius = BlastRadius.Limited
      ),
      hypothesis = "Le système maintient un taux de succès > 99.9% avec 500ms de latence réseau",
      method = NetworkChaos.LatencyInjection(500.milliseconds),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(BusinessMetric.TransactionSuccessRate(0.999))
      ),
      duration = 15.minutes,
      rollbackStrategy = RollbackStrategy.Immediate
    )

    val podFailureHypothesis = ChaosExperiment(
      name = "Pod Failure Recovery",
      scope = ExperimentScope(
        targetServices = List("order-matching-engine"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(OffHours),
        blastRadius = BlastRadius.SingleService
      ),
      hypothesis = "L'arrêt d'un pod est compensé en < 30 secondes sans perte de transactions",
      method = KubernetesChaos.PodKill(1),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.TransactionLoss(0),
          BusinessMetric.RecoveryTime(30.seconds)
        )
      ),
      duration = 5.minutes,
      rollbackStrategy = RollbackStrategy.Graceful
    )

    val databaseFailureHypothesis = ChaosExperiment(
      name = "Database Failure Handling",
      scope = ExperimentScope(
        targetServices = List("account-service", "transaction-service"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(MaintenanceWindow),
        blastRadius = BlastRadius.MultiService
      ),
      hypothesis = "Le système bascule vers la DB secondaire en < 10 secondes",
      method = DatabaseChaos.ConnectionDrop(30.seconds),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.DataConsistency(true),
          BusinessMetric.FailoverTime(10.seconds)
        )
      ),
      duration = 10.minutes,
      rollbackStrategy = RollbackStrategy.Automatic
    )
  }

  // Métriques d'affaires à protéger
  sealed trait BusinessMetric
  object BusinessMetric {
    case class TransactionSuccessRate(minimum: Double) extends BusinessMetric
    case class CustomerFacingLatency(maximum: FiniteDuration) extends BusinessMetric
    case class TransactionLoss(maximum: Int) extends BusinessMetric
    case class RecoveryTime(maximum: FiniteDuration) extends BusinessMetric
    case class DataConsistency(required: Boolean) extends BusinessMetric
    case class FailoverTime(maximum: FiniteDuration) extends BusinessMetric
  }
}
```

## Chaos Mesh : Injection de Chaos dans Kubernetes

### Configuration des Expériences Chaos

```yaml
# chaos-mesh-workflow.yaml - Workflow de chaos pour système bancaire
apiVersion: chaos-mesh.org/v1alpha1
kind: Workflow
metadata:
  name: banking-chaos-workflow
  namespace: chaos-testing
spec:
  entry: banking-chaos-experiments
  templates:
    - name: banking-chaos-experiments
      type: Serial  # Exécuter séquentiellement
      children:
        - network-latency-test
        - pod-failure-test
        - database-failure-test
        - full-system-chaos

    - name: network-latency-test
      type: Task
      templateType: NetworkChaos
      deadline: 15m
      networkChaos:
        action: delay
        mode: all  # Affecter tous les pods
        selector:
          namespaces:
            - banking-core
          labelSelectors:
            app: payment-service
        delay:
          latency: 500ms
          correlation: 100  # 100% de corrélation
          jitter: 50ms

    - name: pod-failure-test
      type: Task
      templateType: PodChaos
      deadline: 10m
      podChaos:
        action: pod-kill
        mode: one  # Tuer un pod à la fois
        selector:
          namespaces:
            - banking-core
          labelSelectors:
            app: order-matching-engine
        gracePeriod: 0  # Arrêt immédiat

    - name: database-failure-test
      type: Task
      templateType: IOChaos
      deadline: 5m
      ioChaos:
        action: latency
        mode: one
        selector:
          namespaces:
            - banking-core
          labelSelectors:
            app: postgres
        volumePath: /var/lib/postgresql/data
        delay: 100ms
        percent: 100
        duration: 30s

    - name: full-system-chaos
      type: Task
      templateType: StressChaos
      deadline: 20m
      stressChaos:
        mode: all
        selector:
          namespaces:
            - banking-core
        stressors:
          cpu:
            workers: 2
            load: 80
          memory:
            workers: 2
            size: 256MB
```

### Expériences de Chaos Programmées

```scala
object ChaosExperiments {

  import chaos.mesh.api.v1alpha1.{Workflow, Schedule}

  // Planification des expériences de chaos
  class ChaosScheduler[F[_]: Async](
    chaosMeshClient: ChaosMeshClient[F]
  ) {

    def scheduleRegularChaosExperiments(): F[Unit] = {
      val schedules = List(
        // Test quotidien de latence réseau (heures creuses)
        createScheduledExperiment(
          name = "daily-network-chaos",
          experiment = BankingHypotheses.networkLatencyHypothesis,
          cronExpression = "0 2 * * *"  // 2h du matin chaque jour
        ),

        // Test hebdomadaire de panne pod (weekend)
        createScheduledExperiment(
          name = "weekly-pod-chaos",
          experiment = BankingHypotheses.podFailureHypothesis,
          cronExpression = "0 3 * * 6"  // Samedi 3h du matin
        ),

        // Test mensuel de reprise sur sinistre
        createScheduledExperiment(
          name = "monthly-disaster-recovery",
          experiment = BankingHypotheses.databaseFailureHypothesis,
          cronExpression = "0 4 1 * *"  // Premier jour du mois, 4h du matin
        )
      )

      schedules.traverse_(chaosMeshClient.scheduleExperiment)
    }

    def createScheduledExperiment(
      name: String,
      experiment: ChaosExperiment,
      cronExpression: String
    ): Schedule = {

      Schedule(
        apiVersion = "chaos-mesh.org/v1alpha1",
        kind = "Schedule",
        metadata = ObjectMeta(name = name, namespace = "chaos-testing"),
        spec = ScheduleSpec(
          schedule = cronExpression,
          type = "Workflow",
          workflowSpec = WorkflowSpec(
            entry = s"${name}-workflow",
            templates = List(createWorkflowTemplate(experiment))
          ),
          concurrencyPolicy = ConcurrencyPolicy.Forbid,
          historyLimit = 10
        )
      )
    }

    private def createWorkflowTemplate(experiment: ChaosExperiment): WorkflowTemplate = {
      // Conversion de ChaosExperiment vers WorkflowTemplate
      experiment.method match {
        case NetworkChaos.LatencyInjection(latency) =>
          createNetworkLatencyTemplate(experiment, latency)
        case KubernetesChaos.PodKill(count) =>
          createPodKillTemplate(experiment, count)
        case DatabaseChaos.ConnectionDrop(duration) =>
          createDatabaseFailureTemplate(experiment, duration)
      }
    }
  }

  // Surveillance des expériences
  class ChaosMonitor[F[_]: Async](
    prometheusClient: PrometheusClient[F],
    alertManager: AlertManager[F]
  ) {

    def monitorExperiment(experiment: ChaosExperiment): F[ExperimentResult] = {
      for {
        startMetrics <- collectBaselineMetrics(experiment)
        _ <- executeExperiment(experiment)
        endMetrics <- collectPostExperimentMetrics(experiment)
        analysis <- analyzeExperimentImpact(experiment, startMetrics, endMetrics)
        result <- generateExperimentReport(experiment, analysis)
        _ <- alertIfNecessary(experiment, analysis)
      } yield result
    }

    private def collectBaselineMetrics(experiment: ChaosExperiment): F[Map[String, Double]] = {
      // Collecter les métriques avant l'expérience
      val metrics = experiment.safetyLimits.mustNotAffect.map {
        case BusinessMetric.TransactionSuccessRate(_) => "transaction_success_rate"
        case BusinessMetric.CustomerFacingLatency(_) => "customer_latency_p95"
        case _ => "other_metric"
      }

      metrics.traverse(name => prometheusClient.getMetricValue(name).map(name -> _)).map(_.toMap)
    }

    private def analyzeExperimentImpact(
      experiment: ChaosExperiment,
      startMetrics: Map[String, Double],
      endMetrics: Map[String, Double]
    ): F[ImpactAnalysis] = IO {

      val metricChanges = startMetrics.map { case (name, startValue) =>
        val endValue = endMetrics.getOrElse(name, 0.0)
        val changePercent = if (startValue > 0) ((endValue - startValue) / startValue) * 100 else 0
        name -> changePercent
      }

      val safetyViolations = experiment.safetyLimits.mustNotAffect.collect {
        case BusinessMetric.TransactionSuccessRate(min) if endMetrics.get("transaction_success_rate").exists(_ < min) =>
          SafetyViolation("Transaction success rate below threshold", Map("threshold" -> min.toString))
        case BusinessMetric.CustomerFacingLatency(max) if endMetrics.get("customer_latency_p95").exists(_ > max.toMillis) =>
          SafetyViolation("Customer latency above threshold", Map("threshold" -> max.toString))
      }

      ImpactAnalysis(
        metricChanges = metricChanges,
        safetyViolations = safetyViolations,
        recoveryTime = calculateRecoveryTime(startMetrics, endMetrics),
        blastRadius = assessBlastRadius(experiment, endMetrics)
      )
    }
  }
}
```

## Types de Chaos et Scénarios Bancaires

### Chaos Réseau

```scala
object NetworkChaos {

  // Injection de latence réseau
  case class LatencyInjection(latency: FiniteDuration) extends ChaosMethod

  // Perte de paquets
  case class PacketLoss(lossPercentage: Double) extends ChaosMethod

  // Partition réseau
  case class NetworkPartition(
    sourceSelector: PodSelector,
    targetSelector: PodSelector,
    direction: TrafficDirection = TrafficDirection.Both
  ) extends ChaosMethod

  // Expérience de chaos réseau pour système bancaire
  object BankingNetworkChaos {

    val crossRegionLatency = ChaosExperiment(
      name = "Cross-Region Network Latency",
      scope = ExperimentScope(
        targetServices = List("global-banking-api"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(BusinessHours),
        blastRadius = BlastRadius.Regional
      ),
      hypothesis = "L'API globale maintient < 1s de latence avec 200ms de latence inter-région",
      method = NetworkPartition(
        sourceSelector = PodSelector(region = "us-east-1"),
        targetSelector = PodSelector(region = "eu-west-1"),
        direction = TrafficDirection.Both
      ),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.CustomerFacingLatency(1.second),
          BusinessMetric.TransactionSuccessRate(0.99)
        )
      ),
      duration = 30.minutes,
      rollbackStrategy = RollbackStrategy.Immediate
    )
  }
}
```

### Chaos Infrastructure

```scala
object InfrastructureChaos {

  // Chaos CPU
  case class CPUStress(
    cores: Int,
    utilizationPercent: Int,
    duration: FiniteDuration
  ) extends ChaosMethod

  // Chaos mémoire
  case class MemoryStress(
    size: String,  // e.g., "256MB"
    workers: Int,
    duration: FiniteDuration
  ) extends ChaosMethod

  // Chaos disque
  case class DiskStress(
    path: String,
    method: DiskStressMethod,
    duration: FiniteDuration
  ) extends ChaosMethod

  // Expériences pour moteurs de trading haute fréquence
  object TradingEngineChaos {

    val cpuSpikeUnderLoad = ChaosExperiment(
      name = "CPU Spike Under Load",
      scope = ExperimentScope(
        targetServices = List("order-matching-engine"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(MarketHours),
        blastRadius = BlastRadius.SingleService
      ),
      hypothesis = "Le moteur d'appariement maintient < 10ms latence sous charge CPU 90%",
      method = CPUStress(
        cores = 4,
        utilizationPercent = 90,
        duration = 5.minutes
      ),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.CustomerFacingLatency(10.milliseconds)
        )
      ),
      duration = 5.minutes,
      rollbackStrategy = RollbackStrategy.Graceful
    )

    val memoryPressure = ChaosExperiment(
      name = "Memory Pressure Test",
      scope = ExperimentScope(
        targetServices = List("risk-calculation-engine"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(OffHours),
        blastRadius = BlastRadius.SingleService
      ),
      hypothesis = "Le calculateur de risque déclenche GC sans OOM sous pression mémoire",
      method = MemoryStress(
        size = "1GB",
        workers = 4,
        duration = 10.minutes
      ),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.TransactionLoss(0)
        )
      ),
      duration = 10.minutes,
      rollbackStrategy = RollbackStrategy.Automatic
    )
  }
}
```

### Chaos Application

```scala
object ApplicationChaos {

  // Injection d'exceptions
  case class ExceptionInjection(
    exceptionClass: Class[_ <: Exception],
    probability: Double,
    methods: List[String]
  ) extends ChaosMethod

  // Injection de latence
  case class LatencyInjection(
    baseLatency: FiniteDuration,
    jitter: FiniteDuration,
    methods: List[String]
  ) extends ChaosMethod

  // Corruption de données (contrôlée)
  case class DataCorruption(
    corruptionType: CorruptionType,
    probability: Double,
    fields: List[String]
  ) extends ChaosMethod

  // Expériences pour services de paiement
  object PaymentServiceChaos {

    val paymentFailureInjection = ChaosExperiment(
      name = "Payment Failure Injection",
      scope = ExperimentScope(
        targetServices = List("payment-processor"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(TestHours),
        blastRadius = BlastRadius.Limited
      ),
      hypothesis = "Le système gère 5% d'échecs de paiement sans interruption de service",
      method = ExceptionInjection(
        exceptionClass = classOf[PaymentProcessingException],
        probability = 0.05,
        methods = List("processPayment")
      ),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.TransactionSuccessRate(0.95)  // Tolère 5% d'échec
        )
      ),
      duration = 20.minutes,
      rollbackStrategy = RollbackStrategy.Immediate
    )

    val slowPaymentSimulation = ChaosExperiment(
      name = "Slow Payment Simulation",
      scope = ExperimentScope(
        targetServices = List("payment-gateway-integration"),
        environment = Environment.Staging,
        timeWindow = TimeWindow(TestHours),
        blastRadius = BlastRadius.SingleService
      ),
      hypothesis = "Les timeouts sont respectés et les transactions rollback automatiquement",
      method = LatencyInjection(
        baseLatency = 35.seconds,  // Supérieur au timeout de 30s
        jitter = 5.seconds,
        methods = List("callExternalPaymentGateway")
      ),
      safetyLimits = SafetyLimits(
        mustNotAffect = List(
          BusinessMetric.DataConsistency(true)
        )
      ),
      duration = 15.minutes,
      rollbackStrategy = RollbackStrategy.Graceful
    )
  }
}
```

## Game Days et Expérimentations Collaboratives

### Organisation de Game Days

```scala
object GameDays {

  case class GameDay(
    title: String,
    objective: String,
    participants: List[TeamMember],
    scenarios: List[ChaosScenario],
    schedule: GameDaySchedule,
    successCriteria: List[SuccessCriterion],
    debriefingPlan: DebriefingPlan
  )

  case class ChaosScenario(
    name: String,
    description: String,
    chaosMethods: List[ChaosMethod],
    duration: FiniteDuration,
    monitoring: MonitoringPlan
  )

  // Game Day bancaire typique
  object BankingGameDay {

    val blackFridayGameDay = GameDay(
      title = "Black Friday Chaos Game Day",
      objective = "Tester la résilience sous charge extrême et pannes multiples",
      participants = List(
        TeamMember("SRE Team", 5),
        TeamMember("Dev Team", 8),
        TeamMember("Ops Team", 3),
        TeamMember("Business Team", 2)
      ),
      scenarios = List(
        ChaosScenario(
          name = "Traffic Spike + Pod Failures",
          description = "Simuler un pic de trafic + pannes de pods",
          chaosMethods = List(
            StressChaos.CPUStress(cores = 8, utilizationPercent = 95),
            KubernetesChaos.PodKill(count = 3),
            NetworkChaos.LatencyInjection(200.milliseconds)
          ),
          duration = 30.minutes,
          monitoring = MonitoringPlan.RealTime
        ),
        ChaosScenario(
          name = "Database + Network Partition",
          description = "Panne base de données + partition réseau",
          chaosMethods = List(
            DatabaseChaos.ConnectionDrop(2.minutes),
            NetworkChaos.NetworkPartition(
              sourceSelector = PodSelector(service = "web-api"),
              targetSelector = PodSelector(service = "database")
            )
          ),
          duration = 15.minutes,
          monitoring = MonitoringPlan.RealTime
        )
      ),
      schedule = GameDaySchedule(
        preparationTime = 2.hours,
        executionTime = 4.hours,
        debriefingTime = 1.hour,
        date = LocalDate.of(2024, 11, 15)
      ),
      successCriteria = List(
        SuccessCriterion("System remains operational", "Uptime > 99.5%"),
        SuccessCriterion("No data loss", "Zero transaction loss"),
        SuccessCriterion("Fast recovery", "Recovery < 5 minutes"),
        SuccessCriterion("Team response", "Effective incident response")
      ),
      debriefingPlan = DebriefingPlan(
        format = DebriefingFormat.Retrospective,
        actionItems = true,
        improvementPlan = true,
        followUpMeetings = true
      )
    )
  }

  // Outils de collaboration pendant les Game Days
  class GameDayCollaborationTools {

    def createCommunicationChannels(gameDay: GameDay): F[CommunicationSetup] = {
      for {
        slackChannel <- SlackApi.createChannel(s"chaos-${gameDay.title.toLowerCase.replace(" ", "-")}")
        zoomMeeting <- ZoomApi.scheduleMeeting(gameDay.schedule.date, gameDay.schedule.executionTime)
        dashboard <- GrafanaApi.createTemporaryDashboard(gameDay.title)
      } yield CommunicationSetup(slackChannel, zoomMeeting, dashboard)
    }

    def setupRealTimeMonitoring(gameDay: GameDay): F[MonitoringSetup] = {
      // Configurer les dashboards temps réel
      // Métriques clés, alertes, status des scénarios
      ???
    }

    def recordIncidents(gameDay: GameDay): F[IncidentLog] = {
      // Capturer tous les incidents, réponses, leçons apprises
      ???
    }
  }
}
```

## Mesure de l'Amélioration Continue

### Métriques de Chaos Engineering

```scala
object ChaosMetrics {

  // Métriques de maturité chaos
  case class ChaosMaturityMetrics(
    experimentsPerMonth: Int,
    automatedExperiments: Double,  // Pourcentage
    meanTimeToRecovery: FiniteDuration,
    blastRadiusReduction: Double,  // Pourcentage
    teamConfidenceScore: Double    // 1-10
  )

  // Métriques d'impact business
  case class BusinessImpactMetrics(
    downtimeReduction: Double,     // Pourcentage
    incidentFrequency: Double,     // Incidents par mois
    customerImpactReduction: Double, // Pourcentage
    recoveryAutomation: Double     // Pourcentage
  )

  class ChaosAnalytics[F[_]: Async](
    experimentStore: ExperimentStore[F],
    metricsCollector: MetricsCollector[F]
  ) {

    def calculateMaturityMetrics(): F[ChaosMaturityMetrics] = {
      for {
        experiments <- experimentStore.getExperimentsLastMonth()
        recoveryTimes <- calculateRecoveryTimes(experiments)
        automationLevel <- calculateAutomationLevel(experiments)
        blastRadius <- calculateBlastRadiusTrend(experiments)
        confidence <- surveyTeamConfidence()
      } yield ChaosMaturityMetrics(
        experimentsPerMonth = experiments.size,
        automatedExperiments = automationLevel,
        meanTimeToRecovery = recoveryTimes.sum / recoveryTimes.size,
        blastRadiusReduction = blastRadius,
        teamConfidenceScore = confidence
      )
    }

    def calculateBusinessImpact(): F[BusinessImpactMetrics] = {
      for {
        baselineIncidents <- getBaselineIncidents()
        currentIncidents <- getCurrentIncidents()
        downtimeReduction <- calculateDowntimeReduction()
        customerImpact <- calculateCustomerImpactReduction()
        automation <- calculateRecoveryAutomation()
      } yield BusinessImpactMetrics(
        downtimeReduction = downtimeReduction,
        incidentFrequency = currentIncidents.toDouble / baselineIncidents,
        customerImpactReduction = customerImpact,
        recoveryAutomation = automation
      )
    }

    private def calculateRecoveryTimes(experiments: List[ChaosExperiment]): F[List[FiniteDuration]] = {
      experiments.traverse { experiment =>
        metricsCollector.getRecoveryTime(experiment.name)
      }
    }

    private def calculateAutomationLevel(experiments: List[ChaosExperiment]): F[Double] = {
      val automatedCount = experiments.count(_.method.isInstanceOf[AutomatedChaos])
      (automatedCount.toDouble / experiments.size) * 100
    }
  }

  // Tableaux de bord de maturité
  class ChaosMaturityDashboard[F[_]: Async](
    analytics: ChaosAnalytics[F],
    grafanaClient: GrafanaClient[F]
  ) {

    def updateMaturityDashboard(): F[Unit] = {
      for {
        maturity <- analytics.calculateMaturityMetrics()
        businessImpact <- analytics.calculateBusinessImpact()
        dashboard <- createMaturityDashboard(maturity, businessImpact)
        _ <- grafanaClient.updateDashboard("chaos-maturity", dashboard)
      } yield ()
    }

    private def createMaturityDashboard(
      maturity: ChaosMaturityMetrics,
      impact: BusinessImpactMetrics
    ): F[GrafanaDashboard] = {

      val panels = List(
        Panel(
          title = "Experiments per Month",
          value = maturity.experimentsPerMonth.toString,
          trend = "increasing"
        ),
        Panel(
          title = "Mean Time to Recovery",
          value = maturity.meanTimeToRecovery.toString,
          trend = "decreasing"
        ),
        Panel(
          title = "Downtime Reduction",
          value = s"${impact.downtimeReduction}%",
          trend = "decreasing"
        ),
        Panel(
          title = "Team Confidence",
          value = s"${maturity.teamConfidenceScore}/10",
          trend = "increasing"
        )
      )

      GrafanaDashboard(
        title = "Chaos Engineering Maturity",
        panels = panels,
        timeRange = TimeRange.last30Days
      ).pure[F]
    }
  }
}
```

## Bonnes Pratiques et Culture

### Adoption Progressive du Chaos Engineering

```scala
object ChaosAdoption {

  // Niveaux de maturité
  sealed trait ChaosMaturityLevel
  object ChaosMaturityLevel {
    case object Beginner extends ChaosMaturityLevel      // Tests manuels occasionnels
    case object Intermediate extends ChaosMaturityLevel  // Expérimentations régulières
    case object Advanced extends ChaosMaturityLevel      // Automation complète + Game Days
    case object Expert extends ChaosMaturityLevel        // Chaos en production contrôlé
  }

  // Plan d'adoption progressif
  case class AdoptionRoadmap(
    currentLevel: ChaosMaturityLevel,
    targetLevel: ChaosMaturityLevel,
    milestones: List[AdoptionMilestone],
    timeline: FiniteDuration,
    resources: List[ResourceRequirement]
  )

  object BankingAdoptionRoadmap {

    val standardRoadmap = AdoptionRoadmap(
      currentLevel = ChaosMaturityLevel.Beginner,
      targetLevel = ChaosMaturityLevel.Advanced,
      milestones = List(
        AdoptionMilestone(
          name = "Chaos Basics",
          duration = 3.months,
          activities = List(
            "Formation équipe Chaos Engineering",
            "Setup Chaos Mesh en staging",
            "Premiers experiments simples (pod kill)"
          ),
          successCriteria = List("5 experiments réussis", "Équipe formée")
        ),
        AdoptionMilestone(
          name = "Regular Experiments",
          duration = 6.months,
          activities = List(
            "Planification mensuelle d'experiments",
            "Création de scénarios métier",
            "Intégration métriques monitoring"
          ),
          successCriteria = List("15 experiments/mois", "Feedback loop établi")
        ),
        AdoptionMilestone(
          name = "Automation & Game Days",
          duration = 9.months,
          activities = List(
            "Automation des experiments",
            "Organisation Game Days trimestriels",
            "Intégration CI/CD"
          ),
          successCriteria = List("80% automation", "Game Days réussis")
        )
      ),
      timeline = 18.months,
      resources = List(
        ResourceRequirement("Chaos Engineer", 1),
        ResourceRequirement("Formation", 160.hours),
        ResourceRequirement("Outils", 50000.euros)
      )
    )
  }

  // Culture de résilience
  object ResilienceCulture {

    val principles = List(
      "Failure is expected and embraced",
      "Learn from incidents, not from success",
      "Share knowledge across teams",
      "Automate everything possible",
      "Chaos in production is the goal",
      "Recovery is a feature, not a bug"
    )

    class ResilienceTraining[F[_]: Async] {

      def conductResilienceWorkshop(team: Team): F[WorkshopResult] = {
        // Atelier de formation à la résilience
        // Exercices pratiques, études de cas
        ???
      }

      def organizeFailureFriday(): F[EventResult] = {
        // Session hebdomadaire de revue d'incidents
        // Discussion ouverte, blameless culture
        ???
      }

      def createResiliencePlaybook(): F[Playbook] = {
        // Document des procédures de réponse aux incidents
        // Runbooks, contacts d'urgence, escalation paths
        ???
      }
    }
  }
}
```

Chaos Mesh transforme vos systèmes bancaires en forteresses inexpugnables. En injectant intentionnellement le chaos, vous découvrez les faiblesses avant qu'elles ne causent des dommages réels. Le Chaos Engineering n'est pas de la destruction gratuite — c'est l'assurance que votre système bancaire tiendra bon quand la tempête arrivera vraiment.

