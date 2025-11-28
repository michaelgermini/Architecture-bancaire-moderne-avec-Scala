# 4.5. Idempotence et cohérence transactionnelle

## La répétition sans conséquence : quand faire et refaire donnent le même résultat

Imaginez un instant que vous appuyez plusieurs fois sur le bouton d'un ascenseur. Peu importe combien de fois vous appuyez, l'ascenseur viendra une seule fois à votre étage. Cette propriété d'idempotence – où répéter une opération donne le même résultat – est fondamentale dans les systèmes distribués.

Dans les systèmes bancaires, où les pannes réseau et les retry automatiques sont la norme, l'idempotence devient la garde-fou contre les incohérences catastrophiques. Combinée avec la cohérence transactionnelle, elle permet de construire des systèmes à la fois résilients et prévisibles.

### Les fondements de l'idempotence

#### Définition et propriétés

```scala
// Définition mathématique de l'idempotence
trait IdempotentOperation[T] {
  def apply(state: T): T

  // Propriété : f(f(x)) = f(x) pour toute valeur x
  def isIdempotent: Boolean = {
    // Test empirique sur un échantillon représentatif
    val testValues = generateTestValues()
    testValues.forall { x =>
      val once = apply(x)
      val twice = apply(once)
      once == twice
    }
  }
}

// Exemples d'opérations idempotentes et non-idempotentes
object OperationExamples {

  // Idempotente : définir une valeur absolue
  case class SetBalance(accountId: AccountId, newBalance: BigDecimal) extends IdempotentOperation[Account] {
    def apply(account: Account): Account = {
      account.copy(balance = Balance(newBalance))
    }
  }

  // Non-idempotente : ajouter à une valeur existante
  case class AddToBalance(accountId: AccountId, amount: BigDecimal) extends BankingOperation {
    // add(add(x, 5), 5) = add(x, 10) ≠ add(x, 5)
    // Cette opération n'est pas idempotente !
  }

  // Idempotente : opération avec contrôle d'idempotence
  case class IdempotentTransfer(
    transferId: TransferId,
    fromAccount: AccountId,
    toAccount: AccountId,
    amount: BigDecimal
  ) extends BankingOperation

  // Non-idempotente : incrément sans contrôle
  case class IncrementCounter(counterId: String) extends BankingOperation {
    // inc(inc(x)) = x + 2 ≠ x + 1
  }
}
```

#### Clés d'idempotence naturelle et artificielle

```scala
// Clés d'idempotence dans les opérations bancaires
object IdempotencyKeys {

  // Clé basée sur l'identité métier
  case class BusinessIdempotencyKey(
    operationType: String,
    entityId: String,
    requestId: String
  ) {
    def toKeyString: String = s"$operationType:$entityId:$requestId"
  }

  // Clé basée sur le contenu (hash)
  case class ContentIdempotencyKey(
    operationType: String,
    contentHash: String
  ) {
    def toKeyString: String = s"$operationType:$contentHash"
  }

  // Générateurs de clés pour différents types d'opérations
  object KeyGenerators {

    def forTransfer(transfer: Transfer): BusinessIdempotencyKey = {
      BusinessIdempotencyKey(
        operationType = "TRANSFER",
        entityId = transfer.id.value,
        requestId = transfer.requestId.value
      )
    }

    def forPayment(payment: Payment): ContentIdempotencyKey = {
      val content = s"${payment.fromAccount}-${payment.toAccount}-${payment.amount}"
      ContentIdempotencyKey(
        operationType = "PAYMENT",
        contentHash = sha256(content)
      )
    }

    def forOrderSubmission(order: Order): BusinessIdempotencyKey = {
      BusinessIdempotencyKey(
        operationType = "ORDER_SUBMISSION",
        entityId = order.portfolioId.value,
        requestId = order.clientOrderId
      )
    }

    private def sha256(text: String): String = {
      java.security.MessageDigest
        .getInstance("SHA-256")
        .digest(text.getBytes("UTF-8"))
        .map("%02x".format(_))
        .mkString
    }
  }
}
```

### Implémentation de l'idempotence

#### Pattern Idempotency Store

