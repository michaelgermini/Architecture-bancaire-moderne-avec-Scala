# 10.3. OAuth2, JWT et intégration Keycloak

## L'authentification moderne : sécuriser les APIs bancaires

Dans les systèmes bancaires modernes, l'authentification et l'autorisation doivent être robustes, scalables et interopérables. OAuth2 et JWT (JSON Web Tokens) fournissent un cadre standardisé pour gérer l'authentification et l'autorisation, tandis que Keycloak offre une solution complète de gestion des identités et des accès (IAM).

### Architecture OAuth2

OAuth2 définit plusieurs flux d'autorisation adaptés à différents cas d'usage :

```scala
package com.bank.security.oauth2

import akka.http.scaladsl.model.{HttpRequest, HttpResponse, StatusCodes}
import akka.http.scaladsl.server.Directives._
import cats.effect.IO
import io.circe.generic.auto._
import io.circe.syntax._
import java.time.Instant
import java.util.UUID

// Types OAuth2
case class AuthorizationRequest(
  responseType: String, // "code" pour Authorization Code Flow
  clientId: String,
  redirectUri: String,
  scope: String,
  state: Option[String] = None
)

case class AuthorizationCode(
  code: String,
  clientId: String,
  redirectUri: String,
  expiresAt: Instant,
  scope: String
)

case class TokenRequest(
  grantType: String,
  code: Option[String] = None,
  redirectUri: Option[String] = None,
  clientId: String,
  clientSecret: String,
  refreshToken: Option[String] = None,
  username: Option[String] = None,
  password: Option[String] = None
)

case class TokenResponse(
  accessToken: String,
  tokenType: String = "Bearer",
  expiresIn: Int,
  refreshToken: Option[String] = None,
  scope: Option[String] = None
)

// Serveur d'autorisation OAuth2
class OAuth2AuthorizationServer(
  clientRepository: OAuth2ClientRepository,
  authorizationCodeRepository: AuthorizationCodeRepository,
  tokenService: TokenService
) {

  // Endpoint d'autorisation (Authorization Code Flow)
  def authorizationEndpoint: Route = {
    path("oauth" / "authorize") {
      get {
        parameters(
          "response_type".as[String],
          "client_id".as[String],
          "redirect_uri".as[String],
          "scope".as[String],
          "state".optional
        ) { (responseType, clientId, redirectUri, scope, state) =>
          // Vérifier le client
          onSuccess(clientRepository.findClient(clientId).unsafeToFuture()) {
            case Some(client) =>
              // Vérifier que redirect_uri est autorisé
              if (client.redirectUris.contains(redirectUri)) {
                // Rediriger vers la page de login
                redirect(s"/login?client_id=$clientId&redirect_uri=$redirectUri&scope=$scope&state=${state.getOrElse("")}", StatusCodes.Found)
              } else {
                complete(StatusCodes.BadRequest, "Invalid redirect_uri")
              }
            case None =>
              complete(StatusCodes.BadRequest, "Invalid client_id")
          }
        }
      }
    }
  }

  // Endpoint de token
  def tokenEndpoint: Route = {
    path("oauth" / "token") {
      post {
        formFields(
          "grant_type".as[String],
          "code".optional,
          "redirect_uri".optional,
          "client_id".as[String],
          "client_secret".as[String],
          "refresh_token".optional,
          "username".optional,
          "password".optional
        ) { (grantType, code, redirectUri, clientId, clientSecret, refreshToken, username, password) =>
          // Vérifier les credentials du client
          onSuccess(authenticateClient(clientId, clientSecret).unsafeToFuture()) {
            case true =>
              grantType match {
                case "authorization_code" =>
                  handleAuthorizationCodeGrant(code.get, redirectUri.get, clientId)
                case "refresh_token" =>
                  handleRefreshTokenGrant(refreshToken.get, clientId)
                case "password" =>
                  handlePasswordGrant(username.get, password.get, clientId)
                case _ =>
                  complete(StatusCodes.BadRequest, "Unsupported grant type")
              }
            case false =>
              complete(StatusCodes.Unauthorized, "Invalid client credentials")
          }
        }
      }
    }
  }

  private def handleAuthorizationCodeGrant(
    code: String,
    redirectUri: String,
    clientId: String
  ): Route = {
    onSuccess(authorizationCodeRepository.findByCode(code).unsafeToFuture()) {
      case Some(authCode) =>
        // Vérifier que le code n'est pas expiré
        if (authCode.expiresAt.isAfter(Instant.now())) {
          // Vérifier que le redirect_uri correspond
          if (authCode.redirectUri == redirectUri && authCode.clientId == clientId) {
            // Générer les tokens
            val accessToken = tokenService.generateAccessToken(authCode.clientId, authCode.scope)
            val refreshToken = tokenService.generateRefreshToken(authCode.clientId)
            
            // Supprimer le code d'autorisation (one-time use)
            authorizationCodeRepository.delete(code)
            
            complete(TokenResponse(
              accessToken = accessToken.token,
              expiresIn = accessToken.expiresIn,
              refreshToken = Some(refreshToken.token),
              scope = Some(authCode.scope)
            ))
          } else {
            complete(StatusCodes.BadRequest, "Invalid redirect_uri or client_id")
          }
        } else {
          complete(StatusCodes.BadRequest, "Authorization code expired")
        }
      case None =>
        complete(StatusCodes.BadRequest, "Invalid authorization code")
    }
  }

  private def handleRefreshTokenGrant(
    refreshToken: String,
    clientId: String
  ): Route = {
    onSuccess(tokenService.validateRefreshToken(refreshToken).unsafeToFuture()) {
      case Some(tokenInfo) =>
        if (tokenInfo.clientId == clientId) {
          // Générer un nouveau access token
          val newAccessToken = tokenService.generateAccessToken(clientId, tokenInfo.scope)
          complete(TokenResponse(
            accessToken = newAccessToken.token,
            expiresIn = newAccessToken.expiresIn,
            refreshToken = Some(refreshToken), // Réutiliser le refresh token
            scope = Some(tokenInfo.scope)
          ))
        } else {
          complete(StatusCodes.Unauthorized, "Invalid client")
        }
      case None =>
        complete(StatusCodes.Unauthorized, "Invalid refresh token")
    }
  }

  private def handlePasswordGrant(
    username: String,
    password: String,
    clientId: String
  ): Route = {
    // Vérifier les credentials utilisateur
    onSuccess(authenticateUser(username, password).unsafeToFuture()) {
      case Some(user) =>
        val accessToken = tokenService.generateAccessToken(clientId, "read write")
        val refreshToken = tokenService.generateRefreshToken(clientId)
        complete(TokenResponse(
          accessToken = accessToken.token,
          expiresIn = accessToken.expiresIn,
          refreshToken = Some(refreshToken.token),
          scope = Some("read write")
        ))
      case None =>
        complete(StatusCodes.Unauthorized, "Invalid username or password")
    }
  }

  private def authenticateClient(clientId: String, clientSecret: String): IO[Boolean] = {
    clientRepository.findClient(clientId).map {
      case Some(client) => client.secret == clientSecret
      case None => false
    }
  }

  private def authenticateUser(username: String, password: String): IO[Option[User]] = {
    // Authentification utilisateur
    IO.pure(None) // Simplifié
  }
}

case class OAuth2Client(
  id: String,
  secret: String,
  redirectUris: List[String],
  grantTypes: List[String],
  scopes: List[String]
)

case class User(
  id: String,
  username: String,
  email: String
)
```

