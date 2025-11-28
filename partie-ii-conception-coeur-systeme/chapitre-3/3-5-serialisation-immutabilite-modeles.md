# 3.5. Sérialisation et immutabilité des modèles

## La persistance sûre : sérialiser sans compromettre l'intégrité

Dans un système bancaire distribué, les modèles de domaine doivent être sérialisés pour être transmis entre services, stockés dans des bases de données, ou répliqués entre nœuds. La sérialisation doit préserver l'intégrité des données financières tout en maintenant l'immuabilité des modèles.

Scala offre plusieurs bibliothèques de sérialisation qui respectent l'immuabilité et permettent la versioning, essentielles pour les systèmes bancaires qui évoluent dans le temps.

### Sérialisation avec Circe (JSON)

Circe est une bibliothèque de sérialisation JSON fonctionnelle qui respecte l'immuabilité :

```scala
import io.circe._
import io.circe.generic.semiauto._
import io.circe.syntax._

// Modèles immutables avec sérialisation Circe
case class BankAccount(
  id: AccountId,
  clientId: ClientId,
  accountType: AccountType,
  balance: Money,
  currency: Currency,
  status: AccountStatus,
  version: Long
)

// Codecs implicites pour les types personnalisés
object BankAccount {
  implicit val accountIdEncoder: Encoder[AccountId] = 
    Encoder.encodeString.contramap(_.value)
  
  implicit val accountIdDecoder: Decoder[AccountId] = 
    Decoder.decodeString.map(AccountId.apply)

  implicit val clientIdEncoder: Encoder[ClientId] = 
    Encoder.encodeString.contramap(_.value)
  
  implicit val clientIdDecoder: Decoder[ClientId] = 
    Decoder.decodeString.map(ClientId.apply)

  implicit val moneyEncoder: Encoder[Money] = 
    Encoder.forProduct2("amount", "currency")(m => (m.amount, m.currency))
  
  implicit val moneyDecoder: Decoder[Money] = 
    Decoder.forProduct2("amount", "currency")(Money.apply)

  implicit val accountTypeEncoder: Encoder[AccountType] = 
    Encoder.encodeString.contramap {
      case AccountType.Checking => "CHECKING"
      case AccountType.Savings => "SAVINGS"
      case AccountType.Investment => "INVESTMENT"
    }
  
  implicit val accountTypeDecoder: Decoder[AccountType] = 
    Decoder.decodeString.emap {
      case "CHECKING" => Right(AccountType.Checking)
      case "KAVINGS" => Right(AccountType.Savings)
      case "INVESTMENT" => Right(AccountType.Investment)
      case other => Left(s"Unknown account type: $other")
    }

  implicit val accountStatusEncoder: Encoder[AccountStatus] = 
    Encoder.encodeString.contramap {
      case AccountStatus.Active => "ACTIVE"
      case AccountStatus.Frozen => "FROZEN"
      case AccountStatus.Suspended => "SUSPENDED"
      case AccountStatus.Closed => "CLOSED"
    }
  
  implicit val accountStatusDecoder: Decoder[AccountStatus] = 
    Decoder.decodeString.emap {
      case "ACTIVE" => Right(AccountStatus.Active)
      case "FROZEN" => Right(AccountStatus.Frozen)
      case "SUSPENDED" => Right(AccountStatus.Suspended)
      case "CLOSED" => Right(AccountStatus.Closed)
      case other => Left(s"Unknown account status: $other")
    }

  // Codec automatique pour BankAccount
  implicit val bankAccountEncoder: Encoder[BankAccount] = deriveEncoder
  implicit val bankAccountDecoder: Decoder[BankAccount] = deriveDecoder
}

// Utilisation
object SerializationExample {
  def serializeAccount(account: BankAccount): String = {
    account.asJson.noSpaces
  }

  def deserializeAccount(json: String): Either[Error, BankAccount] = {
    parser.decode[BankAccount](json)
  }
}
```

### Sérialisation binaire avec ScalaPB (Protocol Buffers)

Pour les systèmes haute performance, Protocol Buffers offre une sérialisation binaire efficace :

