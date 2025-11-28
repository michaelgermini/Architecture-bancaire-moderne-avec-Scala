# 4.2. APIs REST/gRPC avec Akka HTTP et http4s

## L'interface du système bancaire : quand la communication devient un art

Imaginez un instant une grande banque comme un théâtre majestueux. À l'extérieur, les clients arrivent par différentes portes : les guichets traditionnels, les applications mobiles, les APIs partenaires, les systèmes de trading algorithmique. À l'intérieur, chaque entrée conduit à des salles spécialisées où des acteurs professionnels – les services métier – orchestrent leur performance.

Les APIs REST et gRPC sont ces portes d'entrée modernes. REST offre la simplicité et l'universalité du web, tandis que gRPC apporte la performance et la sécurité des systèmes distribués. Avec Scala, ces protocoles deviennent des interfaces élégantes qui masquent la complexité sous-jacente tout en garantissant la sécurité et les performances exigées par la finance.

### REST APIs : l'universalité du web

#### Conception d'APIs RESTful avec http4s

```scala
// Modèle de domaine pour les APIs
object BankingApiModel {

  // Représentations REST
  case class AccountResponse(
    id: String,
    clientId: String,
    currency: String,
    balance: String,
    status: String,
    createdAt: Instant
  )

  case class CreateAccountRequest(
    clientId: String,
    currency: String,
    initialDeposit: Option[BigDecimal]
  )

  case class TransferRequest(
    fromAccount: String,
    toAccount: String,
    amount: BigDecimal,
    description: Option[String]
  )

  // Conversions entre domaine et API
  object Converters {
    def toAccountResponse(account: BankAccount): AccountResponse = AccountResponse(
      id = account.id.value,
      clientId = account.owner.value,
      currency = account.currency.code,
      balance = account.balance.amount.toString(),
      status = account.status.toString,
      createdAt = account.openedAt
    )

    def toCreateAccountCommand(request: CreateAccountRequest): CreateAccount =
      CreateAccount(
        clientId = ClientId(request.clientId),
        currency = Currency(request.currency),
        initialDeposit = request.initialDeposit
      )
  }
}

// API REST avec http4s
class BankingRestApi[F[_]: Async](
  accountService: AccountService[F],
  transferService: TransferService[F],
  authMiddleware: AuthMiddleware[F]
) extends CirceEntityDecoder {

  // Middleware d'authentification
  private val authenticatedRoutes = authMiddleware.middleware

  // Routes des comptes
  val accountRoutes: HttpRoutes[F] = authenticatedRoutes {
    HttpRoutes.of[F] {

      // GET /accounts/{accountId} - Récupération d'un compte
      case GET -> Root / "accounts" / accountId =>
        for {
          account <- accountService.getAccount(AccountId(accountId))
          response <- account match {
            case Some(acc) => Ok(Converters.toAccountResponse(acc).asJson)
            case None => NotFound(s"Account $accountId not found".asJson)
          }
        } yield response

      // POST /accounts - Création d'un compte
      case req @ POST -> Root / "accounts" =>
        for {
          createReq <- req.as[CreateAccountRequest]
          command = Converters.toCreateAccountCommand(createReq)
          accountId <- accountService.createAccount(command)
          response <- Created(Map("accountId" -> accountId.value).asJson)
        } yield response

      // GET /accounts/{accountId}/balance - Solde du compte
      case GET -> Root / "accounts" / accountId / "balance" =>
        for {
          balance <- accountService.getBalance(AccountId(accountId))
          response <- Ok(BalanceResponse(balance.amount.toString()).asJson)
        } yield response
    }
  }

  // Routes des virements
  val transferRoutes: HttpRoutes[F] = authenticatedRoutes {
    HttpRoutes.of[F] {

      // POST /transfers - Initiation d'un virement
      case req @ POST -> Root / "transfers" =>
        for {
          transferReq <- req.as[TransferRequest]
          transferId <- transferService.initiateTransfer(
            fromAccount = AccountId(transferReq.fromAccount),
            toAccount = AccountId(transferReq.toAccount),
            amount = transferReq.amount,
            description = transferReq.description
          )
          response <- Accepted(TransferInitiated(transferId.value).asJson)
        } yield response

      // GET /transfers/{transferId} - Statut d'un virement
      case GET -> Root / "transfers" / transferId =>
        for {
          status <- transferService.getTransferStatus(TransferId(transferId))
          response <- Ok(status.asJson)
        } yield response
    }
  }

  // Composition des routes
  val routes: HttpRoutes[F] = accountRoutes <+> transferRoutes

  // Gestion des erreurs globale
  val errorHandler: HttpRoutes[F] = HttpRoutes.of[F] {
    case req => OptionT.liftF {
      for {
        error <- Async[F].raiseError[Throwable](new Exception("Unhandled route"))
        response <- InternalServerError("Internal server error".asJson)
      } yield response
    }
  }

  val allRoutes = routes <+> errorHandler
}
```

