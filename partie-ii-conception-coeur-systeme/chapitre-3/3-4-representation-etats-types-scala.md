# 3.4. Représentation des états avec les types Scala

## La puissance des types : modéliser les états financiers avec précision

Dans un système bancaire, chaque entité peut exister dans plusieurs états : un compte peut être actif, gelé, suspendu ou fermé ; une transaction peut être en attente, complétée, échouée ou annulée ; un ordre peut être en cours, partiellement rempli, complété ou expiré.

Scala offre un système de types riche qui permet de modéliser ces états de manière sûre et expressive, garantissant que les transitions d'état sont valides et que les opérations ne peuvent être effectuées que dans les états appropriés.

### Types algébriques de données (ADT) pour les états

Les types algébriques de données sont parfaits pour représenter des états mutuellement exclusifs :

```scala
// Représentation des états d'une transaction avec ADT
sealed trait TransactionState {
  def canTransitionTo(newState: TransactionState): Boolean
  def allowedOperations: Set[TransactionOperation]
}

object TransactionState {
  case object Pending extends TransactionState {
    def canTransitionTo(newState: TransactionState): Boolean = 
      newState == Completed || newState == Failed || newState == Cancelled
    
    def allowedOperations: Set[TransactionOperation] = 
      Set(TransactionOperation.Complete, TransactionOperation.Fail, TransactionOperation.Cancel)
  }

  case object Completed extends TransactionState {
    def canTransitionTo(newState: TransactionState): Boolean = false // État final
    
    def allowedOperations: Set[TransactionOperation] = Set.empty
  }

  case class Failed(reason: FailureReason) extends TransactionState {
    def canTransitionTo(newState: TransactionState): Boolean = 
      newState == Pending // Retry possible
    
    def allowedOperations: Set[TransactionOperation] = 
      Set(TransactionOperation.Retry)
  }

  case object Cancelled extends TransactionState {
    def canTransitionTo(newState: TransactionState): Boolean = false // État final
    
    def allowedOperations: Set[TransactionOperation] = Set.empty
  }
}

sealed trait TransactionOperation
object TransactionOperation {
  case object Complete extends TransactionOperation
  case object Fail extends TransactionOperation
  case object Cancel extends TransactionOperation
  case object Retry extends TransactionOperation
}

sealed trait FailureReason
object FailureReason {
  case object InsufficientFunds extends FailureReason
  case object InvalidAccount extends FailureReason
  case object NetworkError extends FailureReason
  case object Timeout extends FailureReason
  case class Other(reason: String) extends FailureReason
}

// Transaction avec état typé
case class Transaction(
  id: TransactionId,
  accountId: AccountId,
  amount: Money,
  operationType: OperationType,
  state: TransactionState,
  createdAt: Instant,
  updatedAt: Instant
) {
  // Transition d'état avec validation
  def transitionTo(newState: TransactionState): Either[StateTransitionError, Transaction] = {
    if (state.canTransitionTo(newState)) {
      Right(copy(
        state = newState,
        updatedAt = Instant.now()
      ))
    } else {
      Left(InvalidStateTransition(state, newState))
    }
  }

  // Opération avec vérification de l'état
  def performOperation(operation: TransactionOperation): Either[StateTransitionError, Transaction] = {
    if (state.allowedOperations.contains(operation)) {
      operation match {
        case TransactionOperation.Complete => transitionTo(TransactionState.Completed)
        case TransactionOperation.Fail => Left(OperationRequiresReason)
        case TransactionOperation.Cancel => transitionTo(TransactionState.Cancelled)
        case TransactionOperation.Retry => transitionTo(TransactionState.Pending)
      }
    } else {
      Left(OperationNotAllowedInState(state, operation))
    }
  }

  def fail(reason: FailureReason): Either[StateTransitionError, Transaction] = {
    if (state.canTransitionTo(TransactionState.Failed(reason))) {
      Right(copy(
        state = TransactionState.Failed(reason),
        updatedAt = Instant.now()
      ))
    } else {
      Left(InvalidStateTransition(state, TransactionState.Failed(reason)))
    }
  }
}
```

