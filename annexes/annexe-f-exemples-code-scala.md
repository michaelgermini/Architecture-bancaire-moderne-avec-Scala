# Annexe F — Exemples de code Scala complets

## Patterns et implémentations pratiques pour systèmes bancaires

Cette annexe présente des exemples de code Scala complets et production-ready pour les systèmes bancaires, couvrant les patterns les plus courants.

> 💡 **Conseil** : Les types sécurisés (Newtype, Refined) éliminent une classe entière d'erreurs à la compilation. Investissez dans la modélisation du domaine avant d'écrire la logique métier.

### Tableau de comparaison des stratégies de typage

| Stratégie | Sécurité | Performance | Lisibilité | Cas d'usage |
|-----------|----------|-------------|------------|-------------|
| **Primitifs** | Faible | Maximale | Faible | Prototypage rapide |
| **Value Classes** | Moyenne | Maximale | Moyenne | Types wrapper simples |
| **Newtype** | Élevée | Maximale | Élevée | IDs, références |
| **Refined Types** | Très élevée | Élevée | Élevée | Validation à la compilation |
| **Case Classes** | Élevée | Moyenne | Très élevée | Structures complexes |

> ⚠️ **Attention** : Les types raffinés (Refined) peuvent augmenter le temps de compilation. Utilisez-les pour les validations critiques, pas partout.

### Formules de validation financière

**Validation IBAN :**
```
IBAN valide si :
1. Format : 2 lettres (code pays) + 2 chiffres (clé) + jusqu'à 30 caractères
2. Clé de contrôle valide selon algorithme MOD-97-10
```

**Validation montant :**
```
Montant valide si :
1. Montant > 0 (strictement positif)
2. Précision ≤ 2 décimales (pour devises standard)
3. Montant ≤ Limite maximale du compte
```

**Calcul de solde après transaction :**
```
Nouveau solde = Ancien solde + Montant transaction
Si transaction DEBIT : Nouveau solde = Solde - Montant
Si transaction CREDIT : Nouveau solde = Solde + Montant
```

### Domain Model avec types sécurisés

```scala
package com.bank.domain

import eu.timepit.refined.api.Refined
import eu.timepit.refined.numeric.Positive
import eu.timepit.refined.string.MatchesRegex
import io.estatico.newtype.macros.newtype
import java.time.Instant
import java.util.UUID

// Types nouveaux pour éviter les primitifs
@newtype case class AccountId(value: UUID)
@newtype case class TransactionId(value: UUID)
@newtype case class CustomerId(value: UUID)

// Types raffinés pour validation à la compilation
type Iban = String Refined MatchesRegex["[A-Z]{2}[0-9]{2}[A-Z0-9]{4}[0-9]{7}([A-Z0-9]?){0,16}"]
type PositiveAmount = BigDecimal Refined Positive
type CurrencyCode = String Refined MatchesRegex["[A-Z]{3}"]

// Modèles de domaine immutables
sealed trait AccountStatus
object AccountStatus {
  case object Active extends AccountStatus
  case object Suspended extends AccountStatus
  case object Closed extends AccountStatus
}

case class Money(
  amount: PositiveAmount,
  currency: CurrencyCode
) {
  // Opération d'addition avec validation de devise
  // Formule : Montant résultat = Montant1 + Montant2 (si même devise)
  def +(other: Money): Either[String, Money] =
    if (currency == other.currency)
      Right(Money(amount + other.amount, currency))
    else
      Left(s"Cannot add ${currency} and ${other.currency}")
  
  // Opération de soustraction avec vérification de solde
  // Formule : Nouveau solde = Solde actuel - Montant (si solde suffisant)
  def -(other: Money): Either[String, Money] =
    if (currency == other.currency && amount > other.amount)
      Right(Money(amount - other.amount, currency))
    else
      Left("Insufficient funds or currency mismatch")
  
  // Conversion de devise (simplifié, nécessite taux de change)
  def convertTo(targetCurrency: CurrencyCode, exchangeRate: BigDecimal): Money = {
    Money(amount * exchangeRate, targetCurrency)
  }
  
> ✓ **Bonnes pratiques** : Utilisez `Either` pour les opérations qui peuvent échouer. Cela force la gestion explicite des erreurs et évite les exceptions silencieuses.
}

case class Account(
  id: AccountId,
  customerId: CustomerId,
  iban: Iban,
  balance: Money,
  status: AccountStatus,
  createdAt: Instant,
  updatedAt: Instant
) {
  def deposit(amount: Money): Either[String, Account] =
    if (status != AccountStatus.Active)
      Left("Account is not active")
    else
      (balance + amount).map(newBalance =>
        copy(
          balance = newBalance,
          updatedAt = Instant.now()
        )
      )
  
  def withdraw(amount: Money): Either[String, Account] =
    if (status != AccountStatus.Active)
      Left("Account is not active")
    else
      (balance - amount).map(newBalance =>
        copy(
          balance = newBalance,
          updatedAt = Instant.now()
        )
      )
}

sealed trait TransactionType
object TransactionType {
  case object Deposit extends TransactionType
  case object Withdrawal extends TransactionType
  case object Transfer extends TransactionType
  case object Payment extends TransactionType
}

case class Transaction(
  id: TransactionId,
  accountId: AccountId,
  transactionType: TransactionType,
  amount: Money,
  description: String,
  timestamp: Instant,
  status: TransactionStatus
)

sealed trait TransactionStatus
object TransactionStatus {
  case object Pending extends TransactionStatus
  case object Completed extends TransactionStatus
  case object Failed extends TransactionStatus
  case object Cancelled extends TransactionStatus
}
```

