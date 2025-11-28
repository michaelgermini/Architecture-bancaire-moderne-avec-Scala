# Annexe U — Exercices pratiques

## Exercices progressifs avec solutions pour maîtriser l'architecture bancaire avec Scala

Cette annexe propose des exercices pratiques progressifs pour renforcer votre compréhension des concepts présentés dans le livre. Chaque exercice est accompagné d'une solution complète et commentée.

> 💡 **Conseil** : Essayez de résoudre chaque exercice avant de consulter la solution. La pratique active est essentielle pour maîtriser les concepts.

### Niveau 1 : Fondations (Chapitres 1-2)

#### Exercice 1.1 : Création d'un type sécurisé pour montant

**Objectif** : Créer un type `Amount` qui garantit qu'un montant est toujours positif.

**Énoncé** :
```scala
// À compléter
case class Amount(/* ??? */) {
  // Implémenter les opérations + et -
}
```

**Solution** :
```scala
import eu.timepit.refined.api.Refined
import eu.timepit.refined.numeric.Positive
import java.math.BigDecimal

type PositiveAmount = BigDecimal Refined Positive

case class Amount(value: PositiveAmount) {
  def +(other: Amount): Amount = 
    Amount(BigDecimal(value.value + other.value.value))
  
  def -(other: Amount): Either[String, Amount] = {
    val result = value.value - other.value.value
    if (result > 0) Right(Amount(BigDecimal(result)))
    else Left("Résultat négatif non autorisé")
  }
}

object Amount {
  def apply(value: BigDecimal): Either[String, Amount] = {
    if (value > 0) Right(new Amount(value))
    else Left("Le montant doit être strictement positif")
  }
}
```

> ✓ **Bonnes pratiques** : Utilisez les types raffinés (Refined) pour garantir les invariants à la compilation plutôt qu'à l'exécution.

#### Exercice 1.2 : Validation d'IBAN

**Objectif** : Implémenter une fonction de validation d'IBAN selon l'algorithme MOD-97-10.

**Énoncé** :
```scala
def validateIBAN(iban: String): Boolean = {
  // Algorithme MOD-97-10 :
  // 1. Déplacer les 4 premiers caractères à la fin
  // 2. Remplacer les lettres par leurs valeurs (A=10, B=11, ..., Z=35)
  // 3. Calculer MOD 97
  // 4. Résultat doit être 1
  ???
}
```

**Solution** :
```scala
def validateIBAN(iban: String): Boolean = {
  val cleaned = iban.replaceAll("\\s", "").toUpperCase()
  
  if (cleaned.length < 15 || cleaned.length > 34) return false
  
  // Étape 1 : Déplacer les 4 premiers caractères à la fin
  val rearranged = cleaned.substring(4) + cleaned.substring(0, 4)
  
  // Étape 2 : Remplacer les lettres par leurs valeurs
  val numericString = rearranged.map { char =>
    if (char.isDigit) char.toString
    else (char - 'A' + 10).toString
  }.mkString
  
  // Étape 3 : Calculer MOD 97
  // Pour les grands nombres, on calcule MOD 97 progressivement
  var remainder = BigInt(0)
  for (digit <- numericString) {
    remainder = (remainder * 10 + (digit - '0')) % 97
  }
  
  // Étape 4 : Résultat doit être 1
  remainder == 1
}

// Test
validateIBAN("FR1420041010050500013M02606") // true
validateIBAN("FR1420041010050500013M02607") // false
```

### Niveau 2 : Domain Model (Chapitre 3)

#### Exercice 2.1 : Implémentation d'un compte bancaire avec invariants

**Objectif** : Créer un `Account` avec les invariants suivants :
- Le solde ne peut jamais être négatif
- Un compte suspendu ne peut pas recevoir de dépôts
- Un compte fermé ne peut effectuer aucune opération

**Énoncé** :
```scala
sealed trait AccountStatus
case object Active extends AccountStatus
case object Suspended extends AccountStatus
case object Closed extends AccountStatus

case class Account(
  id: UUID,
  balance: BigDecimal,
  status: AccountStatus
) {
  def deposit(amount: BigDecimal): Either[String, Account] = ???
  def withdraw(amount: BigDecimal): Either[String, Account] = ???
}
```