#### Gestion des erreurs RESTful

```scala
// Gestion d'erreurs structurée
object ErrorHandling {

  // Types d'erreurs métier
  sealed trait BankingError extends Exception {
    def statusCode: Status
    def errorCode: String
    def message: String
  }

  case class AccountNotFound(accountId: String) extends BankingError {
    val statusCode = Status.NotFound
    val errorCode = "ACCOUNT_NOT_FOUND"
    val message = s"Account $accountId not found"
  }

  case class InsufficientFunds(required: BigDecimal, available: BigDecimal) extends BankingError {
    val statusCode = Status.BadRequest
    val errorCode = "INSUFFICIENT_FUNDS"
    val message = s"Insufficient funds: required $required, available $available"
  }

  case class InvalidAmount(amount: BigDecimal) extends BankingError {
    val statusCode = Status.BadRequest
    val errorCode = "INVALID_AMOUNT"
    val message = s"Invalid amount: $amount"
  }

  // Réponse d'erreur standardisée
  case class ErrorResponse(
    errorCode: String,
    message: String,
    timestamp: Instant = Instant.now(),
    correlationId: Option[String] = None
  )

  // Middleware de gestion d'erreurs
  class ErrorHandlerMiddleware[F[_]: Async] extends Http4sMiddleware[F] {

    def apply(routes: HttpRoutes[F]): HttpRoutes[F] = HttpRoutes.of[F] { req =>
      routes.run(req).handleErrorWith {
        case bankingError: BankingError =>
          bankingError.statusCode(
            ErrorResponse(
              errorCode = bankingError.errorCode,
              message = bankingError.message,
              correlationId = extractCorrelationId(req)
            ).asJson
          )

        case _: Exception =>
          InternalServerError(
            ErrorResponse(
              errorCode = "INTERNAL_ERROR",
              message = "An internal error occurred",
              correlationId = extractCorrelationId(req)
            ).asJson
          )
      }
    }

    private def extractCorrelationId(req: Request[F]): Option[String] =
      req.headers.get("X-Correlation-ID".ci).map(_.head.value)
  }
}
```

#### Sécurité et authentification

```scala
// Authentification JWT
object Authentication {

  case class JwtClaims(
    clientId: String,
    permissions: Set[String],
    issuedAt: Instant,
    expiresAt: Instant
  )

  class JwtAuthMiddleware[F[_]: Async](
    jwtSecret: String,
    authService: AuthService[F]
  ) extends AuthMiddleware[F, JwtClaims] {

    override def authenticate(req: Request[F]): F[Either[String, JwtClaims]] = {
      req.headers.get("Authorization".ci) match {
        case Some(Authorization(Credentials.Token(AuthScheme.Bearer, token))) =>
          decodeJwtToken(token)

        case _ =>
          Async[F].pure(Left("Missing or invalid Authorization header"))
      }
    }

    private def decodeJwtToken(token: String): F[Either[String, JwtClaims]] = {
      // Décodage et validation du JWT
      jwtDecode.decode(token, jwtSecret).fold(
        error => Async[F].pure(Left(s"Invalid JWT: ${error.getMessage}")),
        claims => Async[F].pure(Right(extractClaims(claims)))
      )
    }

    private def extractClaims(claims: JwtClaims): JwtClaims = {
      // Extraction des claims personnalisés
      JwtClaims(
        clientId = claims.getClaim("client_id").asString(),
        permissions = claims.getClaim("permissions").asArray().map(_.map(_.asString())),
        issuedAt = claims.getClaim("iat").asInstant(),
        expiresAt = claims.getClaim("exp").asInstant()
      )
    }
  }

  // Autorisation basée sur les rôles
  class RoleBasedAuthorization[F[_]: Async](
    requiredPermissions: Set[String]
  ) extends AuthMiddleware[F, JwtClaims] {

    override def authorize(claims: JwtClaims): F[Boolean] = {
      Async[F].pure {
        requiredPermissions.subsetOf(claims.permissions)
      }
    }
  }
}
```

