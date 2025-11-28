# 13.1. Résilience et tests

## La forteresse imprenable : quand les tests deviennent la garantie de robustesse

Imaginez un instant une forteresse médiévale capable de résister aux sièges les plus longs, aux tempêtes les plus violentes, aux trahisons internes. Dans les systèmes financiers modernes, la résilience n'est pas un accident : elle est le résultat d'une stratégie de test exhaustive qui transforme les vulnérabilités potentielles en forces maîtrisées.

Les tests de résilience vont au-delà de la simple vérification fonctionnelle pour simuler les conditions extrêmes, les défaillances systématiques et les scénarios catastrophiques, garantissant que le système reste opérationnel même face à l'adversité.

### Tests unitaires avec ScalaTest et property-based testing

```scala
// Framework de tests unitaires avancés pour la finance
object AdvancedUnitTesting {

  import org.scalatest._
  import org.scalatest.flatspec.AnyFlatSpec
  import org.scalatest.matchers.should.Matchers
  import org.scalatestplus.scalacheck.ScalaCheckPropertyChecks
  import org.scalacheck.{Arbitrary, Gen, Prop}
  import org.scalacheck.Prop._

  // Classe de base pour les tests financiers
  abstract class BankingSpec extends AnyFlatSpec
    with Matchers
    with ScalaCheckPropertyChecks
    with BeforeAndAfterAll
    with BeforeAndAfterEach {

    // Configuration commune pour tous les tests
    implicit override val generatorDrivenConfig: PropertyCheckConfiguration =
      PropertyCheckConfiguration(
        minSuccessful = 100,
        maxDiscardedFactor = 5.0,
        minSize = 0,
        sizeRange = 100,
        workers = 2
      )

    // Métriques de test
    private var testStartTime: Long = _

    override def beforeEach(): Unit = {
      testStartTime = System.currentTimeMillis()
      // Configuration spécifique au test
      setupTestContext()
    }

    override def afterEach(): Unit = {
      val duration = System.currentTimeMillis() - testStartTime
      recordTestMetrics(testName = testNames.head, duration = duration)
      // Nettoyage après le test
      cleanupTestContext()
    }

    protected def setupTestContext(): Unit = {}
    protected def cleanupTestContext(): Unit = {}
    protected def recordTestMetrics(testName: String, duration: Long): Unit = {}
  }

  // Tests pour les calculs financiers
  class FinancialCalculationSpec extends BankingSpec {

    "A VaR calculator" should "compute correct value at risk" in {
      val calculator = new VaRCalculator()
      val portfolio = Portfolio.sample()

      val var95 = calculator.calculateVaR(portfolio, 0.95)

      var95 should be > BigDecimal(0)
      var95 should be < portfolio.totalValue
    }

    it should "be monotonic with confidence level" in {
      forAll(portfolioGen) { portfolio =>
        val calculator = new VaRCalculator()

        val var95 = calculator.calculateVaR(portfolio, 0.95)
        val var99 = calculator.calculateVaR(portfolio, 0.99)

        // VaR plus conservateur pour niveau de confiance plus élevé
        var99 should be >= var95
      }
    }

    it should "handle edge cases correctly" in {
      val calculator = new VaRCalculator()

      // Test avec portefeuille vide
      assertThrows[IllegalArgumentException] {
        calculator.calculateVaR(Portfolio.empty, 0.95)
      }

      // Test avec niveau de confiance invalide
      assertThrows[IllegalArgumentException] {
        calculator.calculateVaR(Portfolio.sample(), 1.5)
      }
    }

    it should "satisfy mathematical properties" in {
      forAll(portfolioGen, confidenceGen) { (portfolio, confidence) =>
        val calculator = new VaRCalculator()
        val varValue = calculator.calculateVaR(portfolio, confidence)

        // Propriétés mathématiques du VaR
        Prop.all(
          "VaR should be positive" |: varValue > 0,
          "VaR should not exceed portfolio value" |: varValue <= portfolio.totalValue,
          "VaR should be finite" |: varValue.isFinite
        )
      }
    }
  }

  // Tests pour les moteurs d'ordres
  class OrderMatchingEngineSpec extends BankingSpec {

    "An order matching engine" should "match compatible orders" in {
      val engine = new OrderMatchingEngine()
      val buyOrder = LimitOrder(BUY, "AAPL", 100, 150.0)
      val sellOrder = LimitOrder(SELL, "AAPL", 100, 149.0)

      val result = engine.matchOrders(buyOrder, sellOrder)

      result shouldBe a [SuccessfulMatch]
      result.asInstanceOf[SuccessfulMatch].price shouldBe 149.5 // Prix moyen
    }

    it should "reject incompatible orders" in {
      val engine = new OrderMatchingEngine()
      val buyOrder = LimitOrder(BUY, "AAPL", 100, 150.0)
      val sellOrder = LimitOrder(SELL, "AAPL", 100, 151.0) // Prix trop élevé

      val result = engine.matchOrders(buyOrder, sellOrder)

      result shouldBe NoMatch
    }

    it should "handle order book correctly" in {
      forAll(orderBookGen) { orderBook =>
        val engine = new OrderMatchingEngine()

        // Ajouter tous les ordres
        orderBook.orders.foreach(engine.addOrder)

        // Vérifier la cohérence du livre d'ordres
        val bestBid = engine.getBestBid("AAPL")
        val bestAsk = engine.getBestAsk("AAPL")

        whenever(bestBid.isDefined && bestAsk.isDefined) {
          bestBid.get.price should be < bestAsk.get.price
        }
      }
    }

    it should "maintain price-time priority" in {
      val engine = new OrderMatchingEngine()

      // Ajouter des ordres dans l'ordre chronologique
      val order1 = LimitOrder(BUY, "AAPL", 100, 150.0, timestamp = Instant.now().minusSeconds(10))
      val order2 = LimitOrder(BUY, "AAPL", 100, 150.0, timestamp = Instant.now().minusSeconds(5))
      val sellOrder = LimitOrder(SELL, "AAPL", 150, 150.0)

      engine.addOrder(order1)
      engine.addOrder(order2)

      val result = engine.matchOrders(sellOrder)

      result shouldBe a [SuccessfulMatch]
      // L'ordre 1 (plus ancien) devrait être apparié en premier
      result.asInstanceOf[SuccessfulMatch].matchedOrders should contain (order1)
    }
  }

  // Tests pour les systèmes distribués
  class DistributedSystemSpec extends BankingSpec {

    "A distributed ledger" should "maintain consistency across nodes" in {
      withDistributedCluster(3) { cluster =>
        val ledger = cluster.createDistributedLedger()

        // Écrire sur un nœud
        val transaction = Transaction.sample()
        ledger.append(transaction)

        // Attendre la propagation
        Thread.sleep(1000)

        // Vérifier la cohérence sur tous les nœuds
        cluster.nodes.foreach { node =>
          val replicatedLedger = node.getLedger()
          replicatedLedger.getLatestTransaction() shouldBe transaction
        }
      }
    }

    it should "handle network partitions gracefully" in {
      withDistributedCluster(5) { cluster =>
        // Créer une partition réseau
        cluster.createNetworkPartition()

        // Tenter des écritures sur les deux partitions
        val partition1 = cluster.getPartition(0)
        val partition2 = cluster.getPartition(1)

        val tx1 = Transaction.sample()
        val tx2 = Transaction.sample()

        partition1.getLedger().append(tx1)
        partition2.getLedger().append(tx2)

        // Résoudre la partition
        cluster.healNetworkPartition()

        // Attendre la convergence
        Thread.sleep(5000)

        // Vérifier que tous les nœuds ont convergé
        cluster.nodes.foreach { node =>
          val ledger = node.getLedger()
          ledger.contains(tx1) shouldBe true
          ledger.contains(tx2) shouldBe true
        }
      }
    }

    it should "maintain availability during failures" in {
      forAll(clusterSizeGen, failureRateGen) { (clusterSize, failureRate) =>
        whenever(clusterSize >= 3 && failureRate >= 0.0 && failureRate <= 1.0) {
          withFaultyCluster(clusterSize, failureRate) { cluster =>
            val initialFailures = cluster.countFailedNodes()

            // Effectuer des opérations pendant les pannes
            val operations = (1 to 100).map(_ => Transaction.sample())
            operations.foreach(cluster.submitOperation)

            // Vérifier que le système reste disponible
            val finalFailures = cluster.countFailedNodes()
            val completedOperations = cluster.getCompletedOperations()

            // Tant qu'il y a un quorum, les opérations devraient réussir
            if (finalFailures < clusterSize / 2) {
              completedOperations shouldBe operations.size
            }
          }
        }
      }
    }
  }

  // Générateurs ScalaCheck pour les tests property-based
  object Generators {

    val bigDecimalGen: Gen[BigDecimal] = Gen.choose(0.01, 10000.0).map(BigDecimal(_))

    val currencyGen: Gen[Currency] = Gen.oneOf(USD, EUR, GBP, JPY, CHF)

    val instrumentGen: Gen[Instrument] = for {
      symbol <- Gen.alphaUpperStr.filter(_.nonEmpty).map(_.take(5))
      currency <- currencyGen
      price <- bigDecimalGen
    } yield Equity(symbol, currency, price)

    val portfolioGen: Gen[Portfolio] = for {
      id <- Gen.uuid.map(_.toString)
      instruments <- Gen.listOfN(5, instrumentGen)
      quantities <- Gen.listOfN(5, Gen.choose(1, 1000))
    } yield Portfolio(id, instruments.zip(quantities).map { case (inst, qty) =>
      Position(inst, qty, inst.price * qty)
    })

    val confidenceGen: Gen[Double] = Gen.choose(0.90, 0.999)

    val orderBookGen: Gen[OrderBook] = for {
      symbol <- Gen.alphaUpperStr.filter(_.nonEmpty).map(_.take(3))
      buyOrders <- Gen.listOfN(10, limitOrderGen(BUY, symbol))
      sellOrders <- Gen.listOfN(10, limitOrderGen(SELL, symbol))
    } yield OrderBook(symbol, buyOrders ++ sellOrders)

    def limitOrderGen(side: Side, symbol: String): Gen[LimitOrder] = for {
      quantity <- Gen.choose(1, 10000)
      price <- bigDecimalGen
      timestamp <- Gen.const(Instant.now())
    } yield LimitOrder(side, symbol, quantity, price, timestamp)

    val clusterSizeGen: Gen[Int] = Gen.choose(3, 7)
    val failureRateGen: Gen[Double] = Gen.choose(0.0, 0.8)
  }

  // Utilitaires de test pour les systèmes distribués
  object TestUtils {

    def withDistributedCluster[T](nodeCount: Int)(test: DistributedCluster => T): T = {
      val cluster = new DistributedCluster(nodeCount)
      try {
        cluster.start()
        test(cluster)
      } finally {
        cluster.stop()
      }
    }

    def withFaultyCluster[T](nodeCount: Int, failureRate: Double)(test: FaultyCluster => T): T = {
      val cluster = new FaultyCluster(nodeCount, failureRate)
      try {
        cluster.start()
        test(cluster)
      } finally {
        cluster.stop()
      }
    }

    class DistributedCluster(nodeCount: Int) {
      val nodes: List[TestNode] = (1 to nodeCount).map(_ => new TestNode()).toList

      def start(): Unit = nodes.foreach(_.start())
      def stop(): Unit = nodes.foreach(_.stop())
      def createDistributedLedger(): DistributedLedger = new DistributedLedger(nodes)
      def createNetworkPartition(): Unit = ??? // Implémentation simplifiée
      def healNetworkPartition(): Unit = ??? // Implémentation simplifiée
      def getPartition(index: Int): Partition = ??? // Implémentation simplifiée
    }

    class FaultyCluster(nodeCount: Int, failureRate: Double) extends DistributedCluster(nodeCount) {
      override def start(): Unit = {
        super.start()
        // Injecter des pannes selon le taux de défaillance
        nodes.zipWithIndex.foreach { case (node, index) =>
          if (scala.util.Random.nextDouble() < failureRate) {
            node.injectFailure()
          }
        }
      }

      def countFailedNodes(): Int = nodes.count(_.isFailed)
      def submitOperation(tx: Transaction): Unit = ??? // Implémentation simplifiée
      def getCompletedOperations(): Int = ??? // Implémentation simplifiée
    }

    class TestNode {
      def start(): Unit = ??? // Implémentation simplifiée
      def stop(): Unit = ??? // Implémentation simplifiée
      def injectFailure(): Unit = ??? // Implémentation simplifiée
      def isFailed: Boolean = ??? // Implémentation simplifiée
      def getLedger(): Ledger = ??? // Implémentation simplifiée
    }
  }

  // Classes de données simplifiées pour les tests
  case class Portfolio(id: String, positions: List[Position])
  object Portfolio {
    def empty: Portfolio = Portfolio("empty", Nil)
    def sample(): Portfolio = Generators.portfolioGen.sample.get
  }

  case class Position(instrument: Instrument, quantity: Int, marketValue: BigDecimal)

  sealed trait Instrument
  case class Equity(symbol: String, currency: Currency, price: BigDecimal) extends Instrument

  sealed trait Currency
  case object USD extends Currency
  case object EUR extends Currency
  case object GBP extends Currency
  case object JPY extends Currency
  case object CHF extends Currency

  case class Transaction(id: String, amount: BigDecimal, from: String, to: String, timestamp: Instant)
  object Transaction {
    def sample(): Transaction = Transaction(
      java.util.UUID.randomUUID().toString,
      BigDecimal(scala.util.Random.nextDouble() * 1000),
      "account1",
      "account2",
      Instant.now()
    )
  }

  // Import des générateurs
  import Generators._
  val portfolioGen = Generators.portfolioGen
  val confidenceGen = Generators.confidenceGen
  val orderBookGen = Generators.orderBookGen
  val clusterSizeGen = Generators.clusterSizeGen
  val failureRateGen = Generators.failureRateGen
}
```