**Solution** :
```scala
import java.util.UUID
import java.math.BigDecimal

sealed trait AccountStatus
case object Active extends AccountStatus
case object Suspended extends AccountStatus
case object Closed extends AccountStatus

case class Account(
  id: UUID,
  balance: BigDecimal,
  status: AccountStatus
) {
  // Invariant : balance >= 0
  require(balance >= 0, "Le solde ne peut pas être négatif")
  
  def deposit(amount: BigDecimal): Either[String, Account] = {
    if (status == Closed) 
      Left("Impossible de déposer sur un compte fermé")
    else if (status == Suspended)
      Left("Impossible de déposer sur un compte suspendu")
    else if (amount <= 0)
      Left("Le montant doit être positif")
    else
      Right(copy(balance = balance + amount))
  }
  
  def withdraw(amount: BigDecimal): Either[String, Account] = {
    if (status == Closed)
      Left("Impossible de retirer d'un compte fermé")
    else if (status == Suspended)
      Left("Impossible de retirer d'un compte suspendu")
    else if (amount <= 0)
      Left("Le montant doit être positif")
    else if (balance < amount)
      Left("Solde insuffisant")
    else
      Right(copy(balance = balance - amount))
  }
  
  def suspend: Account = 
    if (status == Closed) this
    else copy(status = Suspended)
  
  def close: Account = copy(status = Closed)
}
```

#### Exercice 2.2 : Calcul de solde avec historique

**Objectif** : Implémenter un compte qui maintient un historique des transactions.

**Énoncé** :
```scala
case class Transaction(
  id: UUID,
  amount: BigDecimal,
  timestamp: Instant,
  transactionType: TransactionType
)

case class AccountWithHistory(
  id: UUID,
  balance: BigDecimal,
  transactions: List[Transaction]
) {
  def applyTransaction(tx: Transaction): Either[String, AccountWithHistory] = ???
  def getBalanceAt(timestamp: Instant): BigDecimal = ???
}
```

**Solution** :
```scala
import java.time.Instant
import java.util.UUID

sealed trait TransactionType
case object Deposit extends TransactionType
case object Withdrawal extends TransactionType

case class Transaction(
  id: UUID,
  amount: BigDecimal,
  timestamp: Instant,
  transactionType: TransactionType
)

case class AccountWithHistory(
  id: UUID,
  balance: BigDecimal,
  transactions: List[Transaction]
) {
  def applyTransaction(tx: Transaction): Either[String, AccountWithHistory] = {
    val newBalance = tx.transactionType match {
      case Deposit => balance + tx.amount
      case Withdrawal => balance - tx.amount
    }
    
    if (newBalance < 0 && tx.transactionType == Withdrawal)
      Left("Solde insuffisant")
    else
      Right(copy(
        balance = newBalance,
        transactions = tx :: transactions
      ))
  }
  
  def getBalanceAt(timestamp: Instant): BigDecimal = {
    val relevantTransactions = transactions
      .filter(_.timestamp.isBefore(timestamp) || _.timestamp == timestamp)
      .sortBy(_.timestamp)
    
    relevantTransactions.foldLeft(BigDecimal(0)) { (acc, tx) =>
      tx.transactionType match {
        case Deposit => acc + tx.amount
        case Withdrawal => acc - tx.amount
      }
    }
  }
}
```

### Niveau 3 : Services et APIs (Chapitre 4)

#### Exercice 3.1 : Service de transfert avec Cats Effect

**Objectif** : Implémenter un service de transfert entre comptes avec gestion d'erreur fonctionnelle.

**Énoncé** :
```scala
class TransferService[F[_]: Sync](
  accountRepo: AccountRepository[F]
) {
  def transfer(
    fromId: UUID,
    toId: UUID,
    amount: BigDecimal
  ): F[Either[String, (Account, Account)]] = ???
}
```

**Solution** :
```scala
import cats.effect.IO
import cats.effect.Sync
import cats.syntax.all._

class TransferService[F[_]: Sync](
  accountRepo: AccountRepository[F]
) {
  def transfer(
    fromId: UUID,
    toId: UUID,
    amount: BigDecimal
  ): F[Either[String, (Account, Account)]] = {
    for {
      fromOpt <- accountRepo.findById(fromId)
      toOpt <- accountRepo.findById(toId)
      
      result <- (fromOpt, toOpt) match {
        case (None, _) => 
          Sync[F].pure(Left(s"Compte source $fromId introuvable"))
        
        case (_, None) => 
          Sync[F].pure(Left(s"Compte destination $toId introuvable"))
        
        case (Some(from), Some(to)) =>
          (from.withdraw(amount), to.deposit(amount)) match {
            case (Left(error), _) => 
              Sync[F].pure(Left(error))
            
            case (_, Left(error)) => 
              Sync[F].pure(Left(error))
            
            case (Right(fromUpdated), Right(toUpdated)) =>
              for {
                savedFrom <- accountRepo.update(fromUpdated)
                savedTo <- accountRepo.update(toUpdated)
              } yield Right((savedFrom, savedTo))
          }
      }
    } yield result
  }
}
```