### gRPC : la performance des systèmes distribués

#### Définition de services gRPC

```protobuf
// banking.proto
syntax = "proto3";

package banking;

option java_package = "com.bank.banking";
option java_outer_classname = "BankingProto";

service AccountService {
  rpc GetAccount(GetAccountRequest) returns (AccountResponse);
  rpc CreateAccount(CreateAccountRequest) returns (CreateAccountResponse);
  rpc GetBalance(GetBalanceRequest) returns (BalanceResponse);
  rpc ListAccounts(ListAccountsRequest) returns (stream AccountSummary);
}

service TransferService {
  rpc InitiateTransfer(InitiateTransferRequest) returns (InitiateTransferResponse);
  rpc GetTransferStatus(GetTransferStatusRequest) returns (TransferStatusResponse);
  rpc StreamTransferUpdates(StreamTransferUpdatesRequest) returns (stream TransferUpdate);
}

message Account {
  string account_id = 1;
  string client_id = 2;
  string currency = 3;
  string balance = 4;
  AccountStatus status = 5;
  google.protobuf.Timestamp created_at = 6;
}

enum AccountStatus {
  ACTIVE = 0;
  SUSPENDED = 1;
  CLOSED = 2;
}

message GetAccountRequest {
  string account_id = 1;
}

message AccountResponse {
  Account account = 1;
}

message CreateAccountRequest {
  string client_id = 1;
  string currency = 2;
  optional string initial_deposit = 3;
}

message CreateAccountResponse {
  string account_id = 1;
}
```

#### Implémentation Scala avec fs2-grpc

```scala
// Service gRPC généré
object AccountServiceGrpc {

  // Implémentation du service
  class AccountServiceImpl[F[_]: Async](
    accountService: AccountService[F]
  ) extends AccountServiceFs2Grpc[F, Metadata] {

    override def getAccount(request: GetAccountRequest, metadata: Metadata): F[AccountResponse] = {
      for {
        account <- accountService.getAccount(AccountId(request.accountId))
        response <- account match {
          case Some(acc) =>
            val protoAccount = Account(
              accountId = acc.id.value,
              clientId = acc.owner.value,
              currency = acc.currency.code,
              balance = acc.balance.amount.toString(),
              status = acc.status match {
                case AccountStatus.Active => AccountStatus.ACTIVE
                case AccountStatus.Suspended => AccountStatus.SUSPENDED
                case AccountStatus.Closed => AccountStatus.CLOSED
              },
              createdAt = Some(Timestamps.fromInstant(acc.openedAt))
            )
            Async[F].pure(AccountResponse(Some(protoAccount)))

          case None =>
            Async[F].raiseError(new StatusException(Status.NOT_FOUND))
        }
      } yield response
    }

    override def createAccount(request: CreateAccountRequest, metadata: Metadata): F[CreateAccountResponse] = {
      for {
        // Validation de l'authentification
        clientId <- extractClientId(metadata)

        // Création du compte
        command = CreateAccount(
          clientId = ClientId(clientId),
          currency = Currency(request.currency),
          initialDeposit = request.initialDeposit.map(BigDecimal(_))
        )

        accountId <- accountService.createAccount(command)

      } yield CreateAccountResponse(accountId.value)
    }

    override def listAccounts(request: ListAccountsRequest, metadata: Metadata): Stream[F, AccountSummary] = {
      for {
        clientId <- Stream.eval(extractClientId(metadata))
        accounts <- Stream.eval(accountService.getClientAccounts(ClientId(clientId)))
        accountSummary <- Stream.emits(accounts.map(toAccountSummary))
      } yield accountSummary
    }

    private def extractClientId(metadata: Metadata): F[String] = {
      metadata.get("client-id".ci) match {
        case Some(clientId) => Async[F].pure(clientId)
        case None => Async[F].raiseError(new StatusException(Status.UNAUTHENTICATED))
      }
    }

    private def toAccountSummary(account: BankAccount): AccountSummary = {
      AccountSummary(
        accountId = account.id.value,
        currency = account.currency.code,
        balance = account.balance.amount.toString(),
        status = account.status match {
          case AccountStatus.Active => AccountStatus.ACTIVE
          case _ => AccountStatus.CLOSED
        }
      )
    }
  }
}
```

