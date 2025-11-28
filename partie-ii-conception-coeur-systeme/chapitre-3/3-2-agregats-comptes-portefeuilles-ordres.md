# 3.2. Les agrégats : comptes, portefeuilles, ordres

## L'art de la modélisation : des entités aux agrégats

Imaginez une banque comme un organisme vivant : chaque compte est une cellule, chaque portefeuille un organe, et chaque transaction un flux sanguin. Les agrégats en DDD sont ces organes : des unités cohérentes qui maintiennent leurs propres invariants et garantissent l'intégrité du domaine bancaire.

Dans un système bancaire moderne, identifier et modéliser correctement les agrégats est crucial. Un agrégat mal conçu peut mener à des incohérences financières, des pertes de données, ou des violations de règles métier critiques.

### L'agrégat Compte : le cœur battant de la banque

Un compte bancaire n'est pas simplement une structure de données contenant un solde. C'est un agrégat complexe qui maintient des invariants financiers stricts :

```scala
// Agrégat racine : BankAccount
case class BankAccount(
  id: AccountId,
  clientId: ClientId,
  accountType: AccountType,
  balance: Money,
  currency: Currency,
  status: AccountStatus,
  transactions: List[Transaction],
  limits: AccountLimits,
  version: Long = 0L // Pour l'optimistic locking
) {

  // Invariant principal : le solde ne peut jamais être négatif sans autorisation
  require(
    balance.amount >= 0 || accountType.allowsOverdraft,
    s"Account ${id.value} cannot have negative balance"
  )

  // Invariant : toutes les transactions doivent être dans la même devise
  require(
    transactions.forall(_.currency == currency),
    "All transactions must be in the same currency"
  )

  // Opération métier : Débiter le compte
  def debit(amount: Money, description: String): Either[AccountError, BankAccount] = {
    for {
      _ <- validateDebit(amount)
      newBalance <- calculateNewBalance(balance, amount, OperationType.Debit)
      transaction = Transaction.createDebit(
        accountId = id,
        amount = amount,
        description = description,
        timestamp = Instant.now()
      )
    } yield copy(
      balance = newBalance,
      transactions = transaction :: transactions,
      version = version + 1
    )
  }

  // Opération métier : Créditer le compte
  def credit(amount: Money, description: String): Either[AccountError, BankAccount] = {
    for {
      _ <- validateCredit(amount)
      newBalance <- calculateNewBalance(balance, amount, OperationType.Credit)
      transaction = Transaction.createCredit(
        accountId = id,
        amount = amount,
        description = description,
        timestamp = Instant.now()
      )
    } yield copy(
      balance = newBalance,
      transactions = transaction :: transactions,
      version = version + 1
    )
  }

  // Opération métier : Virement inter-comptes
  def transferTo(
    targetAccount: BankAccount,
    amount: Money,
    description: String
  ): Either[AccountError, (BankAccount, BankAccount)] = {
    for {
      debitedAccount <- this.debit(amount, s"Transfer to ${targetAccount.id.value}: $description")
      creditedAccount <- targetAccount.credit(amount, s"Transfer from ${this.id.value}: $description")
    } yield (debitedAccount, creditedAccount)
  }

  private def validateDebit(amount: Money): Either[AccountError, Unit] = {
    if (amount.currency != currency) {
      Left(CurrencyMismatch(amount.currency, currency))
    } else if (amount.amount <= 0) {
      Left(InvalidAmount(amount.amount))
    } else if (!accountType.allowsOverdraft && balance.amount < amount.amount) {
      Left(InsufficientFunds(balance.amount, amount.amount))
    } else if (balance.amount - amount.amount < limits.minimumBalance) {
      Left(MinimumBalanceViolation(balance.amount - amount.amount, limits.minimumBalance))
    } else {
      Right(())
    }
  }

  private def validateCredit(amount: Money): Either[AccountError, Unit] = {
    if (amount.currency != currency) {
      Left(CurrencyMismatch(amount.currency, currency))
    } else if (amount.amount <= 0) {
      Left(InvalidAmount(amount.amount))
    } else if (balance.amount + amount.amount > limits.maximumBalance) {
      Left(MaximumBalanceExceeded(balance.amount + amount.amount, limits.maximumBalance))
    } else {
      Right(())
    }
  }

  private def calculateNewBalance(
    currentBalance: Money,
    amount: Money,
    operationType: OperationType
  ): Either[AccountError, Money] = {
    val newAmount = operationType match {
      case OperationType.Debit => currentBalance.amount - amount.amount
      case OperationType.Credit => currentBalance.amount + amount.amount
    }
    Right(Money(newAmount, currency))
  }

  // Calcul du solde disponible (solde - réserves)
  def availableBalance: Money = {
    val reservedAmount = transactions
      .filter(_.status == TransactionStatus.Pending)
      .map(_.amount.amount)
      .sum
    Money(balance.amount - reservedAmount, currency)
  }

  // Vérification de la cohérence interne
  def verifyConsistency: Boolean = {
    val calculatedBalance = transactions
      .filter(_.status == TransactionStatus.Completed)
      .foldLeft(BigDecimal(0)) { (acc, tx) =>
        tx.operationType match {
          case OperationType.Debit => acc - tx.amount.amount
          case OperationType.Credit => acc + tx.amount.amount
        }
      }
    Math.abs(calculatedBalance - balance.amount) < 0.01 // Tolérance pour arrondis
  }
}

// Value Objects
case class AccountId(value: String) extends AnyVal
case class Money(amount: BigDecimal, currency: Currency)
case class AccountLimits(
  minimumBalance: BigDecimal,
  maximumBalance: BigDecimal,
  dailyDebitLimit: BigDecimal,
  dailyCreditLimit: BigDecimal
)

sealed trait AccountType {
  def allowsOverdraft: Boolean
  def allowsNegativeBalance: Boolean
}
object AccountType {
  case object Checking extends AccountType {
    def allowsOverdraft = true
    def allowsNegativeBalance = true
  }
  case object Savings extends AccountType {
    def allowsOverdraft = false
    def allowsNegativeBalance = false
  }
  case object Investment extends AccountType {
    def allowsOverdraft = false
    def allowsNegativeBalance = false
  }
}

sealed trait AccountStatus
object AccountStatus {
  case object Active extends AccountStatus
  case object Frozen extends AccountStatus
  case object Closed extends AccountStatus
  case object Suspended extends AccountStatus
}
```