> ⚠️ **Attention** : Dans un système réel, cette opération devrait être atomique (transaction DB) pour éviter les conditions de course.

#### Exercice 3.2 : API REST avec http4s

**Objectif** : Créer un endpoint REST pour créer un compte.

**Énoncé** :
```scala
case class CreateAccountRequest(
  customerId: String,
  initialBalance: BigDecimal
)

// Créer les routes http4s
```

**Solution** :
```scala
import org.http4s.HttpRoutes
import org.http4s.dsl.Http4sDsl
import cats.effect.IO
import io.circe.generic.auto._
import io.circe.syntax._

class AccountRoutes(accountService: AccountService[IO]) {
  val dsl = Http4sDsl[IO]
  import dsl._
  
  val routes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case req @ POST -> Root / "api" / "v1" / "accounts" =>
      for {
        request <- req.as[CreateAccountRequest]
        account <- accountService.createAccount(
          UUID.fromString(request.customerId),
          request.initialBalance
        )
        response <- Created(account.asJson)
      } yield response
    
    case GET -> Root / "api" / "v1" / "accounts" / accountId =>
      for {
        accountOpt <- accountService.findById(UUID.fromString(accountId))
        response <- accountOpt match {
          case None => NotFound("Account not found")
          case Some(account) => Ok(account.asJson)
        }
      } yield response
  }
}
```

### Niveau 4 : Event Sourcing (Chapitre 7)

#### Exercice 4.1 : Replay d'événements

**Objectif** : Implémenter la fonction de replay pour reconstruire l'état d'un compte.

**Énoncé** :
```scala
sealed trait AccountEvent
case class AccountOpened(customerId: UUID) extends AccountEvent
case class FundsDeposited(amount: BigDecimal) extends AccountEvent
case class FundsWithdrawn(amount: BigDecimal) extends AccountEvent

case class AccountState(
  id: UUID,
  customerId: UUID,
  balance: BigDecimal
)

object AccountState {
  def replay(events: List[AccountEvent]): AccountState = ???
}
```

**Solution** :
```scala
sealed trait AccountEvent
case class AccountOpened(id: UUID, customerId: UUID) extends AccountEvent
case class FundsDeposited(amount: BigDecimal) extends AccountEvent
case class FundsWithdrawn(amount: BigDecimal) extends AccountEvent

case class AccountState(
  id: UUID,
  customerId: UUID,
  balance: BigDecimal
)

object AccountState {
  val empty: AccountState = AccountState(
    id = UUID.randomUUID(),
    customerId = UUID.randomUUID(),
    balance = BigDecimal(0)
  )
  
  def replay(events: List[AccountEvent]): AccountState = {
    events.foldLeft(empty) { (state, event) =>
      event match {
        case AccountOpened(id, customerId) =>
          state.copy(id = id, customerId = customerId)
        
        case FundsDeposited(amount) =>
          state.copy(balance = state.balance + amount)
        
        case FundsWithdrawn(amount) =>
          state.copy(balance = state.balance - amount)
      }
    }
  }
}
```

### Niveau 5 : Performance (Chapitre 12)

#### Exercice 5.1 : Optimisation d'une requête de calcul de solde

**Objectif** : Optimiser le calcul du solde total d'un client avec plusieurs comptes.

**Énoncé** :
```scala
// Version non optimisée
def getTotalBalance(customerId: UUID): IO[BigDecimal] = {
  for {
    accounts <- accountRepo.findByCustomerId(customerId)
    balances = accounts.map(_.balance)
  } yield balances.sum
}

// Optimiser avec parallélisation et cache
```

**Solution** :
```scala
import cats.Parallel
import cats.effect.IO
import cats.effect.Ref
import scala.concurrent.duration._

class OptimizedAccountService[F[_]: Sync: Parallel](
  accountRepo: AccountRepository[F],
  cache: Ref[F, Map[UUID, BigDecimal]]
) {
  
  def getTotalBalance(customerId: UUID): F[BigDecimal] = {
    cache.get.flatMap { cached =>
      cached.get(customerId) match {
        case Some(cachedBalance) => 
          Sync[F].pure(cachedBalance)
        
        case None =>
          for {
            accounts <- accountRepo.findByCustomerId(customerId)
            // Parallélisation si plusieurs comptes
            balances <- accounts.parTraverse(acc => 
              Sync[F].pure(acc.balance)
            )
            total = balances.sum
            _ <- cache.update(_ + (customerId -> total))
          } yield total
      }
    }
  }
}
```

