# 12.2. Profiling JVM

## Les rayons X du système : quand la performance devient visible

Imaginez un instant un médecin radiologue examinant les os et organes d'un patient avec des rayons X, révélant des fractures invisibles à l'œil nu et des anomalies cachées. Dans les systèmes financiers modernes, le profiling JVM joue ce rôle de radiologue numérique : il révèle les goulots d'étranglement invisibles, les fuites mémoire insidieuses et les optimisations de performance cachées.

Le profiling transforme les conjectures sur les performances en mesures objectives, permettant d'optimiser précisément les systèmes où chaque milliseconde compte et où les pannes peuvent coûter des millions.

### Outils de profiling JVM

#### Async-profiler : le chirurgien de précision

```scala
// Intégration d'async-profiler dans les applications Scala
object AsyncProfilerIntegration {

  // Configuration du profiler
  case class ProfilerConfig(
    outputFormat: OutputFormat = OutputFormat.HTML,
    samplingInterval: Duration = Duration.ofMillis(10),
    samplingMode: SamplingMode = SamplingMode.CPU,
    frameBufferSize: Int = 1000000,
    includeSystemThreads: Boolean = false,
    collapsedStackTraces: Boolean = true
  )

  enum OutputFormat {
    case HTML, JFR, COLLAPSED, TREE, TRACES
  }

  enum SamplingMode {
    case CPU, ALLOC, LOCK, WALL, ITIMER
  }

  // Agent de profiling automatique
  class AutoProfilerAgent(config: ProfilerConfig) extends Runnable {

    private val profiler = new AsyncProfiler()
    private val executor = Executors.newSingleThreadScheduledExecutor(
      ThreadFactoryBuilder()
        .setNameFormat("async-profiler-agent-%d")
        .setDaemon(true)
        .build()
    )

    def startAutomaticProfiling(): Unit = {
      // Profiling continu avec rotation des fichiers
      executor.scheduleAtFixedRate(
        () => performProfiling(),
        Duration.ofMinutes(5), // Délai initial
        Duration.ofMinutes(15), // Intervalle
        TimeUnit.MINUTES
      )

      // Profiling déclenché par la charge système
      startLoadBasedProfiling()
    }

    private def performProfiling(): Unit = {
      try {
        val timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss"))
        val outputFile = s"profiling_$timestamp.${config.outputFormat.toString.toLowerCase}"

        // Démarrage du profiling
        profiler.start(config.samplingMode.toString.toLowerCase, config.samplingInterval.toMillis)

        // Attente de la période d'échantillonnage
        Thread.sleep(Duration.ofMinutes(2).toMillis)

        // Arrêt et génération du rapport
        profiler.stop()
        generateReport(outputFile)

        // Nettoyage des anciens rapports
        cleanupOldReports()

      } catch {
        case ex: Exception =>
          logger.error("Error during automatic profiling", ex)
      }
    }

    private def generateReport(outputFile: String): Unit = {
      config.outputFormat match {
        case OutputFormat.HTML =>
          profiler.dumpCollapsed(FileOutputStream(outputFile))
          convertToHtml(outputFile)

        case OutputFormat.JFR =>
          profiler.dumpJfr(FileOutputStream(outputFile))

        case OutputFormat.COLLAPSED =>
          profiler.dumpCollapsed(FileOutputStream(outputFile))

        case OutputFormat.TREE =>
          profiler.dumpTraces(FileOutputStream(outputFile))

        case OutputFormat.TRACES =>
          profiler.dumpTraces(FileOutputStream(outputFile))
      }
    }

    private def startLoadBasedProfiling(): Unit = {
      // Monitoring de la charge système
      val loadMonitor = new SystemLoadMonitor()

      loadMonitor.addLoadThresholdListener { load =>
        if (load > 0.8) { // 80% de charge CPU
          logger.info(s"High system load detected: $load, starting emergency profiling")
          performEmergencyProfiling()
        }
      }
    }

    private def performEmergencyProfiling(): Unit = {
      val emergencyConfig = config.copy(
        samplingInterval = Duration.ofMillis(1), // Échantillonnage plus fréquent
        samplingMode = SamplingMode.CPU
      )

      // Profiling d'urgence avec configuration optimisée
      val timestamp = System.currentTimeMillis()
      val outputFile = s"emergency_profiling_$timestamp.html"

      profiler.start(emergencyConfig.samplingMode.toString.toLowerCase, emergencyConfig.samplingInterval.toMillis)
      Thread.sleep(Duration.ofSeconds(30).toMillis) // Profiling plus court mais plus intensif
      profiler.stop()

      generateReport(outputFile)

      // Alerte les équipes
      alertTeam("Emergency profiling completed", Map("file" -> outputFile))
    }

    private def cleanupOldReports(): Unit = {
      val profilingDir = new File("profiling-reports")
      if (profilingDir.exists()) {
        val files = profilingDir.listFiles()
          .filter(_.getName.startsWith("profiling_"))
          .sortBy(_.lastModified())
          .dropRight(50) // Garde les 50 rapports les plus récents

        files.foreach(_.delete())
      }
    }

    private def convertToHtml(collapsedFile: String): Unit = {
      // Conversion des traces collapsed vers HTML interactif
      val flameGraphGenerator = new FlameGraphGenerator()
      flameGraphGenerator.generate(
        inputFile = collapsedFile,
        outputFile = collapsedFile.replace(".collapsed", ".html"),
        title = "Async Profiler Flame Graph"
      )
    }

    def stop(): Unit = {
      executor.shutdown()
      try {
        if (!executor.awaitTermination(5, TimeUnit.SECONDS)) {
          executor.shutdownNow()
        }
      } catch {
        case _: InterruptedException =>
          executor.shutdownNow()
      }
    }
  }

  // Générateur de flame graphs
  class FlameGraphGenerator {

    def generate(inputFile: String, outputFile: String, title: String): Unit = {
      // Utilisation de l'outil flamegraph.pl pour générer des visualisations interactives
      import sys.process._

      val command = Seq(
        "perl", "flamegraph.pl",
        "--title", title,
        "--width", "1200",
        "--height", "16",
        "--minwidth", "0.1",
        inputFile
      )

      val output = command.!!

      Files.write(Paths.get(outputFile), output.getBytes(StandardCharsets.UTF_8))
    }
  }

  // Monitoring de charge système
  class SystemLoadMonitor {

    private val listeners = mutable.ListBuffer[Double => Unit]()

    def addLoadThresholdListener(listener: Double => Unit): Unit = {
      listeners += listener
    }

    def startMonitoring(): Unit = {
      val executor = Executors.newSingleThreadScheduledExecutor(
        ThreadFactoryBuilder()
          .setNameFormat("load-monitor-%d")
          .setDaemon(true)
          .build()
      )

      executor.scheduleAtFixedRate(
        () => checkSystemLoad(),
        0,
        30, // Vérification toutes les 30 secondes
        TimeUnit.SECONDS
      )
    }

    private def checkSystemLoad(): Unit = {
      try {
        val osBean = ManagementFactory.getOperatingSystemMXBean
        val load = osBean.getSystemCpuLoad

        if (load >= 0) { // -1 si indisponible
          listeners.foreach(_(load))
        }
      } catch {
        case ex: Exception =>
          logger.warn("Failed to monitor system load", ex)
      }
    }
  }
}
```