### L'agrégat Portefeuille : la gestion d'actifs

Un portefeuille financier est un agrégat complexe qui gère des positions multiples, calcule des valeurs en temps réel, et maintient des ratios de risque :

```scala
// Agrégat racine : Portfolio
case class Portfolio(
  id: PortfolioId,
  ownerId: ClientId,
  name: String,
  positions: Map[InstrumentId, Position],
  cashBalance: Money,
  currency: Currency,
  riskProfile: RiskProfile,
  rebalancingStrategy: RebalancingStrategy,
  lastRebalanced: Option[Instant],
  version: Long = 0L
) {

  // Invariant : la valeur totale du portefeuille doit être cohérente
  require(
    positions.values.forall(_.instrument.currency == currency) || positions.isEmpty,
    "All positions must be in the portfolio currency"
  )

  // Calcul de la valeur totale du portefeuille
  def totalValue(marketData: MarketDataProvider): BigDecimal = {
    val positionsValue = positions.values.map { position =>
      marketData.getPrice(position.instrument.id) match {
        case Some(price) => position.quantity * price
        case None => position.bookValue // Fallback sur valeur comptable
      }
    }.sum
    cashBalance.amount + positionsValue
  }

  // Ajouter une position au portefeuille
  def addPosition(
    instrument: Instrument,
    quantity: BigDecimal,
    price: BigDecimal
  ): Either[PortfolioError, Portfolio] = {
    for {
      _ <- validatePosition(instrument, quantity, price)
      existingPosition = positions.get(instrument.id)
      newPosition = existingPosition match {
        case Some(pos) => pos.add(quantity, price)
        case None => Position.create(instrument, quantity, price)
      }
    } yield copy(
      positions = positions + (instrument.id -> newPosition),
      version = version + 1
    )
  }

  // Retirer une position
  def removePosition(
    instrumentId: InstrumentId,
    quantity: BigDecimal
  ): Either[PortfolioError, Portfolio] = {
    positions.get(instrumentId) match {
      case Some(position) =>
        if (position.quantity < quantity) {
          Left(InsufficientPosition(position.quantity, quantity))
        } else {
          val updatedPosition = position.subtract(quantity)
          val newPositions = if (updatedPosition.quantity == 0) {
            positions - instrumentId
          } else {
            positions + (instrumentId -> updatedPosition)
          }
          Right(copy(positions = newPositions, version = version + 1))
        }
      case None =>
        Left(PositionNotFound(instrumentId))
    }
  }

  // Rééquilibrer le portefeuille selon la stratégie
  def rebalance(marketData: MarketDataProvider): Either[PortfolioError, Portfolio] = {
    val currentValue = totalValue(marketData)
    val targetAllocations = rebalancingStrategy.targetAllocations

    val rebalancingActions = targetAllocations.flatMap { allocation =>
      val targetValue = currentValue * allocation.percentage
      positions.get(allocation.instrumentId) match {
        case Some(position) =>
          val currentPrice = marketData.getPrice(allocation.instrumentId).getOrElse(BigDecimal(0))
          val currentValue = position.quantity * currentPrice
          val difference = targetValue - currentValue

          if (Math.abs(difference) > rebalancingStrategy.threshold) {
            val quantityDiff = difference / currentPrice
            Some(RebalancingAction(allocation.instrumentId, quantityDiff))
          } else {
            None
          }
        case None =>
          val currentPrice = marketData.getPrice(allocation.instrumentId).getOrElse(BigDecimal(0))
          val quantity = targetValue / currentPrice
          Some(RebalancingAction(allocation.instrumentId, quantity))
      }
    }

    // Appliquer les actions de rééquilibrage
    rebalancingActions.foldLeft[Either[PortfolioError, Portfolio]](Right(this)) {
      case (acc, action) =>
        acc.flatMap { portfolio =>
          if (action.quantity > 0) {
            // Acheter
            val instrument = getInstrument(action.instrumentId)
            val price = marketData.getPrice(action.instrumentId).get
            portfolio.addPosition(instrument, action.quantity, price)
          } else {
            // Vendre
            portfolio.removePosition(action.instrumentId, -action.quantity)
          }
        }
    }.map(_.copy(lastRebalanced = Some(Instant.now()), version = version + 1))
  }

  // Calcul du risque du portefeuille (VaR simplifié)
  def calculateVaR(
    marketData: MarketDataProvider,
    confidenceLevel: Double = 0.95,
    timeHorizon: Int = 1
  ): BigDecimal = {
    val positionsVaR = positions.values.map { position =>
      val price = marketData.getPrice(position.instrument.id).getOrElse(BigDecimal(0))
      val volatility = marketData.getVolatility(position.instrument.id).getOrElse(BigDecimal(0))
      val positionValue = position.quantity * price
      // VaR simplifié : valeur * volatilité * facteur de confiance
      positionValue * volatility * getConfidenceFactor(confidenceLevel)
    }.sum
    positionsVaR
  }

  private def getConfidenceFactor(confidenceLevel: Double): BigDecimal = {
    confidenceLevel match {
      case 0.95 => BigDecimal(1.65)
      case 0.99 => BigDecimal(2.33)
      case _ => BigDecimal(1.65)
    }
  }

  private def validatePosition(
    instrument: Instrument,
    quantity: BigDecimal,
    price: BigDecimal
  ): Either[PortfolioError, Unit] = {
    if (quantity <= 0) {
      Left(InvalidQuantity(quantity))
    } else if (price <= 0) {
      Left(InvalidPrice(price))
    } else if (instrument.currency != currency) {
      Left(CurrencyMismatch(instrument.currency, currency))
    } else {
      Right(())
    }
  }

  private def getInstrument(instrumentId: InstrumentId): Instrument = {
    positions.get(instrumentId).map(_.instrument)
      .getOrElse(throw new IllegalArgumentException(s"Instrument $instrumentId not found"))
  }
}

// Value Objects pour Portfolio
case class PortfolioId(value: String) extends AnyVal
case class Position(
  instrument: Instrument,
  quantity: BigDecimal,
  averagePrice: BigDecimal,
  bookValue: BigDecimal
) {
  def add(newQuantity: BigDecimal, price: BigDecimal): Position = {
    val totalQuantity = quantity + newQuantity
    val totalCost = (quantity * averagePrice) + (newQuantity * price)
    val newAveragePrice = totalCost / totalQuantity
    copy(
      quantity = totalQuantity,
      averagePrice = newAveragePrice,
      bookValue = totalQuantity * newAveragePrice
    )
  }

  def subtract(quantityToRemove: BigDecimal): Position = {
    copy(
      quantity = quantity - quantityToRemove,
      bookValue = (quantity - quantityToRemove) * averagePrice
    )
  }
}

object Position {
  def create(instrument: Instrument, quantity: BigDecimal, price: BigDecimal): Position = {
    Position(
      instrument = instrument,
      quantity = quantity,
      averagePrice = price,
      bookValue = quantity * price
    )
  }
}

case class RebalancingStrategy(
  targetAllocations: List[TargetAllocation],
  threshold: BigDecimal = BigDecimal(0.05) // 5% de seuil
)

case class TargetAllocation(
  instrumentId: InstrumentId,
  percentage: BigDecimal
)
```

