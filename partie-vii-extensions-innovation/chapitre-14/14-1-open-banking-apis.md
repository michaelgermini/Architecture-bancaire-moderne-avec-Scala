# 14.1. Open Banking et APIs

## L'ouverture des coffres-forts : quand les données financières deviennent un bien commun

Imaginez un instant les imposantes portes des banques s'ouvrant grand, permettant aux clients, aux fintechs et aux développeurs d'accéder directement aux données financières. L'Open Banking transforme les institutions financières traditionnelles en plateformes ouvertes, où les APIs deviennent les clés d'un écosystème d'innovation collaborative.

Dans ce nouveau paradigme, les APIs ne sont plus de simples interfaces techniques : elles deviennent les fondations d'une économie des données, permettant aux consommateurs de reprendre le contrôle de leurs finances et aux innovateurs de construire des services financiers de nouvelle génération.

### Architecture d'APIs Open Banking

#### APIs RESTful avec http4s et Tapir

```scala
// Architecture d'APIs Open Banking avec http4s et Tapir
object OpenBankingAPIs {

  import sttp.tapir._
  import sttp.tapir.json.circe._
  import sttp.tapir.generic.auto._
  import io.circe.generic.auto._
  import org.http4s._
  import org.http4s.server.Router
  import org.http4s.blaze.server.BlazeServerBuilder
  import cats.effect.{IO, Resource}
  import scala.concurrent.ExecutionContext

  // Modèles de données Open Banking (basés sur UK Open Banking)
  case class Account(
    accountId: AccountId,
    status: AccountStatus,
    accountType: AccountType,
    currency: String,
    accountSubType: AccountSubType,
    nickname: Option[String],
    openingDate: LocalDate,
    maturityDate: Option[LocalDate]
  )

  case class AccountBalance(
    accountId: AccountId,
    creditDebitIndicator: CreditDebitIndicator,
    `type`: BalanceType,
    dateTime: Instant,
    amount: Amount
  )

  case class Transaction(
    transactionId: TransactionId,
    accountId: AccountId,
    transactionReference: Option[String],
    amount: Amount,
    creditDebitIndicator: CreditDebitIndicator,
    status: TransactionStatus,
    bookingDateTime: Instant,
    valueDateTime: Option[Instant],
    transactionInformation: Option[String],
    merchantDetails: Option[MerchantDetails]
  )

  // Énumérations
  enum AccountStatus { case Enabled, Disabled, Deleted, ProForma }
  enum AccountType { case Personal, Business }
  enum AccountSubType { case CurrentAccount, Savings, CreditCard, Loan, Mortgage }
  enum CreditDebitIndicator { case Credit, Debit }
  enum BalanceType { case ClosingAvailable, ClosingBooked, Expected, ForwardAvailable, Information, InterimAvailable, InterimBooked, OpeningAvailable, OpeningBooked, PreviouslyClosedBooked }
  enum TransactionStatus { case Booked, Pending }

  case class Amount(currency: String, amount: String)
  case class MerchantDetails(merchantName: Option[String], merchantCategoryCode: Option[String])
  case class AccountId(value: String)
  case class TransactionId(value: String)

  // Définition des endpoints avec Tapir
  object AccountEndpoints {

    // Récupération des comptes
    val getAccounts = endpoint
      .get
      .in("accounts")
      .in(header("Authorization", "Bearer token"))
      .in(query[Option[String]]("status"))
      .out(jsonBody[List[Account]])
      .errorOut(statusCode)
      .description("Retrieve list of accounts")

    // Récupération d'un compte spécifique
    val getAccount = endpoint
      .get
      .in("accounts" / path[AccountId]("accountId"))
      .in(header("Authorization", "Bearer token"))
      .out(jsonBody[Account])
      .errorOut(statusCode)
      .description("Retrieve specific account details")

    // Récupération des soldes
    val getBalances = endpoint
      .get
      .in("accounts" / path[AccountId]("accountId") / "balances")
      .in(header("Authorization", "Bearer token"))
      .out(jsonBody[List[AccountBalance]])
      .errorOut(statusCode)
      .description("Retrieve account balances")

    // Récupération des transactions
    val getTransactions = endpoint
      .get
      .in("accounts" / path[AccountId]("accountId") / "transactions")
      .in(header("Authorization", "Bearer token"))
      .in(query[Option[LocalDate]]("fromBookingDateTime"))
      .in(query[Option[LocalDate]]("toBookingDateTime"))
      .out(jsonBody[TransactionsResponse])
      .errorOut(statusCode)
      .description("Retrieve account transactions")

    case class TransactionsResponse(
      transactions: List[Transaction],
      links: Option[Links] = None,
      meta: Option[Meta] = None
    )

    case class Links(self: String, first: Option[String], prev: Option[String], next: Option[String], last: Option[String])
    case class Meta(totalPages: Int, firstAvailableDateTime: Option[Instant], lastAvailableDateTime: Option[Instant])
  }

  // Endpoints de paiement
  object PaymentEndpoints {

    case class PaymentRequest(
      instructionIdentification: String,
      endToEndIdentification: String,
      instructedAmount: Amount,
      debtorAccount: DebtorAccount,
      creditorAccount: CreditorAccount,
      remittanceInformation: Option[String]
    )

    case class DebtorAccount(identification: String, name: Option[String], secondaryIdentification: Option[String])
    case class CreditorAccount(identification: String, name: Option[String], secondaryIdentification: Option[String])

    case class PaymentResponse(
      paymentId: PaymentId,
      status: PaymentStatus,
      statusUpdateDateTime: Instant,
      expectedExecutionDateTime: LocalDate,
      expectedSettlementDateTime: LocalDate
    )

    enum PaymentStatus { case AcceptedCustomerProfile, AcceptedSettlementCompleted, AcceptedSettlementInProcess, Pending, Rejected }

    // Initiation de paiement
    val initiatePayment = endpoint
      .post
      .in("payments" / "domestic-payments")
      .in(header("Authorization", "Bearer token"))
      .in(header("x-idempotency-key"))
      .in(header("x-jws-signature"))
      .in(jsonBody[PaymentRequest])
      .out(statusCode(StatusCode.Accepted))
      .out(header("x-oauth-client-id"))
      .out(jsonBody[PaymentResponse])
      .errorOut(statusCode)
      .description("Initiate a domestic payment")

    // Statut d'un paiement
    val getPaymentStatus = endpoint
      .get
      .in("payments" / path[PaymentId]("paymentId"))
      .in(header("Authorization", "Bearer token"))
      .out(jsonBody[PaymentResponse])
      .errorOut(statusCode)
      .description("Retrieve payment status")

    case class PaymentId(value: String)
  }

  // Serveur HTTP4s avec les routes Tapir
  class OpenBankingServer(
    accountService: AccountService[IO],
    paymentService: PaymentService[IO],
    authMiddleware: AuthMiddleware[IO]
  ) {

    // Conversion des endpoints Tapir en routes HTTP4s
    val accountRoutes = List(
      AccountEndpoints.getAccounts.serverLogic { case (token, statusFilter) =>
        authMiddleware.authenticate(token).flatMap { user =>
          accountService.getAccounts(user.id, statusFilter)
        }
      },

      AccountEndpoints.getAccount.serverLogic { case (accountId, token) =>
        authMiddleware.authenticate(token).flatMap { user =>
          accountService.getAccount(user.id, accountId)
        }
      },

      AccountEndpoints.getBalances.serverLogic { case (accountId, token) =>
        authMiddleware.authenticate(token).flatMap { user =>
          accountService.getBalances(user.id, accountId)
        }
      },

      AccountEndpoints.getTransactions.serverLogic { case (accountId, token, fromDate, toDate) =>
        authMiddleware.authenticate(token).flatMap { user =>
          accountService.getTransactions(user.id, accountId, fromDate, toDate)
        }
      }
    )

    val paymentRoutes = List(
      PaymentEndpoints.initiatePayment.serverLogic { case (token, idempotencyKey, signature, paymentRequest) =>
        authMiddleware.authenticate(token).flatMap { user =>
          paymentService.initiatePayment(user.id, idempotencyKey, signature, paymentRequest)
        }
      },

      PaymentEndpoints.getPaymentStatus.serverLogic { case (paymentId, token) =>
        authMiddleware.authenticate(token).flatMap { user =>
          paymentService.getPaymentStatus(user.id, paymentId)
        }
      }
    )

    // Combinaison de toutes les routes
    val allRoutes = accountRoutes ++ paymentRoutes

    // Création du serveur
    def serve: Resource[IO, Unit] = {
      val httpApp = Router("/open-banking/v3.1/" -> allRoutes.toRoutes).orNotFound

      BlazeServerBuilder[IO](ExecutionContext.global)
        .bindHttp(8080, "0.0.0.0")
        .withHttpApp(httpApp)
        .resource
    }
  }

  // Services métier
  trait AccountService[F[_]] {
    def getAccounts(userId: UserId, statusFilter: Option[String]): F[List[Account]]
    def getAccount(userId: UserId, accountId: AccountId): F[Account]
    def getBalances(userId: UserId, accountId: AccountId): F[List[AccountBalance]]
    def getTransactions(
      userId: UserId,
      accountId: AccountId,
      fromDate: Option[LocalDate],
      toDate: Option[LocalDate]
    ): F[AccountEndpoints.TransactionsResponse]
  }

  trait PaymentService[F[_]] {
    def initiatePayment(
      userId: UserId,
      idempotencyKey: String,
      signature: String,
      request: PaymentEndpoints.PaymentRequest
    ): F[PaymentEndpoints.PaymentResponse]

    def getPaymentStatus(userId: UserId, paymentId: PaymentEndpoints.PaymentId): F[PaymentEndpoints.PaymentResponse]
  }

  // Middleware d'authentification Open Banking
  class AuthMiddleware[F[_]: Monad] {

    def authenticate(token: String): F[AuthenticatedUser] = {
      // Validation du token OAuth2/OpenID Connect
      // Vérification des scopes (accounts, payments)
      // Vérification des permissions utilisateur
      ???
    }
  }

  case class AuthenticatedUser(id: UserId, scopes: Set[String], clientId: String)
  case class UserId(value: String)
}
```

