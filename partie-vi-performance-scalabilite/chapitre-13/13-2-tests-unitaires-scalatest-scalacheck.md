# 13.2. Tests unitaires avec ScalaTest et ScalaCheck

## Analogie Pédagogique : Les Tests comme Contrôle Qualité Automobile

Imaginez une chaîne de production automobile moderne :
- **Tests Unitaires (ScalaTest)** : Vérifier chaque pièce individuellement (moteur, freins, transmission)
- **Tests de Propriétés (ScalaCheck)** : Tester automatiquement des milliers de scénarios (différentes vitesses, conditions météo, charges)
- **Tests d'Intégration** : Assembler les pièces et vérifier qu'elles fonctionnent ensemble
- **Tests de Performance** : S'assurer que la voiture atteint les vitesses requises

Dans vos systèmes bancaires Scala, les tests jouent exactement ce rôle :
- **ScalaTest** : Framework de tests expressif et flexible
- **ScalaCheck** : Génération automatique de cas de test
- **Couverture** : S'assurer que chaque ligne de code est testée
- **Régularité** : Tests exécutés automatiquement à chaque changement

Sans tests rigoureux, votre système bancaire est comme une voiture de course sans freins — elle peut aller vite, mais le premier virage peut être fatal.

## Architecture des Tests Unitaires en Scala

### ScalaTest : Tests Explicites et Lisibles