### Repository pattern avec Doobie

```scala
package com.bank.persistence

import com.bank.domain._
import doobie._
import doobie.implicits._
import doobie.postgres.implicits._
import cats.effect.IO
import cats.implicits._

trait AccountRepository[F[_]] {
  def findById(id: AccountId): F[Option[Account]]
  def findByIban(iban: Iban): F[Option[Account]]
  def findByCustomerId(customerId: CustomerId): F[List[Account]]
  def save(account: Account): F[Account]
  def update(account: Account): F[Account]
}

class DoobieAccountRepository(transactor: Transactor[IO]) extends AccountRepository[IO] {
  
  implicit val accountIdMeta: Meta[AccountId] = Meta[UUID].imap(AccountId.apply)(_.value)
  implicit val customerIdMeta: Meta[CustomerId] = Meta[UUID].imap(CustomerId.apply)(_.value)
  implicit val moneyMeta: Meta[Money] = Meta[(BigDecimal, String)].imap {
    case (amount, currency) => Money(BigDecimal(amount), currency)
  }(money => (money.amount.value, money.currency.value))
  
  override def findById(id: AccountId): IO[Option[Account]] =
    sql"""
      SELECT id, customer_id, iban, balance_amount, balance_currency, 
             status, created_at, updated_at
      FROM accounts
      WHERE id = ${id.value}
    """
      .query[Account]
      .option
      .transact(transactor)
  
  override def findByIban(iban: Iban): IO[Option[Account]] =
    sql"""
      SELECT id, customer_id, iban, balance_amount, balance_currency, 
             status, created_at, updated_at
      FROM accounts
      WHERE iban = ${iban.value}
    """
      .query[Account]
      .option
      .transact(transactor)
  
  override def findByCustomerId(customerId: CustomerId): IO[List[Account]] =
    sql"""
      SELECT id, customer_id, iban, balance_amount, balance_currency, 
             status, created_at, updated_at
      FROM accounts
      WHERE customer_id = ${customerId.value}
      ORDER BY created_at DESC
    """
      .query[Account]
      .to[List]
      .transact(transactor)
  
  override def save(account: Account): IO[Account] =
    sql"""
      INSERT INTO accounts (id, customer_id, iban, balance_amount, balance_currency, 
                          status, created_at, updated_at)
      VALUES (${account.id.value}, ${account.customerId.value}, ${account.iban.value},
              ${account.balance.amount.value}, ${account.balance.currency.value},
              ${account.status.toString}, ${account.createdAt}, ${account.updatedAt})
    """
      .update
      .run
      .transact(transactor)
      .as(account)
  
  override def update(account: Account): IO[Account] =
    sql"""
      UPDATE accounts
      SET balance_amount = ${account.balance.amount.value},
          balance_currency = ${account.balance.currency.value},
          status = ${account.status.toString},
          updated_at = ${account.updatedAt}
      WHERE id = ${account.id.value}
    """
      .update
      .run
      .transact(transactor)
      .as(account)
}
```

