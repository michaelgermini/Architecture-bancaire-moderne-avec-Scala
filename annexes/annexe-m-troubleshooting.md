# Annexe M — Guide de troubleshooting

## Résolution de problèmes courants dans les systèmes bancaires Scala

Cette annexe présente les problèmes les plus fréquents rencontrés en production et leurs solutions.

### Problèmes JVM

#### 1. OutOfMemoryError

**Symptômes :**
```
java.lang.OutOfMemoryError: Java heap space
```

**Diagnostic :**
```bash
# Analyser les logs GC
jstat -gcutil <pid> 1000

# Dump heap
jmap -dump:format=b,file=heap.dump <pid>

# Analyser avec jhat ou VisualVM
jhat heap.dump
```

**Solutions :**

```scala
// Configuration JVM optimisée
JVM_OPTS="-Xmx4g -Xms4g \
  -XX:+UseG1GC \
  -XX:MaxGCPauseMillis=200 \
  -XX:G1HeapRegionSize=16m \
  -XX:+HeapDumpOnOutOfMemoryError \
  -XX:HeapDumpPath=/var/log/heap-dumps/"

// Code: Limiter la taille des collections
def processLargeDataset[A](items: List[A]): IO[Unit] = {
  Stream.emits(items)
    .chunkN(1000) // Traiter par chunks
    .evalMap(chunk => processChunk(chunk.toList))
    .compile
    .drain
}
```

#### 2. GC Pauses trop longues

**Symptômes :**
- Latence élevée pendant les GC
- Timeouts dans les requêtes

**Solutions :**

```scala
// Configuration G1 optimisée
JVM_OPTS="-XX:+UseG1GC \
  -XX:MaxGCPauseMillis=100 \
  -XX:G1NewSizePercent=30 \
  -XX:G1MaxNewSizePercent=40 \
  -XX:G1ReservePercent=10 \
  -XX:InitiatingHeapOccupancyPercent=45"

// Ou utiliser ZGC pour très faible latence
JVM_OPTS="-XX:+UseZGC \
  -XX:+UnlockExperimentalVMOptions \
  -Xmx8g"
```

#### 3. ClassLoader leaks

**Symptômes :**
- Métaspace qui augmente indéfiniment
- `OutOfMemoryError: Metaspace`

**Solutions :**

```scala
// Éviter les références statiques aux classes
// ❌ Mauvais
object BadCache {
  val cache = new ConcurrentHashMap[String, Class[_]]()
}

// ✅ Bon
class GoodCache {
  private val cache = new ConcurrentHashMap[String, Class[_]]()
}

// Monitoring
JVM_OPTS="-XX:MetaspaceSize=256m \
  -XX:MaxMetaspaceSize=512m \
  -XX:+TraceClassLoading"
```

### Problèmes de performance

#### 1. Latence élevée des requêtes HTTP

**Diagnostic :**

```scala
// Ajouter des métriques de latence
class LatencyMiddleware[F[_]: Sync] extends HttpRoutes[F] {
  def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes[F] { req =>
      val start = System.nanoTime()
      routes(req).map { response =>
        val duration = (System.nanoTime() - start) / 1_000_000 // ms
        MetricsCollector.recordLatency(req.uri.path.toString, duration)
        response
      }
    }
  }
}
```

**Solutions :**

```scala
// 1. Connection pooling
val httpClient = EmberClientBuilder.default[IO]
  .withMaxConnections(100)
  .withIdleConnectionTime(Duration.ofSeconds(30))
  .build

// 2. Caching
val cachedService = new CachedAccountService(
  underlying = accountService,
  cache = ttlCache,
  ttl = 5.minutes
)

// 3. Async processing pour opérations longues
def processLargeTransfer(transfer: Transfer): IO[TransferId] = {
  for {
    transferId <- IO.delay(UUID.randomUUID())
    _ <- eventPublisher.publish(TransferInitiated(transferId, transfer))
    // Retour immédiat, traitement asynchrone
  } yield transferId
}
```

#### 2. Throughput faible

**Diagnostic :**

```scala
// Mesurer le débit
class ThroughputMonitor[F[_]: Sync] {
  private val requestCount = Ref.unsafe[F, Long](0)
  private val startTime = System.currentTimeMillis()
  
  def recordRequest(): F[Unit] = {
    requestCount.update(_ + 1)
  }
  
  def getThroughput(): F[Double] = {
    for {
      count <- requestCount.get
      elapsed = (System.currentTimeMillis() - startTime) / 1000.0
    } yield count / elapsed
  }
}
```