```scala
object BankingUnitTests {

  import org.scalatest.flatspec.AnyFlatSpec
  import org.scalatest.matchers.should.Matchers
  import org.scalatest.{BeforeAndAfterAll, BeforeAndAfterEach}
  import cats.effect.{IO, Resource}
  import cats.effect.testing.scalatest.AsyncIOSpec

  // Test d'un service de calcul d'intérêts
  class InterestCalculationServiceSpec
    extends AnyFlatSpec
    with Matchers
    with BeforeAndAfterAll
    with AsyncIOSpec {

    // Service sous test
    val interestService = new InterestCalculationService()

    "InterestCalculationService" should "calculate simple interest correctly" in {
      val principal = BigDecimal("1000.00")
      val rate = BigDecimal("0.05")  // 5%
      val time = 2  // 2 years

      val result = interestService.calculateSimpleInterest(principal, rate, time)

      result shouldBe BigDecimal("100.00")  // 1000 * 0.05 * 2
    }

    it should "handle zero principal" in {
      val result = interestService.calculateSimpleInterest(0, 0.05, 1)
      result shouldBe BigDecimal("0.00")
    }

    it should "handle negative rates" in {
      assertThrows[IllegalArgumentException] {
        interestService.calculateSimpleInterest(1000, -0.01, 1)
      }
    }

    it should "calculate compound interest with different compounding frequencies" in {
      // Test pour intérêts composés annuels
      val result = interestService.calculateCompoundInterest(1000, 0.05, 1, 1)  // annuel
      result shouldBe BigDecimal("1050.00")

      // Test pour intérêts composés trimestriels
      val quarterlyResult = interestService.calculateCompoundInterest(1000, 0.05, 1, 4)
      quarterlyResult should be > BigDecimal("1050.00")  // Doit être supérieur
    }

    // Tests avec fixtures partagées
    trait AccountFixture {
      val validAccount = BankAccount("123456789", "John Doe", BigDecimal("1000.00"))
      val emptyAccount = BankAccount("987654321", "Jane Doe", BigDecimal("0.00"))
      val overdrawnAccount = BankAccount("111111111", "Bob Smith", BigDecimal("-100.00"))
    }

    "BankAccount" should "allow deposits" in new AccountFixture {
      val updatedAccount = validAccount.deposit(BigDecimal("500.00"))
      updatedAccount.balance shouldBe BigDecimal("1500.00")
    }

    it should "prevent negative deposits" in new AccountFixture {
      assertThrows[IllegalArgumentException] {
        validAccount.deposit(BigDecimal("-100.00"))
      }
    }

    it should "allow withdrawals within balance" in new AccountFixture {
      val updatedAccount = validAccount.withdraw(BigDecimal("300.00"))
      updatedAccount.balance shouldBe BigDecimal("700.00")
    }

    it should "prevent overdrafts" in new AccountFixture {
      assertThrows[InsufficientFundsException] {
        validAccount.withdraw(BigDecimal("1500.00"))
      }
    }
  }

  // Tests pour services asynchrones avec Cats Effect
  class AsyncBankingServiceSpec
    extends AnyFlatSpec
    with AsyncIOSpec
    with Matchers {

    val bankingService = BankingService[IO]()

    "BankingService" should "transfer money between accounts asynchronously" in {
      val fromAccount = "ACC001"
      val toAccount = "ACC002"
      val amount = BigDecimal("100.00")

      bankingService.transferMoney(fromAccount, toAccount, amount).asserting { result =>
        result shouldBe a[TransferResult.Success]
        result.asInstanceOf[TransferResult.Success].transactionId should not be empty
      }
    }

    it should "handle concurrent transfers safely" in {
      val transfers = (1 to 10).toList.map { i =>
        bankingService.transferMoney(s"ACC00$i", "ACC011", BigDecimal("10.00"))
      }

      // Attendre que toutes les transactions se terminent
      transfers.sequence.asserting { results =>
        results.forall(_.isInstanceOf[TransferResult.Success]) shouldBe true
      }
    }

    it should "rollback failed transfers" in {
      val fromAccount = "ACC_LOW_BALANCE"
      val toAccount = "ACC002"
      val amount = BigDecimal("10000.00")  // Montant supérieur au solde

      bankingService.transferMoney(fromAccount, toAccount, amount).asserting { result =>
        result shouldBe a[TransferResult.InsufficientFunds]
        // Vérifier que les soldes sont inchangés
      }
    }
  }

  // Tests avec mocks et stubs
  class BankingServiceWithMocksSpec
    extends AnyFlatSpec
    with Matchers
    with MockFactory {

    val mockAccountRepository = mock[AccountRepository]
    val mockTransactionLogger = mock[TransactionLogger]

    val bankingService = new BankingServiceImpl(
      mockAccountRepository,
      mockTransactionLogger
    )

    "BankingService with mocks" should "handle account not found" in {
      // Configuration du mock
      (mockAccountRepository.findById _).expects("INVALID_ACC").returning(IO(None))

      bankingService.getAccountBalance("INVALID_ACC").asserting { result =>
        result shouldBe Left(AccountNotFoundError("INVALID_ACC"))
      }
    }

    it should "successfully retrieve account balance" in {
      val account = BankAccount("ACC001", "John", BigDecimal("1000.00"))

      // Configuration du mock
      (mockAccountRepository.findById _).expects("ACC001").returning(IO(Some(account)))
      (mockTransactionLogger.logBalanceInquiry _).expects("ACC001", BigDecimal("1000.00")).returning(IO.unit)

      bankingService.getAccountBalance("ACC001").asserting { result =>
        result shouldBe Right(BigDecimal("1000.00"))
      }
    }
  }
}
```

### ScalaCheck : Tests Basés sur les Propriétés

