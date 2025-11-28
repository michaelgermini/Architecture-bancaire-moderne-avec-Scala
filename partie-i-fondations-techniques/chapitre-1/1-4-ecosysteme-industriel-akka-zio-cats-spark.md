# 1.4. Écosystème industriel (Akka, ZIO, Cats, Spark)

## L'orchestre symphonique : quand les bibliothèques forment une mélodie

Imaginez un instant que vous assistez à un concert de l'Orchestre Philharmonique de Vienne. Chaque musicien est un virtuose dans son domaine : le violoniste excelle dans les mélodies complexes, le percussionniste maîtrise les rythmes endiablés, les cuivres apportent la puissance, et le chef d'orchestre coordonne le tout.

L'écosystème Scala est exactement cet orchestre. Ce n'est pas un monolithe, mais un ensemble de bibliothèques spécialisées, chacune excellant dans son domaine, et toutes orchestrées pour créer des systèmes financiers robustes et performants.

### Akka : le chef d'orchestre des systèmes distribués

Akka est le pilier central de l'écosystème Scala pour les applications distribuées. Créé par Jonas Bonér en 2009, Akka apporte le modèle acteur à Scala, permettant de construire des systèmes concurrentes et résilients.

#### Le modèle acteur : simplicité dans la complexité

```scala
// Acteur pour le traitement d'ordres de bourse
class OrderProcessor extends Actor {
  // État mutable isolé dans l'acteur
  private var pendingOrders = Map.empty[OrderId, Order]
  private var executedTrades = List.empty[Trade]

  def receive: Receive = {
    case SubmitOrder(order) =>
      val validation = validateOrder(order)
      validation match {
        case ValidOrder(validOrder) =>
          pendingOrders += (order.id -> validOrder)
          sender() ! OrderAccepted(order.id)
        case InvalidOrder(reason) =>
          sender() ! OrderRejected(order.id, reason)
      }

    case ExecuteOrder(orderId) =>
      pendingOrders.get(orderId).foreach { order =>
        executeOrder(order).foreach { trade =>
          executedTrades ::= trade
          pendingOrders -= orderId
          sender() ! TradeExecuted(trade)
        }
      }
  }
}
```

#### Akka Cluster : coordination à grande échelle

Pour les systèmes financiers distribués, Akka Cluster permet la coordination transparente :

```scala
// Cluster singleton pour la gestion centralisée du livre d'ordres
object OrderBookManager {
  def props = Props[OrderBookManager]
}

class OrderBookManager extends Actor with Stash {
  val cluster = Cluster(context.system)

  // Gestion des événements de cluster
  cluster.subscribe(self, initialStateMode = InitialStateAsEvents,
    classOf[MemberUp], classOf[MemberRemoved])

  def receive = initializing

  def initializing: Receive = {
    case MemberUp(member) if member.hasRole("order-book") =>
      // Nouveau noeud disponible
      unstashAll()
      context.become(active(member))
    case _ => stash()
  }

  def active(leader: Member): Receive = {
    case order: Order =>
      // Routage vers le leader pour cohérence
      if (cluster.selfMember == leader) {
        processOrder(order)
      } else {
        context.actorSelection(leader.address + "/user/order-book") ! order
      }
  }
}
```

#### Akka Streams : traitement réactif des données

Pour le traitement temps réel des flux financiers :

```scala
// Pipeline de calcul de risque temps réel
val riskCalculationFlow: Flow[MarketData, RiskAlert, NotUsed] = {
  Flow[MarketData]
    // Étape 1 : Validation des données
    .filter(validMarketData)

    // Étape 2 : Calcul des métriques de risque
    .map(calculateRiskMetrics)

    // Étape 3 : Agrégation par portefeuille
    .groupBy(1000, _.portfolioId)
    .fold(RiskMetrics.empty)(_ combine _)
    .mergeSubstreams

    // Étape 4 : Déclenchement d'alertes
    .filter(_.breachesThreshold)
    .map(createRiskAlert)
}

// Traitement de millions d'événements par seconde
val graph = Source.fromPublisher(marketDataPublisher)
  .via(riskCalculationFlow)
  .to(Sink.foreach(alert => riskOfficer ! alert))
```

### ZIO : la programmation fonctionnelle effectful

ZIO apporte une approche différente, centrée sur la programmation fonctionnelle avec effets :

```scala
// Service de validation d'ordres avec ZIO
trait OrderValidationService {
  def validateOrder(order: Order): ZIO[Any, ValidationError, ValidOrder]
}

object OrderValidationService {
  def validate(order: Order): ZIO[OrderValidationService, ValidationError, ValidOrder] =
    ZIO.serviceWithZIO(_.validateOrder(order))
}

// Implémentation concrète
case class OrderValidationServiceLive(
  marketData: MarketDataService,
  riskLimits: RiskLimitService
) extends OrderValidationService {

  def validateOrder(order: Order): ZIO[Any, ValidationError, ValidOrder] = {
    for {
      // Validation des données de base
      _ <- ZIO.cond(order.quantity > 0, (), InvalidQuantity)
      _ <- ZIO.cond(order.price > 0, (), InvalidPrice)

      // Validation avec données de marché
      marketPrice <- marketData.getPrice(order.instrument)
      _ <- ZIO.cond(
        Math.abs(order.price - marketPrice) / marketPrice < 0.1,
        (),
        PriceDeviationTooLarge
      )

      // Validation des limites de risque
      currentExposure <- riskLimits.getCurrentExposure(order.portfolio)
      newExposure = currentExposure + (order.quantity * order.price)
      limit <- riskLimits.getLimit(order.portfolio)
      _ <- ZIO.cond(newExposure <= limit, (), RiskLimitExceeded)

    } yield ValidOrder(order)
  }
}
```