### Service layer avec Cats Effect

```scala
package com.bank.service

import com.bank.domain._
import com.bank.persistence.AccountRepository
import cats.effect.IO
import cats.implicits._
import java.time.Instant

class AccountService[F[_]: Sync](
  accountRepo: AccountRepository[F],
  eventPublisher: EventPublisher[F]
) {
  
  def openAccount(
    customerId: CustomerId,
    iban: Iban,
    initialBalance: Money
  ): F[Account] = {
    val account = Account(
      id = AccountId(UUID.randomUUID()),
      customerId = customerId,
      iban = iban,
      balance = initialBalance,
      status = AccountStatus.Active,
      createdAt = Instant.now(),
      updatedAt = Instant.now()
    )
    
    for {
      saved <- accountRepo.save(account)
      _ <- eventPublisher.publish(AccountOpened(saved))
    } yield saved
  }
  
  def deposit(
    accountId: AccountId,
    amount: Money
  ): F[Either[String, Account]] = {
    for {
      accountOpt <- accountRepo.findById(accountId)
      result <- accountOpt match {
        case None => 
          Sync[F].pure(Left("Account not found"))
        case Some(account) =>
          account.deposit(amount) match {
            case Left(error) => 
              Sync[F].pure(Left(error))
            case Right(updated) =>
              for {
                saved <- accountRepo.update(updated)
                _ <- eventPublisher.publish(FundsDeposited(saved.id, amount))
              } yield Right(saved)
          }
      }
    } yield result
  }
  
  def withdraw(
    accountId: AccountId,
    amount: Money
  ): F[Either[String, Account]] = {
    for {
      accountOpt <- accountRepo.findById(accountId)
      result <- accountOpt match {
        case None => 
          Sync[F].pure(Left("Account not found"))
        case Some(account) =>
          account.withdraw(amount) match {
            case Left(error) => 
              Sync[F].pure(Left(error))
            case Right(updated) =>
              for {
                saved <- accountRepo.update(updated)
                _ <- eventPublisher.publish(FundsWithdrawn(saved.id, amount))
              } yield Right(saved)
          }
      }
    } yield result
  }
  
  def transfer(
    fromAccountId: AccountId,
    toAccountId: AccountId,
    amount: Money
  ): F[Either[String, (Account, Account)]] = {
    for {
      fromOpt <- accountRepo.findById(fromAccountId)
      toOpt <- accountRepo.findById(toAccountId)
      result <- (fromOpt, toOpt) match {
        case (None, _) => Sync[F].pure(Left("Source account not found"))
        case (_, None) => Sync[F].pure(Left("Destination account not found"))
        case (Some(from), Some(to)) =>
          (from.withdraw(amount), to.deposit(amount)) match {
            case (Left(error), _) => Sync[F].pure(Left(error))
            case (_, Left(error)) => Sync[F].pure(Left(error))
            case (Right(fromUpdated), Right(toUpdated)) =>
              for {
                savedFrom <- accountRepo.update(fromUpdated)
                savedTo <- accountRepo.update(toUpdated)
                _ <- eventPublisher.publish(TransferCompleted(
                  fromAccountId, toAccountId, amount
                ))
              } yield Right((savedFrom, savedTo))
          }
      }
    } yield result
  }
}
```

### API REST avec http4s et Tapir