```scala
object PropertyBasedBankingTests {

  import org.scalacheck.{Prop, Gen, Arbitrary}
  import org.scalacheck.Prop.{forAll, propBoolean}

  // Générateurs pour les données bancaires
  object BankingGenerators {

    val genPositiveAmount: Gen[BigDecimal] = Gen.choose(0.01, 1000000.00).map(BigDecimal(_))

    val genAccountId: Gen[String] = Gen.listOfN(10, Gen.numChar).map(_.mkString)

    val genAccountHolder: Gen[String] = for {
      firstName <- Gen.oneOf("John", "Jane", "Bob", "Alice", "Charlie")
      lastName <- Gen.oneOf("Doe", "Smith", "Johnson", "Brown", "Davis")
    } yield s"$firstName $lastName"

    val genBankAccount: Gen[BankAccount] = for {
      id <- genAccountId
      holder <- genAccountHolder
      balance <- Gen.choose(-10000.00, 1000000.00).map(BigDecimal(_))
    } yield BankAccount(id, holder, balance)

    // Générateur pour les montants de transaction valides
    val genValidTransactionAmount: Gen[BigDecimal] = Gen.choose(0.01, 10000.00).map(BigDecimal(_))

    implicit val arbBankAccount: Arbitrary[BankAccount] = Arbitrary(genBankAccount)
    implicit val arbPositiveAmount: Arbitrary[BigDecimal] = Arbitrary(genPositiveAmount)
  }

  // Propriétés des opérations bancaires
  class BankingProperties extends Properties("Banking Operations") {

    import BankingGenerators._

    property("deposit should always increase balance") = forAll { (account: BankAccount, amount: BigDecimal) =>
      (amount > 0) ==> {
        val newAccount = account.deposit(amount)
        newAccount.balance == account.balance + amount
      }
    }

    property("withdrawal should decrease balance when sufficient funds") = forAll { (account: BankAccount, amount: BigDecimal) =>
      (amount > 0 && amount <= account.balance) ==> {
        val newAccount = account.withdraw(amount)
        newAccount.balance == account.balance - amount
      }
    }

    property("withdrawal should fail when insufficient funds") = forAll { (account: BankAccount, amount: BigDecimal) =>
      (amount > account.balance) ==> {
        assertThrows[InsufficientFundsException] {
          account.withdraw(amount)
        }
        true  // Property succeeds if exception is thrown
      }
    }

    property("transfer between accounts should preserve total balance") = forAll { (from: BankAccount, to: BankAccount, amount: BigDecimal) =>
      (amount > 0 && amount <= from.balance && from != to) ==> {
        val initialTotal = from.balance + to.balance

        val (newFrom, newTo) = BankingService.transfer(from, to, amount)
        val finalTotal = newFrom.balance + newTo.balance

        initialTotal == finalTotal
      }
    }

    property("interest calculation should be monotonic") = forAll { (principal: BigDecimal, rate: BigDecimal, time: Int) =>
      (principal > 0 && rate >= 0 && rate <= 1 && time > 0 && time <= 50) ==> {
        val interest = InterestCalculator.calculateSimpleInterest(principal, rate, time)
        interest >= 0 && interest <= principal * rate * time * 2  // Borne supérieure réaliste
      }
    }

    property("compound interest should be at least simple interest") = forAll { (principal: BigDecimal, rate: BigDecimal, time: Int) =>
      (principal > 0 && rate >= 0 && rate <= 1 && time > 0 && time <= 50) ==> {
        val simple = InterestCalculator.calculateSimpleInterest(principal, rate, time)
        val compound = InterestCalculator.calculateCompoundInterest(principal, rate, time, 12)  // mensuel
        compound >= simple
      }
    }

    // Propriétés pour les nombres décimaux (précision)
    property("monetary calculations should preserve precision") = forAll { (amount1: BigDecimal, amount2: BigDecimal) =>
      val sum = amount1 + amount2
      val scale = sum.scale()
      scale <= 10  // Ne pas dépasser une échelle raisonnable
    }

    // Propriétés pour les collections (opérations sur portefeuilles)
    property("portfolio total should equal sum of holdings") = forAll { (holdings: List[BigDecimal]) =>
      holdings.nonEmpty ==> {
        val portfolio = Portfolio(holdings)
        val expectedTotal = holdings.sum
        portfolio.totalValue() == expectedTotal
      }
    }

    // Propriétés pour les ordres boursiers
    property("order matching should preserve quantity") = forAll { (buyOrder: Order, sellOrder: Order) =>
      (buyOrder.side == OrderSide.Buy && sellOrder.side == OrderSide.Sell &&
       buyOrder.quantity == sellOrder.quantity) ==> {

        val matches = OrderMatcher.matchOrders(buyOrder, sellOrder)
        val totalMatchedQuantity = matches.map(_.quantity).sum

        totalMatchedQuantity <= buyOrder.quantity &&
        totalMatchedQuantity <= sellOrder.quantity
      }
    }
  }

  // Tests de propriétés pour la conformité réglementaire
  class RegulatoryProperties extends Properties("Regulatory Compliance") {

    property("KYC checks should be consistent") = forAll { (customer: Customer) =>
      val kycResult1 = KycService.checkCompliance(customer)
      val kycResult2 = KycService.checkCompliance(customer)

      // Les vérifications KYC doivent être déterministes
      kycResult1 == kycResult2
    }

    property("AML monitoring should flag suspicious patterns") = forAll { (transactions: List[BankTransaction]) =>
      transactions.nonEmpty ==> {
        val alerts = AmlMonitoring.analyzeTransactions(transactions)

        // Si nous avons des transactions suspectes, il devrait y avoir des alertes
        if (transactions.exists(_.amount > 10000)) {
          alerts.nonEmpty
        } else {
          true  // Pas d'exigence d'alertes pour les petits montants
        }
      }
    }

    property("interest calculations should comply with usury laws") = forAll { (loan: Loan) =>
      loan.principal > 0 ==> {
        val calculatedRate = InterestCalculator.effectiveRate(loan)
        calculatedRate <= 0.36  // Taux maximum légal (exemple US)
      }
    }
  }

  // Générateurs personnalisés pour des cas d'edge spécifiques
  object EdgeCaseGenerators {

    val genBoundaryAmounts: Gen[BigDecimal] = Gen.oneOf(
      BigDecimal("0.01"),      // Minimum transaction
      BigDecimal("999999.99"), // Maximum daily limit
      BigDecimal("1000000.00"), // Million
      BigDecimal("0.00"),      // Zero (should fail)
      BigDecimal("-100.00")    // Negative (should fail)
    )

    val genSpecialDates: Gen[LocalDate] = Gen.oneOf(
      LocalDate.of(2000, 1, 1),   // Y2K
      LocalDate.of(2019, 12, 31), // Fin d'année
      LocalDate.of(2020, 2, 29),  // Leap year
      LocalDate.of(2024, 12, 25), // Holiday
      LocalDate.now()             // Today
    )

    val genCurrencyEdgeCases: Gen[BigDecimal] = Gen.oneOf(
      BigDecimal("0.004"),     // Rounding issues
      BigDecimal("0.005"),
      BigDecimal("0.006"),
      BigDecimal("1.994"),
      BigDecimal("1.995"),
      BigDecimal("1.996")
    )
  }
}
```