#### Gestion d'erreurs et résilience

ZIO excelle dans la gestion des erreurs complexes :

```scala
// Retry automatique avec backoff exponentiel
val resilientOrderProcessing =
  OrderValidationService.validate(order)
    .retry(Schedule.exponential(100.milliseconds).upTo(5.seconds))
    .catchAll {
      case ValidationError.Retryable(error) =>
        // Log et retry
        ZIO.logWarning(s"Validation failed, retrying: $error") *>
        ZIO.fail(error)
      case ValidationError.Fatal(error) =>
        // Alert et arrêt
        alertSystem.sendAlert(s"Fatal validation error: $error") *>
        ZIO.fail(error)
    }
```

### Cats : les abstractions fonctionnelles

Cats apporte les structures algébriques essentielles à la programmation fonctionnelle :

```scala
// Modélisation fonctionnelle d'un portefeuille
case class Portfolio(positions: Map[Instrument, Quantity]) {

  // Utilisation de Monoid pour l'agrégation
  def totalValue(pricing: Instrument => Price): Price = {
    positions.foldLeft(Price.zero) { case (acc, (instrument, qty)) =>
      acc |+| (pricing(instrument) |*| qty)
    }
  }

  // Combinaison de portefeuilles avec Semigroup
  def combine(other: Portfolio): Portfolio = {
    Portfolio(
      (positions combine other.positions)(_ |+| _)
    )
  }
}

// Type classes pour l'abstraction
trait PricingService[F[_]] {
  def price(instrument: Instrument): F[Price]
}

object PricingService {
  // Instance pour Future (asynchrone)
  implicit val futurePricing: PricingService[Future] = new PricingService[Future] {
    def price(instrument: Instrument): Future[Price] =
      marketDataService.getPrice(instrument)
  }

  // Instance pour Id (synchrone)
  implicit val idPricing: PricingService[Id] = new PricingService[Id] {
    def price(instrument: Instrument): Id[Price] =
      cachedPrices(instrument)
  }
}
```

### Apache Spark : le traitement massif de données

Pour les calculs de risque et l'analyse à grande échelle :

```scala
// Calcul de Value at Risk avec Spark
object VaRCalculator {

  def calculatePortfolioVaR(
    spark: SparkSession,
    positions: Dataset[Position],
    historicalReturns: Dataset[Return],
    confidenceLevel: Double = 0.99
  ): Dataset[VaRResult] = {

    // Étape 1 : Calcul des rendements du portefeuille
    val portfolioReturns = positions
      .join(historicalReturns, "instrument")
      .groupBy("date", "portfolio")
      .agg(sum("weight * return").as("portfolio_return"))

    // Étape 2 : Simulation Monte Carlo distribuée
    val simulatedReturns = portfolioReturns
      .groupBy("portfolio")
      .agg(
        collect_list("portfolio_return").as("returns"),
        count("*").as("num_returns")
      )
      .flatMap { row =>
        val portfolio = row.getAs[String]("portfolio")
        val returns = row.getAs[Seq[Double]]("returns").toArray
        val numSimulations = 10000

        // Simulation distribuée sur le cluster
        (1 to numSimulations).map { _ =>
          val simulatedPath = simulateGBMPath(returns)
          (portfolio, simulatedPath)
        }
      }

    // Étape 3 : Calcul du percentile
    simulatedReturns
      .groupBy("portfolio")
      .agg(
        percentile_approx(col("_2"), 1 - confidenceLevel).as("var")
      )
      .select(
        col("portfolio"),
        (-col("var")).as("value_at_risk")
      )
  }

  private def simulateGBMPath(historicalReturns: Array[Double]): Double = {
    // Simulation de mouvement brownien géométrique
    val drift = historicalReturns.sum / historicalReturns.length
    val volatility = calculateVolatility(historicalReturns)

    // Génération d'un chemin simulé
    val randomShock = Random.nextGaussian()
    drift + volatility * randomShock
  }
}
```

### L'intégration harmonieuse : quand les bibliothèques collaborent

La véritable puissance vient de l'intégration de ces bibliothèques :