#### Authentification OAuth2 et OpenID Connect

```scala
// Implémentation OAuth2/OpenID Connect pour Open Banking
object OAuth2OpenIDConnect {

  import org.http4s._
  import org.http4s.circe.CirceEntityEncoder._
  import org.http4s.circe.CirceEntityDecoder._
  import pdi.jwt.{Jwt, JwtAlgorithm, JwtClaim}

  // Configuration OAuth2
  case class OAuth2Config(
    issuer: String,
    clientId: String,
    clientSecret: String,
    redirectUri: Uri,
    scopes: Set[String] = Set("accounts", "payments"),
    tokenEndpoint: Uri,
    authorizationEndpoint: Uri,
    jwksEndpoint: Uri,
    idTokenSigningAlg: JwtAlgorithm = JwtAlgorithm.RS256
  )

  // Flux d'autorisation OAuth2
  object AuthorizationFlows {

    // Authorization Code Flow (principal pour Open Banking)
    val authorizationCodeFlow = endpoint
      .get
      .in("authorize")
      .in(query[String]("response_type"))
      .in(query[String]("client_id"))
      .in(query[String]("redirect_uri"))
      .in(query[Option[String]]("scope"))
      .in(query[String]("state"))
      .in(query[Option[String]]("nonce"))
      .out(htmlBodyUtf8) // Page de consentement
      .errorOut(statusCode)
      .description("OAuth2 Authorization Endpoint")

    // Token endpoint
    val tokenEndpoint = endpoint
      .post
      .in("token")
      .in(formBody[String]("grant_type"))
      .in(formBody[String]("code"))
      .in(formBody[String]("redirect_uri"))
      .in(formBody[String]("client_id"))
      .in(formBody[String]("client_secret"))
      .out(jsonBody[TokenResponse])
      .errorOut(statusCode)
      .description("OAuth2 Token Endpoint")

    case class TokenResponse(
      access_token: String,
      token_type: String = "Bearer",
      expires_in: Int,
      refresh_token: Option[String],
      id_token: Option[String],
      scope: Option[String]
    )
  }

  // Gestionnaire d'autorisation
  class AuthorizationServer(config: OAuth2Config) {

    def handleAuthorizationRequest(
      responseType: String,
      clientId: String,
      redirectUri: String,
      scope: Option[String],
      state: String,
      nonce: Option[String]
    ): IO[Response[IO]] = {

      // Validation du client
      validateClient(clientId, redirectUri).flatMap {
        case Left(error) => IO.pure(Response[IO](Status.BadRequest).withEntity(error))
        case Right(client) =>
          // Validation des scopes
          val requestedScopes = parseScopes(scope)
          validateScopes(requestedScopes, client.allowedScopes).flatMap {
            case Left(error) => IO.pure(Response[IO](Status.BadRequest).withEntity(error))
            case Right(validScopes) =>
              // Génération de l'URL d'autorisation
              generateConsentPage(client, validScopes, state, nonce)
          }
      }
    }

    def handleTokenRequest(
      grantType: String,
      code: String,
      redirectUri: String,
      clientId: String,
      clientSecret: String
    ): IO[TokenResponse] = {

      // Validation du code d'autorisation
      validateAuthorizationCode(code, clientId, redirectUri).flatMap {
        case Left(error) => IO.raiseError(new Exception(error))
        case Right(authCode) =>
          // Échange du code contre des tokens
          generateTokens(authCode)
      }
    }

    private def validateClient(clientId: String, redirectUri: String): IO[Either[String, OAuthClient]] = {
      // Validation de l'enregistrement du client
      // Vérification du redirect URI
      ???
    }

    private def parseScopes(scope: Option[String]): Set[String] = {
      scope.map(_.split(" ").toSet).getOrElse(Set.empty)
    }

    private def validateScopes(requested: Set[String], allowed: Set[String]): IO[Either[String, Set[String]]] = {
      val invalidScopes = requested.diff(allowed)
      if (invalidScopes.nonEmpty) {
        IO.pure(Left(s"Invalid scopes: ${invalidScopes.mkString(", ")}"))
      } else {
        IO.pure(Right(requested))
      }
    }

    private def generateConsentPage(
      client: OAuthClient,
      scopes: Set[String],
      state: String,
      nonce: Option[String]
    ): IO[Response[IO]] = {

      // Génération de la page de consentement HTML
      val consentHtml = generateConsentHtml(client, scopes, state, nonce)

      IO.pure(Response[IO](Status.Ok)
        .withEntity(consentHtml)
        .withContentType(`Content-Type`(MediaType.text.html)))
    }

    private def generateConsentHtml(
      client: OAuthClient,
      scopes: Set[String],
      state: String,
      nonce: String
    ): String = {
      s"""
      <!DOCTYPE html>
      <html>
      <head>
        <title>Authorization Consent</title>
        <style>
          body { font-family: Arial, sans-serif; margin: 40px; }
          .consent-form { max-width: 600px; margin: 0 auto; }
          .scope { margin: 10px 0; padding: 10px; background: #f5f5f5; }
          .buttons { margin-top: 20px; }
          button { padding: 10px 20px; margin: 0 10px; }
        </style>
      </head>
      <body>
        <div class="consent-form">
          <h2>Authorization Request</h2>
          <p><strong>${client.clientName}</strong> is requesting access to:</p>

          ${scopes.map(scope => s"<div class='scope'>${getScopeDescription(scope)}</div>").mkString}

          <div class="buttons">
            <form method="post" action="/consent">
              <input type="hidden" name="client_id" value="${client.clientId}">
              <input type="hidden" name="state" value="$state">
              <input type="hidden" name="nonce" value="$nonce">
              <input type="hidden" name="scopes" value="${scopes.mkString(" ")}">
              <button type="submit" name="consent" value="approve">Approve</button>
              <button type="submit" name="consent" value="deny">Deny</button>
            </form>
          </div>
        </div>
      </body>
      </html>
      """
    }

    private def getScopeDescription(scope: String): String = {
      scope match {
        case "accounts" => "Read your account information"
        case "payments" => "Initiate payments from your accounts"
        case "openid" => "Access your identity information"
        case _ => scope
      }
    }

    private def generateTokens(authCode: AuthorizationCode): IO[TokenResponse] = {
      // Génération des tokens JWT
      val accessToken = generateAccessToken(authCode)
      val idToken = generateIdToken(authCode)
      val refreshToken = generateRefreshToken(authCode)

      IO.pure(TokenResponse(
        access_token = accessToken,
        expires_in = 3600, // 1 heure
        refresh_token = Some(refreshToken),
        id_token = Some(idToken),
        scope = Some(authCode.scopes.mkString(" "))
      ))
    }

    private def generateAccessToken(authCode: AuthorizationCode): String = {
      val claims = JwtClaim(
        issuer = Some(config.issuer),
        subject = Some(authCode.userId),
        audience = Some(Set(config.clientId)),
        expiration = Some(Instant.now().plusSeconds(3600).getEpochSecond),
        issuedAt = Some(Instant.now().getEpochSecond)
      ).about(authCode.userId)
        .+("client_id", authCode.clientId)
        .+("scope", authCode.scopes.mkString(" "))

      Jwt.encode(claims, getPrivateKey(), JwtAlgorithm.RS256)
    }

    private def generateIdToken(authCode: AuthorizationCode): String = {
      // ID Token OpenID Connect
      val claims = JwtClaim(
        issuer = Some(config.issuer),
        subject = Some(authCode.userId),
        audience = Some(Set(config.clientId)),
        expiration = Some(Instant.now().plusSeconds(3600).getEpochSecond),
        issuedAt = Some(Instant.now().getEpochSecond),
        nonce = authCode.nonce
      )

      Jwt.encode(claims, getPrivateKey(), JwtAlgorithm.RS256)
    }

    private def generateRefreshToken(authCode: AuthorizationCode): String = {
      // Refresh token (plus long)
      val claims = JwtClaim(
        issuer = Some(config.issuer),
        subject = Some(authCode.userId),
        expiration = Some(Instant.now().plusSeconds(30 * 24 * 3600).getEpochSecond), // 30 jours
        issuedAt = Some(Instant.now().getEpochSecond)
      ).+("client_id", authCode.clientId)
        .+("scope", authCode.scopes.mkString(" "))

      Jwt.encode(claims, getPrivateKey(), JwtAlgorithm.RS256)
    }

    // Méthodes utilitaires
    private def validateAuthorizationCode(
      code: String,
      clientId: String,
      redirectUri: String
    ): IO[Either[String, AuthorizationCode]] = ???

    private def getPrivateKey(): PrivateKey = ???
  }

  // Structures de données
  case class OAuthClient(
    clientId: String,
    clientName: String,
    allowedScopes: Set[String],
    redirectUris: Set[String]
  )

  case class AuthorizationCode(
    code: String,
    clientId: String,
    userId: String,
    redirectUri: String,
    scopes: Set[String],
    nonce: Option[String],
    expiresAt: Instant
  )
}
```