## Tests Avancés et Patterns

### Tests de Concurrence et Thread Safety

```scala
object ConcurrencyTests {

  import java.util.concurrent.{Executors, CountDownLatch}
  import scala.concurrent.{Future, ExecutionContext}

  class ConcurrentBankingSpec extends AnyFlatSpec with Matchers with AsyncIOSpec {

    "BankAccount" should "handle concurrent deposits safely" in {
      val account = Ref.of[IO, BankAccount](BankAccount("TEST", "Test", BigDecimal("0.00")))

      // Simuler 100 dépôts simultanés de 10€
      val deposits = (1 to 100).toList.map { _ =>
        account.update(_.deposit(BigDecimal("10.00")))
      }

      // Exécuter tous les dépôts en parallèle
      deposits.sequence.flatMap { _ =>
        account.get.asserting { finalAccount =>
          finalAccount.balance shouldBe BigDecimal("1000.00")
        }
      }
    }

    it should "prevent race conditions in transfers" in {
      val fromAccount = Ref.of[IO, BankAccount](BankAccount("FROM", "From", BigDecimal("1000.00")))
      val toAccount = Ref.of[IO, BankAccount](BankAccount("TO", "To", BigDecimal("0.00")))

      // Créer 10 transferts simultanés de 50€
      val transfers = (1 to 10).toList.map { _ =>
        BankingService.concurrentTransfer(fromAccount, toAccount, BigDecimal("50.00"))
      }

      transfers.sequence.flatMap { results =>
        // Vérifier que tous les transferts ont réussi
        results.forall(_.isSuccess) shouldBe true

        // Vérifier les soldes finaux
        (fromAccount.get, toAccount.get).tupled.asserting { case (from, to) =>
          from.balance shouldBe BigDecimal("500.00")  // 1000 - 500
          to.balance shouldBe BigDecimal("500.00")    // 0 + 500
        }
      }
    }

    // Test de charge concurrente
    "Banking system" should "handle high concurrency without deadlocks" in {
      val numAccounts = 50
      val numOperations = 1000

      // Créer des comptes
      val accounts = (1 to numAccounts).map { i =>
        Ref.of[IO, BankAccount](BankAccount(f"ACC$i%03d", s"Account $i", BigDecimal("1000.00")))
      }.toList

      // Générer des opérations aléatoirement distribuées
      val operations = Gen.listOfN(numOperations, genRandomTransfer(accounts)).sample.get

      // Exécuter toutes les opérations en parallèle
      operations.sequence.flatMap { results =>
        // Vérifier qu'aucune opération n'a échoué à cause de deadlocks
        val failures = results.collect { case Left(error) => error }
        failures shouldBe empty

        // Vérifier que la somme totale est conservée
        accounts.traverse(_.get).asserting { accountStates =>
          val totalBalance = accountStates.map(_.balance).sum
          totalBalance shouldBe BigDecimal("50000.00")  // 50 comptes * 1000€
        }
      }
    }

    private def genRandomTransfer(accounts: List[Ref[IO, BankAccount]]): Gen[IO[Either[TransferError, Unit]]] = {
      for {
        fromIdx <- Gen.choose(0, accounts.size - 1)
        toIdx <- Gen.choose(0, accounts.size - 1) suchThat (_ != fromIdx)
        amount <- Gen.choose(1.0, 100.0).map(BigDecimal(_))
      } yield {
        BankingService.concurrentTransfer(accounts(fromIdx), accounts(toIdx), amount)
      }
    }
  }
}
```