```scala
package com.bank.api

import com.bank.domain._
import com.bank.service.AccountService
import sttp.tapir._
import sttp.tapir.json.circe._
import sttp.tapir.generic.auto._
import io.circe.generic.auto._
import org.http4s.HttpRoutes
import org.http4s.dsl.Http4sDsl
import cats.effect.IO
import cats.implicits._

case class CreateAccountRequest(
  customerId: String,
  iban: String,
  initialBalance: BigDecimal,
  currency: String
)

case class DepositRequest(
  amount: BigDecimal,
  currency: String
)

case class AccountResponse(
  id: String,
  customerId: String,
  iban: String,
  balance: BigDecimal,
  currency: String,
  status: String
)

class AccountRoutes(accountService: AccountService[IO]) {
  
  val dsl = Http4sDsl[IO]
  import dsl._
  
  val createAccountEndpoint = endpoint
    .post
    .in("api" / "v1" / "accounts")
    .in(jsonBody[CreateAccountRequest])
    .out(jsonBody[AccountResponse])
    .errorOut(stringBody)
    .description("Create a new bank account")
  
  val getAccountEndpoint = endpoint
    .get
    .in("api" / "v1" / "accounts" / path[String]("accountId"))
    .out(jsonBody[AccountResponse])
    .errorOut(stringBody)
    .description("Get account by ID")
  
  val depositEndpoint = endpoint
    .post
    .in("api" / "v1" / "accounts" / path[String]("accountId") / "deposit")
    .in(jsonBody[DepositRequest])
    .out(jsonBody[AccountResponse])
    .errorOut(stringBody)
    .description("Deposit funds to account")
  
  val routes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case req @ POST -> Root / "api" / "v1" / "accounts" =>
      for {
        request <- req.as[CreateAccountRequest]
        account <- accountService.openAccount(
          CustomerId(UUID.fromString(request.customerId)),
          Iban(request.iban),
          Money(BigDecimal(request.initialBalance), CurrencyCode(request.currency))
        )
        response = AccountResponse(
          account.id.value.toString,
          account.customerId.value.toString,
          account.iban.value,
          account.balance.amount.value,
          account.balance.currency.value,
          account.status.toString
        )
        result <- Ok(response)
      } yield result
    
    case GET -> Root / "api" / "v1" / "accounts" / accountId =>
      for {
        accountOpt <- accountService.findById(AccountId(UUID.fromString(accountId)))
        result <- accountOpt match {
          case None => NotFound("Account not found")
          case Some(account) =>
            val response = AccountResponse(
              account.id.value.toString,
              account.customerId.value.toString,
              account.iban.value,
              account.balance.amount.value,
              account.balance.currency.value,
              account.status.toString
            )
            Ok(response)
        }
      } yield result
    
    case req @ POST -> Root / "api" / "v1" / "accounts" / accountId / "deposit" =>
      for {
        request <- req.as[DepositRequest]
        result <- accountService.deposit(
          AccountId(UUID.fromString(accountId)),
          Money(BigDecimal(request.amount), CurrencyCode(request.currency))
        )
        response <- result match {
          case Left(error) => BadRequest(error)
          case Right(account) =>
            val response = AccountResponse(
              account.id.value.toString,
              account.customerId.value.toString,
              account.iban.value,
              account.balance.amount.value,
              account.balance.currency.value,
              account.status.toString
            )
            Ok(response)
        }
      } yield response
  }
}
```

### Event Sourcing avec Akka Persistence