### États avec données contextuelles : types paramétrés

Pour les états qui nécessitent des données contextuelles, nous utilisons des types paramétrés :

```scala
// Représentation typée des états d'un ordre avec contexte
sealed trait OrderState[+A] {
  def map[B](f: A => B): OrderState[B]
  def flatMap[B](f: A => OrderState[B]): OrderState[B]
}

object OrderState {
  // État initial sans données
  case object Pending extends OrderState[Nothing] {
    def map[B](f: Nothing => B): OrderState[B] = this
    def flatMap[B](f: Nothing => OrderState[B]): OrderState[B] = this
  }

  // État avec données de remplissage partiel
  case class PartiallyFilled[A](
    filledQuantity: BigDecimal,
    averagePrice: BigDecimal,
    fills: List[Fill],
    context: A
  ) extends OrderState[A] {
    def map[B](f: A => B): OrderState[B] = 
      PartiallyFilled(filledQuantity, averagePrice, fills, f(context))
    
    def flatMap[B](f: A => OrderState[B]): OrderState[B] = f(context)
  }

  // État final avec résultat
  case class Filled[A](
    totalQuantity: BigDecimal,
    averagePrice: BigDecimal,
    allFills: List[Fill],
    result: A
  ) extends OrderState[A] {
    def map[B](f: A => B): OrderState[B] = 
      Filled(totalQuantity, averagePrice, allFills, f(result))
    
    def flatMap[B](f: A => OrderState[B]): OrderState[B] = f(result)
  }

  // État d'erreur avec raison
  case class Failed[A](reason: String, error: A) extends OrderState[A] {
    def map[B](f: A => B): OrderState[B] = Failed(reason, f(error))
    def flatMap[B](f: A => OrderState[B]): OrderState[B] = f(error)
  }

  case object Cancelled extends OrderState[Nothing] {
    def map[B](f: Nothing => B): OrderState[B] = this
    def flatMap[B](f: Nothing => OrderState[B]): OrderState[B] = this
  }
}

// Ordre avec état typé et contexte
case class TypedOrder[A](
  id: OrderId,
  accountId: AccountId,
  instrument: Instrument,
  side: OrderSide,
  quantity: BigDecimal,
  state: OrderState[A]
) {
  // Pattern matching exhaustif garanti par le compilateur
  def processFill(fillQuantity: BigDecimal, fillPrice: BigDecimal): TypedOrder[FillContext] = {
    state match {
      case OrderState.Pending =>
        val fill = Fill(fillQuantity, fillPrice, Instant.now())
        val newState = if (fillQuantity >= quantity) {
          OrderState.Filled(quantity, fillPrice, List(fill), FillContext.complete(quantity, fillPrice))
        } else {
          OrderState.PartiallyFilled(fillQuantity, fillPrice, List(fill), FillContext.partial(fillQuantity, fillPrice))
        }
        copy(state = newState)

      case OrderState.PartiallyFilled(filled, avgPrice, fills, context) =>
        val newFill = Fill(fillQuantity, fillPrice, Instant.now())
        val newFilled = filled + fillQuantity
        val newAvgPrice = calculateAveragePrice(fills :+ newFill)
        val newFills = fills :+ newFill

        if (newFilled >= quantity) {
          val newState = OrderState.Filled(
            quantity,
            newAvgPrice,
            newFills,
            FillContext.complete(quantity, newAvgPrice)
          )
          copy(state = newState)
        } else {
          val newState = OrderState.PartiallyFilled(
            newFilled,
            newAvgPrice,
            newFills,
            FillContext.partial(newFilled, newAvgPrice)
          )
          copy(state = newState)
        }

      case _ => this // Ne peut pas remplir un ordre déjà complété ou annulé
    }
  }

  private def calculateAveragePrice(fills: List[Fill]): BigDecimal = {
    val totalCost = fills.map(f => f.quantity * f.price).sum
    val totalQuantity = fills.map(_.quantity).sum
    totalCost / totalQuantity
  }
}

case class FillContext(
  filledQuantity: BigDecimal,
  averagePrice: BigDecimal,
  isComplete: Boolean
)

object FillContext {
  def partial(quantity: BigDecimal, price: BigDecimal): FillContext = 
    FillContext(quantity, price, isComplete = false)
  
  def complete(quantity: BigDecimal, price: BigDecimal): FillContext = 
    FillContext(quantity, price, isComplete = true)
}
```