**Solutions :**

```scala
// 1. Parallélisation
def processAccounts(accountIds: List[UUID]): IO[List[Account]] = {
  accountIds.parTraverse(id => accountRepository.findById(id))
    .map(_.flatten)
}

// 2. Batching
def batchUpdate(updates: List[AccountUpdate]): IO[Unit] = {
  Stream.emits(updates)
    .groupWithin(100, 1.second)
    .evalMap(batch => repository.batchUpdate(batch.toList))
    .compile
    .drain
}

// 3. Optimisation des requêtes DB
def findAccountsOptimized(customerId: UUID): IO[List[Account]] = {
  sql"""
    SELECT id, customer_id, iban, balance_amount, balance_currency, status
    FROM accounts
    WHERE customer_id = $customerId
    LIMIT 1000
  """.query[Account].to[List].transact(transactor)
}
```

### Problèmes de concurrence

#### 1. Race conditions

**Symptômes :**
- Soldes incorrects
- Transactions dupliquées

**Solutions :**

```scala
// Utiliser des transactions DB
def transferWithLock(
  fromId: UUID,
  toId: UUID,
  amount: BigDecimal
): IO[Either[String, Unit]] = {
  transactor.trans.apply { implicit session =>
    sql"""
      SELECT * FROM accounts
      WHERE id IN ($fromId, $toId)
      FOR UPDATE
    """.query[Account].to[List].flatMap { accounts =>
      // Traitement atomique
      ???
    }
  }
}

// Ou utiliser Akka Cluster Sharding pour isolation
val accountRegion = ClusterSharding(system).shardRegion("Account")
accountRegion ! Deposit(accountId, amount)
```

#### 2. Deadlocks

**Symptômes :**
- Requêtes qui timeout
- Threads bloqués

**Diagnostic :**

```bash
# Thread dump
jstack <pid> > thread-dump.txt

# Détecter les deadlocks
jstack <pid> | grep -A 10 "deadlock"
```

**Solutions :**

```scala
// 1. Ordre cohérent des verrous
def transferSafe(fromId: UUID, toId: UUID, amount: BigDecimal): IO[Unit] = {
  val (first, second) = if (fromId.compareTo(toId) < 0) {
    (fromId, toId)
  } else {
    (toId, fromId)
  }
  
  lock(first).bracket { _ =>
    lock(second).bracket { _ =>
      executeTransfer(fromId, toId, amount)
    }(_ => unlock(second))
  }(_ => unlock(first))
}

// 2. Timeout sur les verrous
def lockWithTimeout(key: String, timeout: Duration): IO[Option[Lock]] = {
  IO.race(
    acquireLock(key),
    IO.sleep(timeout)
  ).map {
    case Left(lock) => Some(lock)
    case Right(_) => None
  }
}
```

### Problèmes Kafka

#### 1. Consumer lag élevé

**Diagnostic :**

```bash
# Vérifier le lag
kafka-consumer-groups --bootstrap-server localhost:9092 \
  --group banking-service \
  --describe
```

**Solutions :**

```scala
// 1. Augmenter le parallélisme
val consumerSettings = ConsumerSettings[IO, String, String]
  .withBootstrapServers("localhost:9092")
  .withGroupId("banking-service")
  .withMaxPollRecords(500) // Augmenter le batch
  .withFetchMinBytes(1024 * 1024) // 1MB

// 2. Traitement parallèle
def processStream(stream: Stream[IO, ConsumerRecord]): Stream[IO, Unit] = {
  stream
    .parEvalMapUnordered(10) { record => // 10 workers parallèles
      processRecord(record)
    }
}

// 3. Scaling horizontal
// Augmenter le nombre de partitions du topic
kafka-topics --alter --topic banking.events \
  --partitions 24 \
  --bootstrap-server localhost:9092
```

#### 2. Messages dupliqués

**Solutions :**

```scala
// Idempotence avec cache
class IdempotentProcessor[F[_]: Sync](
  cache: TTLCache[String, Unit]
) {
  def process(idempotencyKey: String, action: F[Unit]): F[Unit] = {
    cache.get(idempotencyKey).flatMap {
      case Some(_) => Sync[F].unit // Déjà traité
      case None =>
        action.flatMap { _ =>
          cache.put(idempotencyKey, ())
        }
    }
  }
}

// Exact-once avec Kafka transactions
val producerSettings = ProducerSettings[IO, String, String]
  .withBootstrapServers("localhost:9092")
  .withEnableIdempotence(true)
  .withTransactionalId("banking-service")
```