### Tests d'intégration avec bases de données

```scala
// Tests d'intégration pour les composants financiers
object IntegrationTesting {

  import org.scalatest._
  import org.scalatest.flatspec.FixtureAnyFlatSpec
  import org.testcontainers.containers.PostgreSQLContainer
  import org.testcontainers.utility.DockerImageName
  import slick.jdbc.PostgresProfile.api._

  // Test d'intégration avec base de données
  class DatabaseIntegrationSpec extends FixtureAnyFlatSpec
    with Matchers
    with BeforeAndAfterAll {

    private var postgresContainer: PostgreSQLContainer[Nothing] = _

    override def beforeAll(): Unit = {
      // Démarrer PostgreSQL dans un conteneur
      postgresContainer = new PostgreSQLContainer(
        DockerImageName.parse("postgres:13-alpine")
      )
      postgresContainer.start()

      // Attendre que la base soit prête
      Thread.sleep(5000)
    }

    override def afterAll(): Unit = {
      if (postgresContainer != null) {
        postgresContainer.stop()
      }
    }

    case class FixtureParam(
      database: Database,
      accountRepository: AccountRepository,
      tradeRepository: TradeRepository
    )

    def withFixture(test: OneArgTest): Outcome = {
      // Configuration de la base de données de test
      val dbConfig = DatabaseConfig.forURL(
        url = postgresContainer.getJdbcUrl,
        user = postgresContainer.getUsername,
        password = postgresContainer.getPassword,
        driver = "org.postgresql.Driver"
      )

      val database = Database.forConfig("", dbConfig)

      // Création des repositories
      val accountRepository = new SlickAccountRepository(database)
      val tradeRepository = new SlickTradeRepository(database)

      // Migration de la base
      val migration = new DatabaseMigration(database)
      migration.run()

      val fixture = FixtureParam(database, accountRepository, tradeRepository)

      try {
        withFixture(test.toNoArgTest(fixture))
      } finally {
        // Nettoyage après le test
        database.close()
      }
    }

    "Account repository" should "persist and retrieve accounts correctly" in { fixture =>
      val account = Account(
        id = AccountId.generate(),
        owner = ClientId.generate(),
        currency = USD,
        balance = BigDecimal(1000)
      )

      // Créer un compte
      fixture.accountRepository.save(account).futureValue

      // Récupérer le compte
      val retrieved = fixture.accountRepository.get(account.id).futureValue

      retrieved shouldBe defined
      retrieved.get shouldBe account
    }

    it should "handle concurrent updates correctly" in { fixture =>
      val account = Account(
        id = AccountId.generate(),
        owner = ClientId.generate(),
        currency = USD,
        balance = BigDecimal(1000)
      )

      fixture.accountRepository.save(account).futureValue

      // Simuler des mises à jour concurrentes
      val updates = (1 to 10).map { _ =>
        Future {
          Thread.sleep(scala.util.Random.nextInt(100)) // Délai aléatoire
          fixture.accountRepository.updateBalance(account.id, BigDecimal(100)).futureValue
        }
      }

      // Attendre que toutes les mises à jour soient terminées
      Future.sequence(updates).futureValue

      // Vérifier le solde final
      val finalAccount = fixture.accountRepository.get(account.id).futureValue.get
      finalAccount.balance shouldBe BigDecimal(2000) // 1000 + 10 * 100
    }

    "Trade repository" should "handle complex trade queries" in { fixture =>
      // Créer des trades de test
      val trades = (1 to 100).map { i =>
        Trade(
          id = TradeId.generate(),
          instrument = s"TEST$i",
          quantity = 100 * i,
          price = BigDecimal(50 + i),
          buyer = ClientId.generate(),
          seller = ClientId.generate(),
          tradeDate = LocalDate.now(),
          settlementDate = LocalDate.now().plusDays(2)
        )
      }

      // Sauvegarder tous les trades
      trades.foreach(fixture.tradeRepository.save(_).futureValue)

      // Tester différentes requêtes
      val highValueTrades = fixture.tradeRepository
        .findTradesByValueRange(BigDecimal(1000), BigDecimal(5000))
        .futureValue

      highValueTrades.size should be > 0
      highValueTrades.foreach { trade =>
        val value = trade.quantity * trade.price
        value should (be >= BigDecimal(1000) and be <= BigDecimal(5000))
      }

      // Tester la recherche par instrument
      val testTrades = fixture.tradeRepository
        .findTradesByInstrument("TEST50")
        .futureValue

      testTrades.size shouldBe 1
      testTrades.head.instrument shouldBe "TEST50"
    }

    it should "maintain referential integrity" in { fixture =>
      val account1 = Account(AccountId.generate(), ClientId.generate(), USD, BigDecimal(1000))
      val account2 = Account(AccountId.generate(), ClientId.generate(), USD, BigDecimal(1000))

      fixture.accountRepository.save(account1).futureValue
      fixture.accountRepository.save(account2).futureValue

      // Créer un trade entre les deux comptes
      val trade = Trade(
        id = TradeId.generate(),
        instrument = "BONDS",
        quantity = 10,
        price = BigDecimal(100),
        buyer = account1.owner,
        seller = account2.owner,
        tradeDate = LocalDate.now(),
        settlementDate = LocalDate.now().plusDays(1)
      )

      fixture.tradeRepository.save(trade).futureValue

      // Vérifier que les comptes existent toujours
      fixture.accountRepository.get(account1.id).futureValue shouldBe defined
      fixture.accountRepository.get(account2.id).futureValue shouldBe defined

      // Supprimer un compte devrait échouer si des trades référencent
      assertThrows[Exception] {
        fixture.accountRepository.delete(account1.id).futureValue
      }
    }
  }

  // Tests de performance pour les repositories
  class PerformanceIntegrationSpec extends FixtureAnyFlatSpec
    with Matchers
    with BeforeAndAfterAll {

    private var cassandraContainer: CassandraContainer = _

    override def beforeAll(): Unit = {
      // Démarrer Cassandra pour les tests haute performance
      cassandraContainer = new CassandraContainer("cassandra:3.11")
        .withExposedPorts(9042)
      cassandraContainer.start()
    }

    override def afterAll(): Unit = {
      if (cassandraContainer != null) {
        cassandraContainer.stop()
      }
    }

    "High-performance repository" should "handle high throughput" in { _ =>
      val repository = createHighPerformanceRepository()

      // Test de débit
      val operations = (1 to 10000).map { i =>
        Future {
          val account = Account(AccountId.generate(), ClientId.generate(), USD, BigDecimal(i))
          repository.save(account)
        }
      }

      val startTime = System.currentTimeMillis()
      Future.sequence(operations).futureValue
      val endTime = System.currentTimeMillis()

      val throughput = 10000.0 / ((endTime - startTime) / 1000.0)
      println(f"Throughput: $throughput%.2f operations/second")

      throughput should be > 1000.0 // Au moins 1000 ops/sec
    }

    it should "maintain performance under load" in { _ =>
      val repository = createHighPerformanceRepository()

      // Test de charge avec montée en puissance
      val loadLevels = List(10, 50, 100, 200, 500)

      loadLevels.foreach { concurrency =>
        val operations = (1 to concurrency).map { _ =>
          Future {
            val account = Account(AccountId.generate(), ClientId.generate(), USD, BigDecimal(1000))
            repository.save(account)
          }
        }

        val startTime = System.currentTimeMillis()
        Future.sequence(operations).futureValue
        val endTime = System.currentTimeMillis()

        val avgLatency = (endTime - startTime).toDouble / concurrency
        println(f"Concurrency $concurrency: avg latency ${avgLatency}%.2f ms")

        avgLatency should be < 100.0 // Latence moyenne < 100ms
      }
    }

    private def createHighPerformanceRepository(): AccountRepository = {
      // Configuration pour Cassandra haute performance
      ???
    }
  }

  // Tests de migration de base de données
  class DatabaseMigrationSpec extends FixtureAnyFlatSpec with Matchers {

    "Database migration" should "apply all migrations in order" in { fixture =>
      val migration = new DatabaseMigration(fixture.database)

      // Vérifier que les migrations sont appliquées
      migration.getAppliedMigrations().futureValue.size should be > 0

      // Vérifier que les tables existent
      val tables = fixture.database.run {
        sql"SELECT table_name FROM information_schema.tables WHERE table_schema = 'public'"
          .as[String]
      }.futureValue

      tables should contain ("accounts")
      tables should contain ("trades")
      tables should contain ("migrations")
    }

    it should "be idempotent" in { fixture =>
      val migration = new DatabaseMigration(fixture.database)

      // Appliquer les migrations deux fois
      migration.run().futureValue
      migration.run().futureValue

      // Ne devrait pas y avoir d'erreur
      succeed
    }

    it should "rollback on failure" in { fixture =>
      val failingMigration = new FailingMigration(fixture.database)

      // La migration devrait échouer et rollback
      assertThrows[MigrationException] {
        failingMigration.run().futureValue
      }

      // Vérifier que l'état est propre
      val appliedCount = fixture.database.run {
        sql"SELECT COUNT(*) FROM migrations".as[Int]
      }.futureValue.head

      appliedCount should be < failingMigration.totalMigrations
    }
  }

  // Classes utilitaires pour les tests
  case class Account(id: AccountId, owner: ClientId, currency: Currency, balance: BigDecimal)
  case class Trade(id: TradeId, instrument: String, quantity: Int, price: BigDecimal,
                   buyer: ClientId, seller: ClientId, tradeDate: LocalDate, settlementDate: LocalDate)

  case class AccountId(value: String)
  object AccountId {
    def generate(): AccountId = AccountId(java.util.UUID.randomUUID().toString)
  }

  case class ClientId(value: String)
  object ClientId {
    def generate(): ClientId = ClientId(java.util.UUID.randomUUID().toString)
  }

  case class TradeId(value: String)
  object TradeId {
    def generate(): TradeId = TradeId(java.util.UUID.randomUUID().toString)
  }

  // Interfaces simplifiées
  trait AccountRepository {
    def save(account: Account): Future[Unit]
    def get(id: AccountId): Future[Option[Account]]
    def updateBalance(id: AccountId, amount: BigDecimal): Future[Unit]
    def delete(id: AccountId): Future[Unit]
  }

  trait TradeRepository {
    def save(trade: Trade): Future[Unit]
    def findTradesByValueRange(min: BigDecimal, max: BigDecimal): Future[List[Trade]]
    def findTradesByInstrument(instrument: String): Future[List[Trade]]
  }

  // Implémentations simplifiées (à remplacer par les vraies implémentations)
  class SlickAccountRepository(db: Database) extends AccountRepository {
    def save(account: Account): Future[Unit] = ???
    def get(id: AccountId): Future[Option[Account]] = ???
    def updateBalance(id: AccountId, amount: BigDecimal): Future[Unit] = ???
    def delete(id: AccountId): Future[Unit] = ???
  }

  class SlickTradeRepository(db: Database) extends TradeRepository {
    def save(trade: Trade): Future[Unit] = ???
    def findTradesByValueRange(min: BigDecimal, max: BigDecimal): Future[List[Trade]] = ???
    def findTradesByInstrument(instrument: String): Future[List[Trade]] = ???
  }

  class DatabaseMigration(db: Database) {
    def run(): Future[Unit] = ???
    def getAppliedMigrations(): Future[List[String]] = ???
  }

  class FailingMigration(db: Database) {
    val totalMigrations = 5
    def run(): Future[Unit] = ???
  }

  case class MigrationException(message: String) extends Exception(message)
}
```

