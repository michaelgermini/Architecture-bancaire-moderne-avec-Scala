# Annexe H — Guide de migration Java vers Scala

## Stratégies et bonnes pratiques pour migrer des systèmes bancaires

Ce guide présente une approche progressive et sûre pour migrer des systèmes bancaires existants de Java vers Scala, en minimisant les risques et en préservant la stabilité opérationnelle.

### Stratégies de migration

#### 1. Migration progressive (Strangler Pattern)

```
┌─────────────────────────────────────────┐
│     Application Java Legacy              │
│  ┌──────────┐  ┌──────────┐            │
│  │ Module A │  │ Module B │            │
│  └──────────┘  └──────────┘            │
└─────────────────────────────────────────┘
           │              │
           │              │
           ▼              ▼
┌─────────────────────────────────────────┐
│     Application Scala Nouvelle           │
│  ┌──────────┐  ┌──────────┐            │
│  │ Module A' │  │ Module B'│            │
│  └──────────┘  └──────────┘            │
└─────────────────────────────────────────┘
```

**Avantages :**
- Migration progressive sans interruption de service
- Possibilité de tester chaque module indépendamment
- Rollback facile en cas de problème
- Réduction des risques opérationnels

#### 2. Migration par couches

```
┌─────────────────────────────────────┐
│      Couche Présentation (Java)    │
├─────────────────────────────────────┤
│      Couche Service (Scala)        │  ← Migration ici
├─────────────────────────────────────┤
│      Couche Persistence (Java)      │
└─────────────────────────────────────┘
```

### Plan de migration étape par étape

#### Phase 1 : Préparation et infrastructure

**1.1 Mise en place de l'environnement Scala**

```xml
<!-- pom.xml - Ajout de Scala au projet Maven existant -->
<properties>
  <scala.version>2.13.8</scala.version>
  <scala.binary.version>2.13</scala.binary.version>
</properties>

<dependencies>
  <!-- Dépendances Scala -->
  <dependency>
    <groupId>org.scala-lang</groupId>
    <artifactId>scala-library</artifactId>
    <version>${scala.version}</version>
  </dependency>
</dependencies>

<build>
  <plugins>
    <plugin>
      <groupId>net.alchim31.maven</groupId>
      <artifactId>scala-maven-plugin</artifactId>
      <version>4.5.6</version>
      <executions>
        <execution>
          <goals>
            <goal>compile</goal>
            <goal>testCompile</goal>
          </goals>
        </execution>
      </executions>
    </plugin>
  </plugins>
</build>
```

**1.2 Configuration sbt pour projet hybride**

```scala
// build.sbt - Projet multi-module Java/Scala
lazy val javaModules = Seq(
  "legacy-service",
  "legacy-persistence"
)

lazy val scalaModules = Seq(
  "new-service",
  "new-api"
)

lazy val root = (project in file("."))
  .aggregate(javaModules ++ scalaModules: _*)
  .settings(
    crossPaths := false,
    publishArtifact := false
  )

lazy val `new-service` = (project in file("new-service"))
  .settings(
    scalaVersion := "2.13.8",
    libraryDependencies ++= Seq(
      // Dépendances Scala
      "org.typelevel" %% "cats-effect" % "3.3.14",
      // Dépendances Java communes
      "com.legacy" % "legacy-common" % "1.0.0"
    )
  )
```

#### Phase 2 : Migration des modèles de domaine

**2.1 Conversion des entités Java vers Scala**

```java
// Java - Account.java
public class Account {
    private UUID id;
    private String iban;
    private BigDecimal balance;
    private String currency;
    private AccountStatus status;
    
    public Account(UUID id, String iban, BigDecimal balance, 
                   String currency, AccountStatus status) {
        this.id = id;
        this.iban = iban;
        this.balance = balance;
        this.currency = currency;
        this.status = status;
    }
    
    public void deposit(BigDecimal amount) {
        if (status != AccountStatus.ACTIVE) {
            throw new IllegalStateException("Account is not active");
        }
        this.balance = this.balance.add(amount);
    }
    
    // Getters...
}
```