```scala
// Store d'idempotence générique
trait IdempotencyStore[F[_]] {

  // Vérification et stockage atomique
  def checkAndStore[T](
    key: IdempotencyKey,
    operation: => F[T],
    ttl: Option[Duration] = None
  ): F[IdempotencyResult[T]]

  // Récupération de résultat mis en cache
  def getResult[T](key: IdempotencyKey): F[Option[T]]

  // Nettoyage des entrées expirées
  def cleanupExpired(): F[Unit]

  // Statistiques d'utilisation
  def getStats(): F[IdempotencyStats]
}

case class IdempotencyResult[T](
  result: T,
  wasCached: Boolean,
  executionTime: Duration
)

case class IdempotencyStats(
  totalRequests: Long,
  cacheHits: Long,
  cacheMisses: Long,
  hitRate: Double,
  averageExecutionTime: Duration
)

// Implémentation Redis pour haute performance
class RedisIdempotencyStore[F[_]: Async](
  redis: RedisClient,
  serializer: Serializer
) extends IdempotencyStore[F] {

  override def checkAndStore[T](
    key: IdempotencyKey,
    operation: => F[T],
    ttl: Option[Duration]
  ): F[IdempotencyResult[T]] = {

    val lockKey = s"lock:${key.toKeyString}"
    val resultKey = s"result:${key.toKeyString}"

    // Acquisition du lock distribué
    redis.set(lockKey, "locked", NX, EX(30)).flatMap { acquired =>
      if (acquired) {
        // Lock acquis, vérification du cache
        redis.get(resultKey).flatMap {
          case Some(cached) =>
            // Résultat déjà calculé
            redis.del(lockKey).as {
              IdempotencyResult(
                serializer.deserialize[T](cached),
                wasCached = true,
                executionTime = Duration.Zero
              )
            }

          case None =>
            // Première exécution
            val startTime = System.nanoTime()
            operation.attempt.flatMap {
              case Right(result) =>
                val executionTime = Duration.ofNanos(System.nanoTime() - startTime)
                val serialized = serializer.serialize(result)

                // Stockage atomique du résultat
                val ttlCmd = ttl.map(t => EX(t.toSeconds.toInt)).getOrElse(SetParams())
                redis.set(resultKey, serialized, ttlCmd).flatMap { _ =>
                  redis.del(lockKey).as {
                    IdempotencyResult(result, wasCached = false, executionTime)
                  }
                }

              case Left(error) =>
                // Échec, libération du lock
                redis.del(lockKey).flatMap(_ => Async[F].raiseError(error))
            }
        }
      } else {
        // Lock déjà pris, retry avec backoff
        Async[F].raiseError(IdempotencyLockException(key))
      }
    }
  }

  override def getResult[T](key: IdempotencyKey): F[Option[T]] = {
    val resultKey = s"result:${key.toKeyString}"
    redis.get(resultKey).map(_.map(serializer.deserialize[T]))
  }

  override def cleanupExpired(): F[Unit] = {
    // Les TTL Redis gèrent automatiquement l'expiration
    Async[F].unit
  }

  override def getStats(): F[IdempotencyStats] = {
    // Collecte des métriques depuis Redis INFO
    redis.info("stats").map(parseRedisStats)
  }
}
```

#### Middleware d'idempotence

```scala
// Middleware HTTP pour l'idempotence
class IdempotencyMiddleware[F[_]: Async](
  idempotencyStore: IdempotencyStore[F],
  keyGenerator: Request => IdempotencyKey
) extends Http4sMiddleware[F] {

  override def apply(routes: HttpRoutes[F]): HttpRoutes[F] = {
    HttpRoutes.of[F] { request =>
      // Extraction de la clé d'idempotence depuis les headers
      val idempotencyKey = request.headers.get("Idempotency-Key".ci) match {
        case Some(key) => IdempotencyKey(key.head.value)
        case None => keyGenerator.generate(request)
      }

      // Vérification d'idempotence
      OptionT.liftF(idempotencyStore.getResult[Response[F]](idempotencyKey)).flatMap {
        case Some(cachedResponse) =>
          // Réponse mise en cache
          OptionT.pure(cachedResponse)

        case None =>
          // Première exécution
          routes.run(request).semiflatMap { response =>
            // Stockage de la réponse pour idempotence
            idempotencyStore.checkAndStore(
              key = idempotencyKey,
              operation = Async[F].pure(response),
              ttl = Some(Duration.ofHours(24))
            ).map(_.result)
          }
      }
    }
  }
}

// Intégration dans les APIs REST
object IdempotentBankingApi {

  def createIdempotentRoutes[F[_]: Async](
    bankingService: BankingService[F],
    idempotencyStore: IdempotencyStore[F]
  ): HttpRoutes[F] = {

    val idempotencyMiddleware = new IdempotencyMiddleware[F](
      idempotencyStore,
      request => IdempotencyKeys.KeyGenerators.forRequest(request)
    )

    val bankingRoutes = HttpRoutes.of[F] {
      case req @ POST -> Root / "transfers" =>
        req.as[TransferRequest].flatMap { transferReq =>
          bankingService.initiateTransfer(transferReq).map { result =>
            Created(result.asJson)
          }
        }

      case req @ POST -> Root / "payments" =>
        req.as[PaymentRequest].flatMap { paymentReq =>
          bankingService.processPayment(paymentReq).map { result =>
            Ok(result.asJson)
          }
        }
    }

    // Application du middleware d'idempotence
    idempotencyMiddleware(bankingRoutes)
  }
}
```

