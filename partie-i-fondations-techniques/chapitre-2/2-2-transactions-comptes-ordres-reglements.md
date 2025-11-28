# 2.2. Transactions, comptes, ordres et règlements

## Les atomes de la finance : les opérations fondamentales

Imaginez un instant que vous observez une cellule vivante au microscope. Ce que vous voyez n'est pas du chaos, mais une machinerie complexe où chaque molécule joue un rôle précis : l'ADN stocke l'information, les enzymes catalysent les réactions, les membranes contrôlent les échanges.

Dans un système bancaire, les transactions, comptes, ordres et règlements sont ces molécules fondamentales. Chacune a un rôle précis, et leur orchestration crée la vie financière.

### Les comptes : les conteneurs de valeur

#### Modélisation des comptes bancaires

```scala
// Hiérarchie des types de comptes
sealed trait Account {
  def id: AccountId
  def owner: ClientId
  def currency: Currency
  def balance: Balance
  def status: AccountStatus
  def openedAt: Instant
}

case class CheckingAccount(
  id: AccountId,
  owner: ClientId,
  currency: Currency,
  balance: Balance,
  status: AccountStatus,
  openedAt: Instant,
  overdraftLimit: BigDecimal
) extends Account

case class SavingsAccount(
  id: AccountId,
  owner: ClientId,
  currency: Currency,
  balance: Balance,
  status: AccountStatus,
  openedAt: Instant,
  interestRate: BigDecimal,
  minimumBalance: BigDecimal
) extends Account

case class InvestmentAccount(
  id: AccountId,
  owner: ClientId,
  currency: Currency,
  balance: Balance,
  status: AccountStatus,
  openedAt: Instant,
  portfolio: Portfolio,
  riskProfile: RiskProfile
) extends Account
```

#### Gestion des soldes avec précision

```scala
// Type sûr pour les soldes
case class Balance(amount: BigDecimal) extends AnyVal {
  def +(other: Balance): Balance = Balance(amount + other.amount)
  def -(other: Balance): Balance = Balance(amount - other.amount)
  def *(factor: BigDecimal): Balance = Balance(amount * factor)
  def >(other: Balance): Boolean = amount > other.amount
  def >=(other: BigDecimal): Boolean = amount >= other

  def isPositive: Boolean = amount > 0
  def isNegative: Boolean = amount < 0
}

object Balance {
  val zero: Balance = Balance(0)
  def apply(amount: BigDecimal): Balance = new Balance(amount.setScale(2, RoundingMode.HALF_UP))
}
```

### Les transactions : les mouvements de valeur

#### Cycle de vie d'une transaction

```scala
// États d'une transaction
sealed trait TransactionStatus
case object Initiated extends TransactionStatus
case object Authorized extends TransactionStatus
case object Pending extends TransactionStatus
case object Processed extends TransactionStatus
case object Failed extends TransactionStatus
case object Cancelled extends TransactionStatus

// Transaction bancaire générique
sealed trait Transaction {
  def id: TransactionId
  def amount: BigDecimal
  def currency: Currency
  def status: TransactionStatus
  def createdAt: Instant
  def updatedAt: Instant
}

case class TransferTransaction(
  id: TransactionId,
  fromAccount: AccountId,
  toAccount: AccountId,
  amount: BigDecimal,
  currency: Currency,
  description: String,
  status: TransactionStatus,
  createdAt: Instant,
  updatedAt: Instant,
  fees: BigDecimal = 0
) extends Transaction

case class DepositTransaction(
  id: TransactionId,
  toAccount: AccountId,
  amount: BigDecimal,
  currency: Currency,
  source: DepositSource,
  status: TransactionStatus,
  createdAt: Instant,
  updatedAt: Instant
) extends Transaction
```

#### Validation des transactions

```scala
// Service de validation des transactions
object TransactionValidator {

  def validateTransaction[F[_]: Sync](
    transaction: Transaction,
    account: Account
  )(implicit limits: LimitService[F]): F[ValidationResult[ValidatedTransaction]] = {

    for {
      // Vérification du statut du compte
      _ <- validateAccountStatus(account)

      // Vérification des fonds (pour les débits)
      _ <- transaction match {
        case debit: DebitTransaction => validateSufficientFunds(debit, account)
        case _ => Sync[F].pure(())
      }

      // Vérification des limites
      _ <- checkTransactionLimits(transaction, account.owner)

      // Vérification temporelle (pas de transactions futures)
      _ <- validateTimestamp(transaction.createdAt)

      // Validation métier spécifique
      validated <- validateBusinessRules(transaction)

    } yield validated
  }

  private def validateSufficientFunds[F[_]: Sync](
    debit: DebitTransaction,
    account: Account
  ): F[Unit] = {
    val requiredAmount = debit.amount + debit.fees
    val availableBalance = account.balance.amount + accountOverdraft(account)

    if (availableBalance >= requiredAmount) Sync[F].pure(())
    else Sync[F].raiseError(InsufficientFundsError(requiredAmount, availableBalance))
  }
}
```