### Problèmes de base de données

#### 1. Connections épuisées

**Symptômes :**
```
org.postgresql.util.PSQLException: FATAL: sorry, too many clients already
```

**Solutions :**

```scala
// Configuration du pool de connexions
val transactor = Transactor.fromDriverManager[IO](
  driver = "org.postgresql.Driver",
  url = "jdbc:postgresql://localhost/banking",
  user = "banking",
  password = "password",
  connectEC = ExecutionContext.fromExecutorService(
    Executors.newFixedThreadPool(10)
  )
)

// Avec HikariCP
val hikariConfig = new HikariConfig()
hikariConfig.setMaximumPoolSize(20)
hikariConfig.setMinimumIdle(5)
hikariConfig.setConnectionTimeout(30000)
hikariConfig.setIdleTimeout(600000)
hikariConfig.setMaxLifetime(1800000)

val transactor = HikariTransactor.fromHikariConfig[IO](hikariConfig)
```

#### 2. Requêtes lentes

**Diagnostic :**

```sql
-- Analyser les requêtes lentes
SELECT query, mean_exec_time, calls
FROM pg_stat_statements
ORDER BY mean_exec_time DESC
LIMIT 10;
```

**Solutions :**

```scala
// 1. Index appropriés
sql"""
  CREATE INDEX idx_accounts_customer_id ON accounts(customer_id);
  CREATE INDEX idx_transactions_account_id ON transactions(account_id);
""".update.run.transact(transactor)

// 2. Requêtes préparées
def findAccountPrepared(id: UUID): IO[Option[Account]] = {
  sql"SELECT * FROM accounts WHERE id = $id"
    .query[Account]
    .option
    .transact(transactor)
}

// 3. Pagination
def listAccountsPaginated(
  customerId: UUID,
  offset: Int,
  limit: Int
): IO[List[Account]] = {
  sql"""
    SELECT * FROM accounts
    WHERE customer_id = $customerId
    ORDER BY created_at DESC
    LIMIT $limit OFFSET $offset
  """.query[Account].to[List].transact(transactor)
}
```

### Problèmes de sécurité

#### 1. Tokens expirés non gérés

**Solutions :**

```scala
class TokenRefreshMiddleware[F[_]: Sync](
  tokenService: TokenService[F]
) extends HttpRoutes[F] {
  
  def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes[F] { req =>
      extractBearerToken(req).flatMap {
        case Some(token) =>
          tokenService.validateToken(token).flatMap {
            case Right(_) => routes(req)
            case Left(TokenExpired(_)) =>
              // Retourner 401 avec header de refresh
              Response[F](Status.Unauthorized)
                .withHeaders(Header("WWW-Authenticate", "Bearer realm=\"banking\""))
                .pure[F]
            case Left(_) => routes(req) // Autre erreur
          }
        case None => routes(req)
      }
    }
  }
}
```

#### 2. Injection SQL

**Solutions :**

```scala
// ✅ Utiliser Doobie (protection automatique)
def findAccount(id: UUID): IO[Option[Account]] = {
  sql"SELECT * FROM accounts WHERE id = $id"
    .query[Account]
    .option
    .transact(transactor)
}

// ❌ Ne jamais faire ça
def findAccountUnsafe(id: String): IO[Option[Account]] = {
  sql"SELECT * FROM accounts WHERE id = '$id'".query[Account].option.transact(transactor)
}
```

### Checklist de diagnostic

#### Problème de performance
- [ ] Vérifier les métriques JVM (heap, GC)
- [ ] Analyser les logs d'application
- [ ] Vérifier les métriques de latence (Prometheus)
- [ ] Examiner les thread dumps
- [ ] Analyser les requêtes DB lentes
- [ ] Vérifier le lag Kafka

#### Problème de disponibilité
- [ ] Vérifier les health checks
- [ ] Examiner les logs d'erreur
- [ ] Vérifier la connectivité réseau
- [ ] Analyser les métriques de circuit breaker
- [ ] Vérifier les dépendances externes

#### Problème de données
- [ ] Vérifier l'intégrité des données
- [ ] Analyser les événements manquants
- [ ] Vérifier la cohérence entre systèmes
- [ ] Examiner les transactions échouées

Ce guide de troubleshooting permet de résoudre rapidement les problèmes les plus courants en production.