### Cohérence transactionnelle distribuée

#### Transactions XA pour la cohérence multi-ressources

```scala
// Gestionnaire de transactions distribuées
class DistributedTransactionManager[F[_]: Async](
  resources: List[XAResource[F]]
) {

  def executeInTransaction[T](
    operation: F[T]
  )(implicit xa: XADataSource): F[T] = {

    for {
      // Démarrage de la transaction globale
      transactionId <- startGlobalTransaction()

      // Enrôlement des ressources
      _ <- enlistResources(resources, transactionId)

      result <- operation.attempt.flatMap {
        case Success(value) =>
          // Commit en deux phases
          twoPhaseCommit(transactionId).as(value)

        case Failure(error) =>
          // Rollback global
          rollbackTransaction(transactionId).flatMap(_ => Async[F].raiseError(error))
      }
    } yield result
  }

  private def twoPhaseCommit(transactionId: TransactionId): F[Unit] = {
    for {
      // Phase 1 : Préparation (vote)
      votes <- collectPrepareVotes(transactionId)

      // Décision basée sur les votes
      decision = if (votes.forall(_ == Vote.Commit)) Vote.Commit else Vote.Rollback

      // Phase 2 : Commit/Rollback
      _ <- executeDecision(transactionId, decision)
    } yield ()
  }

  private def collectPrepareVotes(transactionId: TransactionId): F[List[Vote]] = {
    resources.traverse(_.prepare(transactionId))
  }
}

// Ressource XA pour une base de données
class DatabaseXAResource[F[_]: Async](
  dataSource: javax.sql.XADataSource
) extends XAResource[F] {

  override def prepare(transactionId: TransactionId): F[Vote] = {
    Async[F].delay {
      val xaConnection = dataSource.getXAConnection()
      val xaResource = xaConnection.getXAResource()

      // Préparation de la transaction locale
      val xid = createXid(transactionId)
      val result = xaResource.prepare(xid)

      result match {
        case XA_OK => Vote.Commit
        case XA_RDONLY => Vote.ReadOnly
        case _ => Vote.Rollback
      }
    }
  }

  override def commit(transactionId: TransactionId): F[Unit] = {
    Async[F].delay {
      val xaConnection = dataSource.getXAConnection()
      val xaResource = xaConnection.getXAResource()
      xaResource.commit(createXid(transactionId), onePhase = false)
    }
  }

  override def rollback(transactionId: TransactionId): F[Unit] = {
    Async[F].delay {
      val xaConnection = dataSource.getXAConnection()
      val xaResource = xaConnection.getXAResource()
      xaResource.rollback(createXid(transactionId))
    }
  }
}
```

#### Saga Pattern pour la cohérence sans locking