### JWT (JSON Web Tokens)

Les JWT permettent de transmettre des informations d'autorisation de manière sécurisée :

```scala
package com.bank.security.jwt

import io.circe.generic.auto._
import io.circe.syntax._
import pdi.jwt.{Jwt, JwtAlgorithm, JwtClaim, JwtHeader}
import java.time.Instant

// Service JWT
class JWTService(
  secretKey: String,
  issuer: String = "banking-system"
) {

  // Générer un access token JWT
  def generateAccessToken(
    subject: String,
    scope: String,
    expiresIn: Int = 3600
  ): AccessToken = {
    val now = Instant.now()
    val expiration = now.plusSeconds(expiresIn)
    
    val claim = JwtClaim(
      content = Map(
        "sub" -> subject,
        "iss" -> issuer,
        "exp" -> expiration.getEpochSecond,
        "iat" -> now.getEpochSecond,
        "scope" -> scope,
        "type" -> "access"
      ).asJson.noSpaces,
      expiration = Some(expiration.getEpochSecond),
      issuedAt = Some(now.getEpochSecond),
      issuer = Some(issuer),
      subject = Some(subject)
    )
    
    val token = Jwt.encode(claim, secretKey, JwtAlgorithm.HS256)
    
    AccessToken(
      token = token,
      tokenType = "Bearer",
      expiresIn = expiresIn,
      expiresAt = expiration
    )
  }

  // Générer un refresh token JWT
  def generateRefreshToken(
    subject: String,
    expiresIn: Int = 86400 * 30 // 30 jours
  ): RefreshToken = {
    val now = Instant.now()
    val expiration = now.plusSeconds(expiresIn)
    
    val claim = JwtClaim(
      content = Map(
        "sub" -> subject,
        "iss" -> issuer,
        "exp" -> expiration.getEpochSecond,
        "iat" -> now.getEpochSecond,
        "type" -> "refresh"
      ).asJson.noSpaces,
      expiration = Some(expiration.getEpochSecond),
      issuedAt = Some(now.getEpochSecond),
      issuer = Some(issuer),
      subject = Some(subject)
    )
    
    val token = Jwt.encode(claim, secretKey, JwtAlgorithm.HS256)
    
    RefreshToken(
      token = token,
      expiresAt = expiration
    )
  }

  // Valider et décoder un JWT
  def validateToken(token: String): Either[String, JwtClaims] = {
    Jwt.decode(token, secretKey, Seq(JwtAlgorithm.HS256)) match {
      case scala.util.Success(claim) =>
        val json = io.circe.parser.parse(claim.content).getOrElse(io.circe.Json.Null)
        Right(JwtClaims.fromJson(json))
      case scala.util.Failure(e) =>
        Left(s"Invalid token: ${e.getMessage}")
    }
  }

  // Extraire les claims d'un token
  def extractClaims(token: String): Option[JwtClaims] = {
    validateToken(token).toOption
  }
}

case class AccessToken(
  token: String,
  tokenType: String,
  expiresIn: Int,
  expiresAt: Instant
)

case class RefreshToken(
  token: String,
  expiresAt: Instant
)

case class JwtClaims(
  sub: String, // Subject (user ID)
  iss: Option[String] = None, // Issuer
  exp: Option[Long] = None, // Expiration
  iat: Option[Long] = None, // Issued at
  scope: Option[String] = None,
  roles: List[String] = Nil,
  `type`: Option[String] = None
)

object JwtClaims {
  def fromJson(json: io.circe.Json): JwtClaims = {
    val cursor = json.hcursor
    JwtClaims(
      sub = cursor.downField("sub").as[String].getOrElse(""),
      iss = cursor.downField("iss").as[String].toOption,
      exp = cursor.downField("exp").as[Long].toOption,
      iat = cursor.downField("iat").as[Long].toOption,
      scope = cursor.downField("scope").as[String].toOption,
      roles = cursor.downField("roles").as[List[String]].getOrElse(Nil),
      `type` = cursor.downField("type").as[String].toOption
    )
  }
}
```