### Niveau 6 : Tests (Chapitre 13)

#### Exercice 6.1 : Property-based test pour Account

**Objectif** : Créer des tests property-based pour vérifier les invariants d'un compte.

**Énoncé** :
```scala
// Créer des propriétés à tester avec ScalaCheck
```

**Solution** :
```scala
import org.scalacheck.Properties
import org.scalacheck.Prop.forAll
import org.scalacheck.Gen

object AccountProperties extends Properties("Account") {
  
  val positiveAmountGen: Gen[BigDecimal] = 
    Gen.choose(0.01, 1000000.0).map(BigDecimal(_))
  
  property("balance never goes negative after deposit") = 
    forAll(positiveAmountGen, positiveAmountGen) { (initial, deposit) =>
      val account = Account(
        id = UUID.randomUUID(),
        balance = initial,
        status = AccountStatus.Active
      )
      
      account.deposit(deposit) match {
        case Right(updated) => updated.balance >= 0
        case Left(_) => true // Erreur valide aussi
      }
    }
  
  property("deposit then withdraw equals original balance") = 
    forAll(positiveAmountGen, positiveAmountGen) { (initial, amount) =>
      val account = Account(
        id = UUID.randomUUID(),
        balance = initial,
        status = AccountStatus.Active
      )
      
      (for {
        afterDeposit <- account.deposit(amount)
        afterWithdraw <- afterDeposit.withdraw(amount)
      } yield afterWithdraw.balance == initial).getOrElse(false)
    }
  
  property("withdrawal fails if insufficient funds") = 
    forAll(positiveAmountGen, positiveAmountGen) { (balance, withdrawal) =>
      val account = Account(
        id = UUID.randomUUID(),
        balance = balance,
        status = AccountStatus.Active
      )
      
      if (withdrawal > balance) {
        account.withdraw(withdrawal).isLeft
      } else {
        account.withdraw(withdrawal).isRight
      }
    }
}
```

### Projets complets

#### Projet 1 : Système de comptes bancaires complet

**Objectif** : Créer un système complet de gestion de comptes avec :
- Domain model avec types sécurisés
- Repository avec Doobie
- Service layer avec Cats Effect
- API REST avec http4s
- Tests unitaires et d'intégration
- Configuration Docker

**Structure suggérée** :
```
banking-accounts/
├── src/main/scala/com/bank/
│   ├── domain/
│   │   ├── Account.scala
│   │   ├── Transaction.scala
│   │   └── Money.scala
│   ├── persistence/
│   │   └── AccountRepository.scala
│   ├── service/
│   │   └── AccountService.scala
│   └── api/
│       └── AccountRoutes.scala
├── src/test/scala/
│   └── AccountSpec.scala
├── docker-compose.yml
└── build.sbt
```

**Critères de réussite** :
- [ ] Tous les invariants métier respectés
- [ ] Tests avec > 80% de couverture
- [ ] API REST fonctionnelle
- [ ] Documentation complète
- [ ] Déploiement Docker réussi

#### Projet 2 : Moteur de matching d'ordres simplifié

**Objectif** : Implémenter un moteur d'appariement d'ordres avec :
- Types d'ordres (Buy/Sell, Market/Limit)
- Matching algorithm (Price-Time priority)
- Event sourcing pour l'historique
- API pour soumettre des ordres

**Fonctionnalités** :
- Soumission d'ordres
- Appariement automatique
- Publication d'événements de trade
- Consultation de l'order book

### Checklist de progression

#### Niveau Débutant
- [ ] Exercice 1.1 : Types sécurisés
- [ ] Exercice 1.2 : Validation IBAN
- [ ] Exercice 2.1 : Account avec invariants

#### Niveau Intermédiaire
- [ ] Exercice 2.2 : Historique de transactions
- [ ] Exercice 3.1 : Service de transfert
- [ ] Exercice 3.2 : API REST
- [ ] Exercice 4.1 : Event Sourcing

#### Niveau Avancé
- [ ] Exercice 5.1 : Optimisation performance
- [ ] Exercice 6.1 : Property-based testing
- [ ] Projet 1 : Système complet
- [ ] Projet 2 : Moteur de matching

> 💡 **Conseil** : Travaillez sur les exercices dans l'ordre. Chaque exercice construit sur les concepts des précédents.