```protobuf
// account.proto
syntax = "proto3";

package banking;

message BankAccount {
  string id = 1;
  string client_id = 2;
  AccountType account_type = 3;
  Money balance = 4;
  string currency = 5;
  AccountStatus status = 6;
  int64 version = 7;
}

message Money {
  string amount = 1; // Utiliser string pour BigDecimal
  string currency = 2;
}

enum AccountType {
  CHECKING = 0;
  SAVINGS = 1;
  INVESTMENT = 2;
}

enum AccountStatus {
  ACTIVE = 0;
  FROZEN = 1;
  SUSPENDED = 2;
  CLOSED = 3;
}
```

```scala
// Code généré par ScalaPB
import banking.account.{AccountType, AccountStatus, BankAccount => ProtoBankAccount, Money => ProtoMoney}

// Conversion entre modèles de domaine et Protobuf
object AccountProtoConverter {
  def toProto(account: BankAccount): ProtoBankAccount = {
    ProtoBankAccount(
      id = account.id.value,
      clientId = account.clientId.value,
      accountType = accountTypeToProto(account.accountType),
      balance = Some(moneyToProto(account.balance)),
      currency = account.currency.code,
      status = accountStatusToProto(account.status),
      version = account.version
    )
  }

  def fromProto(proto: ProtoBankAccount): Either[ConversionError, BankAccount] = {
    for {
      accountId <- AccountId.fromString(proto.id).toRight(InvalidAccountId(proto.id))
      clientId <- ClientId.fromString(proto.clientId).toRight(InvalidClientId(proto.clientId))
      accountType <- protoAccountTypeToDomain(proto.accountType)
      balance <- proto.balance.map(moneyFromProto).getOrElse(Left(MissingBalance))
      currency <- Currency.fromCode(proto.currency).toRight(InvalidCurrency(proto.currency))
      status <- protoAccountStatusToDomain(proto.status)
    } yield BankAccount(
      id = accountId,
      clientId = clientId,
      accountType = accountType,
      balance = balance,
      currency = currency,
      status = status,
      version = proto.version
    )
  }

  private def accountTypeToProto(accountType: AccountType): AccountType = {
    accountType match {
      case AccountType.Checking => AccountType.CHECKING
      case AccountType.Savings => AccountType.SAVINGS
      case AccountType.Investment => AccountType.INVESTMENT
    }
  }

  private def protoAccountTypeToDomain(proto: AccountType): Either[ConversionError, AccountType] = {
    proto match {
      case AccountType.CHECKING => Right(AccountType.Checking)
      case AccountType.SAVINGS => Right(AccountType.Savings)
      case AccountType.INVESTMENT => Right(AccountType.Investment)
      case _ => Left(UnknownAccountType(proto.value))
    }
  }

  private def moneyToProto(money: Money): ProtoMoney = {
    ProtoMoney(
      amount = money.amount.toString(),
      currency = money.currency.code
    )
  }

  private def moneyFromProto(proto: ProtoMoney): Either[ConversionError, Money] = {
    for {
      amount <- Either.catchNonFatal(BigDecimal(proto.amount))
        .left.map(_ => InvalidAmount(proto.amount))
      currency <- Currency.fromCode(proto.currency)
        .toRight(InvalidCurrency(proto.currency))
    } yield Money(amount, currency)
  }

  private def accountStatusToProto(status: AccountStatus): AccountStatus = {
    status match {
      case AccountStatus.Active => AccountStatus.ACTIVE
      case AccountStatus.Frozen => AccountStatus.FROZEN
      case AccountStatus.Suspended => AccountStatus.SUSPENDED
      case AccountStatus.Closed => AccountStatus.CLOSED
    }
  }

  private def protoAccountStatusToDomain(proto: AccountStatus): Either[ConversionError, AccountStatus] = {
    proto match {
      case AccountStatus.ACTIVE => Right(AccountStatus.Active)
      case AccountStatus.FROZEN => Right(AccountStatus.Frozen)
      case AccountStatus.SUSPENDED => Right(AccountStatus.Suspended)
      case AccountStatus.CLOSED => Right(AccountStatus.Closed)
      case _ => Left(UnknownAccountStatus(proto.value))
    }
  }
}

sealed trait ConversionError
case class InvalidAccountId(value: String) extends ConversionError
case class InvalidClientId(value: String) extends ConversionError
case class InvalidCurrency(value: String) extends ConversionError
case class InvalidAmount(value: String) extends ConversionError
case class MissingBalance extends ConversionError
case class UnknownAccountType(value: Int) extends ConversionError
case class UnknownAccountStatus(value: Int) extends ConversionError
```

