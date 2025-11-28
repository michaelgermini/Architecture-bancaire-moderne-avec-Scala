# Guide de terminologie

## Standards terminologiques pour le livre "Architecture bancaire moderne avec Scala"

Ce document définit les conventions terminologiques à utiliser de manière cohérente dans tout le livre.

> 💡 **Objectif** : Assurer une cohérence terminologique dans tout le livre pour améliorer la lisibilité et éviter les confusions.

---

## Termes techniques

### Architecture et patterns

| Terme à utiliser | Variantes à éviter | Notes |
|-----------------|-------------------|-------|
| **microservice** | micro-service, micro service | Un seul mot, pas de trait d'union |
| **microservices** | micro-services | Pluriel standard |
| **Event Sourcing** | event sourcing, Event Sourcing | Capitalisation exacte |
| **CQRS** | cqrs, Cqrs | Toujours en majuscules |
| **Domain-Driven Design** | DDD, domain-driven design | Nom complet préféré, DDD acceptable après première mention |
| **Actor Model** | actor model, Actor model | Capitalisation exacte |
| **Circuit Breaker** | circuit breaker | Capitalisation exacte |
| **Bulkhead Pattern** | bulkhead pattern | Capitalisation exacte |

### Technologies Scala

| Terme à utiliser | Variantes à éviter | Notes |
|-----------------|-------------------|-------|
| **Scala** | SCALA, scala | Toujours avec majuscule initiale |
| **Akka** | AKKA, akka | Toujours avec majuscule initiale |
| **Cats Effect** | cats-effect, Cats-Effect | Deux mots, pas de trait d'union |
| **http4s** | http4s, HTTP4s | Toujours en minuscules |
| **Doobie** | DOOBIE, doobie | Toujours avec majuscule initiale |
| **ZIO** | zio, Zio | Toujours en majuscules |
| **sbt** | SBT, Sbt | Toujours en minuscules |
| **ScalaTest** | scalatest, Scala Test | Un seul mot, capitalisation exacte |
| **ScalaCheck** | scalacheck, Scala Check | Un seul mot, capitalisation exacte |

### Technologies infrastructure

| Terme à utiliser | Variantes à éviter | Notes |
|-----------------|-------------------|-------|
| **Kafka** | KAFKA, kafka | Toujours avec majuscule initiale |
| **Kafka Streams** | kafka-streams, Kafka-Streams | Deux mots |
| **PostgreSQL** | Postgres, postgresql | Nom complet préféré |
| **Kubernetes** | K8s, kubernetes | Nom complet préféré, K8s acceptable après première mention |
| **Docker** | docker | Toujours avec majuscule initiale |
| **Prometheus** | prometheus | Toujours avec majuscule initiale |
| **Grafana** | grafana | Toujours avec majuscule initiale |
| **OpenTelemetry** | OpenTelemetry, opentelemetry | Capitalisation exacte |
| **GitHub Actions** | github-actions, GitHub-Actions | Capitalisation exacte |

### Concepts financiers

| Terme à utiliser | Variantes à éviter | Notes |
|-----------------|-------------------|-------|
| **IBAN** | iban, Iban | Toujours en majuscules |
| **VaR** | var, VAR | Value at Risk, toujours en majuscules |
| **SWIFT** | Swift, swift | Toujours en majuscules (acronyme) |
| **SEPA** | Sepa, sepa | Toujours en majuscules (acronyme) |
| **PSD2** | psd2, Psd2 | Toujours en majuscules (acronyme) |
| **GDPR** | gdpr, Gdpr | Toujours en majuscules (acronyme) |
| **Basel III** | basel 3, Basel 3 | Chiffre romain, capitalisation exacte |
| **mTLS** | mtls, MTLS, mutual TLS | Préférer mTLS après première mention |
| **TLS** | tls, Tls | Toujours en majuscules |

### Concepts techniques généraux

| Terme à utiliser | Variantes à éviter | Notes |
|-----------------|-------------------|-------|
| **API** | api, Api | Toujours en majuscules (acronyme) |
| **REST** | rest, Rest | Toujours en majuscules (acronyme) |
| **gRPC** | grpc, GRPC | Toujours en minuscules avec g majuscule |
| **JSON** | json, Json | Toujours en majuscules (acronyme) |
| **UUID** | uuid, Uuid | Toujours en majuscules (acronyme) |
| **JVM** | jvm, Jvm | Toujours en majuscules (acronyme) |
| **GC** | gc, Gc | Garbage Collector, toujours en majuscules |
| **CI/CD** | ci/cd, CI-CD | Toujours avec slash |
| **RBAC** | rbac, Rbac | Role-Based Access Control, toujours en majuscules |
| **OAuth2** | oauth2, OAuth 2 | Pas d'espace, capitalisation exacte |
| **JWT** | jwt, Jwt | JSON Web Token, toujours en majuscules |