### Tests de charge et performance

```scala
// Tests de charge et de performance pour les systèmes financiers
object LoadTesting {

  import io.gatling.core.Predef._
  import io.gatling.http.Predef._
  import scala.concurrent.duration._

  // Scénario de test de charge pour l'API bancaire
  class BankingLoadTest extends Simulation {

    // Configuration du test
    val baseUrl = "https://api.banking-system.com"
    val usersPerSecond = 50
    val testDuration = 5.minutes

    // Scénario principal
    val bankingScenario = scenario("Banking Load Test")
      .exec(loginScenario)
      .exec(accountOperationsScenario)
      .exec(tradeOperationsScenario)

    // Scénario de connexion
    val loginScenario = exec(
      http("Login")
        .post("/auth/login")
        .body(StringBody("""{"username": "${username}", "password": "${password}"}"""))
        .asJson
        .check(status.is(200))
        .check(jsonPath("$.token").saveAs("authToken"))
    )

    // Scénario d'opérations sur compte
    val accountOperationsScenario = randomSwitch(
      60.0 -> exec(viewAccountScenario),
      30.0 -> exec(transferScenario),
      10.0 -> exec(updateProfileScenario)
    )

    // Scénario de visualisation de compte
    val viewAccountScenario = exec(
      http("View Account")
        .get("/accounts/${accountId}")
        .header("Authorization", "Bearer ${authToken}")
        .check(status.is(200))
        .check(jsonPath("$.balance").ofType[Double])
    )

    // Scénario de virement
    val transferScenario = exec(
      http("Transfer Money")
        .post("/transfers")
        .header("Authorization", "Bearer ${authToken}")
        .body(StringBody("""{
          "fromAccount": "${accountId}",
          "toAccount": "${recipientAccount}",
          "amount": ${transferAmount},
          "currency": "EUR"
        }""")).asJson
        .check(status.is(201))
        .check(jsonPath("$.transferId").saveAs("transferId"))
    )

    // Scénario d'opérations de trading
    val tradeOperationsScenario = randomSwitch(
      70.0 -> exec(viewPortfolioScenario),
      20.0 -> exec(placeOrderScenario),
      10.0 -> exec(cancelOrderScenario)
    )

    // Scénario de visualisation de portefeuille
    val viewPortfolioScenario = exec(
      http("View Portfolio")
        .get("/portfolio")
        .header("Authorization", "Bearer ${authToken}")
        .check(status.is(200))
        .check(jsonPath("$.totalValue").ofType[Double])
    )

    // Scénario de placement d'ordre
    val placeOrderScenario = exec(
      http("Place Order")
        .post("/orders")
        .header("Authorization", "Bearer ${authToken}")
        .body(StringBody("""{
          "instrument": "${instrument}",
          "side": "${side}",
          "quantity": ${quantity},
          "orderType": "LIMIT",
          "price": ${price}
        }""")).asJson
        .check(status.is(201))
        .check(jsonPath("$.orderId").saveAs("orderId"))
    )

    // Scénario d'annulation d'ordre
    val cancelOrderScenario = exec(
      http("Cancel Order")
        .delete("/orders/${orderId}")
        .header("Authorization", "Bearer ${authToken}")
        .check(status.in(200, 404)) // 404 si déjà exécuté
    )

    // Injection d'utilisateurs
    setUp(
      bankingScenario.inject(
        // Ramp-up progressif
        rampUsersPerSec(1) to usersPerSecond during (2.minutes),

        // Charge constante
        constantUsersPerSec(usersPerSecond) during testDuration,

        // Spike de charge
        stressPeakUsers(200) during (30.seconds)
      )
    ).protocols(
      http.baseUrl(baseUrl)
        .acceptHeader("application/json")
        .contentTypeHeader("application/json")
        .userAgentHeader("BankingLoadTest/1.0")
    ).assertions(
      // Assertions sur les performances
      global.responseTime.max.lt(5000), // Temps de réponse max < 5s
      global.responseTime.percentile3.lt(2000), // 99th percentile < 2s
      global.successfulRequests.percent.gt(99.5), // Taux de succès > 99.5%

      // Assertions métier
      forAll.requests().responseTime.lt(10000), // Aucun appel > 10s
      details("Login").successfulRequests.percent.gt(99.9), // Connexion très fiable
      details("Transfer Money").responseTime.percentile3.lt(3000) // Virements rapides
    )
  }

  // Tests de charge distribués
  object DistributedLoadTesting {

    // Configuration pour les tests distribués
    case class DistributedTestConfig(
      regions: List[String] = List("us-east-1", "eu-west-1", "ap-southeast-1"),
      totalUsers: Int = 10000,
      rampUpDuration: Duration = 10.minutes,
      steadyStateDuration: Duration = 30.minutes,
      coolDownDuration: Duration = 5.minutes
    )

    class DistributedLoadTest(config: DistributedTestConfig) {

      def runDistributedTest(): TestResult = {
        // Calculer la distribution des utilisateurs par région
        val usersPerRegion = distributeUsersByRegion(config.totalUsers, config.regions)

        // Lancer les tests en parallèle dans chaque région
        val regionalResults = config.regions.zip(usersPerRegion).par.map { case (region, users) =>
          runRegionalTest(region, users, config)
        }.toList

        // Agréger les résultats
        aggregateResults(regionalResults)
      }

      private def distributeUsersByRegion(totalUsers: Int, regions: List[String]): List[Int] = {
        val baseUsers = totalUsers / regions.size
        val remainder = totalUsers % regions.size

        // Distribution équilibrée avec ajustement pour le reste
        regions.zipWithIndex.map { case (region, index) =>
          baseUsers + (if (index < remainder) 1 else 0)
        }
      }

      private def runRegionalTest(
        region: String,
        users: Int,
        config: DistributedTestConfig
      ): RegionalTestResult = {

        // Configuration spécifique à la région
        val regionalConfig = createRegionalConfig(region, users, config)

        // Exécution du test dans la région
        val result = executeTestInRegion(regionalConfig)

        RegionalTestResult(region, users, result)
      }

      private def createRegionalConfig(
        region: String,
        users: Int,
        config: DistributedTestConfig
      ): RegionalConfig = {

        val baseUrl = s"https://api-$region.banking-system.com"

        RegionalConfig(
          region = region,
          baseUrl = baseUrl,
          users = users,
          rampUpDuration = config.rampUpDuration,
          steadyStateDuration = config.steadyStateDuration,
          coolDownDuration = config.coolDownDuration
        )
      }

      private def executeTestInRegion(config: RegionalConfig): GatlingTestResult = {
        // Simulation Gatling pour la région
        ???
      }

      private def aggregateResults(results: List[RegionalTestResult]): TestResult = {
        val totalRequests = results.map(_.result.totalRequests).sum
        val totalErrors = results.map(_.result.totalErrors).sum
        val avgResponseTime = results.map(_.result.avgResponseTime).sum / results.size
        val minResponseTime = results.map(_.result.minResponseTime).min
        val maxResponseTime = results.map(_.result.maxResponseTime).max

        val regionalBreakdown = results.map { result =>
          RegionalSummary(
            region = result.region,
            users = result.users,
            throughput = result.result.throughput,
            errorRate = result.result.errorRate
          )
        }

        TestResult(
          totalRequests = totalRequests,
          totalErrors = totalErrors,
          successRate = (totalRequests - totalErrors).toDouble / totalRequests * 100,
          avgResponseTime = avgResponseTime,
          minResponseTime = minResponseTime,
          maxResponseTime = maxResponseTime,
          regionalBreakdown = regionalBreakdown,
          testDuration = config.steadyStateDuration
        )
      }
    }

    // Tests de chaos engineering
    object ChaosTesting {

      // Injection de pannes contrôlées
      class ChaosMonkey(config: ChaosConfig) {

        def injectFailures(): Unit = {
          // Injection de différents types de pannes
          injectNetworkLatency()
          injectServiceOutages()
          injectResourceExhaustion()
          injectDataCorruption()
        }

        private def injectNetworkLatency(): Unit = {
          // Ajouter de la latence réseau
          val tcCommand = s"tc qdisc add dev eth0 root netem delay ${config.networkLatency}ms"
          executeCommand(tcCommand)

          // Programmer la restauration
          scheduleRecovery(config.failureDuration, "tc qdisc del dev eth0 root")
        }

        private def injectServiceOutages(): Unit = {
          // Arrêter des services aléatoirement
          val servicesToKill = selectRandomServices(config.servicesToAffect)

          servicesToKill.foreach { service =>
            executeCommand(s"docker stop $service")
            scheduleRecovery(config.failureDuration, s"docker start $service")
          }
        }

        private def injectResourceExhaustion(): Unit = {
          // Épuiser les ressources système
          val stressCommand = s"stress --cpu ${config.cpuStress} --timeout ${config.failureDuration.toSeconds}s"
          executeCommandAsync(stressCommand)
        }

        private def injectDataCorruption(): Unit = {
          // Corrompre des données de test
          val corruptionScript = createDataCorruptionScript()
          executeCommandAsync(corruptionScript)
        }

        private def selectRandomServices(services: List[String]): List[String] = {
          val count = (services.size * config.failureRate).toInt
          scala.util.Random.shuffle(services).take(count)
        }

        private def scheduleRecovery(delay: Duration, recoveryCommand: String): Unit = {
          val executor = Executors.newSingleThreadScheduledExecutor()
          executor.schedule(
            () => executeCommand(recoveryCommand),
            delay.toMillis,
            TimeUnit.MILLISECONDS
          )
          executor.shutdown()
        }

        private def executeCommand(command: String): Unit = {
          import sys.process._
          val result = command.!
          if (result != 0) {
            logger.warn(s"Command failed: $command")
          }
        }

        private def executeCommandAsync(command: String): Unit = {
          import sys.process._
          command.run()
        }
      }

      case class ChaosConfig(
        networkLatency: Int = 500, // ms
        failureDuration: Duration = 2.minutes,
        servicesToAffect: List[String] = List("database", "cache", "message-queue"),
        failureRate: Double = 0.3, // 30% des services
        cpuStress: Int = 4 // Nombre de CPU à stresser
      )

      // Tests de résilience aux pannes
      class ResilienceTest extends BankingLoadTest {

        override def before(): Unit = {
          // Démarrer le chaos monkey
          val chaosMonkey = new ChaosMonkey(ChaosConfig())
          chaosMonkey.injectFailures()
        }

        // Assertions spécifiques à la résilience
        override def assertions(): Unit = {
          // Même pendant les pannes, maintenir un certain niveau de service
          global.responseTime.max.lt(30000), // Max 30s pendant les pannes
          global.successfulRequests.percent.gt(95.0), // Au moins 95% de succès
          details("Transfer Money").responseTime.percentile3.lt(10000) // Virements < 10s même en cas de panne
        }
      }
    }

    // Classes de données pour les tests distribués
    case class RegionalConfig(
      region: String,
      baseUrl: String,
      users: Int,
      rampUpDuration: Duration,
      steadyStateDuration: Duration,
      coolDownDuration: Duration
    )

    case class RegionalTestResult(
      region: String,
      users: Int,
      result: GatlingTestResult
    )

    case class GatlingTestResult(
      totalRequests: Int,
      totalErrors: Int,
      throughput: Double,
      avgResponseTime: Long,
      minResponseTime: Long,
      maxResponseTime: Long,
      errorRate: Double
    )

    case class TestResult(
      totalRequests: Int,
      totalErrors: Int,
      successRate: Double,
      avgResponseTime: Double,
      minResponseTime: Long,
      maxResponseTime: Long,
      regionalBreakdown: List[RegionalSummary],
      testDuration: Duration
    )

    case class RegionalSummary(
      region: String,
      users: Int,
      throughput: Double,
      errorRate: Double
    )
  }

  // Métriques et rapports de performance
  object PerformanceMetrics {

    // Collecte de métriques pendant les tests
    class PerformanceCollector(metricsRegistry: MeterRegistry) {

      private val testMetrics = TestMetrics(metricsRegistry)

      def startCollection(scenario: String): Unit = {
        testMetrics.activeScenarios.increment()
        testMetrics.currentScenario.set(scenario)
      }

      def recordRequest(
        method: String,
        endpoint: String,
        responseTime: Long,
        statusCode: Int,
        success: Boolean
      ): Unit = {
        testMetrics.totalRequests.increment()

        if (success) {
          testMetrics.successfulRequests.increment()
        } else {
          testMetrics.failedRequests.increment()
        }

        testMetrics.responseTime.record(responseTime)

        // Métriques par endpoint
        testMetrics.endpointRequests
          .tags("method", method, "endpoint", endpoint)
          .increment()

        if (statusCode >= 400) {
          testMetrics.errorResponses
            .tags("status_code", statusCode.toString)
            .increment()
        }
      }

      def recordBusinessMetrics(
        transactionType: String,
        amount: BigDecimal,
        duration: Long
      ): Unit = {
        testMetrics.businessTransactions
          .tags("type", transactionType)
          .increment()

        testMetrics.transactionAmount
          .tags("type", transactionType)
          .record(amount.toDouble)

        testMetrics.transactionDuration
          .tags("type", transactionType)
          .record(duration)
      }

      def generateReport(): PerformanceReport = {
        PerformanceReport(
          totalRequests = testMetrics.totalRequests.count(),
          successfulRequests = testMetrics.successfulRequests.count(),
          failedRequests = testMetrics.failedRequests.count(),
          averageResponseTime = testMetrics.responseTime.mean(),
          percentiles95 = testMetrics.responseTime.percentile(0.95),
          percentiles99 = testMetrics.responseTime.percentile(0.99),
          throughput = calculateThroughput(),
          errorRate = calculateErrorRate(),
          businessMetrics = collectBusinessMetrics()
        )
      }

      private def calculateThroughput(): Double = {
        // Calcul du débit en requests/seconde
        testMetrics.totalRequests.count().toDouble / testMetrics.testDuration.getSeconds
      }

      private def calculateErrorRate(): Double = {
        val total = testMetrics.totalRequests.count()
        if (total == 0) 0.0 else testMetrics.failedRequests.count().toDouble / total * 100.0
      }

      private def collectBusinessMetrics(): Map[String, BusinessMetric] = {
        // Collecte des métriques métier
        Map(
          "transfers" -> BusinessMetric(
            count = testMetrics.businessTransactions.tags("type", "transfer").count(),
            totalAmount = testMetrics.transactionAmount.tags("type", "transfer").totalAmount(),
            avgDuration = testMetrics.transactionDuration.tags("type", "transfer").mean()
          ),
          "trades" -> BusinessMetric(
            count = testMetrics.businessTransactions.tags("type", "trade").count(),
            totalAmount = testMetrics.transactionAmount.tags("type", "trade").totalAmount(),
            avgDuration = testMetrics.transactionDuration.tags("type", "trade").mean()
          )
        )
      }
    }

    case class TestMetrics(registry: MeterRegistry) {
      val activeScenarios = Counter.builder("test.scenarios.active")
        .description("Number of active test scenarios")
        .register(registry)

      val currentScenario = Gauge.builder("test.scenario.current")
        .description("Current test scenario identifier")
        .register(registry)
        .wrap(() => 0.0) // Placeholder

      val totalRequests = Counter.builder("test.requests.total")
        .description("Total number of requests")
        .register(registry)

      val successfulRequests = Counter.builder("test.requests.successful")
        .description("Number of successful requests")
        .register(registry)

      val failedRequests = Counter.builder("test.requests.failed")
        .description("Number of failed requests")
        .register(registry)

      val responseTime = Timer.builder("test.response.time")
        .description("Request response time")
        .register(registry)

      val endpointRequests = Counter.builder("test.endpoint.requests")
        .description("Requests per endpoint")
        .tag("method", "")
        .tag("endpoint", "")
        .register(registry)

      val errorResponses = Counter.builder("test.responses.errors")
        .description("Error responses by status code")
        .tag("status_code", "")
        .register(registry)

      val businessTransactions = Counter.builder("test.business.transactions")
        .description("Business transactions by type")
        .tag("type", "")
        .register(registry)

      val transactionAmount = DistributionSummary.builder("test.transaction.amount")
        .description("Transaction amounts by type")
        .tag("type", "")
        .register(registry)

      val transactionDuration = Timer.builder("test.transaction.duration")
        .description("Transaction duration by type")
        .tag("type", "")
        .register(registry)

      val testDuration = Timer.builder("test.duration")
        .description("Test execution duration")
        .register(registry)
    }

    case class PerformanceReport(
      totalRequests: Long,
      successfulRequests: Long,
      failedRequests: Long,
      averageResponseTime: Double,
      percentiles95: Double,
      percentiles99: Double,
      throughput: Double,
      errorRate: Double,
      businessMetrics: Map[String, BusinessMetric]
    )

    case class BusinessMetric(
      count: Long,
      totalAmount: Double,
      avgDuration: Double
    )
  }
}
```

Cette architecture complète de tests de résilience transforme les systèmes financiers en forteresses imprenables, capables de résister aux attaques, aux pannes et aux conditions extrêmes tout en maintenant des niveaux de service élevés. Les tests deviennent non seulement des gardiens de la qualité mais aussi des prédicteurs de la robustesse future du système. Les chapitres suivants exploreront les extensions et innovations apportées par l'open banking et l'intelligence artificielle.