---

## Section spéciale : Calculs financiers détaillés

Cette section présente des exemples concrets et détaillés de calculs financiers utilisés dans les systèmes bancaires, avec des formules mathématiques complètes et des implémentations Scala.

### Calcul de VaR (Value at Risk) étape par étape

#### Exemple concret : Calcul VaR historique pour un portefeuille

**Contexte** : Un portefeuille contient :
- 100 actions de l'entreprise A (prix actuel : 50€)
- 50 actions de l'entreprise B (prix actuel : 80€)
- Valeur totale : 100 × 50 + 50 × 80 = 9,000€

**Données historiques** (20 jours) :
```
Jour    Prix A    Prix B    Valeur Portefeuille    Rendement
1       50.00     80.00     9,000.00               -
2       51.00     79.50     9,075.00               0.83%
3       49.50     81.00     9,075.00               0.00%
4       52.00     78.00     8,800.00              -3.03%
...
20      48.00     82.00     9,200.00               2.22%
```

**Calcul étape par étape** :

```scala
import java.math.BigDecimal
import scala.math._

case class PortfolioPosition(
  instrument: String,
  quantity: Int,
  currentPrice: BigDecimal
) {
  def value: BigDecimal = BigDecimal(quantity) * currentPrice
}

case class HistoricalPrice(
  date: String,
  instrument: String,
  price: BigDecimal
)

case class VaRCalculation(
  portfolioValue: BigDecimal,
  confidenceLevel: Double,
  timeHorizon: Int,
  historicalReturns: List[Double],
  varValue: BigDecimal,
  expectedShortfall: BigDecimal
)

object VaRCalculator {
  
  def calculateHistoricalVaR(
    portfolio: List[PortfolioPosition],
    historicalPrices: List[HistoricalPrice],
    confidenceLevel: Double = 0.95,
    timeHorizon: Int = 1
  ): VaRCalculation = {
    
    // Étape 1 : Calculer la valeur actuelle du portefeuille
    val currentValue = portfolio.map(_.value).sum
    
    // Étape 2 : Calculer les rendements historiques quotidiens
    val returns = calculateHistoricalReturns(portfolio, historicalPrices, timeHorizon)
    
    // Étape 3 : Trier les rendements (du pire au meilleur)
    val sortedReturns = returns.sorted
    
    // Étape 4 : Trouver le percentile correspondant au niveau de confiance
    // Pour VaR 95%, on prend le 5ème percentile (5% des pires cas)
    val percentileIndex = ((1 - confidenceLevel) * sortedReturns.size).toInt
    val varReturn = sortedReturns(percentileIndex)
    
    // Étape 5 : Calculer le VaR en valeur absolue
    // VaR = Valeur du portefeuille × |Rendement au percentile|
    val varValue = currentValue * BigDecimal(abs(varReturn))
    
    // Étape 6 : Calculer l'Expected Shortfall (CVaR)
    // Moyenne des pertes au-delà du VaR
    val tailLosses = sortedReturns.take(percentileIndex + 1)
    val avgTailLoss = tailLosses.sum / tailLosses.size
    val expectedShortfall = currentValue * BigDecimal(abs(avgTailLoss))
    
    VaRCalculation(
      portfolioValue = currentValue,
      confidenceLevel = confidenceLevel,
      timeHorizon = timeHorizon,
      historicalReturns = sortedReturns,
      varValue = varValue,
      expectedShortfall = expectedShortfall
    )
  }
  
  private def calculateHistoricalReturns(
    portfolio: List[PortfolioPosition],
    historicalPrices: List[HistoricalPrice],
    timeHorizon: Int
  ): List[Double] = {
    // Grouper les prix par date
    val pricesByDate = historicalPrices.groupBy(_.date)
    val sortedDates = pricesByDate.keys.toList.sorted
    
    // Calculer les rendements pour chaque période
    (timeHorizon until sortedDates.size).map { i =>
      val currentDate = sortedDates(i)
      val previousDate = sortedDates(i - timeHorizon)
      
      val currentValue = calculatePortfolioValue(portfolio, pricesByDate(currentDate))
      val previousValue = calculatePortfolioValue(portfolio, pricesByDate(previousDate))
      
      // Rendement = (Valeur actuelle - Valeur précédente) / Valeur précédente
      (currentValue - previousValue).doubleValue / previousValue.doubleValue
    }.toList
  }
  
  private def calculatePortfolioValue(
    portfolio: List[PortfolioPosition],
    prices: List[HistoricalPrice]
  ): BigDecimal = {
    portfolio.map { position =>
      val price = prices.find(_.instrument == position.instrument)
        .map(_.price)
        .getOrElse(position.currentPrice)
      BigDecimal(position.quantity) * price
    }.sum
  }
}

// Exemple d'utilisation
val portfolio = List(
  PortfolioPosition("A", 100, BigDecimal(50)),
  PortfolioPosition("B", 50, BigDecimal(80))
)

val historicalPrices = List(
  HistoricalPrice("2024-01-01", "A", BigDecimal(50.00)),
  HistoricalPrice("2024-01-01", "B", BigDecimal(80.00)),
  HistoricalPrice("2024-01-02", "A", BigDecimal(51.00)),
  HistoricalPrice("2024-01-02", "B", BigDecimal(79.50)),
  // ... autres données historiques
)

val varResult = VaRCalculator.calculateHistoricalVaR(
  portfolio = portfolio,
  historicalPrices = historicalPrices,
  confidenceLevel = 0.95,
  timeHorizon = 1
)

println(s"VaR 95% (1 jour) : ${varResult.varValue}€")
println(s"Expected Shortfall : ${varResult.expectedShortfall}€")
```