#### Streaming avec gRPC

```scala
// Service de streaming de données de marché
object MarketDataServiceGrpc {

  class MarketDataServiceImpl[F[_]: Async](
    marketDataStream: Stream[F, MarketData]
  ) extends MarketDataServiceFs2Grpc[F, Metadata] {

    override def streamMarketData(
      request: StreamMarketDataRequest,
      metadata: Metadata
    ): Stream[F, MarketDataUpdate] = {

      marketDataStream
        .filter(_.instrument.value == request.instrument)
        .map(toMarketDataUpdate)
        .handleErrorWith { error =>
          Stream.eval(Async[F].delay(logger.error("Streaming error", error))) *>
          Stream.empty
        }
    }

    private def toMarketDataUpdate(data: MarketData): MarketDataUpdate = {
      MarketDataUpdate(
        instrument = data.instrument.value,
        price = data.price.toString(),
        volume = data.volume.toString(),
        timestamp = Some(Timestamps.fromInstant(data.timestamp))
      )
    }
  }
}

// Client gRPC pour les appels inter-services
class BankingGrpcClient[F[_]: Async](channel: Channel) {

  private val accountStub = AccountServiceFs2Grpc.stub(channel)
  private val transferStub = TransferServiceFs2Grpc.stub(channel)

  def getAccountBalance(accountId: String): F[BigDecimal] = {
    val request = GetBalanceRequest(accountId)

    accountStub.getBalance(request, Metadata()).map { response =>
      BigDecimal(response.balance)
    }
  }

  def initiateTransfer(request: InitiateTransferRequest): F[String] = {
    transferStub.initiateTransfer(request, Metadata()).map(_.transferId)
  }

  def streamTransferUpdates(transferId: String): Stream[F, TransferUpdate] = {
    val request = StreamTransferUpdatesRequest(transferId)
    transferStub.streamTransferUpdates(request, Metadata())
  }
}
```

### Akka HTTP : l'approche acteur pour les APIs

#### APIs avec Akka HTTP

