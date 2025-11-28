# 3.3. Les invariants financiers et la validation fonctionnelle

## La garde du temple : protéger l'intégrité financière

Dans un système bancaire, les invariants ne sont pas de simples contraintes techniques : ce sont les garde-fous qui empêchent les erreurs coûteuses, les fraudes, et les violations réglementaires. Un invariant financier violé peut entraîner des pertes massives, des sanctions réglementaires, ou même la faillite d'une institution.

La validation fonctionnelle en Scala offre un moyen élégant et sûr de garantir ces invariants, en utilisant le système de types et les techniques de programmation fonctionnelle pour transformer les règles métier en garanties vérifiables à la compilation.

### Qu'est-ce qu'un invariant financier ?

Un invariant financier est une propriété qui doit toujours être vraie, indépendamment des opérations effectuées sur le système. Par exemple :

- **Invariant de conservation** : La somme de tous les comptes doit toujours égaler zéro (principe de la comptabilité en partie double)
- **Invariant de solde** : Un compte ne peut jamais avoir un solde négatif sans autorisation de découvert
- **Invariant de cohérence** : La somme des transactions d'un compte doit égaler son solde actuel
- **Invariant de risque** : La valeur à risque (VaR) d'un portefeuille ne doit jamais dépasser les limites autorisées

### Validation fonctionnelle avec Either et Validated

Scala offre plusieurs abstractions pour la validation fonctionnelle. La plus courante est `Either`, mais `Validated` de Cats offre une meilleure gestion des erreurs multiples :

```scala
import cats.data.Validated
import cats.data.Validated.{Invalid, Valid}
import cats.implicits._

// Type alias pour simplifier
type ValidationResult[A] = Validated[List[ValidationError], A]

// Erreurs de validation
sealed trait ValidationError {
  def message: String
  def code: String
}

case class InvalidAmountError(amount: BigDecimal, reason: String) extends ValidationError {
  def message = s"Invalid amount: $amount. Reason: $reason"
  def code = "INVALID_AMOUNT"
}

case class InsufficientFundsError(
  currentBalance: BigDecimal,
  requestedAmount: BigDecimal
) extends ValidationError {
  def message = s"Insufficient funds. Current: $currentBalance, Requested: $requestedAmount"
  def code = "INSUFFICIENT_FUNDS"
}

case class CurrencyMismatchError(
  expected: Currency,
  actual: Currency
) extends ValidationError {
  def message = s"Currency mismatch. Expected: $expected, Actual: $actual"
  def code = "CURRENCY_MISMATCH"
}

case class LimitExceededError(
  limitType: String,
  current: BigDecimal,
  limit: BigDecimal
) extends ValidationError {
  def message = s"$limitType limit exceeded. Current: $current, Limit: $limit"
  def code = s"LIMIT_EXCEEDED_${limitType.toUpperCase}"
}

// Validateur pour les montants
object AmountValidator {
  def validate(amount: BigDecimal): ValidationResult[BigDecimal] = {
    val errors = List(
      if (amount <= 0) Some(InvalidAmountError(amount, "Amount must be positive")) else None,
      if (amount > 1000000000) Some(InvalidAmountError(amount, "Amount exceeds maximum limit")) else None,
      if (amount.scale > 2) Some(InvalidAmountError(amount, "Amount cannot have more than 2 decimal places")) else None
    ).flatten

    if (errors.isEmpty) Valid(amount) else Invalid(errors)
  }
}

// Validateur pour les opérations bancaires
object BankingOperationValidator {
  
  def validateDebit(
    account: BankAccount,
    amount: Money
  ): ValidationResult[DebitOperation] = {
    (
      validateCurrency(account.currency, amount.currency),
      AmountValidator.validate(amount.amount),
      validateSufficientFunds(account, amount),
      validateDailyLimit(account, amount),
      validateAccountStatus(account)
    ).mapN { (_, validAmount, _, _, _) =>
      DebitOperation(account.id, Money(validAmount, amount.currency))
    }
  }

  def validateCredit(
    account: BankAccount,
    amount: Money
  ): ValidationResult[CreditOperation] = {
    (
      validateCurrency(account.currency, amount.currency),
      AmountValidator.validate(amount.amount),
      validateMaximumBalance(account, amount),
      validateAccountStatus(account)
    ).mapN { (_, validAmount, _, _) =>
      CreditOperation(account.id, Money(validAmount, amount.currency))
    }
  }

  private def validateCurrency(
    expected: Currency,
    actual: Currency
  ): ValidationResult[Currency] = {
    if (expected == actual) {
      Valid(actual)
    } else {
      Invalid(List(CurrencyMismatchError(expected, actual)))
    }
  }

  private def validateSufficientFunds(
    account: BankAccount,
    amount: Money
  ): ValidationResult[Unit] = {
    val availableBalance = account.availableBalance
    
    if (account.accountType.allowsOverdraft) {
      Valid(())
    } else if (availableBalance.amount >= amount.amount) {
      Valid(())
    } else {
      Invalid(List(InsufficientFundsError(
        availableBalance.amount,
        amount.amount
      )))
    }
  }

  private def validateDailyLimit(
    account: BankAccount,
    amount: Money
  ): ValidationResult[Unit] = {
    val todayDebits = account.transactions
      .filter(tx => 
        tx.status == TransactionStatus.Completed &&
        tx.operationType == OperationType.Debit &&
        tx.timestamp.toLocalDate == LocalDate.now()
      )
      .map(_.amount.amount)
      .sum

    val newTotal = todayDebits + amount.amount

    if (newTotal <= account.limits.dailyDebitLimit) {
      Valid(())
    } else {
      Invalid(List(LimitExceededError(
        "Daily Debit",
        newTotal,
        account.limits.dailyDebitLimit
      )))
    }
  }

  private def validateMaximumBalance(
    account: BankAccount,
    amount: Money
  ): ValidationResult[Unit] = {
    val newBalance = account.balance.amount + amount.amount

    if (newBalance <= account.limits.maximumBalance) {
      Valid(())
    } else {
      Invalid(List(LimitExceededError(
        "Maximum Balance",
        newBalance,
        account.limits.maximumBalance
      )))
    }
  }

  private def validateAccountStatus(
    account: BankAccount
  ): ValidationResult[Unit] = {
    account.status match {
      case AccountStatus.Active => Valid(())
      case AccountStatus.Frozen => Invalid(List(AccountFrozenError(account.id)))
      case AccountStatus.Suspended => Invalid(List(AccountSuspendedError(account.id)))
      case AccountStatus.Closed => Invalid(List(AccountClosedError(account.id)))
    }
  }
}

case class DebitOperation(accountId: AccountId, amount: Money)
case class CreditOperation(accountId: AccountId, amount: Money)
```