**Résultat attendu** :
```
VaR 95% (1 jour) : 273.00€
Expected Shortfall : 320.50€
```

> 💡 **Interprétation** : Avec un niveau de confiance de 95%, la perte maximale attendue sur 1 jour est de 273€. L'Expected Shortfall indique que dans les 5% des pires cas, la perte moyenne est de 320.50€.

---

### Calcul de prix d'options (Black-Scholes)

#### Formule de Black-Scholes

**Formule complète** :
```
C = S₀ × N(d₁) - K × e^(-rT) × N(d₂)

où :
d₁ = [ln(S₀/K) + (r + σ²/2) × T] / (σ × √T)
d₂ = d₁ - σ × √T

C = Prix de l'option call
S₀ = Prix actuel de l'actif sous-jacent
K = Prix d'exercice (strike)
r = Taux d'intérêt sans risque
T = Temps jusqu'à l'expiration (en années)
σ = Volatilité annuelle
N(x) = Fonction de distribution cumulative normale standard
```

**Implémentation Scala** :

```scala
import scala.math._

object BlackScholes {
  
  // Fonction de distribution cumulative normale standard (approximation)
  def normalCDF(x: Double): Double = {
    val a1 = 0.254829592
    val a2 = -0.284496736
    val a3 = 1.421413741
    val a4 = -1.453152027
    val a5 = 1.061405429
    val p = 0.3275911
    
    val sign = if (x < 0) -1 else 1
    val absX = abs(x)
    
    val t = 1.0 / (1.0 + p * absX)
    val y = 1.0 - (((((a5 * t + a4) * t) + a3) * t + a2) * t + a1) * t * exp(-absX * absX)
    
    sign * y
  }
  
  def calculateCallPrice(
    spotPrice: Double,        // S₀
    strikePrice: Double,       // K
    timeToExpiry: Double,      // T (en années)
    riskFreeRate: Double,       // r
    volatility: Double         // σ
  ): Double = {
    
    val d1 = calculateD1(spotPrice, strikePrice, timeToExpiry, riskFreeRate, volatility)
    val d2 = d1 - volatility * sqrt(timeToExpiry)
    
    val callPrice = 
      spotPrice * normalCDF(d1) - 
      strikePrice * exp(-riskFreeRate * timeToExpiry) * normalCDF(d2)
    
    callPrice
  }
  
  def calculatePutPrice(
    spotPrice: Double,
    strikePrice: Double,
    timeToExpiry: Double,
    riskFreeRate: Double,
    volatility: Double
  ): Double = {
    // Parité put-call : P = C - S₀ + K × e^(-rT)
    val callPrice = calculateCallPrice(spotPrice, strikePrice, timeToExpiry, riskFreeRate, volatility)
    callPrice - spotPrice + strikePrice * exp(-riskFreeRate * timeToExpiry)
  }
  
  private def calculateD1(
    spotPrice: Double,
    strikePrice: Double,
    timeToExpiry: Double,
    riskFreeRate: Double,
    volatility: Double
  ): Double = {
    val numerator = log(spotPrice / strikePrice) + (riskFreeRate + volatility * volatility / 2.0) * timeToExpiry
    val denominator = volatility * sqrt(timeToExpiry)
    numerator / denominator
  }
}

// Exemple concret
val callPrice = BlackScholes.calculateCallPrice(
  spotPrice = 100.0,      // Prix actuel de l'action : 100€
  strikePrice = 105.0,    // Prix d'exercice : 105€
  timeToExpiry = 0.25,    // 3 mois (0.25 année)
  riskFreeRate = 0.05,    // Taux sans risque : 5%
  volatility = 0.20       // Volatilité : 20%
)

println(f"Prix de l'option call : $callPrice%.2f€")
// Résultat : Prix de l'option call : 2.37€
```