### États de compte avec machine à états finie

Pour les comptes bancaires, une machine à états finie garantit les transitions valides :

```scala
// Machine à états pour les comptes bancaires
sealed trait AccountState {
  def canDebit: Boolean
  def canCredit: Boolean
  def canClose: Boolean
  def canFreeze: Boolean
  def canUnfreeze: Boolean
}

object AccountState {
  case object Active extends AccountState {
    def canDebit = true
    def canCredit = true
    def canClose = true
    def canFreeze = true
    def canUnfreeze = false
  }

  case object Frozen extends AccountState {
    def canDebit = false
    def canCredit = false
    def canClose = false
    def canFreeze = false
    def canUnfreeze = true
  }

  case object Suspended extends AccountState {
    def canDebit = false
    def canCredit = false
    def canClose = true
    def canFreeze = false
    def canUnfreeze = false
  }

  case object Closed extends AccountState {
    def canDebit = false
    def canCredit = false
    def canClose = false
    def canFreeze = false
    def canUnfreeze = false
  }
}

// Compte avec état typé
case class StatefulAccount(
  id: AccountId,
  clientId: ClientId,
  balance: Money,
  state: AccountState,
  stateHistory: List[StateTransition] = Nil
) {
  def debit(amount: Money): Either[AccountError, StatefulAccount] = {
    if (!state.canDebit) {
      Left(OperationNotAllowedInState(state))
    } else if (balance.amount < amount.amount && !allowsOverdraft) {
      Left(InsufficientFunds(balance.amount, amount.amount))
    } else {
      Right(copy(
        balance = Money(balance.amount - amount.amount, balance.currency),
        stateHistory = StateTransition(state, state, Instant.now()) :: stateHistory
      ))
    }
  }

  def credit(amount: Money): Either[AccountError, StatefulAccount] = {
    if (!state.canCredit) {
      Left(OperationNotAllowedInState(state))
    } else {
      Right(copy(
        balance = Money(balance.amount + amount.amount, balance.currency),
        stateHistory = StateTransition(state, state, Instant.now()) :: stateHistory
      ))
    }
  }

  def freeze(reason: String): Either[AccountError, StatefulAccount] = {
    if (!state.canFreeze) {
      Left(InvalidStateTransition(state, AccountState.Frozen))
    } else {
      Right(copy(
        state = AccountState.Frozen,
        stateHistory = StateTransition(state, AccountState.Frozen, Instant.now(), Some(reason)) :: stateHistory
      ))
    }
  }

  def unfreeze(): Either[AccountError, StatefulAccount] = {
    if (!state.canUnfreeze) {
      Left(InvalidStateTransition(state, AccountState.Active))
    } else {
      Right(copy(
        state = AccountState.Active,
        stateHistory = StateTransition(state, AccountState.Active, Instant.now()) :: stateHistory
      ))
    }
  }

  def close(): Either[AccountError, StatefulAccount] = {
    if (!state.canClose) {
      Left(InvalidStateTransition(state, AccountState.Closed))
    } else if (balance.amount != 0) {
      Left(AccountHasNonZeroBalance(balance.amount))
    } else {
      Right(copy(
        state = AccountState.Closed,
        stateHistory = StateTransition(state, AccountState.Closed, Instant.now()) :: stateHistory
      ))
    }
  }

  private def allowsOverdraft: Boolean = true // Simplifié
}

case class StateTransition(
  from: AccountState,
  to: AccountState,
  timestamp: Instant,
  reason: Option[String] = None
)
```