### Les ordres : l'intention d'échange

#### Types d'ordres de bourse

```scala
// Hiérarchie des ordres
sealed trait Order {
  def id: OrderId
  def portfolio: PortfolioId
  def instrument: Instrument
  def side: OrderSide
  def quantity: BigDecimal
  def status: OrderStatus
  def createdAt: Instant
}

case class MarketOrder(
  id: OrderId,
  portfolio: PortfolioId,
  instrument: Instrument,
  side: OrderSide,
  quantity: BigDecimal,
  status: OrderStatus,
  createdAt: Instant
) extends Order

case class LimitOrder(
  id: OrderId,
  portfolio: PortfolioId,
  instrument: Instrument,
  side: OrderSide,
  quantity: BigDecimal,
  limitPrice: BigDecimal,
  status: OrderStatus,
  createdAt: Instant
) extends Order

case class StopOrder(
  id: OrderId,
  portfolio: PortfolioId,
  instrument: Instrument,
  side: OrderSide,
  quantity: BigDecimal,
  stopPrice: BigDecimal,
  status: OrderStatus,
  createdAt: Instant
) extends Order
```

#### Matching des ordres

```scala
// Moteur de matching d'ordres
class OrderMatcher(instrument: Instrument) extends Actor {

  private var buyOrders = PriorityQueue.empty[LimitOrder](Ordering.by(-_.limitPrice))
  private var sellOrders = PriorityQueue.empty[LimitOrder](Ordering.by(_.limitPrice))

  def receive: Receive = {
    case SubmitOrder(order: MarketOrder) =>
      matchMarketOrder(order)

    case SubmitOrder(order: LimitOrder) =>
      matchLimitOrder(order)

    case CancelOrder(orderId) =>
      cancelOrder(orderId)
  }

  private def matchLimitOrder(order: LimitOrder): Unit = {
    order.side match {
      case Buy =>
        // Chercher des ordres de vente à prix limite
        val matchingSells = sellOrders.dequeueAll(_.limitPrice <= order.limitPrice)
        val trades = matchingSells.flatMap(matchWithBuyOrder(order, _))
        // Requeue des ordres non matchés
        sellOrders ++= matchingSells.filterNot(trades.contains(_))

      case Sell =>
        // Chercher des ordres d'achat à prix limite
        val matchingBuys = buyOrders.dequeueAll(_.limitPrice >= order.limitPrice)
        val trades = matchingBuys.flatMap(matchWithSellOrder(order, _))
        buyOrders ++= matchingBuys.filterNot(trades.contains(_))
    }
  }
}
```

### Le règlement : la finalité des échanges

#### Processus de règlement

```scala
// États du règlement
sealed trait SettlementStatus
case object Pending extends SettlementStatus
case object PartiallySettled extends SettlementStatus
case object FullySettled extends SettlementStatus
case object Failed extends SettlementStatus

// Règlement d'une transaction
case class Settlement(
  id: SettlementId,
  tradeId: TradeId,
  amount: BigDecimal,
  currency: Currency,
  deliveryAccount: AccountId,
  receivingAccount: AccountId,
  settlementDate: LocalDate,
  status: SettlementStatus,
  instructions: SettlementInstructions
)

// Service de règlement
object SettlementService {

  def settleTrade[F[_]: Async](
    trade: Trade
  )(implicit accounts: AccountService[F], ledger: LedgerService[F]): F[SettlementResult] = {

    for {
      // Création des instructions de règlement
      instructions <- createSettlementInstructions(trade)

      // Vérification de la liquidité
      _ <- validateSettlementLiquidity(instructions)

      // Réservation des fonds
      reservations <- reserveSettlementFunds(instructions)

      // Exécution atomique
      settlement <- executeSettlement(trade, instructions, reservations)

      // Mise à jour du ledger
      _ <- recordSettlement(settlement)

      // Notification des parties
      _ <- notifySettlementParties(settlement)

    } yield SettlementCompleted(settlement.id)
  }
}
```

#### Règlement de titres (T+2)

```scala
// Règlement de titres selon les standards T+2
object SecuritiesSettlement {

  def settleSecuritiesTrade[F[_]: Async](
    trade: SecuritiesTrade,
    settlementDate: LocalDate
  ): F[SettlementResult] = {

    // Jour J+2 pour les actions européennes
    val actualSettlementDate = calculateActualSettlementDate(trade, settlementDate)

    for {
      // Vérification des positions
      _ <- validateSecuritiesPositions(trade)

      // Blocage des titres chez le vendeur
      _ <- blockSecurities(trade.seller, trade.instrument, trade.quantity)

      // Réservation des fonds chez l'acheteur
      _ <- reserveFunds(trade.buyer, trade.amount)

      // Transfert atomique à la date de règlement
      settlement <- scheduleAtomicSettlement(trade, actualSettlementDate)

    } yield settlement
  }

  private def calculateActualSettlementDate(trade: SecuritiesTrade, requestedDate: LocalDate): LocalDate = {
    val tradeDate = trade.executionTime.toLocalDate
    val standardSettlementDays = trade.instrument.settlementPeriod

    // Calcul du nombre de jours ouvrés
    val calendar = BusinessCalendar.forMarket(trade.market)
    calendar.addBusinessDays(tradeDate, standardSettlementDays)
  }
}
```