```scala
// Scala - Account.scala
package com.bank.domain

import java.util.UUID
import java.math.BigDecimal
import eu.timepit.refined.api.Refined
import eu.timepit.refined.string.MatchesRegex

type Iban = String Refined MatchesRegex["[A-Z]{2}[0-9]{2}[A-Z0-9]{4}[0-9]{7}([A-Z0-9]?){0,16}"]
type CurrencyCode = String Refined MatchesRegex["[A-Z]{3}"]

sealed trait AccountStatus
object AccountStatus {
  case object Active extends AccountStatus
  case object Suspended extends AccountStatus
  case object Closed extends AccountStatus
  
  // Conversion depuis Java
  def fromJava(javaStatus: com.legacy.AccountStatus): AccountStatus = 
    javaStatus match {
      case com.legacy.AccountStatus.ACTIVE => Active
      case com.legacy.AccountStatus.SUSPENDED => Suspended
      case com.legacy.AccountStatus.CLOSED => Closed
    }
}

case class Account(
  id: UUID,
  iban: Iban,
  balance: BigDecimal,
  currency: CurrencyCode,
  status: AccountStatus
) {
  def deposit(amount: BigDecimal): Either[String, Account] =
    if (status != AccountStatus.Active)
      Left("Account is not active")
    else
      Right(copy(balance = balance.add(amount)))
}

// Adapter pour interopérabilité Java
object Account {
  def fromJava(javaAccount: com.legacy.Account): Account = 
    Account(
      id = javaAccount.getId,
      iban = Iban(javaAccount.getIban),
      balance = javaAccount.getBalance,
      currency = CurrencyCode(javaAccount.getCurrency),
      status = AccountStatus.fromJava(javaAccount.getStatus)
    )
  
  def toJava(scalaAccount: Account): com.legacy.Account = {
    val javaAccount = new com.legacy.Account()
    javaAccount.setId(scalaAccount.id)
    javaAccount.setIban(scalaAccount.iban.value)
    javaAccount.setBalance(scalaAccount.balance)
    javaAccount.setCurrency(scalaAccount.currency.value)
    javaAccount.setStatus(toJavaStatus(scalaAccount.status))
    javaAccount
  }
  
  private def toJavaStatus(status: AccountStatus): com.legacy.AccountStatus =
    status match {
      case AccountStatus.Active => com.legacy.AccountStatus.ACTIVE
      case AccountStatus.Suspended => com.legacy.AccountStatus.SUSPENDED
      case AccountStatus.Closed => com.legacy.AccountStatus.CLOSED
    }
}
```

#### Phase 3 : Migration des services

**3.1 Service Java existant**

```java
// Java - AccountService.java
@Service
public class AccountService {
    private final AccountRepository repository;
    
    public AccountService(AccountRepository repository) {
        this.repository = repository;
    }
    
    public Account deposit(UUID accountId, BigDecimal amount) {
        Account account = repository.findById(accountId)
            .orElseThrow(() -> new AccountNotFoundException(accountId));
        
        account.deposit(amount);
        return repository.save(account);
    }
}
```

```scala
// Scala - AccountService.scala
package com.bank.service

import com.bank.domain._
import com.bank.persistence.AccountRepository
import cats.effect.IO
import cats.implicits._
import java.util.UUID

class AccountService[F[_]: Sync](
  repository: AccountRepository[F]
) {
  
  def deposit(
    accountId: UUID,
    amount: BigDecimal
  ): F[Either[String, Account]] = {
    for {
      accountOpt <- repository.findById(AccountId(accountId))
      result <- accountOpt match {
        case None => 
          Sync[F].pure(Left(s"Account $accountId not found"))
        case Some(account) =>
          account.deposit(amount) match {
            case Left(error) => Sync[F].pure(Left(error))
            case Right(updated) =>
              repository.update(updated).map(Right(_))
          }
      }
    } yield result
  }
}

// Wrapper pour compatibilité Java
class AccountServiceJavaWrapper(
  scalaService: AccountService[IO]
) {
  def deposit(accountId: UUID, amount: java.math.BigDecimal): Account = {
    val result = scalaService.deposit(accountId, amount).unsafeRunSync()
    result match {
      case Left(error) => throw new RuntimeException(error)
      case Right(account) => Account.toJava(account)
    }
  }
}
```

#### Phase 4 : Migration des APIs REST

**4.1 Controller Spring Boot Java**

```java
// Java - AccountController.java
@RestController
@RequestMapping("/api/v1/accounts")
public class AccountController {
    private final AccountService accountService;
    
    @PostMapping("/{accountId}/deposit")
    public ResponseEntity<Account> deposit(
        @PathVariable UUID accountId,
        @RequestBody DepositRequest request
    ) {
        Account account = accountService.deposit(
            accountId, 
            request.getAmount()
        );
        return ResponseEntity.ok(account);
    }
}
```

```scala
// Scala - AccountRoutes.scala avec http4s
package com.bank.api

import org.http4s.HttpRoutes
import org.http4s.dsl.Http4sDsl
import cats.effect.IO
import com.bank.service.AccountService
import io.circe.generic.auto._
import io.circe.syntax._

case class DepositRequest(amount: BigDecimal)

class AccountRoutes(accountService: AccountService[IO]) {
  
  val dsl = Http4sDsl[IO]
  import dsl._
  
  val routes: HttpRoutes[IO] = HttpRoutes.of[IO] {
    case req @ POST -> Root / "api" / "v1" / "accounts" / accountId / "deposit" =>
      for {
        request <- req.as[DepositRequest]
        result <- accountService.deposit(
          UUID.fromString(accountId),
          request.amount
        )
        response <- result match {
          case Left(error) => BadRequest(error)
          case Right(account) => Ok(account.asJson)
        }
      } yield response
  }
}

// Intégration avec Spring Boot existant
@Configuration
class ScalaRoutesConfiguration {
  @Bean
  def accountRoutes(accountService: AccountService[IO]): AccountRoutes = {
    new AccountRoutes(accountService)
  }
}
```