#### APIs GraphQL pour l'Open Banking

```scala
// APIs GraphQL pour une expérience développeur enrichie
object GraphQLAPIs {

  import sangria.schema._
  import sangria.macros.derive._
  import sangria.execution._
  import sangria.marshalling.circe._
  import io.circe.Json
  import cats.effect.IO

  // Schéma GraphQL pour les comptes
  object AccountGraphQL {

    // Types GraphQL
    val AccountType = deriveObjectType[Unit, Account](
      ObjectTypeDescription("Bank account information")
    )

    val BalanceType = deriveObjectType[Unit, AccountBalance]()

    val TransactionType = deriveObjectType[Unit, Transaction]()

    val AmountType = deriveObjectType[Unit, Amount]()

    // Arguments de requête
    val AccountIdArg = Argument("accountId", StringType)
    val StatusArg = Argument("status", OptionInputType(StringType))
    val DateFromArg = Argument("fromDate", OptionInputType(LocalDateType))
    val DateToArg = Argument("toDate", OptionInputType(LocalDateType))

    // Requêtes
    val QueryType = ObjectType("Query", fields[GraphQLContext, Unit](
      Field("accounts", ListType(AccountType),
        description = Some("Retrieve user accounts"),
        arguments = StatusArg :: Nil,
        resolve = ctx => ctx.ctx.accountService.getAccounts(ctx.arg(StatusArg))
      ),

      Field("account", OptionType(AccountType),
        description = Some("Retrieve specific account"),
        arguments = AccountIdArg :: Nil,
        resolve = ctx => ctx.ctx.accountService.getAccount(ctx.arg(AccountIdArg))
      ),

      Field("balances", ListType(BalanceType),
        description = Some("Retrieve account balances"),
        arguments = AccountIdArg :: Nil,
        resolve = ctx => ctx.ctx.accountService.getBalances(ctx.arg(AccountIdArg))
      ),

      Field("transactions", ListType(TransactionType),
        description = Some("Retrieve account transactions"),
        arguments = AccountIdArg :: DateFromArg :: DateToArg :: Nil,
        resolve = ctx => ctx.ctx.accountService.getTransactions(
          ctx.arg(AccountIdArg),
          ctx.arg(DateFromArg),
          ctx.arg(DateToArg)
        )
      )
    ))

    // Mutations pour les paiements
    val PaymentRequestInputType = deriveInputObjectType[PaymentRequest](
      InputObjectTypeName("PaymentRequestInput")
    )

    val PaymentResponseType = deriveObjectType[Unit, PaymentResponse]()

    val MutationType = ObjectType("Mutation", fields[GraphQLContext, Unit](
      Field("initiatePayment", PaymentResponseType,
        description = Some("Initiate a payment"),
        arguments = Argument("payment", PaymentRequestInputType) :: Nil,
        resolve = ctx => ctx.ctx.paymentService.initiatePayment(ctx.arg(Argument("payment", PaymentRequestInputType)))
      )
    ))

    // Schéma complet
    val BankingSchema = Schema(QueryType, Some(MutationType))

    // Contexte d'exécution
    case class GraphQLContext(
      accountService: AccountService[IO],
      paymentService: PaymentService[IO],
      userId: UserId
    )

    // Service GraphQL
    class GraphQLService(context: GraphQLContext) {

      def executeQuery(query: String, variables: Json = Json.obj()): IO[Json] = {
        val execution = Executor.execute(
          schema = BankingSchema,
          queryAst = sangria.parser.QueryParser.parse(query).get,
          userContext = context,
          variables = variables
        )

        IO.fromFuture(IO(execution))
      }

      // Introspection pour les outils de développement
      def executeIntrospection(): IO[Json] = {
        val query = """
          query IntrospectionQuery {
            __schema {
              queryType { name }
              mutationType { name }
              types {
                ...FullType
              }
            }
          }

          fragment FullType on __Type {
            kind
            name
            description
            fields(includeDeprecated: true) {
              name
              description
              args {
                name
                description
                type {
                  ...TypeRef
                }
              }
              type {
                ...TypeRef
              }
            }
          }

          fragment TypeRef on __Type {
            kind
            name
            ofType {
              kind
              name
              ofType {
                kind
                name
              }
            }
          }
        """

        executeQuery(query)
      }
    }

    // Types GraphQL personnalisés
    val LocalDateType = ScalarType[LocalDate](
      "LocalDate",
      description = Some("Date without time"),
      coerceOutput = (d, _) => d.toString,
      coerceInput = {
        case StringValue(s, _, _, _, _) => LocalDate.parse(s)
        case _ => Left(DateCoercionViolation)
      },
      coerceUserInput = {
        case s: String => LocalDate.parse(s)
        case _ => Left(DateCoercionViolation)
      }
    )
  }

  // API Gateway GraphQL
  class GraphQLGateway(graphqlService: AccountGraphQL.GraphQLService) {

    def handleGraphQLRequest(request: GraphQLRequest): IO[GraphQLResponse] = {
      for {
        result <- graphqlService.executeQuery(request.query, request.variables.getOrElse(Json.obj()))
        response = GraphQLResponse(data = Some(result), errors = None)
      } yield response
    }

    def handleIntrospection(): IO[GraphQLResponse] = {
      for {
        result <- graphqlService.executeIntrospection()
        response = GraphQLResponse(data = Some(result), errors = None)
      } yield response
    }

    // Cache des schémas
    private val schemaCache = mutable.Map[String, Json]()

    def getCachedSchema(clientId: String): Option[Json] = {
      schemaCache.get(clientId)
    }

    def cacheSchema(clientId: String, schema: Json): Unit = {
      schemaCache.put(clientId, schema)
    }
  }

  // Structures de données
  case class GraphQLRequest(
    query: String,
    operationName: Option[String] = None,
    variables: Option[Json] = None
  )

  case class GraphQLResponse(
    data: Option[Json],
    errors: Option[List[GraphQLError]] = None
  )

  case class GraphQLError(
    message: String,
    locations: Option[List[Location]] = None,
    path: Option[List[String]] = None
  )

  case class Location(line: Int, column: Int)

  // Services (interfaces simplifiées)
  trait AccountService[F[_]] {
    def getAccounts(status: Option[String]): F[List[Account]]
    def getAccount(accountId: String): F[Option[Account]]
    def getBalances(accountId: String): F[List[AccountBalance]]
    def getTransactions(accountId: String, fromDate: Option[LocalDate], toDate: Option[LocalDate]): F[List[Transaction]]
  }

  trait PaymentService[F[_]] {
    def initiatePayment(request: PaymentRequest): F[PaymentResponse]
  }

  case class PaymentRequest(
    instructionIdentification: String,
    endToEndIdentification: String,
    instructedAmount: Amount,
    debtorAccount: DebtorAccount,
    creditorAccount: CreditorAccount,
    remittanceInformation: Option[String]
  )

  case class DebtorAccount(identification: String, name: Option[String])
  case class CreditorAccount(identification: String, name: Option[String])

  case class PaymentResponse(
    paymentId: String,
    status: String,
    statusUpdateDateTime: Instant,
    expectedExecutionDateTime: LocalDate,
    expectedSettlementDateTime: LocalDate
  )
}
```