### L'agrégat Ordre : la commande de marché

Un ordre de bourse est un agrégat éphémère mais critique qui représente l'intention de transaction :

```scala
// Agrégat racine : Order
case class Order(
  id: OrderId,
  accountId: AccountId,
  portfolioId: Option[PortfolioId],
  instrument: Instrument,
  side: OrderSide,
  orderType: OrderType,
  quantity: BigDecimal,
  price: Option[BigDecimal],
  timeInForce: TimeInForce,
  status: OrderStatus,
  filledQuantity: BigDecimal = BigDecimal(0),
  averageFillPrice: Option[BigDecimal] = None,
  fills: List[Fill] = Nil,
  createdAt: Instant,
  updatedAt: Instant,
  expiresAt: Option[Instant],
  version: Long = 0L
) {

  // Invariant : la quantité remplie ne peut jamais dépasser la quantité totale
  require(
    filledQuantity <= quantity,
    s"Filled quantity ($filledQuantity) cannot exceed order quantity ($quantity)"
  )

  // Invariant : le prix moyen de remplissage doit être cohérent avec les fills
  require(
    fills.isEmpty || averageFillPrice.isDefined,
    "Average fill price must be set when fills exist"
  )

  // Calcul de la quantité restante
  def remainingQuantity: BigDecimal = quantity - filledQuantity

  // Vérification si l'ordre est complètement rempli
  def isFullyFilled: Boolean = filledQuantity >= quantity

  // Vérification si l'ordre est expiré
  def isExpired(now: Instant): Boolean = {
    expiresAt.exists(_.isBefore(now)) || 
    (timeInForce == TimeInForce.Day && createdAt.toLocalDate != now.toLocalDate)
  }

  // Remplir partiellement l'ordre
  def fill(
    fillQuantity: BigDecimal,
    fillPrice: BigDecimal,
    timestamp: Instant
  ): Either[OrderError, Order] = {
    for {
      _ <- validateFill(fillQuantity, fillPrice)
      newFilledQuantity = filledQuantity + fillQuantity
      newAverageFillPrice = calculateAverageFillPrice(fillQuantity, fillPrice)
      newFill = Fill(
        quantity = fillQuantity,
        price = fillPrice,
        timestamp = timestamp
      )
      newStatus = if (newFilledQuantity >= quantity) OrderStatus.Filled else OrderStatus.PartiallyFilled
    } yield copy(
      filledQuantity = newFilledQuantity,
      averageFillPrice = Some(newAverageFillPrice),
      fills = newFill :: fills,
      status = newStatus,
      updatedAt = timestamp,
      version = version + 1
    )
  }

  // Annuler l'ordre
  def cancel(reason: String, timestamp: Instant): Either[OrderError, Order] = {
    if (status == OrderStatus.Filled) {
      Left(CannotCancelFilledOrder(id))
    } else if (status == OrderStatus.Cancelled) {
      Left(OrderAlreadyCancelled(id))
    } else {
      Right(copy(
        status = OrderStatus.Cancelled,
        updatedAt = timestamp,
        version = version + 1
      ))
    }
  }

  // Rejeter l'ordre
  def reject(reason: String, timestamp: Instant): Order = {
    copy(
      status = OrderStatus.Rejected,
      updatedAt = timestamp,
      version = version + 1
    )
  }

  private def validateFill(fillQuantity: BigDecimal, fillPrice: BigDecimal): Either[OrderError, Unit] = {
    if (fillQuantity <= 0) {
      Left(InvalidFillQuantity(fillQuantity))
    } else if (fillPrice <= 0) {
      Left(InvalidFillPrice(fillPrice))
    } else if (filledQuantity + fillQuantity > quantity) {
      Left(FillExceedsOrderQuantity(filledQuantity + fillQuantity, quantity))
    } else if (status != OrderStatus.Pending && status != OrderStatus.PartiallyFilled) {
      Left(CannotFillOrderInStatus(status))
    } else {
      // Validation spécifique selon le type d'ordre
      orderType match {
        case OrderType.Limit if price.isDefined =>
          if (side == OrderSide.Buy && fillPrice > price.get) {
            Left(FillPriceExceedsLimit(fillPrice, price.get))
          } else if (side == OrderSide.Sell && fillPrice < price.get) {
            Left(FillPriceBelowLimit(fillPrice, price.get))
          } else {
            Right(())
          }
        case OrderType.Stop if price.isDefined =>
          // Validation pour ordre stop
          Right(())
        case _ =>
          Right(())
      }
    }
  }

  private def calculateAverageFillPrice(
    newFillQuantity: BigDecimal,
    newFillPrice: BigDecimal
  ): BigDecimal = {
    val totalCost = fills.map(f => f.quantity * f.price).sum + (newFillQuantity * newFillPrice)
    val totalQuantity = filledQuantity + newFillQuantity
    totalCost / totalQuantity
  }

  // Calcul de la valeur totale remplie
  def totalFilledValue: BigDecimal = {
    fills.map(f => f.quantity * f.price).sum
  }
}

// Value Objects pour Order
case class OrderId(value: String) extends AnyVal

sealed trait OrderSide
object OrderSide {
  case object Buy extends OrderSide
  case object Sell extends OrderSide
}

sealed trait OrderType
object OrderType {
  case object Market extends OrderType
  case object Limit extends OrderType
  case object Stop extends OrderType
  case object StopLimit extends OrderType
}

sealed trait TimeInForce
object TimeInForce {
  case object Day extends TimeInForce // Valable pour la journée
  case object GTC extends TimeInForce // Good Till Cancelled
  case object IOC extends TimeInForce // Immediate Or Cancel
  case object FOK extends TimeInForce // Fill Or Kill
}

sealed trait OrderStatus
object OrderStatus {
  case object Pending extends OrderStatus
  case object PartiallyFilled extends OrderStatus
  case object Filled extends OrderStatus
  case object Cancelled extends OrderStatus
  case object Rejected extends OrderStatus
  case object Expired extends OrderStatus
}

case class Fill(
  quantity: BigDecimal,
  price: BigDecimal,
  timestamp: Instant
)
```