---

## Conventions de nommage dans le code

### Types et classes

```scala
// ✅ Correct
case class AccountId(value: UUID)
sealed trait AccountStatus
object AccountStatus {
  case object Active extends AccountStatus
}

// ❌ Incorrect
case class accountId(value: UUID)  // Pas de camelCase pour les types
```

### Variables et fonctions

```scala
// ✅ Correct
val accountBalance: BigDecimal = ...
def calculateRisk(portfolio: Portfolio): Risk = ...

// ❌ Incorrect
val AccountBalance: BigDecimal = ...  // Pas de PascalCase pour les variables
def CalculateRisk(...) = ...  // Pas de PascalCase pour les fonctions
```

### Constantes

```scala
// ✅ Correct
val MAX_TRANSACTION_AMOUNT = BigDecimal("1000000")
val DEFAULT_TIMEOUT_SECONDS = 30

// ❌ Incorrect
val maxTransactionAmount = ...  // Constantes en UPPER_SNAKE_CASE
```

---

## Conventions de documentation

### Titres de sections

- **Niveau 1** : `# Titre Principal`
- **Niveau 2** : `## Section`
- **Niveau 3** : `### Sous-section`
- **Niveau 4** : `#### Détail`

### Références aux chapitres

- ✅ "Voir le Chapitre 3 pour plus de détails"
- ✅ "Comme expliqué dans la Partie II"
- ❌ "Voir chapitre 3" (sans majuscule)
- ❌ "Voir Ch. 3" (abréviation à éviter)

### Références aux annexes

- ✅ "Consultez l'Annexe A pour les configurations"
- ✅ "Voir l'Annexe B"
- ❌ "Voir annexe A" (sans majuscule)

---

## Termes à éviter

### Anglicismes inutiles

| À éviter | À utiliser |
|----------|------------|
| "le code" (quand on parle du code source) | "le code source" ou "le code" (selon contexte) |
| "un bug" | "un bogue" ou "une erreur" |
| "un feature" | "une fonctionnalité" |
| "un endpoint" | "un point de terminaison" ou "un endpoint" (acceptable) |
| "un middleware" | "un intergiciel" ou "un middleware" (acceptable) |

### Termes techniques mal utilisés

| À éviter | À utiliser |
|----------|------------|
| "une API" | "une API" (correct) ou "un service API" |
| "le Kafka" | "Kafka" (sans article) |
| "le Scala" | "Scala" (sans article) |
| "un Scala" | "Scala" (sans article) |

---

## Checklist de révision

Avant de finaliser un chapitre ou une annexe, vérifier :

- [ ] Tous les termes techniques suivent les conventions
- [ ] Les acronymes sont en majuscules
- [ ] Les noms de technologies sont correctement capitalisés
- [ ] Les références aux chapitres utilisent "Chapitre" avec majuscule
- [ ] Les références aux annexes utilisent "Annexe" avec majuscule
- [ ] Pas d'anglicismes inutiles
- [ ] Cohérence dans l'utilisation de "microservice" vs "micro-service"

---

## Exceptions et cas spéciaux

### Noms propres d'entreprises

- **Goldman Sachs** : Toujours avec majuscules
- **Morgan Stanley** : Toujours avec majuscules
- **ING** : Toujours en majuscules (acronyme)
- **Barclays** : Toujours avec majuscule initiale

### Noms de produits

- **Let's Encrypt** : Capitalisation exacte
- **GitHub** : Capitalisation exacte
- **GitLab** : Capitalisation exacte
- **Jenkins** : Toujours avec majuscule initiale

---

## Mise à jour

Ce guide doit être mis à jour régulièrement pour refléter :
- Les nouvelles technologies introduites
- Les retours des lecteurs
- Les évolutions des conventions de l'industrie

**Dernière mise à jour** : À compléter

---

## Références

- [Scala Style Guide](https://docs.scala-lang.org/style/)
- [Conventions de nommage Java](https://www.oracle.com/java/technologies/javase/codeconventions-namingconventions.html)
- [Microsoft Writing Style Guide](https://docs.microsoft.com/en-us/style-guide/)