### Sérialisation avec Akka Serialization

Pour les systèmes Akka, la sérialisation est cruciale pour la communication entre acteurs :

```scala
import akka.serialization.Serializer
import akka.actor.ExtendedActorSystem

// Sérialiseur personnalisé pour BankAccount
class BankAccountSerializer(system: ExtendedActorSystem) extends Serializer {
  override def identifier: Int = 12345

  override def includeManifest: Boolean = true

  override def toBinary(obj: AnyRef): Array[Byte] = {
    obj match {
      case account: BankAccount =>
        val json = account.asJson.noSpaces
        json.getBytes("UTF-8")
      case _ =>
        throw new IllegalArgumentException(s"Unknown type: ${obj.getClass}")
    }
  }

  override def fromBinary(bytes: Array[Byte], manifest: Option[Class[_]]): AnyRef = {
    val json = new String(bytes, "UTF-8")
    parser.decode[BankAccount](json) match {
      case Right(account) => account
      case Left(error) =>
        throw new IllegalArgumentException(s"Failed to deserialize: ${error.getMessage}")
    }
  }
}

// Configuration Akka
object AkkaSerializationConfig {
  val config = """
    akka {
      actor {
        serializers {
          bank-account = "com.bank.serialization.BankAccountSerializer"
        }
        serialization-bindings {
          "com.bank.domain.BankAccount" = bank-account
        }
      }
    }
  """
}
```

### Versioning et migration de schémas

Pour les systèmes qui évoluent, la gestion des versions est essentielle :

```scala
// Modèle avec versioning
sealed trait AccountModel {
  def version: Int
}

case class BankAccountV1(
  id: String,
  clientId: String,
  balance: BigDecimal,
  currency: String
) extends AccountModel {
  def version: Int = 1
}

case class BankAccountV2(
  id: String,
  clientId: String,
  balance: BigDecimal,
  currency: String,
  accountType: String,
  status: String
) extends AccountModel {
  def version: Int = 2
}

// Migrateur de versions
object AccountModelMigrator {
  def migrate(model: AccountModel): BankAccount = {
    model match {
      case v1: BankAccountV1 =>
        migrateV1ToV2(v1)
      
      case v2: BankAccountV2 =>
        migrateV2ToCurrent(v2)
      
      case current: BankAccount =>
        current
    }
  }

  private def migrateV1ToV2(v1: BankAccountV1): BankAccount = {
    BankAccount(
      id = AccountId(v1.id),
      clientId = ClientId(v1.clientId),
      accountType = AccountType.Checking, // Valeur par défaut
      balance = Money(v1.balance, Currency.fromCode(v1.currency).get),
      currency = Currency.fromCode(v1.currency).get,
      status = AccountStatus.Active, // Valeur par défaut
      version = 0L
    )
  }

  private def migrateV2ToCurrent(v2: BankAccountV2): BankAccount = {
    BankAccount(
      id = AccountId(v2.id),
      clientId = ClientId(v2.clientId),
      accountType = AccountType.fromString(v2.accountType).getOrElse(AccountType.Checking),
      balance = Money(v2.balance, Currency.fromCode(v2.currency).get),
      currency = Currency.fromCode(v2.currency).get,
      status = AccountStatus.fromString(v2.status).getOrElse(AccountStatus.Active),
      version = 0L
    )
  }
}
```

### Sérialisation d'événements pour Event Sourcing