### États avec effets de bord contrôlés

Pour les opérations qui nécessitent des effets de bord, nous utilisons des types d'effets :

```scala
import cats.effect.IO
import cats.implicits._

// Représentation des états avec effets contrôlés
sealed trait OperationState[+A] {
  def execute: IO[A]
}

object OperationState {
  // État qui nécessite une action externe
  case class RequiresAction[A](
    action: IO[A],
    onSuccess: A => OperationState[A],
    onFailure: Throwable => OperationState[A]
  ) extends OperationState[A] {
    def execute: IO[A] = action.attempt.flatMap {
      case Right(value) => onSuccess(value).execute
      case Left(error) => onFailure(error).execute
    }
  }

  // État final avec résultat
  case class Completed[A](result: A) extends OperationState[A] {
    def execute: IO[A] = IO.pure(result)
  }

  // État d'erreur
  case class Failed[A](error: Throwable) extends OperationState[A] {
    def execute: IO[A] = IO.raiseError(error)
  }
}

// Transaction avec état et effets
case class TransactionWithEffects(
  id: TransactionId,
  accountId: AccountId,
  amount: Money,
  state: OperationState[TransactionResult]
) {
  def process: IO[TransactionResult] = state.execute
}

sealed trait TransactionResult
object TransactionResult {
  case class Success(transactionId: TransactionId, newBalance: Money) extends TransactionResult
  case class Failure(reason: String) extends TransactionResult
}
```

### Pattern matching exhaustif pour la sécurité

Le pattern matching exhaustif garantit que tous les cas sont traités :

```scala
// Utilisation du pattern matching exhaustif
object StateProcessor {
  def processAccountState(account: StatefulAccount): String = {
    account.state match {
      case AccountState.Active => 
        s"Account ${account.id.value} is active with balance ${account.balance.amount}"
      
      case AccountState.Frozen => 
        s"Account ${account.id.value} is frozen. Operations are suspended."
      
      case AccountState.Suspended => 
        s"Account ${account.id.value} is suspended. Contact support."
      
      case AccountState.Closed => 
        s"Account ${account.id.value} is closed."
    }
    // Le compilateur garantit que tous les cas sont couverts
  }

  def handleOrderState[A](order: TypedOrder[A]): String = {
    order.state match {
      case OrderState.Pending => 
        s"Order ${order.id.value} is pending"
      
      case OrderState.PartiallyFilled(filled, avgPrice, _, _) => 
        s"Order ${order.id.value} is partially filled: $filled at avg price $avgPrice"
      
      case OrderState.Filled(total, avgPrice, _, _) => 
        s"Order ${order.id.value} is filled: $total at avg price $avgPrice"
      
      case OrderState.Failed(reason, _) => 
        s"Order ${order.id.value} failed: $reason"
      
      case OrderState.Cancelled => 
        s"Order ${order.id.value} was cancelled"
    }
  }
}
```

### Bonnes pratiques pour la représentation des états

1. **Types scellés** : Utiliser `sealed trait` pour garantir l'exhaustivité
2. **Immutabilité** : Les transitions d'état créent de nouvelles instances
3. **Validation** : Vérifier les transitions avant de les appliquer
4. **Pattern matching** : Utiliser le pattern matching exhaustif pour traiter tous les cas
5. **Documentation** : Documenter clairement les transitions valides
6. **Tests** : Tester toutes les transitions d'état possibles

La représentation des états avec les types Scala offre une sécurité et une expressivité maximales, garantissant que les opérations ne peuvent être effectuées que dans les états appropriés et que toutes les transitions sont valides.