#### APIs Streaming et WebSockets

```scala
// APIs temps réel avec WebSockets pour l'Open Banking
object StreamingAPIs {

  import fs2.Stream
  import fs2.concurrent.Queue
  import org.http4s.websocket.WebSocketFrame
  import org.http4s.websocket.WebSocketFrame._
  import scala.concurrent.duration._

  // WebSocket pour les mises à jour de comptes en temps réel
  class AccountStreamingAPI(
    accountService: AccountService[IO],
    balanceUpdates: Stream[IO, AccountBalance],
    transactionStream: Stream[IO, Transaction]
  ) {

    def accountWebSocket(accountId: AccountId, user: AuthenticatedUser): IO[WebSocket[IO]] = {
      // Vérification des permissions
      if (!user.permissions.contains("accounts:read")) {
        return IO.raiseError(ForbiddenError("Insufficient permissions"))
      }

      // File d'attente pour les messages sortants
      Queue.unbounded[IO, WebSocketFrame].map { outputQueue =>

        // Stream des mises à jour de soldes
        val balanceUpdatesStream = balanceUpdates
          .filter(_.accountId == accountId)
          .map(balance => Text(s"""{"type": "balance_update", "data": ${balance.asJson}}"""))

        // Stream des nouvelles transactions
        val transactionStreamFiltered = transactionStream
          .filter(_.accountId == accountId)
          .map(tx => Text(s"""{"type": "new_transaction", "data": ${tx.asJson}}"""))

        // Combinaison des streams
        val combinedStream = balanceUpdatesStream.merge(transactionStreamFiltered)
          .through(outputQueue.enqueue)
          .drain

        // Gestionnaire des messages entrants (ping/pong, etc.)
        val inputHandler = outputQueue.dequeue.flatMap {
          case Text(message, _) =>
            // Parsing du message JSON
            parse(message) match {
              case Right(json) =>
                json.asObject.flatMap(_.apply("type")).flatMap(_.asString) match {
                  case Some("ping") =>
                    // Répondre au ping
                    Stream.emit(Text("""{"type": "pong"}"""))
                  case Some("subscribe") =>
                    // Gestion des souscriptions
                    Stream.emit(Text("""{"type": "subscribed", "accountId": "$accountId"}"""))
                  case _ =>
                    Stream.empty
                }
              case Left(_) =>
                Stream.emit(Text("""{"type": "error", "message": "Invalid JSON"}"""))
            }
          case Close(_) =>
            Stream.empty
          case _ =>
            Stream.empty
        }.through(outputQueue.enqueue)
          .drain

        // Stream complet
        val combinedStreams = Stream(
          combinedStream,
          inputHandler
        ).parJoinUnbounded

        WebSocket[IO](
          receive = _.drain, // Ignorer les messages entrants pour cet exemple
          send = outputQueue.dequeue
        )
      }
    }

    // Endpoint WebSocket avec Tapir
    val accountWebSocketEndpoint = endpoint
      .get
      .in("accounts" / path[AccountId]("accountId") / "stream")
      .in(header("Authorization", "Bearer token"))
      .out(webSocketBody[WebSocketFrame, CodecFormat.Json, WebSocketFrame, CodecFormat.Json])
      .description("WebSocket stream for real-time account updates")
  }

  // Server-Sent Events pour les notifications
  class NotificationAPI(notificationStream: Stream[IO, Notification]) {

    val notificationEndpoint = endpoint
      .get
      .in("notifications")
      .in(header("Authorization", "Bearer token"))
      .in(query[Option[String]]("types"))
      .out(serverSentEventsBody[Notification])
      .description("Server-Sent Events for notifications")

    def notificationStream(user: AuthenticatedUser, types: Option[String]): Stream[IO, ServerSentEvent[Notification]] = {
      val typeFilter = parseTypes(types)

      notificationStream
        .filter(_.userId == user.id)
        .filter(n => typeFilter.isEmpty || typeFilter.contains(n.notificationType))
        .map(notification =>
          ServerSentEvent(
            data = notification.message,
            eventType = Some(notification.notificationType),
            id = Some(notification.id.toString),
            retry = Some(3000) // 3 secondes
          )
        )
    }

    private def parseTypes(types: Option[String]): Set[String] = {
      types.map(_.split(",").map(_.trim).toSet).getOrElse(Set.empty)
    }
  }

  // API Streaming avec Akka Streams
  class StreamingAPIWithAkka(
    materializer: Materializer,
    accountUpdates: Source[AccountUpdate, NotUsed]
  ) {

    def accountStreamingRoute(user: AuthenticatedUser): Route = {
      path("accounts" / Segment / "streaming") { accountId =>
        parameter('format ? "json") { format =>
          get {
            // Création d'un stream Akka pour cet utilisateur
            val userStream = accountUpdates
              .filter(_.accountId.value == accountId)
              .filter(_.userId == user.id)
              .map(formatUpdate(_, format))

            // Conversion en HTTP response stream
            complete {
              HttpResponse(
                entity = HttpEntity.Chunked(
                  ContentTypes.`application/json`,
                  userStream.map(update => HttpEntity.Chunk(update + "\n"))
                )
              )
            }
          }
        }
      }
    }

    private def formatUpdate(update: AccountUpdate, format: String): String = {
      format match {
        case "json" =>
          update.asJson.noSpaces
        case "csv" =>
          s"${update.timestamp},${update.accountId},${update.updateType},${update.newValue}"
        case _ =>
          update.asJson.noSpaces
      }
    }
  }

  // Gestionnaire de connexions WebSocket
  class WebSocketConnectionManager {

    private val connections = mutable.Map[String, WebSocketConnection]()

    def registerConnection(userId: UserId, accountId: AccountId, connection: WebSocketConnection): Unit = {
      val key = s"$userId:$accountId"
      connections.put(key, connection)
    }

    def unregisterConnection(userId: UserId, accountId: AccountId): Unit = {
      val key = s"$userId:$accountId"
      connections.remove(key).foreach(_.close())
    }

    def broadcastToAccount(accountId: AccountId, message: WebSocketFrame): Unit = {
      connections.filter(_._1.endsWith(s":$accountId")).values.foreach { conn =>
        conn.send(message)
      }
    }

    def sendToUser(userId: UserId, message: WebSocketFrame): Unit = {
      connections.filter(_._1.startsWith(s"$userId:")).values.foreach { conn =>
        conn.send(message)
      }
    }

    def getConnectionCount: Int = connections.size

    def getConnectionsPerAccount: Map[AccountId, Int] = {
      connections.keys.groupBy { key =>
        val accountId = key.split(":")(1)
        AccountId(accountId)
      }.mapValues(_.size)
    }
  }

  // Rate limiting pour les APIs temps réel
  class StreamingRateLimiter(config: RateLimitConfig) {

    private val userLimits = mutable.Map[UserId, TokenBucket]()
    private val accountLimits = mutable.Map[AccountId, TokenBucket]()

    def allowUserMessage(userId: UserId): Boolean = {
      val bucket = userLimits.getOrElseUpdate(userId, new TokenBucket(config.userRateLimit))
      bucket.tryConsume(1)
    }

    def allowAccountUpdate(accountId: AccountId): Boolean = {
      val bucket = accountLimits.getOrElseUpdate(accountId, new TokenBucket(config.accountRateLimit))
      bucket.tryConsume(1)
    }

    def getRemainingTokens(userId: UserId): Long = {
      userLimits.get(userId).map(_.getTokens).getOrElse(0L)
    }
  }

  // Token Bucket pour le rate limiting
  class TokenBucket(capacity: Long, refillRate: Double) {

    private var tokens: Long = capacity
    private var lastRefillTime: Long = System.nanoTime()

    def tryConsume(tokens: Long): Boolean = {
      refill()
      if (this.tokens >= tokens) {
        this.tokens -= tokens
        true
      } else {
        false
      }
    }

    def getTokens: Long = {
      refill()
      tokens
    }

    private def refill(): Unit = {
      val now = System.nanoTime()
      val elapsedTime = now - lastRefillTime
      val tokensToAdd = (elapsedTime * refillRate / 1e9).toLong

      if (tokensToAdd > 0) {
        tokens = math.min(capacity, tokens + tokensToAdd)
        lastRefillTime = now
      }
    }
  }

  case class RateLimitConfig(
    userRateLimit: Long = 100, // messages par seconde par utilisateur
    accountRateLimit: Long = 1000 // mises à jour par seconde par compte
  )

  // Structures de données
  case class WebSocketConnection(id: String, userId: UserId, accountId: AccountId) {
    def send(frame: WebSocketFrame): Unit = ??? // Implémentation spécifique
    def close(): Unit = ??? // Implémentation spécifique
  }

  case class AccountUpdate(
    accountId: AccountId,
    userId: UserId,
    updateType: String,
    newValue: BigDecimal,
    timestamp: Instant
  )

  case class Notification(
    id: NotificationId,
    userId: UserId,
    notificationType: String,
    message: String,
    timestamp: Instant
  )

  case class NotificationId(value: String)
  case class AccountId(value: String)
  case class UserId(value: String)

  case class AuthenticatedUser(
    id: UserId,
    permissions: Set[String]
  )

  case class ForbiddenError(message: String) extends Exception(message)
}
```

Cette architecture d'APIs Open Banking transforme les institutions financières traditionnelles en plateformes ouvertes, où les développeurs peuvent innover librement tout en maintenant la sécurité et la conformité réglementaire. Les APIs deviennent non seulement des interfaces techniques mais aussi les fondations d'un écosystème d'innovation collaborative qui redéfinit l'industrie bancaire.