### Interopérabilité Java-Scala

#### Appel de code Java depuis Scala

```scala
package com.bank.integration

import com.legacy.{AccountService => JavaAccountService, Account => JavaAccount}
import java.util.UUID
import java.math.BigDecimal

class LegacyAccountAdapter(javaService: JavaAccountService) {
  
  def deposit(accountId: UUID, amount: BigDecimal): Either[String, Account] = {
    try {
      val javaAccount = javaService.deposit(accountId, amount)
      Right(Account.fromJava(javaAccount))
    } catch {
      case e: Exception => Left(e.getMessage)
    }
  }
}
```

#### Appel de code Scala depuis Java

```java
// Java - Utilisation d'un service Scala
import com.bank.service.AccountService;
import scala.runtime.BoxedUnit;

public class AccountServiceJavaBridge {
    private final AccountService<IO> scalaService;
    
    public AccountServiceJavaBridge(AccountService<IO> scalaService) {
        this.scalaService = scalaService;
    }
    
    public Account deposit(UUID accountId, BigDecimal amount) {
        Either<String, Account> result = scalaService
            .deposit(accountId, amount)
            .unsafeRunSync();
        
        if (result.isLeft()) {
            throw new RuntimeException(result.left().get());
        }
        
        return Account.toJava(result.right().get());
    }
}
```

### Tests de régression

#### Tests comparatifs Java vs Scala

```scala
package com.bank.migration

import org.scalatest.flatspec.AnyFlatSpec
import org.scalatest.matchers.should.Matchers
import com.legacy.{AccountService => JavaAccountService}
import com.bank.service.AccountService

class MigrationRegressionSpec extends AnyFlatSpec with Matchers {
  
  "Scala AccountService" should "produce same results as Java service" in {
    val javaService = new JavaAccountService(repository)
    val scalaService = new AccountService[IO](repository)
    
    val accountId = UUID.randomUUID()
    val amount = BigDecimal("100.00")
    
    val javaResult = javaService.deposit(accountId, amount)
    val scalaResult = scalaService.deposit(accountId, amount).unsafeRunSync()
    
    scalaResult match {
      case Right(scalaAccount) =>
        Account.toJava(scalaAccount).getBalance shouldEqual javaResult.getBalance
      case Left(error) => fail(s"Scala service failed: $error")
    }
  }
}
```

### Checklist de migration

#### Pré-migration

- [ ] Audit du code Java existant
- [ ] Identification des dépendances critiques
- [ ] Mise en place de tests de régression complets
- [ ] Configuration de l'environnement Scala
- [ ] Formation de l'équipe sur Scala

#### Migration

- [ ] Migration des modèles de domaine (Phase 1)
- [ ] Migration des repositories (Phase 2)
- [ ] Migration des services métier (Phase 3)
- [ ] Migration des APIs REST (Phase 4)
- [ ] Tests d'intégration complets
- [ ] Tests de charge comparatifs

#### Post-migration

- [ ] Monitoring des performances
- [ ] Comparaison des métriques (latence, débit)
- [ ] Documentation de la migration
- [ ] Rétrospective et leçons apprises
- [ ] Planification de la migration suivante

### Métriques de succès

#### KPIs à surveiller

1. **Performance**
   - Latence P50, P95, P99
   - Débit (requêtes/seconde)
   - Utilisation mémoire JVM

2. **Qualité**
   - Taux d'erreur
   - Couverture de tests
   - Dette technique

3. **Productivité**
   - Temps de développement
   - Temps de déploiement
   - Fréquence des releases

### Risques et mitigation

| Risque | Probabilité | Impact | Mitigation |
|--------|------------|--------|------------|
| Incompatibilité de types | Moyenne | Élevé | Tests de régression complets |
| Performance dégradée | Faible | Élevé | Benchmarks avant/après |
| Courbe d'apprentissage | Élevée | Moyen | Formation et pair programming |
| Bugs de migration | Moyenne | Élevé | Tests exhaustifs et rollback plan |

### Conclusion

La migration Java vers Scala pour les systèmes bancaires doit être progressive, testée et mesurée. L'approche par strangleur permet de migrer sans interruption de service tout en bénéficiant progressivement des avantages de Scala.