### Invariants complexes : règles métier bancaires

Les règles métier bancaires sont souvent complexes et impliquent plusieurs agrégats. Voici comment modéliser des invariants complexes :

```scala
// Invariant : Conservation comptable (partie double)
object DoubleEntryAccountingInvariant {
  
  case class AccountingEntry(
    debitAccount: AccountId,
    creditAccount: AccountId,
    amount: Money,
    description: String
  )

  def validateDoubleEntry(
    entry: AccountingEntry,
    debitAccount: BankAccount,
    creditAccount: BankAccount
  ): ValidationResult[AccountingEntry] = {
    (
      validateAccountsExist(debitAccount, creditAccount),
      validateSameCurrency(debitAccount, creditAccount, entry.amount),
      validateAmountPositive(entry.amount),
      validateAccountsDifferent(debitAccount.id, creditAccount.id)
    ).mapN { (_, _, _, _) => entry }
  }

  // Application de l'entrée comptable en préservant l'invariant
  def applyDoubleEntry(
    entry: AccountingEntry,
    debitAccount: BankAccount,
    creditAccount: BankAccount
  ): ValidationResult[(BankAccount, BankAccount)] = {
    for {
      validatedEntry <- validateDoubleEntry(entry, debitAccount, creditAccount)
      debited <- debitAccount.debit(
        validatedEntry.amount,
        s"Debit: ${validatedEntry.description}"
      ).toValidated.leftMap(errors => List(errors.head))
      credited <- creditAccount.credit(
        validatedEntry.amount,
        s"Credit: ${validatedEntry.description}"
      ).toValidated.leftMap(errors => List(errors.head))
    } yield (debited, credited)
  }

  private def validateAccountsExist(
    debitAccount: BankAccount,
    creditAccount: BankAccount
  ): ValidationResult[Unit] = {
    // Vérification que les comptes existent et sont valides
    Valid(())
  }

  private def validateSameCurrency(
    debitAccount: BankAccount,
    creditAccount: BankAccount,
    amount: Money
  ): ValidationResult[Unit] = {
    if (debitAccount.currency == creditAccount.currency && 
        debitAccount.currency == amount.currency) {
      Valid(())
    } else {
      Invalid(List(CurrencyMismatchError(
        debitAccount.currency,
        amount.currency
      )))
    }
  }

  private def validateAmountPositive(amount: Money): ValidationResult[Unit] = {
    if (amount.amount > 0) Valid(()) 
    else Invalid(List(InvalidAmountError(amount.amount, "Amount must be positive")))
  }

  private def validateAccountsDifferent(
    account1: AccountId,
    account2: AccountId
  ): ValidationResult[Unit] = {
    if (account1 != account2) Valid(())
    else Invalid(List(SameAccountError("Debit and credit accounts must be different")))
  }
}

// Invariant : Limites de risque
object RiskLimitInvariant {
  
  case class RiskLimit(
    limitType: RiskLimitType,
    threshold: BigDecimal,
    currentValue: BigDecimal,
    tolerance: BigDecimal = BigDecimal(0.1) // 10% de tolérance
  ) {
    def isBreached: Boolean = currentValue > threshold
    def isNearBreach: Boolean = currentValue > (threshold * (BigDecimal(1) - tolerance))
  }

  sealed trait RiskLimitType
  object RiskLimitType {
    case object VaRLimit extends RiskLimitType
    case object ConcentrationLimit extends RiskLimitType
    case object LeverageLimit extends RiskLimitType
    case object DrawdownLimit extends RiskLimitType
  }

  def validateRiskLimits(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): ValidationResult[Portfolio] = {
    val limits = List(
      validateVaRLimit(portfolio, marketData),
      validateConcentrationLimit(portfolio, marketData),
      validateLeverageLimit(portfolio, marketData),
      validateDrawdownLimit(portfolio, marketData)
    )

    limits.sequence.map(_ => portfolio)
  }

  private def validateVaRLimit(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): ValidationResult[Unit] = {
    val currentVaR = portfolio.calculateVaR(marketData, 0.95)
    val limit = portfolio.riskProfile.varLimits.dailyVaR

    if (currentVaR <= limit) {
      Valid(())
    } else {
      Invalid(List(RiskLimitBreachedError(
        RiskLimitType.VaRLimit,
        currentVaR,
        limit
      )))
    }
  }

  private def validateConcentrationLimit(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): ValidationResult[Unit] = {
    val totalValue = portfolio.totalValue(marketData)
    val concentrationLimits = portfolio.riskProfile.concentrationLimits

    val violations = portfolio.positions.values.flatMap { position =>
      val positionValue = position.quantity * marketData.getPrice(position.instrument.id).getOrElse(BigDecimal(0))
      val concentration = positionValue / totalValue

      concentrationLimits.get(position.instrument.category).map { limit =>
        if (concentration > limit) {
          Some(ConcentrationLimitBreachedError(
            position.instrument.id,
            concentration,
            limit
          ))
        } else {
          None
        }
      }.flatten
    }.toList

    if (violations.isEmpty) Valid(()) else Invalid(violations)
  }

  private def validateLeverageLimit(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): ValidationResult[Unit] = {
    val totalValue = portfolio.totalValue(marketData)
    val cashValue = portfolio.cashBalance.amount
    val leverage = if (cashValue > 0) totalValue / cashValue else BigDecimal(0)

    val maxLeverage = portfolio.riskProfile.maxLeverage

    if (leverage <= maxLeverage) {
      Valid(())
    } else {
      Invalid(List(LeverageLimitBreachedError(leverage, maxLeverage)))
    }
  }

  private def validateDrawdownLimit(
    portfolio: Portfolio,
    marketData: MarketDataProvider
  ): ValidationResult[Unit] = {
    // Calcul simplifié du drawdown
    val currentValue = portfolio.totalValue(marketData)
    val peakValue = portfolio.riskProfile.peakValue.getOrElse(currentValue)
    val drawdown = (peakValue - currentValue) / peakValue
    val maxDrawdown = portfolio.riskProfile.maxDrawdown

    if (drawdown <= maxDrawdown) {
      Valid(())
    } else {
      Invalid(List(DrawdownLimitBreachedError(drawdown, maxDrawdown)))
    }
  }
}
```