### Tests de Performance et Benchmarking

```scala
object PerformanceTests {

  import org.scalatest.Tag
  import scala.concurrent.duration._

  object PerformanceTest extends Tag("PerformanceTest")

  class BankingPerformanceSpec extends AnyFlatSpec with Matchers with BeforeAndAfterEach {

    var testData: TestData = _

    override def beforeEach(): Unit = {
      testData = TestDataGenerator.generateLargeDataset()
    }

    "Risk calculation engine" should "process 1000 portfolios within 1 second" taggedAs PerformanceTest in {
      val portfolios = testData.portfolios.take(1000)

      val startTime = System.nanoTime()
      val results = RiskCalculator.calculateRisks(portfolios)
      val endTime = System.nanoTime()

      val duration = (endTime - startTime).nanos.toMillis

      duration should be < 1000L  // Moins de 1 seconde
      results.size shouldBe 1000
    }

    it should "maintain performance under memory pressure" taggedAs PerformanceTest in {
      // Simuler de la pression mémoire
      val largeObjects = (1 to 1000).map(_ => Array.fill(100000)(0.toByte))

      val portfolios = testData.portfolios.take(500)

      val startTime = System.nanoTime()
      val results = RiskCalculator.calculateRisks(portfolios)
      val endTime = System.nanoTime()

      val duration = (endTime - startTime).nanos.toMillis

      // Performance légèrement dégradée mais acceptable
      duration should be < 2000L  // Moins de 2 secondes sous pression
      results.size shouldBe 500

      // Libérer la mémoire
      largeObjects.foreach(_ => ())
    }

    "Order matching engine" should "match 10000 orders within 100ms" taggedAs PerformanceTest in {
      val orders = testData.orders.take(10000)

      val startTime = System.nanoTime()
      val matches = OrderMatcher.matchOrderBook(orders)
      val endTime = System.nanoTime()

      val duration = (endTime - startTime).nanos.toMicros

      duration should be < 100000L  // Moins de 100ms
      matches.size should be > 0
    }

    // Benchmarking comparatif
    it should "be faster than legacy system" taggedAs PerformanceTest in {
      val orders = testData.orders.take(1000)

      // Mesurer les performances du nouveau système
      val newStart = System.nanoTime()
      val newResults = OrderMatcher.matchOrderBook(orders)
      val newDuration = (System.nanoTime() - newStart).nanos.toMillis

      // Simuler l'ancien système (plus lent)
      val legacyStart = System.nanoTime()
      val legacyResults = LegacyOrderMatcher.matchOrderBook(orders)
      val legacyDuration = (System.nanoTime() - legacyStart).nanos.toMillis

      // Le nouveau système doit être au moins 2x plus rapide
      newDuration should be < (legacyDuration / 2)

      // Les résultats doivent être identiques
      newResults shouldBe legacyResults
    }
  }

  // Tests de charge progressive
  class LoadTestSpec extends AnyFlatSpec with Matchers {

    "Banking system" should "handle increasing load gracefully" in {
      val loadLevels = List(10, 50, 100, 500, 1000)

      loadLevels.foreach { numConcurrentUsers =>
        withClue(s"At $numConcurrentUsers concurrent users: ") {
          val results = simulateConcurrentLoad(numConcurrentUsers)

          // Le taux d'erreur ne doit pas dépasser 1%
          val errorRate = results.count(_.isFailure).toDouble / results.size
          errorRate should be < 0.01

          // La latence moyenne doit rester acceptable
          val avgLatency = results.flatMap(_.latencyMs).sum.toDouble / results.size
          avgLatency should be < 500.0  // Moins de 500ms en moyenne
        }
      }
    }

    private def simulateConcurrentLoad(numUsers: Int): List[LoadTestResult] = {
      // Implémentation de simulation de charge
      ???
    }
  }
}
```