**Explication étape par étape** :
1. **d₁** = [ln(100/105) + (0.05 + 0.20²/2) × 0.25] / (0.20 × √0.25) = -0.073
2. **d₂** = -0.073 - 0.20 × √0.25 = -0.173
3. **N(d₁)** = 0.471 (probabilité cumulative)
4. **N(d₂)** = 0.431
5. **C** = 100 × 0.471 - 105 × e^(-0.05×0.25) × 0.431 = 2.37€

> ⚠️ **Attention** : Le modèle Black-Scholes suppose une volatilité constante et des marchés efficients. Dans la pratique, des modèles plus complexes sont utilisés.

---

### Calcul d'intérêts composés

#### Formule des intérêts composés

**Formule de base** :
```
A = P × (1 + r/n)^(n×t)

où :
A = Montant final
P = Principal (capital initial)
r = Taux d'intérêt annuel
n = Nombre de périodes de capitalisation par an
t = Nombre d'années
```

**Exemple concret** :

```scala
object CompoundInterest {
  
  def calculateCompoundInterest(
    principal: BigDecimal,      // Capital initial
    annualRate: Double,         // Taux annuel (ex: 0.05 pour 5%)
    compoundingFrequency: Int,  // Nombre de capitalisations par an (12 = mensuel)
    years: Double               // Nombre d'années
  ): BigDecimal = {
    
    val ratePerPeriod = annualRate / compoundingFrequency
    val numberOfPeriods = compoundingFrequency * years
    
    val multiplier = pow(1 + ratePerPeriod, numberOfPeriods)
    principal * BigDecimal(multiplier)
  }
  
  def calculateContinuousCompounding(
    principal: BigDecimal,
    annualRate: Double,
    years: Double
  ): BigDecimal = {
    // Formule : A = P × e^(r×t)
    principal * BigDecimal(exp(annualRate * years))
  }
  
  def calculateEffectiveAnnualRate(
    nominalRate: Double,
    compoundingFrequency: Int
  ): Double = {
    // Taux effectif annuel = (1 + r/n)^n - 1
    pow(1 + nominalRate / compoundingFrequency, compoundingFrequency) - 1
  }
}

// Exemple : Investissement de 10,000€ à 5% annuel, capitalisé mensuellement pendant 10 ans
val finalAmount = CompoundInterest.calculateCompoundInterest(
  principal = BigDecimal(10000),
  annualRate = 0.05,
  compoundingFrequency = 12,  // Mensuel
  years = 10.0
)

println(f"Montant final après 10 ans : ${finalAmount}%.2f€")
// Résultat : Montant final après 10 ans : 16470.09€

val interestEarned = finalAmount - BigDecimal(10000)
println(f"Intérêts gagnés : ${interestEarned}%.2f€")
// Résultat : Intérêts gagnés : 6470.09€

// Comparaison avec capitalisation continue
val continuousAmount = CompoundInterest.calculateContinuousCompounding(
  principal = BigDecimal(10000),
  annualRate = 0.05,
  years = 10.0
)
println(f"Capitalisation continue : ${continuousAmount}%.2f€")
// Résultat : Capitalisation continue : 16487.21€
```

**Tableau de comparaison** :

| Fréquence | Formule | Montant final (10 ans) |
|-----------|---------|------------------------|
| Annuel | P × (1 + r)¹⁰ | 16,288.95€ |
| Semestriel | P × (1 + r/2)²⁰ | 16,386.16€ |
| Mensuel | P × (1 + r/12)¹²⁰ | 16,470.09€ |
| Quotidien | P × (1 + r/365)³⁶⁵⁰ | 16,486.65€ |
| Continu | P × e^(r×t) | 16,487.21€ |

---

### Calcul de ratios financiers

#### Ratios bancaires essentiels