```scala
// Application complète combinant Akka, ZIO, Cats et Spark
class FinancialAnalyticsEngine(
  system: ActorSystem,
  spark: SparkSession
)(implicit runtime: Runtime[ZioEnv]) extends Actor {

  import system.dispatcher

  // Service ZIO pour les calculs de risque
  private val riskService = new RiskCalculationService(spark)

  // Actor Akka pour la coordination
  def receive: Receive = {
    case CalculatePortfolioRisk(portfolioId, positions) =>
      val requester = sender()

      // Conversion Future -> ZIO
      val calculation = ZIO.fromFuture { _ =>
        calculateRisk(portfolioId, positions)
      }

      // Exécution avec gestion d'erreur ZIO
      runtime.unsafeRunAsync(calculation) {
        case Success(result) =>
          requester ! RiskCalculationResult(portfolioId, result)
        case Failure(error) =>
          requester ! RiskCalculationFailed(portfolioId, error)
      }

    case CalculateVaR(portfolioId, confidenceLevel) =>
      // Utilisation de Spark pour les calculs massifs
      val result = sparkVaRCalculation(portfolioId, confidenceLevel)
      sender() ! VaRResult(portfolioId, result)
  }

  private def calculateRisk(
    portfolioId: String,
    positions: Seq[Position]
  ): Future[RiskMetrics] = {
    // Combinaison d'Akka Streams et Spark
    Source(positions.toList)
      .mapAsync(4)(position => calculatePositionRisk(position))
      .runFold(RiskMetrics.empty)(_ combine _)
  }
}
```

### Choix architecturaux : quand utiliser quelle bibliothèque

#### Akka pour la coordination distribuée
- Systèmes nécessitant une forte cohérence
- Communication inter-processus
- Gestion d'état distribué

#### ZIO pour la logique métier
- Calculs complexes avec gestion d'erreur fine
- Composition de services
- Testabilité et maintenabilité

#### Cats pour les abstractions
- Code réutilisable à travers domaines
- Composition générique
- Patterns fonctionnels avancés

#### Spark pour le big data
- Calculs massifs de risque
- Analyse historique
- Traitement par batch

### L'écosystème en évolution : les nouvelles arrivées

L'écosystème Scala continue d'évoluer avec de nouveaux outils :

#### Http4s et ZIO-HTTP pour les APIs
```scala
// API REST fonctionnelle avec http4s
object BankingApi {

  val portfolioRoutes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case GET -> Root / "portfolios" / portfolioId =>
      for {
        portfolio <- portfolioService.getPortfolio(portfolioId)
        response <- Ok(portfolio.asJson)
      } yield response

    case POST -> Root / "orders" =>
      for {
        order <- req.as[Order]
        result <- orderService.submitOrder(order)
        response <- Created(result.asJson)
      } yield response
  }
}
```

#### Doobie pour l'accès base de données
```scala
// Accès fonctionnel à PostgreSQL
object PortfolioRepository {

  def getPortfolio(portfolioId: String): ConnectionIO[Option[Portfolio]] =
    sql"""
      SELECT id, owner_id, created_at
      FROM portfolios
      WHERE id = $portfolioId
    """.query[Portfolio].option

  def updatePositions(portfolioId: String, positions: Map[String, BigDecimal]): ConnectionIO[Int] =
    sql"""
      UPDATE portfolio_positions
      SET quantity = $positions
      WHERE portfolio_id = $portfolioId
    """.update.run
}
```

### Les défis de l'écosystème complexe

Cette richesse a un coût : la complexité du choix et de l'intégration.

#### Gestion des dépendances
```scala
// build.sbt avec gestion soigneuse des versions
lazy val root = (project in file("."))
  .settings(
    scalaVersion := "2.13.8",
    libraryDependencies ++= Seq(
      // Akka stack
      "com.typesafe.akka" %% "akka-actor" % AkkaVersion,
      "com.typesafe.akka" %% "akka-stream" % AkkaVersion,
      "com.typesafe.akka" %% "akka-cluster" % AkkaVersion,

      // ZIO ecosystem
      "dev.zio" %% "zio" % ZioVersion,
      "dev.zio" %% "zio-streams" % ZioVersion,

      // Cats ecosystem
      "org.typelevel" %% "cats-core" % CatsVersion,
      "org.typelevel" %% "cats-effect" % CatsEffectVersion,

      // Spark
      "org.apache.spark" %% "spark-core" % SparkVersion,
      "org.apache.spark" %% "spark-sql" % SparkVersion
    )
  )
```

#### Formation et expertise
L'écosystème nécessite une équipe polyvalente maîtrisant :
- Programmation fonctionnelle avancée
- Systèmes distribués
- Traitement de données massives
- Concepts réactifs

### Conclusion : L'orchestre comme avantage compétitif

L'écosystème Scala n'est pas un ensemble disparate de bibliothèques ; c'est un orchestre symphonique où chaque instrument joue sa partition pour créer une harmonie puissante.

Comme l'Orchestre Philharmonique de Vienne qui peut jouer aussi bien Beethoven que des œuvres contemporaines, l'écosystème Scala permet de construire des systèmes financiers qui sont à la fois classiques dans leur robustesse et modernes dans leur expressivité.

Dans un secteur où la technologie est un avantage compétitif, maîtriser cet orchestre permet aux institutions financières de composer les symphonies technologiques du XXIe siècle.