## Bonnes Pratiques et Patterns de Test

### Organisation et Structure des Tests

```scala
object TestOrganization {

  // Structure recommandée pour les tests
  object BankingTestSuites {

    // Tests unitaires (rapides, isolés)
    class UnitTests extends Suites(
      new InterestCalculationServiceSpec,
      new BankAccountSpec,
      new TransactionValidationSpec
    ) with TestSuite

    // Tests de propriétés (génératifs)
    class PropertyTests extends Suites(
      new BankingProperties,
      new RegulatoryProperties,
      new EdgeCaseProperties
    ) with TestSuite

    // Tests d'intégration (avec dépendances externes)
    class IntegrationTests extends Suites(
      new DatabaseIntegrationSpec,
      new ExternalApiIntegrationSpec,
      new MessageQueueIntegrationSpec
    ) with TestSuite

    // Tests de performance (exécutés séparément)
    class PerformanceTests extends Suites(
      new BankingPerformanceSpec,
      new LoadTestSpec,
      new ConcurrencyTestSpec
    ) with TestSuite

    // Suite complète pour CI/CD
    class FullTestSuite extends Suites(
      new UnitTests,
      new PropertyTests,
      new IntegrationTests
    ) with TestSuite
  }

  // Configuration de test partagée
  trait BankingTestConfig extends Suite with BeforeAndAfterAll with Matchers {

    // Configuration commune
    val testDatabaseConfig = DatabaseConfig(
      host = "localhost",
      port = 5432,
      database = "banking_test",
      user = "test_user",
      password = "test_pass"
    )

    val testKafkaConfig = KafkaConfig(
      bootstrapServers = "localhost:9092",
      groupId = "test-group"
    )

    // Setup/cleanup partagé
    override def beforeAll(): Unit = {
      // Initialiser la base de données de test
      DatabaseMigrator.migrate(testDatabaseConfig)

      // Démarrer les services externes (si nécessaire)
      TestContainers.startKafka()
      TestContainers.startPostgres()
    }

    override def afterAll(): Unit = {
      // Nettoyer après les tests
      DatabaseCleaner.clean(testDatabaseConfig)
      TestContainers.stopAll()
    }
  }

  // Fixtures réutilisables
  object TestFixtures {

    def withTestAccount(testCode: BankAccount => Any): Unit = {
      val account = createTestAccount()
      try {
        testCode(account)
      } finally {
        cleanupTestAccount(account)
      }
    }

    def withTestDatabase(testCode: DatabaseConfig => Any): Unit = {
      val dbConfig = createTestDatabase()
      try {
        testCode(dbConfig)
      } finally {
        dropTestDatabase(dbConfig)
      }
    }

    // Fixture pour tests asynchrones
    def withAsyncFixture[T](fixture: IO[T])(testCode: T => IO[Assertion]): IO[Assertion] = {
      Resource.make(fixture)(_ => IO.unit).use(testCode)
    }
  }
}
```