### Relations entre agrégats : la cohérence distribuée

Les agrégats doivent maintenir leur cohérence interne, mais ils communiquent entre eux via des événements de domaine :

```scala
// Domain Events pour la communication entre agrégats
sealed trait BankingEvent {
  def occurredAt: Instant = Instant.now()
}

case class AccountDebited(
  accountId: AccountId,
  amount: Money,
  transactionId: TransactionId,
  description: String
) extends BankingEvent

case class AccountCredited(
  accountId: AccountId,
  amount: Money,
  transactionId: TransactionId,
  description: String
) extends BankingEvent

case class OrderFilled(
  orderId: OrderId,
  accountId: AccountId,
  instrument: Instrument,
  filledQuantity: BigDecimal,
  fillPrice: BigDecimal
) extends BankingEvent

case class PortfolioRebalanced(
  portfolioId: PortfolioId,
  rebalancingActions: List[RebalancingAction],
  newTotalValue: BigDecimal
) extends BankingEvent

// Application des événements pour maintenir la cohérence éventuelle
object AccountEventHandler {
  def apply(event: BankingEvent, account: BankAccount): Option[BankAccount] = {
    event match {
      case AccountDebited(accountId, amount, _, _) if accountId == account.id =>
        account.debit(amount, "Event replay").toOption
      case AccountCredited(accountId, amount, _, _) if accountId == account.id =>
        account.credit(amount, "Event replay").toOption
      case _ => None
    }
  }
}
```

### Bonnes pratiques pour les agrégats bancaires

1. **Invariants stricts** : Les règles métier financières doivent être vérifiées à chaque modification
2. **Immutabilité** : Utiliser des case classes immutables avec `copy()` pour les modifications
3. **Versioning** : Implémenter l'optimistic locking pour éviter les conflits concurrents
4. **Validation précoce** : Valider les entrées avant toute modification d'état
5. **Cohérence éventuelle** : Accepter la cohérence éventuelle entre agrégats pour la performance

Les agrégats sont les briques fondamentales d'un système bancaire robuste. Leur conception correcte garantit que les règles métier sont respectées et que l'intégrité financière est préservée à tout moment.