### Intégration Keycloak

Keycloak fournit une solution complète de gestion des identités :

```scala
package com.bank.security.keycloak

import akka.http.scaladsl.model.headers.Authorization
import akka.http.scaladsl.server.Directives._
import cats.effect.IO
import io.circe.generic.auto._
import sttp.client3._
import sttp.client3.circe._

// Client Keycloak
class KeycloakClient(
  serverUrl: String,
  realm: String,
  clientId: String,
  clientSecret: String
) {

  private val backend = HttpURLConnectionBackend()
  private val baseUrl = s"$serverUrl/realms/$realm"

  // Obtenir un token d'accès pour le client
  def getClientAccessToken(): IO[String] = {
    val request = basicRequest
      .post(uri"$baseUrl/protocol/openid-connect/token")
      .body(Map(
        "grant_type" -> "client_credentials",
        "client_id" -> clientId,
        "client_secret" -> clientSecret
      ))
      .response(asJson[KeycloakTokenResponse])

    IO.fromFuture(IO(request.send(backend))).map { response =>
      response.body match {
        case Right(tokenResponse) => tokenResponse.access_token
        case Left(error) => throw new KeycloakException(s"Failed to get token: $error")
      }
    }
  }

  // Valider un token utilisateur
  def validateUserToken(token: String): IO[KeycloakUserInfo] = {
    val request = basicRequest
      .get(uri"$baseUrl/protocol/openid-connect/userinfo")
      .header("Authorization", s"Bearer $token")
      .response(asJson[KeycloakUserInfo])

    IO.fromFuture(IO(request.send(backend))).map { response =>
      response.body match {
        case Right(userInfo) => userInfo
        case Left(error) => throw new KeycloakException(s"Failed to validate token: $error")
      }
    }
  }

  // Obtenir les rôles d'un utilisateur
  def getUserRoles(userId: String, accessToken: String): IO[List[String]] = {
    val request = basicRequest
      .get(uri"$baseUrl/users/$userId/role-mappings/realm")
      .header("Authorization", s"Bearer $accessToken")
      .response(asJson[List[KeycloakRole]])

    IO.fromFuture(IO(request.send(backend))).map { response =>
      response.body match {
        case Right(roles) => roles.map(_.name)
        case Left(_) => Nil
      }
    }
  }

  // Vérifier si un utilisateur a un rôle spécifique
  def hasRole(userId: String, role: String, accessToken: String): IO[Boolean] = {
    getUserRoles(userId, accessToken).map(_.contains(role))
  }

  // Introspection du token (vérifier la validité)
  def introspectToken(token: String): IO[KeycloakTokenIntrospection] = {
    val clientToken = getClientAccessToken().unsafeRunSync()
    
    val request = basicRequest
      .post(uri"$baseUrl/protocol/openid-connect/token/introspect")
      .header("Authorization", s"Bearer $clientToken")
      .body(Map(
        "token" -> token,
        "client_id" -> clientId,
        "client_secret" -> clientSecret
      ))
      .response(asJson[KeycloakTokenIntrospection])

    IO.fromFuture(IO(request.send(backend))).map { response =>
      response.body match {
        case Right(introspection) => introspection
        case Left(error) => throw new KeycloakException(s"Failed to introspect token: $error")
      }
    }
  }
}

case class KeycloakTokenResponse(
  access_token: String,
  expires_in: Int,
  refresh_expires_in: Int,
  refresh_token: String,
  token_type: String,
  scope: String
)

case class KeycloakUserInfo(
  sub: String,
  email: String,
  preferred_username: String,
  given_name: Option[String],
  family_name: Option[String],
  realm_access: Option[KeycloakRealmAccess]
)

case class KeycloakRealmAccess(
  roles: List[String]
)

case class KeycloakRole(
  id: String,
  name: String,
  description: Option[String]
)

case class KeycloakTokenIntrospection(
  active: Boolean,
  exp: Option[Long],
  iat: Option[Long],
  sub: Option[String],
  username: Option[String],
  email: Option[String],
  realm_access: Option[KeycloakRealmAccess]
)

class KeycloakException(message: String) extends Exception(message)
```