#### Java Flight Recorder : l'enregistreur de vol

```scala
// Intégration de Java Flight Recorder pour le monitoring continu
object FlightRecorderIntegration {

  // Configuration JFR
  case class JFRConfig(
    recordingName: String,
    duration: Duration = Duration.ofMinutes(5),
    maxAge: Duration = Duration.ofHours(1),
    maxSize: Long = 100 * 1024 * 1024, // 100MB
    dumpOnExit: Boolean = true,
    destination: Option[Path] = None,
    settings: Map[String, String] = defaultSettings
  )

  val defaultSettings = Map(
    "jdk.ExecutionSample#period" -> "10ms",
    "jdk.ThreadAllocationStatistics#enabled" -> "true",
    "jdk.ThreadSleep#enabled" -> "true",
    "jdk.JavaMonitorWait#enabled" -> "true",
    "jdk.JavaMonitorEnter#enabled" -> "true",
    "jdk.SocketRead#enabled" -> "true",
    "jdk.SocketWrite#enabled" -> "true",
    "jdk.FileRead#enabled" -> "true",
    "jdk.FileWrite#enabled" -> "true",
    "jdk.GarbageCollection#enabled" -> "true",
    "jdk.GCConfiguration#enabled" -> "true",
    "jdk.GCHeapConfiguration#enabled" -> "true",
    "jdk.AllocationRequiringGC#enabled" -> "true"
  )

  // Gestionnaire d'enregistrements JFR
  class JFRRecordingManager {

    private val flightRecorder = FlightRecorder.getFlightRecorder()
    private val activeRecordings = mutable.Map[String, Recording]()

    def startRecording(config: JFRConfig): String = {
      val recording = new Recording(config.recordingName)

      // Configuration de l'enregistrement
      recording.setDuration(config.duration)
      recording.setMaxAge(config.maxAge)
      recording.setMaxSize(config.maxSize)
      recording.setDumpOnExit(config.dumpOnExit)
      config.destination.foreach(dest => recording.setDestination(Paths.get(dest.toString)))

      // Application des paramètres
      val configuration = createConfiguration(config.settings)
      recording.setSettings(configuration)

      // Démarrage
      recording.start()
      activeRecordings.put(config.recordingName, recording)

      logger.info(s"JFR recording started: ${config.recordingName}")
      config.recordingName
    }

    def stopRecording(recordingName: String): Option[Path] = {
      activeRecordings.get(recordingName).map { recording =>
        recording.stop()
        val dumpPath = dumpRecording(recording)
        activeRecordings.remove(recordingName)
        logger.info(s"JFR recording stopped: $recordingName")
        dumpPath
      }
    }

    def getActiveRecordings: List[String] = {
      activeRecordings.keys.toList
    }

    def dumpRecording(recording: Recording): Path = {
      val timestamp = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss"))
      val dumpFile = Paths.get(s"jfr_recording_${recording.getName}_$timestamp.jfr")

      recording.dump(dumpFile)
      dumpFile
    }

    private def createConfiguration(settings: Map[String, String]): Configuration = {
      val configMap = new java.util.HashMap[String, String]()
      settings.foreach { case (k, v) => configMap.put(k, v) }
      Configuration.create(configMap)
    }

    // Enregistrement automatique basé sur les métriques
    def startAutomaticRecording(metricsRegistry: MeterRegistry): Unit = {
      val errorRate = metricsRegistry.counter("http_requests_errors")
      val latency95 = metricsRegistry.summary("http_request_duration", "quantile", "0.95")

      // Enregistrement déclenché par les erreurs
      errorRate.addListener(new CounterListener {
        override def increment(amount: Double): Unit = {
          if (amount > 10) { // Plus de 10 erreurs
            val config = JFRConfig(
              recordingName = s"error_spike_${System.currentTimeMillis()}",
              duration = Duration.ofMinutes(2),
              settings = defaultSettings ++ Map(
                "jdk.ExceptionStatistics#enabled" -> "true",
                "jdk.Errors#enabled" -> "true"
              )
            )
            startRecording(config)
          }
        }
      })

      // Enregistrement déclenché par la latence
      // Note: Dans un vrai système, on utiliserait un gauge ou histogram
      startLatencyBasedRecording()
    }

    private def startLatencyBasedRecording(): Unit = {
      // Simulation d'un monitoring de latence
      val executor = Executors.newSingleThreadScheduledExecutor(
        ThreadFactoryBuilder()
          .setNameFormat("jfr-latency-monitor-%d")
          .setDaemon(true)
          .build()
      )

      executor.scheduleAtFixedRate(() => {
        // Vérification de la latence moyenne (simulation)
        val currentLatency = measureCurrentLatency()

        if (currentLatency > 500) { // Latence > 500ms
          val config = JFRConfig(
            recordingName = s"high_latency_${System.currentTimeMillis()}",
            duration = Duration.ofMinutes(3),
            settings = defaultSettings ++ Map(
              "jdk.ExecutionSample#period" -> "1ms", // Échantillonnage plus fin
              "jdk.ThreadSleep#threshold" -> "10ms",
              "jdk.JavaMonitorWait#threshold" -> "10ms"
            )
          )
          startRecording(config)
        }
      }, 1, 1, TimeUnit.MINUTES)
    }

    private def measureCurrentLatency(): Long = {
      // Mesure de latence actuelle (implémentation spécifique)
      100 // Simulation
    }
  }

  // Analyseur d'enregistrements JFR
  class JFRAnalyzer {

    def analyzeRecording(jfrFile: Path): JFRReport = {
      val recording = RecordingFile.readAllEvents(jfrFile)

      val events = recording.asScala.toList

      // Analyse des événements par type
      val eventCounts = events.groupBy(_.getEventType.getName).mapValues(_.size)

      // Analyse des échantillons CPU
      val cpuSamples = events.filter(_.getEventType.getName == "jdk.ExecutionSample")
      val stackTraces = cpuSamples.map { event =>
        val stackTrace = event.getStackTrace
        if (stackTrace != null) {
          stackTrace.getFrames.asScala.map(_.getMethod).mkString(";")
        } else {
          "unknown"
        }
      }

      // Analyse des garbage collections
      val gcEvents = events.filter(_.getEventType.getName.startsWith("jdk.GarbageCollection"))
      val gcStats = analyzeGCEvents(gcEvents)

      // Analyse des exceptions
      val exceptionEvents = events.filter(_.getEventType.getName == "jdk.ExceptionStatistics")
      val exceptionStats = analyzeExceptionEvents(exceptionEvents)

      JFRReport(
        recordingFile = jfrFile,
        duration = calculateDuration(events),
        totalEvents = events.size,
        eventCounts = eventCounts,
        topStackTraces = stackTraces.groupBy(identity).mapValues(_.size).toSeq.sortBy(-_._2).take(20),
        gcStats = gcStats,
        exceptionStats = exceptionStats,
        recommendations = generateRecommendations(eventCounts, gcStats, exceptionStats)
      )
    }

    private def calculateDuration(events: List[RecordedEvent]): Duration = {
      if (events.isEmpty) return Duration.ZERO

      val startTime = events.map(_.getStartTime).min
      val endTime = events.map(_.getEndTime).max

      Duration.between(startTime, endTime)
    }

    private def analyzeGCEvents(gcEvents: List[RecordedEvent]): GCStats = {
      val pauses = gcEvents.flatMap { event =>
        Option(event.getValue("gcPause")).map(_.asInstanceOf[Duration])
      }

      val heapBefore = gcEvents.flatMap { event =>
        Option(event.getValue("heapUsed")).map(_.asInstanceOf[Long])
      }

      val heapAfter = gcEvents.flatMap { event =>
        Option(event.getValue("heapUsedAfterGc")).map(_.asInstanceOf[Long])
      }

      GCStats(
        totalCollections = gcEvents.size,
        totalPauseTime = pauses.foldLeft(Duration.ZERO)(_ plus _),
        averagePauseTime = if (pauses.nonEmpty) pauses.reduce(_ plus _) dividedBy pauses.size else Duration.ZERO,
        maxPauseTime = pauses.maxOption.getOrElse(Duration.ZERO),
        averageHeapReclaimed = calculateAverage(heapBefore.zip(heapAfter).map { case (before, after) =>
          before - after
        })
      )
    }

    private def analyzeExceptionEvents(exceptionEvents: List[RecordedEvent]): ExceptionStats = {
      val exceptions = exceptionEvents.flatMap { event =>
        Option(event.getValue("exceptionClass")).map(_.toString)
      }

      ExceptionStats(
        totalExceptions = exceptionEvents.size,
        exceptionTypes = exceptions.groupBy(identity).mapValues(_.size),
        topExceptions = exceptions.groupBy(identity).mapValues(_.size).toSeq.sortBy(-_._2).take(10)
      )
    }

    private def generateRecommendations(
      eventCounts: Map[String, Int],
      gcStats: GCStats,
      exceptionStats: ExceptionStats
    ): List[String] = {

      val recommendations = mutable.ListBuffer[String]()

      // Recommandations basées sur GC
      if (gcStats.averagePauseTime.toMillis > 100) {
        recommendations += "Consider tuning GC parameters to reduce pause times"
      }

      if (gcStats.maxPauseTime.toMillis > 1000) {
        recommendations += "Long GC pauses detected, consider switching to a low-latency GC like ZGC"
      }

      // Recommandations basées sur les exceptions
      if (exceptionStats.totalExceptions > 100) {
        recommendations += "High exception rate detected, review error handling"
      }

      // Recommandations basées sur les événements
      val cpuSamples = eventCounts.getOrElse("jdk.ExecutionSample", 0)
      if (cpuSamples > 100000) {
        recommendations += "High CPU sampling rate, consider profiling for performance bottlenecks"
      }

      recommendations.toList
    }

    private def calculateAverage(values: Seq[Long]): Double = {
      if (values.isEmpty) 0.0 else values.sum.toDouble / values.size
    }
  }

  // Classes de données pour les rapports
  case class JFRReport(
    recordingFile: Path,
    duration: Duration,
    totalEvents: Int,
    eventCounts: Map[String, Int],
    topStackTraces: Seq[(String, Int)],
    gcStats: GCStats,
    exceptionStats: ExceptionStats,
    recommendations: List[String]
  )

  case class GCStats(
    totalCollections: Int,
    totalPauseTime: Duration,
    averagePauseTime: Duration,
    maxPauseTime: Duration,
    averageHeapReclaimed: Double
  )

  case class ExceptionStats(
    totalExceptions: Int,
    exceptionTypes: Map[String, Int],
    topExceptions: Seq[(String, Int)]
  )
}
```