Pour Event Sourcing, les événements doivent être sérialisés de manière versionnée :

```scala
// Événements de domaine avec sérialisation
sealed trait DomainEvent {
  def eventType: String
  def version: Int
  def occurredAt: Instant
}

object DomainEvent {
  case class AccountCreatedV1(
    accountId: String,
    clientId: String,
    initialBalance: BigDecimal,
    occurredAt: Instant = Instant.now()
  ) extends DomainEvent {
    def eventType: String = "AccountCreated"
    def version: Int = 1
  }

  case class AccountCreatedV2(
    accountId: String,
    clientId: String,
    initialBalance: BigDecimal,
    accountType: String,
    occurredAt: Instant = Instant.now()
  ) extends DomainEvent {
    def eventType: String = "AccountCreated"
    def version: Int = 2
  }

  // Sérialisation JSON avec version
  implicit val domainEventEncoder: Encoder[DomainEvent] = {
    case event: AccountCreatedV1 =>
      Json.obj(
        "eventType" -> event.eventType.asJson,
        "version" -> event.version.asJson,
        "accountId" -> event.accountId.asJson,
        "clientId" -> event.clientId.asJson,
        "initialBalance" -> event.initialBalance.asJson,
        "occurredAt" -> event.occurredAt.toEpochMilli.asJson
      )
    case event: AccountCreatedV2 =>
      Json.obj(
        "eventType" -> event.eventType.asJson,
        "version" -> event.version.asJson,
        "accountId" -> event.accountId.asJson,
        "clientId" -> event.clientId.asJson,
        "initialBalance" -> event.initialBalance.asJson,
        "accountType" -> event.accountType.asJson,
        "occurredAt" -> event.occurredAt.toEpochMilli.asJson
      )
  }

  implicit val domainEventDecoder: Decoder[DomainEvent] = (c: HCursor) => {
    for {
      eventType <- c.downField("eventType").as[String]
      version <- c.downField("version").as[Int]
      event <- (eventType, version) match {
        case ("AccountCreated", 1) => decodeAccountCreatedV1(c)
        case ("AccountCreated", 2) => decodeAccountCreatedV2(c)
        case _ => Left(DecodingFailure(s"Unknown event type: $eventType v$version", c.history))
      }
    } yield event
  }

  private def decodeAccountCreatedV1(c: HCursor): Decoder.Result[AccountCreatedV1] = {
    for {
      accountId <- c.downField("accountId").as[String]
      clientId <- c.downField("clientId").as[String]
      initialBalance <- c.downField("initialBalance").as[BigDecimal]
      occurredAt <- c.downField("occurredAt").as[Long].map(Instant.ofEpochMilli)
    } yield AccountCreatedV1(accountId, clientId, initialBalance, occurredAt)
  }

  private def decodeAccountCreatedV2(c: HCursor): Decoder.Result[AccountCreatedV2] = {
    for {
      accountId <- c.downField("accountId").as[String]
      clientId <- c.downField("clientId").as[String]
      initialBalance <- c.downField("initialBalance").as[BigDecimal]
      accountType <- c.downField("accountType").as[String]
      occurredAt <- c.downField("occurredAt").as[Long].map(Instant.ofEpochMilli)
    } yield AccountCreatedV2(accountId, clientId, initialBalance, accountType, occurredAt)
  }
}
```

### Bonnes pratiques pour la sérialisation

1. **Immutabilité préservée** : Les modèles sérialisés doivent rester immutables
2. **Versioning** : Toujours inclure une version dans les schémas de sérialisation
3. **Validation** : Valider les données lors de la désérialisation
4. **Migration** : Fournir des migrateurs pour les anciennes versions
5. **Performance** : Choisir le format approprié (JSON pour la lisibilité, Protobuf pour la performance)
6. **Sécurité** : Ne jamais sérialiser de données sensibles sans chiffrement

La sérialisation et l'immuabilité sont des aspects critiques des systèmes bancaires modernes. En utilisant les bonnes bibliothèques et pratiques, nous garantissons que les données financières restent intactes et cohérentes à travers les frontières des services.