### Middleware d'authentification

Un middleware pour protéger les routes avec OAuth2/JWT :

```scala
package com.bank.security.middleware

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.{AuthorizationFailedRejection, Directive1}
import com.bank.security.jwt.JWTService
import com.bank.security.keycloak.KeycloakClient

// Directive d'authentification
def authenticate(implicit jwtService: JWTService): Directive1[JwtClaims] = {
  extractCredentials.flatMap {
    case Some(Authorization(BasicHttpCredentials(_, _))) =>
      reject(AuthorizationFailedRejection)
    case Some(Authorization(OAuth2BearerToken(token))) =>
      jwtService.validateToken(token) match {
        case Right(claims) =>
          provide(claims)
        case Left(_) =>
          reject(AuthorizationFailedRejection)
      }
    case _ =>
      reject(AuthorizationFailedRejection)
  }
}

// Directive d'autorisation basée sur les rôles
def authorize(requiredRoles: String*)(implicit keycloakClient: KeycloakClient): Directive1[JwtClaims] = {
  authenticate.flatMap { claims =>
    val userRoles = claims.roles
    if (requiredRoles.forall(userRoles.contains)) {
      provide(claims)
    } else {
      reject(AuthorizationFailedRejection)
    }
  }
}

// Directive d'autorisation basée sur les scopes
def requireScope(requiredScopes: String*): Directive1[JwtClaims] = {
  authenticate.flatMap { claims =>
    val scopes = claims.scope.map(_.split(" ").toSet).getOrElse(Set.empty)
    if (requiredScopes.forall(scopes.contains)) {
      provide(claims)
    } else {
      reject(AuthorizationFailedRejection)
    }
  }
}

// Utilisation dans les routes
class ProtectedRoutes(
  jwtService: JWTService,
  keycloakClient: KeycloakClient
) {

  implicit val jwt: JWTService = jwtService
  implicit val kc: KeycloakClient = keycloakClient

  val routes = {
    path("api" / "accounts") {
      get {
        authenticate { claims =>
          // Route protégée, claims disponibles
          complete(s"User ${claims.sub} accessed accounts")
        }
      }
    } ~
    path("api" / "admin" / "users") {
      get {
        authorize("admin") { claims =>
          // Route protégée avec rôle admin requis
          complete(s"Admin ${claims.sub} accessed users")
        }
      }
    } ~
    path("api" / "transactions") {
      post {
        requireScope("write") { claims =>
          // Route protégée avec scope write requis
          complete(s"User ${claims.sub} created transaction")
        }
      }
    }
  }
}
```

OAuth2, JWT et Keycloak fournissent un cadre robuste pour sécuriser les APIs bancaires modernes, permettant une authentification et une autorisation flexibles et interopérables.