### VisualVM et outils graphiques

```scala
// Intégration de VisualVM pour le monitoring graphique
object VisualVMIntegration {

  // Configuration VisualVM
  case class VisualVMConfig(
    jmxPort: Int = 1099,
    jmxHost: String = "localhost",
    enableJmxAuth: Boolean = true,
    username: String = "monitor",
    password: String = "monitor123",
    sslEnabled: Boolean = false,
    samplingInterval: Duration = Duration.ofSeconds(5)
  )

  // Serveur JMX pour VisualVM
  class JMXServer(config: VisualVMConfig) {

    private var mbeanServer: MBeanServer = _
    private var jmxConnectorServer: JMXConnectorServer = _

    def start(): Unit = {
      // Création du MBean server
      mbeanServer = ManagementFactory.getPlatformMBeanServer()

      // Configuration JMX
      val environment = new java.util.HashMap[String, AnyRef]()

      if (config.enableJmxAuth) {
        environment.put(JMXConnectorServer.AUTHENTICATOR, createAuthenticator())
      }

      if (config.sslEnabled) {
        environment.put("jmx.remote.tls.enabled", "true")
        // Configuration SSL additionnelle...
      }

      // URL de service JMX
      val serviceUrl = new JMXServiceURL(
        s"service:jmx:rmi:///jndi/rmi://${config.jmxHost}:${config.jmxPort}/jmxrmi"
      )

      // Création et démarrage du connecteur
      jmxConnectorServer = JMXConnectorServerFactory.newJMXConnectorServer(serviceUrl, environment, mbeanServer)
      jmxConnectorServer.start()

      logger.info(s"JMX server started on ${config.jmxHost}:${config.jmxPort}")
    }

    def stop(): Unit = {
      if (jmxConnectorServer != null) {
        jmxConnectorServer.stop()
        logger.info("JMX server stopped")
      }
    }

    private def createAuthenticator(): JMXAuthenticator = {
      new JMXAuthenticator {
        override def authenticate(credentials: Any): Any = {
          credentials match {
            case Array(username: String, password: String) =>
              if (username == config.username && password == config.password) {
                // Authentification réussie, retourner le sujet
                new Subject()
              } else {
                throw new SecurityException("Invalid credentials")
              }
            case _ =>
              throw new SecurityException("Invalid credentials format")
          }
        }
      }
    }

    // Enregistrement de MBeans personnalisés
    def registerCustomMBeans(): Unit = {
      // MBean pour les métriques d'application
      val applicationMBean = new ApplicationMetrics()
      val applicationObjectName = new ObjectName("com.bank:type=ApplicationMetrics")
      mbeanServer.registerMBean(applicationMBean, applicationObjectName)

      // MBean pour les métriques de performance
      val performanceMBean = new PerformanceMetrics()
      val performanceObjectName = new ObjectName("com.bank:type=PerformanceMetrics")
      mbeanServer.registerMBean(performanceMBean, performanceObjectName)

      // MBean pour les métriques de base de données
      val databaseMBean = new DatabaseMetrics()
      val databaseObjectName = new ObjectName("com.bank:type=DatabaseMetrics")
      mbeanServer.registerMBean(databaseMBean, databaseObjectName)
    }
  }

  // MBeans personnalisés pour VisualVM
  class ApplicationMetrics extends StandardMBean(classOf[ApplicationMetricsMBean]) {

    def getActiveUsers: Int = {
      // Nombre d'utilisateurs actifs
      UserSessionManager.getActiveUserCount()
    }

    def getPendingTrades: Int = {
      // Nombre d'ordres en attente
      TradeEngine.getPendingTradeCount()
    }

    def getSystemHealthScore: Double = {
      // Score de santé du système (0.0 à 1.0)
      HealthChecker.calculateSystemHealthScore()
    }

    def getAverageResponseTime: Long = {
      // Temps de réponse moyen en millisecondes
      ResponseTimeMonitor.getAverageResponseTime()
    }

    def performHealthCheck(): String = {
      // Exécution d'un health check complet
      HealthChecker.performFullHealthCheck().toString
    }
  }

  trait ApplicationMetricsMBean {
    def getActiveUsers: Int
    def getPendingTrades: Int
    def getSystemHealthScore: Double
    def getAverageResponseTime: Long
    def performHealthCheck(): String
  }

  class PerformanceMetrics extends StandardMBean(classOf[PerformanceMetricsMBean]) {

    def getCpuUsage: Double = {
      // Utilisation CPU en pourcentage
      val osBean = ManagementFactory.getOperatingSystemMXBean
      osBean.getSystemCpuLoad * 100
    }

    def getMemoryUsage: Double = {
      // Utilisation mémoire en pourcentage
      val memoryBean = ManagementFactory.getMemoryMXBean
      val heapUsage = memoryBean.getHeapMemoryUsage
      heapUsage.getUsed.toDouble / heapUsage.getMax.toDouble * 100
    }

    def getGcCount: Long = {
      // Nombre total de GC
      val gcBeans = ManagementFactory.getGarbageCollectorMXBeans.asScala
      gcBeans.map(_.getCollectionCount).sum
    }

    def getGcTime: Long = {
      // Temps total passé en GC
      val gcBeans = ManagementFactory.getGarbageCollectorMXBeans.asScala
      gcBeans.map(_.getCollectionTime).sum
    }

    def getActiveThreads: Int = {
      // Nombre de threads actifs
      Thread.activeCount()
    }

    def getThreadPoolStats: String = {
      // Statistiques des pools de threads
      ThreadPoolMonitor.getAllPoolStats().mkString("\n")
    }

    def triggerGc(): Unit = {
      // Déclenchement manuel du GC (pour tests uniquement)
      System.gc()
    }
  }

  trait PerformanceMetricsMBean {
    def getCpuUsage: Double
    def getMemoryUsage: Double
    def getGcCount: Long
    def getGcTime: Long
    def getActiveThreads: Int
    def getThreadPoolStats: String
    def triggerGc(): Unit
  }

  class DatabaseMetrics extends StandardMBean(classOf[DatabaseMetricsMBean]) {

    def getActiveConnections: Int = {
      // Nombre de connexions actives
      DatabaseConnectionPool.getActiveConnectionCount()
    }

    def getIdleConnections: Int = {
      // Nombre de connexions inactives
      DatabaseConnectionPool.getIdleConnectionCount()
    }

    def getQueryCount: Long = {
      // Nombre total de requêtes exécutées
      DatabaseQueryMonitor.getTotalQueryCount()
    }

    def getSlowQueryCount: Long = {
      // Nombre de requêtes lentes (>1s)
      DatabaseQueryMonitor.getSlowQueryCount()
    }

    def getAverageQueryTime: Long = {
      // Temps moyen d'exécution des requêtes
      DatabaseQueryMonitor.getAverageQueryTime()
    }

    def getConnectionPoolStats: String = {
      // Statistiques du pool de connexions
      DatabaseConnectionPool.getPoolStats().toString
    }

    def executeHealthCheckQuery(): Boolean = {
      // Test de santé de la base de données
      DatabaseHealthChecker.performHealthCheckQuery()
    }
  }

  trait DatabaseMetricsMBean {
    def getActiveConnections: Int
    def getIdleConnections: Int
    def getQueryCount: Long
    def getSlowQueryCount: Long
    def getAverageQueryTime: Long
    def getConnectionPoolStats: String
    def executeHealthCheckQuery(): Boolean
  }

  // Outils de monitoring simulés (à remplacer par les vraies implémentations)
  object UserSessionManager { def getActiveUserCount(): Int = 42 }
  object TradeEngine { def getPendingTradeCount(): Int = 15 }
  object HealthChecker {
    def calculateSystemHealthScore(): Double = 0.95
    def performFullHealthCheck(): HealthCheckResult = HealthCheckResult.Passed
  }
  object ResponseTimeMonitor { def getAverageResponseTime(): Long = 150 }
  object ThreadPoolMonitor { def getAllPoolStats(): List[String] = List("pool-1: active=5, total=10") }
  object DatabaseConnectionPool {
    def getActiveConnectionCount(): Int = 8
    def getIdleConnectionCount(): Int = 12
    def getPoolStats(): PoolStats = PoolStats(active = 8, idle = 12, total = 20)
  }
  object DatabaseQueryMonitor {
    def getTotalQueryCount(): Long = 15432
    def getSlowQueryCount(): Long = 23
    def getAverageQueryTime(): Long = 45
  }
  object DatabaseHealthChecker { def performHealthCheckQuery(): Boolean = true }

  case class HealthCheckResult(status: String)
  object HealthCheckResult {
    val Passed = HealthCheckResult("PASSED")
    val Failed = HealthCheckResult("FAILED")
  }

  case class PoolStats(active: Int, idle: Int, total: Int)
}
```