```scala
package com.bank.eventsourcing

import akka.actor.typed.{ActorRef, Behavior}
import akka.persistence.typed.PersistenceId
import akka.persistence.typed.scaladsl.{Effect, EventSourcedBehavior}
import com.bank.domain._

sealed trait AccountCommand
object AccountCommand {
  case class Deposit(amount: Money, replyTo: ActorRef[DepositResult]) extends AccountCommand
  case class Withdraw(amount: Money, replyTo: ActorRef[WithdrawResult]) extends AccountCommand
  case class GetBalance(replyTo: ActorRef[BalanceResponse]) extends AccountCommand
}

sealed trait AccountEvent
object AccountEvent {
  case class Deposited(amount: Money, timestamp: Instant) extends AccountEvent
  case class Withdrawn(amount: Money, timestamp: Instant) extends AccountEvent
  case class AccountOpened(account: Account) extends AccountEvent
}

sealed trait DepositResult
object DepositResult {
  case class Success(account: Account) extends DepositResult
  case class Failed(reason: String) extends DepositResult
}

sealed trait WithdrawResult
object WithdrawResult {
  case class Success(account: Account) extends WithdrawResult
  case class Failed(reason: String) extends WithdrawResult
}

case class BalanceResponse(balance: Money)

case class AccountState(
  account: Account,
  events: List[AccountEvent] = Nil
) {
  def applyEvent(event: AccountEvent): AccountState = event match {
    case AccountEvent.AccountOpened(newAccount) =>
      copy(account = newAccount, events = event :: events)
    case AccountEvent.Deposited(amount, _) =>
      account.deposit(amount) match {
        case Right(updated) => copy(account = updated, events = event :: events)
        case Left(_) => this
      }
    case AccountEvent.Withdrawn(amount, _) =>
      account.withdraw(amount) match {
        case Right(updated) => copy(account = updated, events = event :: events)
        case Left(_) => this
      }
  }
}

object AccountActor {
  
  def apply(accountId: AccountId): Behavior[AccountCommand] =
    EventSourcedBehavior[AccountCommand, AccountEvent, AccountState](
      persistenceId = PersistenceId.ofUniqueId(s"account-${accountId.value}"),
      emptyState = AccountState(
        Account(
          id = accountId,
          customerId = CustomerId(UUID.randomUUID()),
          iban = Iban("FR1420041010050500013M02606"),
          balance = Money(BigDecimal(0), CurrencyCode("EUR")),
          status = AccountStatus.Active,
          createdAt = Instant.now(),
          updatedAt = Instant.now()
        )
      ),
      commandHandler = commandHandler,
      eventHandler = (state, event) => state.applyEvent(event)
    )
  
  private val commandHandler: (AccountState, AccountCommand) => Effect[AccountEvent, AccountState] = {
    (state, command) =>
      command match {
        case AccountCommand.Deposit(amount, replyTo) =>
          if (state.account.status != AccountStatus.Active) {
            Effect.reply(replyTo)(DepositResult.Failed("Account is not active"))
          } else {
            Effect
              .persist(AccountEvent.Deposited(amount, Instant.now()))
              .thenReply(replyTo) { updatedState =>
                DepositResult.Success(updatedState.account)
              }
          }
        
        case AccountCommand.Withdraw(amount, replyTo) =>
          if (state.account.status != AccountStatus.Active) {
            Effect.reply(replyTo)(WithdrawResult.Failed("Account is not active"))
          } else {
            state.account.withdraw(amount) match {
              case Left(error) =>
                Effect.reply(replyTo)(WithdrawResult.Failed(error))
              case Right(_) =>
                Effect
                  .persist(AccountEvent.Withdrawn(amount, Instant.now()))
                  .thenReply(replyTo) { updatedState =>
                    WithdrawResult.Success(updatedState.account)
                  }
            }
          }
        
        case AccountCommand.GetBalance(replyTo) =>
          Effect.reply(replyTo)(BalanceResponse(state.account.balance))
      }
  }
}
```

### Kafka Producer/Consumer avec FS2 Kafka

```scala
package com.bank.messaging

import fs2.kafka._
import cats.effect.IO
import cats.effect.unsafe.implicits.global
import io.circe.generic.auto._
import io.circe.syntax._

case class AccountEventMessage(
  eventId: String,
  eventType: String,
  accountId: String,
  amount: Option[BigDecimal],
  currency: Option[String],
  timestamp: Long
)

class KafkaEventPublisher(bootstrapServers: String) {
  
  val producerSettings = ProducerSettings[IO, String, String]
    .withBootstrapServers(bootstrapServers)
    .withRetries(10)
    .withAcks(Acks.All)
    .withEnableIdempotence(true)
  
  val producer = KafkaProducer.resource(producerSettings)
  
  def publish(event: AccountEventMessage): IO[Unit] = {
    producer.use { p =>
      val record = ProducerRecord(
        topic = "banking.account.events",
        key = event.accountId,
        value = event.asJson.noSpaces
      )
      p.produce(ProducerRecords.one(record)).flatten
    }
  }
}

class KafkaEventConsumer(
  bootstrapServers: String,
  groupId: String,
  handler: AccountEventMessage => IO[Unit]
) {
  
  val consumerSettings = ConsumerSettings[IO, String, String]
    .withBootstrapServers(bootstrapServers)
    .withGroupId(groupId)
    .withAutoOffsetReset(AutoOffsetReset.Earliest)
    .withEnableAutoCommit(false)
  
  def consume: fs2.Stream[IO, Unit] = {
    KafkaConsumer.stream(consumerSettings)
      .evalTap(_.subscribeTo("banking.account.events"))
      .flatMap(_.stream)
      .evalMap { committable =>
        for {
          message <- IO.fromEither(
            io.circe.parser.decode[AccountEventMessage](committable.record.value)
          )
          _ <- handler(message)
          _ <- committable.offset.commit
        } yield ()
      }
  }
}
```

Ces exemples montrent comment structurer du code Scala production-ready pour des systèmes bancaires, en utilisant les meilleures pratiques de programmation fonctionnelle, de types sécurisés et d'architecture réactive.