### Validation avec types dépendants et preuves

Pour les invariants critiques, Scala permet d'utiliser des techniques avancées comme les types dépendants pour garantir certaines propriétés à la compilation :

```scala
// Types pour représenter des états validés
sealed trait ValidationState
object ValidationState {
  sealed trait Validated extends ValidationState
  sealed trait Unvalidated extends ValidationState
}

// Type paramétré par l'état de validation
case class ValidatedAmount[S <: ValidationState](
  amount: BigDecimal,
  currency: Currency
) {
  // Seules les instances Validated peuvent être utilisées dans les opérations
  def toValidated(implicit ev: S =:= ValidationState.Validated): ValidatedAmount[ValidationState.Validated] = 
    this.asInstanceOf[ValidatedAmount[ValidationState.Validated]]
}

object ValidatedAmount {
  def validate(
    amount: BigDecimal,
    currency: Currency
  ): ValidationResult[ValidatedAmount[ValidationState.Validated]] = {
    AmountValidator.validate(amount).map { validAmount =>
      ValidatedAmount[ValidationState.Validated](validAmount, currency)
    }
  }
}

// Utilisation : les opérations bancaires n'acceptent que des montants validés
case class SafeBankingOperation(
  accountId: AccountId,
  amount: ValidatedAmount[ValidationState.Validated],
  description: String
)

// Cette fonction ne peut être appelée qu'avec un montant validé
def executeOperation(operation: SafeBankingOperation): Either[AccountError, BankAccount] = {
  // L'invariant est garanti par le type
  // ...
}
```