### Analyse comparative des outils

```scala
// Comparaison et sélection d'outils de profiling
object ProfilingToolsComparison {

  // Caractéristiques des outils de profiling
  case class ProfilingTool(
    name: String,
    category: ToolCategory,
    overhead: OverheadLevel,
    granularity: GranularityLevel,
    integration: IntegrationLevel,
    supportedPlatforms: Set[Platform],
    license: License,
    keyFeatures: Set[String]
  )

  enum ToolCategory {
    case CPU_PROFILER, MEMORY_PROFILER, LATENCY_PROFILER, FULL_SYSTEM
  }

  enum OverheadLevel {
    case VERY_LOW, LOW, MEDIUM, HIGH, VERY_HIGH
  }

  enum GranularityLevel {
    case METHOD, LINE, INSTRUCTION
  }

  enum IntegrationLevel {
    case MANUAL, API, AGENT, BUILT_IN
  }

  enum Platform {
    case LINUX, WINDOWS, MACOS, JVM_ALL
  }

  enum License {
    case OPEN_SOURCE, COMMERCIAL, FREE
  }

  // Catalogue des outils de profiling
  val profilingTools = Map(
    "async-profiler" -> ProfilingTool(
      name = "async-profiler",
      category = ToolCategory.CPU_PROFILER,
      overhead = OverheadLevel.VERY_LOW,
      granularity = GranularityLevel.METHOD,
      integration = IntegrationLevel.AGENT,
      supportedPlatforms = Set(Platform.LINUX, Platform.MACOS),
      license = License.OPEN_SOURCE,
      keyFeatures = Set("wall-clock profiling", "hardware counters", "flame graphs", "no safepoints")
    ),

    "jfr" -> ProfilingTool(
      name = "Java Flight Recorder",
      category = ToolCategory.FULL_SYSTEM,
      overhead = OverheadLevel.LOW,
      granularity = GranularityLevel.METHOD,
      integration = IntegrationLevel.BUILT_IN,
      supportedPlatforms = Set(Platform.JVM_ALL),
      license = License.COMMERCIAL,
      keyFeatures = Set("built-in", "low overhead", "rich event data", "commercial support")
    ),

    "visualvm" -> ProfilingTool(
      name = "VisualVM",
      category = ToolCategory.FULL_SYSTEM,
      overhead = OverheadLevel.MEDIUM,
      granularity = GranularityLevel.METHOD,
      integration = IntegrationLevel.MANUAL,
      supportedPlatforms = Set(Platform.JVM_ALL),
      license = License.OPEN_SOURCE,
      keyFeatures = Set("gui interface", "heap dump analysis", "thread analysis", "mbean monitoring")
    ),

    "yourkit" -> ProfilingTool(
      name = "YourKit Java Profiler",
      category = ToolCategory.FULL_SYSTEM,
      overhead = OverheadLevel.MEDIUM,
      granularity = GranularityLevel.LINE,
      integration = IntegrationLevel.AGENT,
      supportedPlatforms = Set(Platform.JVM_ALL),
      license = License.COMMERCIAL,
      keyFeatures = Set("line-level profiling", "memory telemetry", "database profiling", "cloud support")
    ),

    "jprofiler" -> ProfilingTool(
      name = "JProfiler",
      category = ToolCategory.FULL_SYSTEM,
      overhead = OverheadLevel.MEDIUM,
      granularity = GranularityLevel.METHOD,
      integration = IntegrationLevel.AGENT,
      supportedPlatforms = Set(Platform.JVM_ALL),
      license = License.COMMERCIAL,
      keyFeatures = Set("memory analysis", "cpu profiling", "thread profiling", "database monitoring")
    ),

    "honest-profiler" -> ProfilingTool(
      name = "Honest Profiler",
      category = ToolCategory.CPU_PROFILER,
      overhead = OverheadLevel.VERY_LOW,
      granularity = GranularityLevel.METHOD,
      integration = IntegrationLevel.AGENT,
      supportedPlatforms = Set(Platform.LINUX),
      license = License.OPEN_SOURCE,
      keyFeatures = Set("async-safe", "low overhead", "flame graphs", "no jvmti")
    ),

    "perf" -> ProfilingTool(
      name = "Linux perf",
      category = ToolCategory.CPU_PROFILER,
      overhead = OverheadLevel.LOW,
      granularity = GranularityLevel.INSTRUCTION,
      integration = IntegrationLevel.MANUAL,
      supportedPlatforms = Set(Platform.LINUX),
      license = License.OPEN_SOURCE,
      keyFeatures = Set("hardware counters", "kernel profiling", "system-wide", "detailed analysis")
    )
  )

  // Sélecteur d'outils basé sur les besoins
  class ToolSelector {

    def selectBestTools(requirements: ProfilingRequirements): List[ProfilingTool] = {
      profilingTools.values
        .filter(tool => matchesRequirements(tool, requirements))
        .toList
        .sortBy(tool => scoreTool(tool, requirements))
        .reverse
        .take(requirements.maxResults)
    }

    private def matchesRequirements(tool: ProfilingTool, req: ProfilingRequirements): Boolean = {
      // Vérification des contraintes de base
      req.allowedCategories.contains(tool.category) &&
      req.maxOverhead.compareTo(tool.overhead) >= 0 &&
      req.minGranularity.compareTo(tool.granularity) >= 0 &&
      req.allowedLicenses.contains(tool.license) &&
      req.requiredPlatforms.exists(tool.supportedPlatforms.contains)
    }

    private def scoreTool(tool: ProfilingTool, req: ProfilingRequirements): Double = {
      var score = 0.0

      // Score basé sur la catégorie préférée
      if (tool.category == req.preferredCategory) score += 10

      // Score basé sur l'overhead
      score += (OverheadLevel.VERY_HIGH.ordinal - tool.overhead.ordinal) * 2

      // Score basé sur la granularité
      score += tool.granularity.ordinal * 3

      // Score basé sur l'intégration
      score += tool.integration.ordinal * 2

      // Score basé sur les features demandées
      val matchingFeatures = tool.keyFeatures.intersect(req.desiredFeatures)
      score += matchingFeatures.size * 5

      // Score basé sur la plateforme
      if (tool.supportedPlatforms.contains(Platform.JVM_ALL)) score += 3
      else if (req.requiredPlatforms.exists(tool.supportedPlatforms.contains)) score += 2

      score
    }

    def getToolComparison(requirements: ProfilingRequirements): ToolComparison = {
      val recommended = selectBestTools(requirements)

      ToolComparison(
        requirements = requirements,
        recommendedTools = recommended,
        comparisonMatrix = createComparisonMatrix(recommended),
        selectionRationale = generateRationale(recommended, requirements)
      )
    }

    private def createComparisonMatrix(tools: List[ProfilingTool]): Map[String, Map[String, Any]] = {
      tools.map { tool =>
        tool.name -> Map(
          "category" -> tool.category.toString,
          "overhead" -> tool.overhead.toString,
          "granularity" -> tool.granularity.toString,
          "integration" -> tool.integration.toString,
          "platforms" -> tool.supportedPlatforms.mkString(", "),
          "license" -> tool.license.toString,
          "key_features" -> tool.keyFeatures.mkString(", ")
        )
      }.toMap
    }

    private def generateRationale(tools: List[ProfilingTool], req: ProfilingRequirements): String = {
      val bestTool = tools.headOption

      bestTool.map { tool =>
        s"""Recommended tool: ${tool.name}
           |Rationale: ${tool.name} offers the best balance for your requirements with
           |${tool.overhead} overhead and ${tool.granularity} granularity.
           |Key features include: ${tool.keyFeatures.take(3).mkString(", ")}"""
          .stripMargin
      }.getOrElse("No suitable tools found matching your requirements")
    }
  }

  // Classes de données
  case class ProfilingRequirements(
    allowedCategories: Set[ToolCategory],
    preferredCategory: ToolCategory,
    maxOverhead: OverheadLevel,
    minGranularity: GranularityLevel,
    allowedLicenses: Set[License],
    requiredPlatforms: Set[Platform],
    desiredFeatures: Set[String],
    maxResults: Int = 3
  )

  case class ToolComparison(
    requirements: ProfilingRequirements,
    recommendedTools: List[ProfilingTool],
    comparisonMatrix: Map[String, Map[String, Any]],
    selectionRationale: String
  )

  // Exemples d'utilisation
  object Examples {

    // Pour un environnement de production haute performance
    val productionRequirements = ProfilingRequirements(
      allowedCategories = Set(ToolCategory.CPU_PROFILER, ToolCategory.FULL_SYSTEM),
      preferredCategory = ToolCategory.CPU_PROFILER,
      maxOverhead = OverheadLevel.LOW,
      minGranularity = GranularityLevel.METHOD,
      allowedLicenses = Set(License.OPEN_SOURCE, License.COMMERCIAL),
      requiredPlatforms = Set(Platform.LINUX),
      desiredFeatures = Set("low overhead", "flame graphs", "no safepoints"),
      maxResults = 2
    )

    // Pour le développement et le debugging
    val developmentRequirements = ProfilingRequirements(
      allowedCategories = Set(ToolCategory.FULL_SYSTEM),
      preferredCategory = ToolCategory.FULL_SYSTEM,
      maxOverhead = OverheadLevel.MEDIUM,
      minGranularity = GranularityLevel.LINE,
      allowedLicenses = Set(License.OPEN_SOURCE, License.FREE),
      requiredPlatforms = Set(Platform.JVM_ALL),
      desiredFeatures = Set("gui interface", "memory analysis", "thread analysis"),
      maxResults = 3
    )

    def demonstrateToolSelection(): Unit = {
      val selector = new ToolSelector()

      println("=== Production Environment ===")
      val prodComparison = selector.getToolComparison(productionRequirements)
      println(prodComparison.selectionRationale)
      println()

      println("=== Development Environment ===")
      val devComparison = selector.getToolComparison(developmentRequirements)
      println(devComparison.selectionRationale)
    }
  }
}
```

Cette architecture complète de profiling JVM transforme les intuitions sur les performances en mesures objectives et actionnables, permettant aux équipes de développement et d'exploitation d'optimiser précisément les systèmes financiers où chaque milliseconde et chaque octet de mémoire comptent. Les outils présentés offrent une couverture complète des besoins de profiling, du développement à la production.