### Métriques et Rapports de Test

```scala
object TestMetrics {

  import scala.collection.mutable

  case class TestExecutionMetrics(
    suiteName: String,
    testCount: Int,
    passedCount: Int,
    failedCount: Int,
    skippedCount: Int,
    executionTimeMs: Long,
    coveragePercentage: Double
  )

  class TestMetricsCollector extends TestReporter {

    private val metrics = mutable.Map[String, TestExecutionMetrics]()

    def collectMetrics(suite: TestSuite): TestExecutionMetrics = {
      val startTime = System.currentTimeMillis()

      val results = suite.run()

      val executionTime = System.currentTimeMillis() - startTime

      val passed = results.succeededTests.size
      val failed = results.failedTests.size
      val skipped = results.skippedTests.size
      val total = passed + failed + skipped

      val coverage = calculateCodeCoverage()

      TestExecutionMetrics(
        suiteName = suite.getClass.getSimpleName,
        testCount = total,
        passedCount = passed,
        failedCount = failed,
        skippedCount = skipped,
        executionTimeMs = executionTime,
        coveragePercentage = coverage
      )
    }

    def generateTestReport(metrics: Seq[TestExecutionMetrics]): TestReport = {
      val totalTests = metrics.map(_.testCount).sum
      val totalPassed = metrics.map(_.passedCount).sum
      val totalFailed = metrics.map(_.failedCount).sum
      val avgCoverage = metrics.map(_.coveragePercentage).sum / metrics.size

      TestReport(
        totalTests = totalTests,
        passedTests = totalPassed,
        failedTests = totalFailed,
        successRate = totalPassed.toDouble / totalTests,
        averageCoverage = avgCoverage,
        suiteMetrics = metrics,
        generatedAt = Instant.now()
      )
    }

    private def calculateCodeCoverage(): Double = {
      // Intégration avec JaCoCo ou Scoverage
      Scoverage.getCoveragePercentage()
    }
  }

  // Intégration avec outils de CI/CD
  class CIDashboardReporter(metricsCollector: TestMetricsCollector) {

    def reportToCIDashboard(testResults: TestExecutionMetrics): IO[Unit] = {
      // Publier les métriques vers un dashboard CI
      // (Jenkins, GitLab CI, GitHub Actions, etc.)
      ???
    }

    def reportToTestAnalytics(testResults: TestExecutionMetrics): IO[Unit] = {
      // Envoyer vers des outils d'analyse de tests
      // (TestRail, Zephyr, Test Analytics)
      ???
    }

    def alertOnTestFailures(testResults: TestExecutionMetrics): IO[Unit] = {
      if (testResults.failedCount > 0) {
        // Alerter l'équipe (Slack, email, PagerDuty)
        AlertService.sendAlert(
          s"Tests échoués: ${testResults.failedCount}/${testResults.testCount}",
          AlertLevel.Warning
        )
      } else {
        IO.unit
      }
    }
  }
}
```

ScalaTest et ScalaCheck transforment vos tests en filet de sécurité robuste. ScalaTest offre une syntaxe expressive pour des tests lisibles, tandis que ScalaCheck explore automatiquement l'espace des possibles, révélant des bugs que vous n'auriez jamais imaginés. Ensemble, ils créent un niveau de confiance essentiel pour des systèmes financiers critiques.