```scala
// Pattern Saga pour les transactions longues
case class Saga[T](
  id: SagaId,
  steps: List[SagaStep],
  compensationSteps: List[SagaStep],
  currentStep: Int,
  status: SagaStatus,
  result: Option[T]
)

sealed trait SagaStatus
case object SagaInProgress extends SagaStatus
case object SagaCompleted extends SagaStatus
case object SagaCompensating extends SagaStatus
case object SagaFailed extends SagaStatus

case class SagaStep(
  id: StepId,
  action: Any => IO[Any],
  compensation: Any => IO[Unit],
  inputMapper: Any => Any
)

// Orchestrateur de saga
class SagaOrchestrator[F[_]: Async] {

  def executeSaga[T](
    sagaDefinition: SagaDefinition[T],
    initialInput: Any
  ): F[SagaResult[T]] = {

    def executeStep(stepIndex: Int, currentInput: Any, saga: Saga[T]): F[Saga[T]] = {
      if (stepIndex >= sagaDefinition.steps.size) {
        // Saga terminée avec succès
        Async[F].pure(saga.copy(status = SagaCompleted))
      } else {
        val step = sagaDefinition.steps(stepIndex)
        val stepInput = step.inputMapper(currentInput)

        step.action(stepInput).attempt.flatMap {
          case Success(stepOutput) =>
            // Étape réussie, passer à la suivante
            val updatedSaga = saga.copy(
              currentStep = stepIndex + 1,
              result = if (stepIndex == sagaDefinition.steps.size - 1) Some(stepOutput.asInstanceOf[T]) else None
            )
            executeStep(stepIndex + 1, stepOutput, updatedSaga)

          case Failure(error) =>
            // Échec, déclencher la compensation
            compensateSaga(saga, stepIndex).flatMap(_ =>
              Async[F].raiseError(SagaExecutionException(saga.id, error))
            )
        }
      }
    }

    def compensateSaga(saga: Saga[T], failedStepIndex: Int): F[Unit] = {
      // Exécuter les compensations dans l'ordre inverse
      val compensationSteps = sagaDefinition.steps
        .take(failedStepIndex + 1)
        .reverse
        .map(_.compensation)

      compensationSteps.zipWithIndex.foldLeft(Async[F].unit) {
        case (acc, (compensation, index)) =>
          acc.flatMap(_ => compensation(()).handleErrorWith { error =>
            logger.warn(s"Compensation failed for step ${failedStepIndex - index}", error)
            Async[F].unit // Continuer malgré les erreurs de compensation
          })
      }
    }

    val initialSaga = Saga(
      id = SagaId.generate(),
      steps = sagaDefinition.steps,
      compensationSteps = sagaDefinition.steps.map(_.compensation),
      currentStep = 0,
      status = SagaInProgress,
      result = None
    )

    executeStep(0, initialInput, initialSaga).map { completedSaga =>
      SagaResult(completedSaga.id, completedSaga.result)
    }
  }
}

// Exemple : Saga de virement bancaire
object BankTransferSaga {

  val transferSteps = List(
    SagaStep(
      id = StepId("debit"),
      action = (input: TransferRequest) => debitAccount(input.fromAccount, input.amount),
      compensation = (_: Any) => creditAccount(/* from compensation context */),
      inputMapper = identity
    ),

    SagaStep(
      id = StepId("credit"),
      action = (input: DebitResult) => creditAccount(input.accountId, input.amount),
      compensation = (_: Any) => debitAccount(/* from compensation context */),
      inputMapper = (debitResult: DebitResult) => debitResult
    ),

    SagaStep(
      id = StepId("notify"),
      action = (input: CreditResult) => notifyParties(input.transferId),
      compensation = (_: Any) => Async[F].unit, // Notification sans compensation
      inputMapper = (creditResult: CreditResult) => creditResult
    )
  )

  val transferSagaDefinition = SagaDefinition(
    steps = transferSteps,
    sagaType = "BANK_TRANSFER"
  )
}
```

### Monitoring et observabilité

#### Métriques d'idempotence et cohérence