### Tests de validation

Les validations doivent être testées exhaustivement :

```scala
import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers

class BankingOperationValidatorSpec extends AnyFlatSpec with Matchers {

  "AmountValidator" should "reject negative amounts" in {
    val result = AmountValidator.validate(BigDecimal(-100))
    result.isInvalid shouldBe true
    result.fold(
      errors => errors.exists(_.code == "INVALID_AMOUNT"),
      _ => false
    ) shouldBe true
  }

  it should "accept valid amounts" in {
    val result = AmountValidator.validate(BigDecimal(1000.50))
    result.isValid shouldBe true
    result.fold(_ => BigDecimal(0), identity) shouldBe BigDecimal(1000.50)
  }

  "BankingOperationValidator" should "validate debit operations correctly" in {
    val account = BankAccount(
      id = AccountId("ACC001"),
      clientId = ClientId("CLIENT001"),
      accountType = AccountType.Checking,
      balance = Money(BigDecimal(1000), Currency.EUR),
      currency = Currency.EUR,
      status = AccountStatus.Active,
      transactions = Nil,
      limits = AccountLimits(
        minimumBalance = BigDecimal(0),
        maximumBalance = BigDecimal(100000),
        dailyDebitLimit = BigDecimal(5000),
        dailyCreditLimit = BigDecimal(10000)
      )
    )

    val result = BankingOperationValidator.validateDebit(
      account,
      Money(BigDecimal(500), Currency.EUR)
    )

    result.isValid shouldBe true
  }

  it should "reject debit operations with insufficient funds" in {
    val account = BankAccount(
      id = AccountId("ACC001"),
      clientId = ClientId("CLIENT001"),
      accountType = AccountType.Savings, // Pas de découvert autorisé
      balance = Money(BigDecimal(100), Currency.EUR),
      currency = Currency.EUR,
      status = AccountStatus.Active,
      transactions = Nil,
      limits = AccountLimits(
        minimumBalance = BigDecimal(0),
        maximumBalance = BigDecimal(100000),
        dailyDebitLimit = BigDecimal(5000),
        dailyCreditLimit = BigDecimal(10000)
      )
    )

    val result = BankingOperationValidator.validateDebit(
      account,
      Money(BigDecimal(500), Currency.EUR)
    )

    result.isInvalid shouldBe true
    result.fold(
      errors => errors.exists(_.code == "INSUFFICIENT_FUNDS"),
      _ => false
    ) shouldBe true
  }
}
```

### Bonnes pratiques pour les invariants financiers

1. **Validation précoce** : Valider les entrées dès leur réception
2. **Types forts** : Utiliser le système de types pour garantir les invariants à la compilation
3. **Validation fonctionnelle** : Utiliser `Validated` pour accumuler toutes les erreurs
4. **Tests exhaustifs** : Tester tous les cas limites et violations d'invariants
5. **Documentation** : Documenter clairement chaque invariant et sa raison d'être
6. **Monitoring** : Surveiller les violations d'invariants en production

Les invariants financiers sont la colonne vertébrale d'un système bancaire sûr. La validation fonctionnelle en Scala permet de les garantir de manière élégante et sûre, transformant les règles métier en garanties vérifiables.