### L'intégration des opérations

#### Flux de traitement unifié

```scala
// Pipeline unifié de traitement
val bankingOperationsFlow: Flow[BankingOperation, OperationResult, NotUsed] = {

  Flow[BankingOperation]
    // Classification de l'opération
    .map(classifyOperation)

    // Validation commune
    .mapAsync(2)(validateOperation)

    // Routage vers le service approprié
    .mapAsync(4) {
      case transaction: Transaction => processTransaction(transaction)
      case order: Order => processOrder(order)
      case settlement: Settlement => processSettlement(settlement)
    }

    // Enregistrement dans le ledger
    .mapAsync(2)(recordInLedger)

    // Notification
    .mapAsync(1)(sendNotifications)
}

// Types d'opérations bancaires
sealed trait BankingOperation
case class TransactionOperation(transaction: Transaction) extends BankingOperation
case class OrderOperation(order: Order) extends BankingOperation
case class SettlementOperation(settlement: Settlement) extends BankingOperation
```

#### Cohérence transactionnelle

```scala
// Gestionnaire de transactions distribuées
class TransactionManager extends Actor {

  private var activeTransactions = Map[TransactionId, TransactionState]()

  def receive: Receive = {
    case BeginTransaction(txId, operations) =>
      val transaction = TransactionState(txId, operations, Set.empty)
      activeTransactions += (txId -> transaction)
      sender() ! TransactionStarted(txId)

    case CommitTransaction(txId) =>
      activeTransactions.get(txId).foreach { tx =>
        if (tx.canCommit) {
          // Exécution atomique de toutes les opérations
          executeAllOperations(tx.operations)
          activeTransactions -= txId
          sender() ! TransactionCommitted(txId)
        } else {
          // Rollback automatique
          rollbackOperations(tx.operations)
          activeTransactions -= txId
          sender() ! TransactionAborted(txId)
        }
      }

    case RollbackTransaction(txId) =>
      activeTransactions.get(txId).foreach { tx =>
        rollbackOperations(tx.operations)
        activeTransactions -= txId
        sender() ! TransactionRolledBack(txId)
      }
  }
}
```

### Les défis opérationnels

#### Gestion de la concurrence

```scala
// Gestion des conflits de concurrence
object ConcurrencyControl {

  def handleConcurrentOperations[F[_]: Sync](
    operations: List[BankingOperation]
  )(implicit accounts: AccountRepository[F]): F[Result] = {

    // Détection des conflits potentiels
    val conflicts = detectConflicts(operations)

    if (conflicts.isEmpty) {
      // Exécution optimiste
      executeOptimistically(operations)
    } else {
      // Résolution des conflits
      resolveConflicts(operations, conflicts)
    }
  }

  private def detectConflicts(operations: List[BankingOperation]): Set[Conflict] = {
    val accountAccesses = operations.flatMap(extractAccountAccesses)

    // Grouper par compte et détecter les accès concurrents
    accountAccesses
      .groupBy(_.accountId)
      .values
      .flatMap(detectAccountConflicts)
      .toSet
  }
}
```

#### Audit et traçabilité

```scala
// Enregistrement immuable de toutes les opérations
case class LedgerEntry(
  id: LedgerEntryId,
  operationId: OperationId,
  operationType: OperationType,
  entityId: EntityId,
  beforeState: Json,
  afterState: Json,
  userId: UserId,
  timestamp: Instant,
  correlationId: CorrelationId
)

// Service de ledger distribué
trait LedgerService[F[_]] {
  def recordEntry(entry: LedgerEntry): F[Unit]
  def getEntityHistory(entityId: EntityId): F[List[LedgerEntry]]
  def getOperationHistory(operationId: OperationId): F[List[LedgerEntry]]
  def searchEntries(criteria: LedgerSearchCriteria): F[List[LedgerEntry]]
}
```

### Conclusion : Les fondations atomiques

Les transactions, comptes, ordres et règlements ne sont pas simplement des opérations techniques ; ce sont les atomes qui constituent la matière de la finance.

Comme dans une cellule vivante où chaque molécule a un rôle précis, chaque opération bancaire contribue à l'économie globale :
- **Les comptes** stockent la valeur
- **Les transactions** déplacent la valeur
- **Les ordres** expriment l'intention d'échange
- **Les règlements** finalisent les échanges

Scala, avec son système de types forts et ses paradigmes fonctionnels, permet de modéliser ces opérations avec une précision mathématique, garantissant que chaque mouvement de valeur est sûr, traçable et cohérent.

Dans les chapitres suivants, nous verrons comment ces opérations de base s'orchestrent dans des systèmes distribués complexes, créant des architectures bancaires qui excellent dans leur mission critique.