```scala
// Métriques pour l'idempotence
object IdempotencyMetrics {

  def registerIdempotencyMetrics(meterRegistry: MeterRegistry): Unit = {

    // Taux de hit du cache d'idempotence
    val cacheHitRate = Gauge.builder("idempotency.cache.hit.rate")
      .description("Rate of idempotency cache hits")
      .tag("operation_type", "")
      .register(meterRegistry)

    // Temps d'exécution avec/sans cache
    val executionTime = Timer.builder("idempotency.execution.time")
      .description("Time taken for idempotent operations")
      .tag("cached", "")
      .register(meterRegistry)

    // Taux de collisions de clés
    val keyCollisions = Counter.builder("idempotency.key.collisions")
      .description("Number of idempotency key collisions")
      .register(meterRegistry)

    // Expiration des clés
    val expiredKeys = Counter.builder("idempotency.keys.expired")
      .description("Number of expired idempotency keys")
      .register(meterRegistry)
  }
}

// Métriques de cohérence transactionnelle
object TransactionConsistencyMetrics {

  def registerConsistencyMetrics(meterRegistry: MeterRegistry): Unit = {

    // Taux de succès des transactions distribuées
    val distributedTxSuccessRate = Gauge.builder("transaction.distributed.success.rate")
      .description("Success rate of distributed transactions")
      .register(meterRegistry)

    // Durée des transactions distribuées
    val distributedTxDuration = Timer.builder("transaction.distributed.duration")
      .description("Duration of distributed transactions")
      .register(meterRegistry)

    // Taux d'échec des sagas
    val sagaFailureRate = Counter.builder("saga.failure.rate")
      .description("Rate of saga execution failures")
      .tag("failure_type", "")
      .register(meterRegistry)

    // Compensations exécutées
    val compensationsExecuted = Counter.builder("saga.compensations.executed")
      .description("Number of saga compensations executed")
      .register(meterRegistry)
  }
}
```

### Patterns avancés

#### Idempotence au niveau des événements

```scala
// Idempotence dans Event Sourcing
class IdempotentEventStore[F[_]: Async](
  underlyingStore: EventStore[F],
  idempotencyStore: IdempotencyStore[F]
) extends EventStore[F] {

  override def saveEvents(
    aggregateId: AggregateId,
    events: List[DomainEvent],
    expectedVersion: Long
  ): F[Unit] = {

    // Création d'une clé d'idempotence basée sur les événements
    val idempotencyKey = IdempotencyKey(
      s"events-$aggregateId-${events.hashCode()}"
    )

    idempotencyStore.checkAndStore(
      key = idempotencyKey,
      operation = underlyingStore.saveEvents(aggregateId, events, expectedVersion),
      ttl = Some(Duration.ofHours(1)) // TTL court pour les événements
    ).void
  }

  override def getEvents(aggregateId: AggregateId): F[List[DomainEvent]] = {
    underlyingStore.getEvents(aggregateId)
  }
}
```

#### Cohérence causale

```scala
// Cohérence causale dans les systèmes distribués
object CausalConsistency {

  case class CausalContext(
    nodeId: NodeId,
    timestamp: VectorClock,
    dependencies: Set[OperationId]
  )

  class CausallyConsistentStore[F[_]: Async](
    underlyingStore: KeyValueStore[F],
    vectorClock: VectorClockService[F]
  ) {

    def put(key: String, value: String, context: CausalContext): F[Unit] = {
      for {
        // Mise à jour de l'horloge vectorielle
        updatedClock <- vectorClock.update(context.timestamp, context.nodeId)

        // Stockage avec contexte causal
        _ <- underlyingStore.put(
          key,
          value,
          metadata = Map(
            "causal_context" -> context.copy(timestamp = updatedClock).asJson.noSpaces
          )
        )
      } yield ()
    }

    def get(key: String): F[Option[(String, CausalContext)]] = {
      underlyingStore.getWithMetadata(key).map {
        case Some((value, metadata)) =>
          val context = decode[CausalContext](metadata("causal_context")).toOption
          context.map(ctx => (value, ctx))
        case None => None
      }
    }
  }
}
```

### Conclusion : L'idempotence comme principe fondamental

L'idempotence et la cohérence transactionnelle ne sont pas des fonctionnalités optionnelles ; elles sont les fondations mêmes des systèmes bancaires distribués.

- **L'idempotence** permet de retry en toute sécurité, éliminant le risque de doublons catastrophiques
- **La cohérence transactionnelle** garantit que les opérations complexes maintiennent l'intégrité des données
- **Les sagas** permettent des transactions longues sans locking global
- **Les stores d'idempotence** fournissent la mémoire nécessaire aux systèmes distribués

Dans un monde où les pannes sont inévitables et les réseaux peu fiables, ces principes deviennent les garde-fous qui transforment les systèmes fragiles en forteresses de fiabilité.

Scala, avec son système de types forts et ses abstractions fonctionnelles, fournit les outils parfaits pour implémenter ces principes avec élégance et sécurité, permettant aux institutions financières de construire des systèmes qui excellent dans l'adversité.