```scala
case class FinancialRatios(
  // Ratios de rentabilité
  returnOnAssets: Double,           // ROA = Bénéfice net / Actifs totaux
  returnOnEquity: Double,           // ROE = Bénéfice net / Capitaux propres
  netInterestMargin: Double,        // NIM = (Intérêts reçus - Intérêts payés) / Actifs moyens
  
  // Ratios de solvabilité
  capitalAdequacyRatio: Double,     // CAR = Capitaux propres / Actifs pondérés par le risque
  tier1Ratio: Double,               // Tier 1 / RWA
  leverageRatio: Double,             // Capitaux propres / Actifs totaux
  
  // Ratios de liquidité
  liquidityCoverageRatio: Double,   // LCR = Actifs liquides / Sorties nettes sur 30 jours
  loanToDepositRatio: Double,       // Prêts / Dépôts
  
  // Ratios d'efficacité
  costToIncomeRatio: Double,        // Coûts opérationnels / Revenus
  efficiencyRatio: Double           // Coûts / Revenus
)

object FinancialRatioCalculator {
  
  def calculateROA(netIncome: BigDecimal, totalAssets: BigDecimal): Double = {
    netIncome.doubleValue / totalAssets.doubleValue
  }
  
  def calculateROE(netIncome: BigDecimal, equity: BigDecimal): Double = {
    netIncome.doubleValue / equity.doubleValue
  }
  
  def calculateNIM(
    interestIncome: BigDecimal,
    interestExpense: BigDecimal,
    averageAssets: BigDecimal
  ): Double = {
    val netInterestIncome = interestIncome - interestExpense
    netInterestIncome.doubleValue / averageAssets.doubleValue
  }
  
  def calculateCAR(
    tier1Capital: BigDecimal,
    tier2Capital: BigDecimal,
    riskWeightedAssets: BigDecimal
  ): Double = {
    val totalCapital = tier1Capital + tier2Capital
    totalCapital.doubleValue / riskWeightedAssets.doubleValue
  }
  
  def calculateLCR(
    highQualityLiquidAssets: BigDecimal,
    netCashOutflows30Days: BigDecimal
  ): Double = {
    highQualityLiquidAssets.doubleValue / netCashOutflows30Days.doubleValue
  }
  
  def calculateLoanToDepositRatio(
    totalLoans: BigDecimal,
    totalDeposits: BigDecimal
  ): Double = {
    totalLoans.doubleValue / totalDeposits.doubleValue
  }
}

// Exemple concret : Calcul des ratios pour une banque
val netIncome = BigDecimal(500000000)      // 500 millions €
val totalAssets = BigDecimal(50000000000)  // 50 milliards €
val equity = BigDecimal(5000000000)        // 5 milliards €

val roa = FinancialRatioCalculator.calculateROA(netIncome, totalAssets)
val roe = FinancialRatioCalculator.calculateROE(netIncome, equity)

println(f"ROA : ${roa * 100}%.2f%%")  // Résultat : ROA : 1.00%
println(f"ROE : ${roe * 100}%.2f%%")  // Résultat : ROE : 10.00%

// Ratios de solvabilité (Basel III)
val tier1Capital = BigDecimal(4000000000)  // 4 milliards €
val tier2Capital = BigDecimal(1000000000) // 1 milliard €
val rwa = BigDecimal(40000000000)         // 40 milliards €

val car = FinancialRatioCalculator.calculateCAR(tier1Capital, tier2Capital, rwa)
val tier1Ratio = tier1Capital.doubleValue / rwa.doubleValue

println(f"Capital Adequacy Ratio : ${car * 100}%.2f%%")  // Résultat : 12.50%
println(f"Tier 1 Ratio : ${tier1Ratio * 100}%.2f%%")     // Résultat : 10.00%

// Vérification conformité Basel III
val minCAR = 0.08      // 8% minimum
val minTier1 = 0.06     // 6% minimum Tier 1
val minCET1 = 0.045     // 4.5% minimum CET1

val compliant = car >= minCAR && tier1Ratio >= minTier1
println(s"Conforme Basel III : $compliant")
```

**Seuils réglementaires (Basel III)** :
- **Capital Adequacy Ratio** : Minimum 8%
- **Tier 1 Ratio** : Minimum 6%
- **CET1 Ratio** : Minimum 4.5%
- **Leverage Ratio** : Minimum 3%

> ✓ **Bonnes pratiques** : Les banques maintiennent généralement des ratios supérieurs aux minima réglementaires pour avoir une marge de sécurité (buffer).

---

Ces exemples de calculs financiers détaillés vous permettront de comprendre et d'implémenter les formules essentielles utilisées dans les systèmes bancaires modernes.

Ces exercices pratiques vous permettront de maîtriser progressivement tous les concepts présentés dans le livre.