```scala
// API REST avec Akka HTTP
class BankingAkkaApi(
  accountActor: ActorRef,
  transferActor: ActorRef
) extends Directives with CirceSupport {

  implicit val timeout: Timeout = 5.seconds

  val routes: Route = {
    pathPrefix("api" / "v1") {
      handleExceptions(exceptionHandler) {
        handleRejections(rejectionHandler) {
          accountRoutes ~ transferRoutes
        }
      }
    }
  }

  // Routes des comptes
  private val accountRoutes: Route = {
    pathPrefix("accounts") {
      authenticateOAuth2("banking", authenticator) { claims =>
        authorize(hasPermission(claims, "account:read")) {
          pathEnd {
            get {
              // GET /accounts - Liste des comptes du client
              val clientId = extractClientId(claims)
              val accounts = (accountActor ? GetClientAccounts(clientId)).mapTo[List[Account]]

              onSuccess(accounts) { accountList =>
                complete(accountList.map(toAccountResponse))
              }
            } ~
            post {
              // POST /accounts - Création d'un compte
              authorize(hasPermission(claims, "account:create")) {
                entity(as[CreateAccountRequest]) { request =>
                  val command = CreateAccount(request.clientId, request.currency)
                  val result = (accountActor ? command).mapTo[AccountCreated]

                  onSuccess(result) { created =>
                    complete(StatusCodes.Created, Map("accountId" -> created.accountId))
                  }
                }
              }
            }
          } ~
          path(Segment) { accountId =>
            get {
              // GET /accounts/{accountId} - Détails du compte
              val account = (accountActor ? GetAccount(accountId)).mapTo[Option[Account]]

              onSuccess(account) {
                case Some(acc) => complete(toAccountResponse(acc))
                case None => complete(StatusCodes.NotFound, "Account not found")
              }
            }
          }
        }
      }
    }
  }

  // Routes des virements
  private val transferRoutes: Route = {
    pathPrefix("transfers") {
      authenticateOAuth2("banking", authenticator) { claims =>
        pathEnd {
          post {
            // POST /transfers - Initiation d'un virement
            authorize(hasPermission(claims, "transfer:create")) {
              entity(as[TransferRequest]) { request =>
                validateTransferRequest(request) {
                  val command = InitiateTransfer(
                    fromAccount = request.fromAccount,
                    toAccount = request.toAccount,
                    amount = request.amount
                  )

                  val result = (transferActor ? command).mapTo[TransferInitiated]

                  onSuccess(result) { initiated =>
                    complete(StatusCodes.Accepted, Map("transferId" -> initiated.transferId))
                  }
                }
              }
            }
          }
        } ~
        path(Segment) { transferId =>
          get {
            // GET /transfers/{transferId} - Statut du virement
            val status = (transferActor ? GetTransferStatus(transferId)).mapTo[TransferStatus]

            onSuccess(status) { transferStatus =>
              complete(toTransferStatusResponse(transferStatus))
            }
          }
        }
      }
    }
  }

  // Gestion des erreurs
  private val exceptionHandler = ExceptionHandler {
    case e: InsufficientFunds =>
      complete(StatusCodes.BadRequest, ErrorResponse("INSUFFICIENT_FUNDS", e.getMessage))
    case e: AccountNotFound =>
      complete(StatusCodes.NotFound, ErrorResponse("ACCOUNT_NOT_FOUND", e.getMessage))
    case _: Exception =>
      complete(StatusCodes.InternalServerError, ErrorResponse("INTERNAL_ERROR", "An error occurred"))
  }

  private val rejectionHandler = RejectionHandler.newBuilder()
    .handle { case AuthorizationFailedRejection =>
      complete(StatusCodes.Forbidden, ErrorResponse("FORBIDDEN", "Insufficient permissions"))
    }
    .handle { case MalformedRequestContentRejection(_, _) =>
      complete(StatusCodes.BadRequest, ErrorResponse("MALFORMED_REQUEST", "Invalid request format"))
    }
    .result()

  // Utilitaires d'authentification
  private def authenticator(credentials: Credentials): Option[JwtClaims] = {
    credentials match {
      case Credentials.Provided(token) =>
        decodeJwtToken(token)
      case _ => None
    }
  }

  private def hasPermission(claims: JwtClaims, permission: String): Boolean = {
    claims.permissions.contains(permission)
  }

  private def extractClientId(claims: JwtClaims): String = {
    claims.clientId
  }

  private def validateTransferRequest(request: TransferRequest): Directive0 = {
    validate(request.amount > 0, "Amount must be positive") &
    validate(request.fromAccount != request.toAccount, "Cannot transfer to same account")
  }
}
```

#### Comparaison des approches

| Aspect | http4s | Akka HTTP | gRPC |
|--------|---------|-----------|------|
| Paradigme | Fonctionnel | Acteur | RPC |
| Performance | Excellente | Excellente | Exceptionnelle |
| Streaming | Bidirectionnel | Limité | Natif |
| Idempotence | Manuelle | Manuelle | Automatique |
| Découverte | REST | REST | Protobuf |
| Écosystème | Cats | Akka | Protobuf |

### Choisir l'approche appropriée

#### REST (http4s/Akka HTTP) pour :
- APIs publiques
- Intégration avec le web
- Clients variés (mobile, web, tiers)
- Évolution fréquente des contrats

#### gRPC pour :
- Communication inter-services haute performance
- Streaming temps réel
- Contrats stricts et évolutifs
- Environnements contrôlés

### Sécurité et conformité

#### Authentification mutuelle

```scala
// mTLS avec gRPC
object GrpcSecurity {

  def createSecureChannel(
    host: String,
    port: Int,
    clientCert: File,
    clientKey: File,
    caCert: File
  ): ManagedChannel = {

    val sslContext = GrpcSslContexts.forClient()
      .keyManager(clientCert, clientKey)
      .trustManager(caCert)
      .build()

    NettyChannelBuilder.forAddress(host, port)
      .sslContext(sslContext)
      .build()
  }
}

// Authentification JWT dans les headers
object RestSecurity {

  val jwtAuth: Directive1[JwtClaims] = {
    optionalHeaderValueByName("Authorization").flatMap {
      case Some(authHeader) if authHeader.startsWith("Bearer ") =>
        val token = authHeader.substring(7)
        decodeJwtToken(token) match {
          case Success(claims) => provide(claims)
          case Failure(_) => reject(AuthorizationFailedRejection)
        }
      case _ => reject(AuthorizationFailedRejection)
    }
  }
}
```

Ces implémentations montrent comment Scala permet de créer des APIs robustes, sécurisées et performantes pour les systèmes bancaires modernes.
