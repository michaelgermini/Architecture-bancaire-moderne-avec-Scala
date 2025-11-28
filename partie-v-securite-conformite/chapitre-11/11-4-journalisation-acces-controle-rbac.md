# 11.4. Journalisation des accès et contrôle RBAC

## La traçabilité des accès : qui a fait quoi et quand

Dans un système bancaire, chaque accès aux données sensibles doit être journalisé et contrôlé. Le contrôle d'accès basé sur les rôles (RBAC) garantit que seuls les utilisateurs autorisés peuvent accéder aux ressources, tandis que la journalisation complète permet de tracer tous les accès pour l'audit et la conformité.

### Système RBAC (Role-Based Access Control)

Un système RBAC définit les rôles, les permissions et les ressources :

```scala
package com.bank.security.rbac

import cats.effect.IO
import java.time.Instant
import java.util.UUID

// Rôles dans le système bancaire
sealed trait Role {
  def name: String
  def permissions: Set[Permission]
}

object Role {
  case object Admin extends Role {
    def name: String = "admin"
    def permissions: Set[Permission] = Permission.all
  }

  case object Trader extends Role {
    def name: String = "trader"
    def permissions: Set[Permission] = Set(
      Permission.TradeExecute,
      Permission.PortfolioView,
      Permission.OrderCreate,
      Permission.OrderCancel,
      Permission.MarketDataView
    )
  }

  case object RiskAnalyst extends Role {
    def name: String = "risk_analyst"
    def permissions: Set[Permission] = Set(
      Permission.RiskView,
      Permission.RiskCalculate,
      Permission.PortfolioView,
      Permission.ReportGenerate
    )
  }

  case object ComplianceOfficer extends Role {
    def name: String = "compliance_officer"
    def permissions: Set[Permission] = Set(
      Permission.AuditView,
      Permission.ReportGenerate,
      Permission.DataExport,
      Permission.ComplianceCheck
    )
  }

  case object CustomerService extends Role {
    def name: String = "customer_service"
    def permissions: Set[Permission] = Set(
      Permission.AccountView,
      Permission.TransactionView,
      Permission.CustomerView
    )
  }

  case object ReadOnly extends Role {
    def name: String = "read_only"
    def permissions: Set[Permission] = Set(
      Permission.PortfolioView,
      Permission.MarketDataView,
      Permission.ReportView
    )
  }
}

// Permissions
sealed trait Permission
object Permission {
  case object TradeExecute extends Permission
  case object TradeCancel extends Permission
  case object PortfolioView extends Permission
  case object PortfolioModify extends Permission
  case object OrderCreate extends Permission
  case object OrderCancel extends Permission
  case object MarketDataView extends Permission
  case object RiskView extends Permission
  case object RiskCalculate extends Permission
  case object AuditView extends Permission
  case object ReportGenerate extends Permission
  case object ReportView extends Permission
  case object DataExport extends Permission
  case object ComplianceCheck extends Permission
  case object AccountView extends Permission
  case object AccountModify extends Permission
  case object TransactionView extends Permission
  case object CustomerView extends Permission
  case object UserManagement extends Permission
  case object SystemConfig extends Permission

  val all: Set[Permission] = Set(
    TradeExecute, TradeCancel, PortfolioView, PortfolioModify,
    OrderCreate, OrderCancel, MarketDataView, RiskView, RiskCalculate,
    AuditView, ReportGenerate, ReportView, DataExport, ComplianceCheck,
    AccountView, AccountModify, TransactionView, CustomerView,
    UserManagement, SystemConfig
  )
}

// Ressources
sealed trait Resource {
  def name: String
  def requiredPermissions: Set[Permission]
}

object Resource {
  case object TradingSystem extends Resource {
    def name: String = "trading_system"
    def requiredPermissions: Set[Permission] = Set(Permission.TradeExecute)
  }

  case object Portfolio extends Resource {
    def name: String = "portfolio"
    def requiredPermissions: Set[Permission] = Set(Permission.PortfolioView)
  }

  case object RiskEngine extends Resource {
    def name: String = "risk_engine"
    def requiredPermissions: Set[Permission] = Set(Permission.RiskView)
  }

  case object AuditLogs extends Resource {
    def name: String = "audit_logs"
    def requiredPermissions: Set[Permission] = Set(Permission.AuditView)
  }

  case object CustomerData extends Resource {
    def name: String = "customer_data"
    def requiredPermissions: Set[Permission] = Set(Permission.CustomerView)
  }
}

// Utilisateur avec rôles
case class User(
  id: String,
  username: String,
  email: String,
  roles: Set[Role],
  active: Boolean = true,
  createdAt: Instant,
  lastLogin: Option[Instant] = None
) {
  def hasPermission(permission: Permission): Boolean = {
    roles.exists(_.permissions.contains(permission))
  }

  def hasAnyPermission(permissions: Set[Permission]): Boolean = {
    permissions.exists(hasPermission)
  }

  def hasAllPermissions(permissions: Set[Permission]): Boolean = {
    permissions.forall(hasPermission)
  }

  def canAccess(resource: Resource): Boolean = {
    hasAllPermissions(resource.requiredPermissions)
  }
}

// Gestionnaire RBAC
class RBACManager(
  userRepository: UserRepository,
  accessLogger: AccessLogger
) {

  // Vérifier l'accès à une ressource
  def checkAccess(
    userId: String,
    resource: Resource,
    action: Permission
  ): IO[AccessResult] = {
    for {
      user <- userRepository.findById(userId)
        .flatMap(IO.fromOption(_)(new UserNotFoundException(userId)))
      
      hasAccess = user.canAccess(resource) && user.hasPermission(action)
      
      // Journaliser l'accès
      _ <- accessLogger.logAccess(
        AccessLog(
          id = UUID.randomUUID().toString,
          userId = userId,
          username = user.username,
          resource = resource.name,
          action = action.toString,
          timestamp = Instant.now(),
          granted = hasAccess,
          ipAddress = None,
          userAgent = None
        )
      )
      
    } yield if (hasAccess) {
      AccessResult.Granted
    } else {
      AccessResult.Denied("Insufficient permissions")
    }
  }

  // Assigner un rôle à un utilisateur
  def assignRole(userId: String, role: Role): IO[Unit] = {
    for {
      user <- userRepository.findById(userId)
        .flatMap(IO.fromOption(_)(new UserNotFoundException(userId)))
      
      updatedUser = user.copy(roles = user.roles + role)
      _ <- userRepository.update(updatedUser)
      
      // Journaliser le changement
      _ <- accessLogger.logRoleChange(
        RoleChangeLog(
          id = UUID.randomUUID().toString,
          userId = userId,
          role = role.name,
          action = RoleChangeAction.Assigned,
          timestamp = Instant.now(),
          changedBy = "system"
        )
      )
      
    } yield ()
  }

  // Révoquer un rôle d'un utilisateur
  def revokeRole(userId: String, role: Role): IO[Unit] = {
    for {
      user <- userRepository.findById(userId)
        .flatMap(IO.fromOption(_)(new UserNotFoundException(userId)))
      
      updatedUser = user.copy(roles = user.roles - role)
      _ <- userRepository.update(updatedUser)
      
      // Journaliser le changement
      _ <- accessLogger.logRoleChange(
        RoleChangeLog(
          id = UUID.randomUUID().toString,
          userId = userId,
          role = role.name,
          action = RoleChangeAction.Revoked,
          timestamp = Instant.now(),
          changedBy = "system"
        )
      )
      
    } yield ()
  }

  // Obtenir les permissions d'un utilisateur
  def getUserPermissions(userId: String): IO[Set[Permission]] = {
    userRepository.findById(userId)
      .flatMap(IO.fromOption(_)(new UserNotFoundException(userId)))
      .map(_.roles.flatMap(_.permissions))
  }
}

sealed trait AccessResult
object AccessResult {
  case object Granted extends AccessResult
  case class Denied(reason: String) extends AccessResult
}

class UserNotFoundException(userId: String) extends Exception(s"User not found: $userId")
```

### Journalisation des accès

Tous les accès doivent être journalisés pour l'audit :

```scala
package com.bank.security.accesslog

import cats.effect.IO
import java.time.Instant
import java.util.UUID

// Journal d'accès
case class AccessLog(
  id: String,
  userId: String,
  username: String,
  resource: String,
  action: String,
  timestamp: Instant,
  granted: Boolean,
  ipAddress: Option[String],
  userAgent: Option[String],
  sessionId: Option[String] = None,
  requestId: Option[String] = None,
  metadata: Map[String, String] = Map.empty
)

// Journal de changement de rôle
case class RoleChangeLog(
  id: String,
  userId: String,
  role: String,
  action: RoleChangeAction,
  timestamp: Instant,
  changedBy: String,
  reason: Option[String] = None
)

sealed trait RoleChangeAction
object RoleChangeAction {
  case object Assigned extends RoleChangeAction
  case object Revoked extends RoleChangeAction
  case object Modified extends RoleChangeAction
}

// Enregistreur d'accès
class AccessLogger(
  logRepository: AccessLogRepository
) {

  def logAccess(log: AccessLog): IO[Unit] = {
    logRepository.save(log)
  }

  def logRoleChange(log: RoleChangeLog): IO[Unit] = {
    logRepository.saveRoleChange(log)
  }

  // Rechercher les accès d'un utilisateur
  def findUserAccesses(
    userId: String,
    from: Instant,
    to: Instant
  ): IO[List[AccessLog]] = {
    logRepository.findByUser(userId, from, to)
  }

  // Rechercher les accès à une ressource
  def findResourceAccesses(
    resource: String,
    from: Instant,
    to: Instant
  ): IO[List[AccessLog]] = {
    logRepository.findByResource(resource, from, to)
  }

  // Rechercher les accès refusés
  def findDeniedAccesses(
    from: Instant,
    to: Instant
  ): IO[List[AccessLog]] = {
    logRepository.findDenied(from, to)
  }

  // Analyser les patterns d'accès suspects
  def detectSuspiciousAccess(): IO[List[SuspiciousAccess]] = {
    for {
      recentLogs <- logRepository.findRecent(Duration.ofHours(24))
      suspicious <- analyzeForSuspiciousPatterns(recentLogs)
    } yield suspicious
  }

  private def analyzeForSuspiciousPatterns(
    logs: List[AccessLog]
  ): IO[List[SuspiciousAccess]] = {
    IO {
      val suspicious = scala.collection.mutable.ListBuffer[SuspiciousAccess]()
      
      // Accès refusés répétés
      val deniedByUser = logs.filter(!_.granted).groupBy(_.userId)
      deniedByUser.foreach { case (userId, deniedLogs) =>
        if (deniedLogs.size > 10) {
          suspicious += SuspiciousAccess(
            userId = userId,
            pattern = "Multiple denied access attempts",
            severity = SuspiciousSeverity.High,
            occurrences = deniedLogs.size,
            firstOccurrence = deniedLogs.minBy(_.timestamp.toEpochMilli).timestamp,
            lastOccurrence = deniedLogs.maxBy(_.timestamp.toEpochMilli).timestamp
          )
        }
      }
      
      // Accès en dehors des heures normales
      val afterHours = logs.filter { log =>
        val hour = log.timestamp.atZone(java.time.ZoneId.systemDefault()).getHour
        hour < 6 || hour > 22
      }
      afterHours.groupBy(_.userId).foreach { case (userId, logs) =>
        if (logs.size > 5) {
          suspicious += SuspiciousAccess(
            userId = userId,
            pattern = "Access outside normal hours",
            severity = SuspiciousSeverity.Medium,
            occurrences = logs.size,
            firstOccurrence = logs.minBy(_.timestamp.toEpochMilli).timestamp,
            lastOccurrence = logs.maxBy(_.timestamp.toEpochMilli).timestamp
          )
        }
      }
      
      // Accès depuis plusieurs IPs différentes
      val multiIP = logs.groupBy(_.userId).map { case (userId, userLogs) =>
        val uniqueIPs = userLogs.flatMap(_.ipAddress).distinct
        (userId, uniqueIPs.size, userLogs)
      }.filter(_._2 > 3)
      
      multiIP.foreach { case (userId, ipCount, userLogs) =>
        suspicious += SuspiciousAccess(
          userId = userId,
          pattern = s"Access from $ipCount different IP addresses",
          severity = SuspiciousSeverity.Medium,
          occurrences = userLogs.size,
          firstOccurrence = userLogs.minBy(_.timestamp.toEpochMilli).timestamp,
          lastOccurrence = userLogs.maxBy(_.timestamp.toEpochMilli).timestamp
        )
      }
      
      suspicious.toList
    }
  }
}

case class SuspiciousAccess(
  userId: String,
  pattern: String,
  severity: SuspiciousSeverity,
  occurrences: Int,
  firstOccurrence: Instant,
  lastOccurrence: Instant
)

sealed trait SuspiciousSeverity
object SuspiciousSeverity {
  case object Low extends SuspiciousSeverity
  case object Medium extends SuspiciousSeverity
  case object High extends SuspiciousSeverity
  case object Critical extends SuspiciousSeverity
}
```

### Middleware d'autorisation

Un middleware pour protéger les routes avec RBAC :

```scala
package com.bank.security.middleware.rbac

import akka.http.scaladsl.server.Directives._
import akka.http.scaladsl.server.{AuthorizationFailedRejection, Directive1}
import com.bank.security.rbac.{RBACManager, Resource, Permission}

// Directive d'autorisation RBAC
def authorize(
  resource: Resource,
  permission: Permission
)(implicit rbacManager: RBACManager): Directive1[User] = {
  extractCredentials.flatMap {
    case Some(Authorization(OAuth2BearerToken(token))) =>
      // Extraire l'utilisateur du token
      extractUserFromToken(token).flatMap { user =>
        onSuccess(rbacManager.checkAccess(user.id, resource, permission).unsafeToFuture()) {
          case AccessResult.Granted =>
            provide(user)
          case AccessResult.Denied(reason) =>
            reject(AuthorizationFailedRejection)
        }
      }
    case _ =>
      reject(AuthorizationFailedRejection)
  }
}

// Utilisation dans les routes
class SecureRoutes(
  rbacManager: RBACManager
) {

  implicit val rbac: RBACManager = rbacManager

  val routes = {
    path("api" / "trades") {
      post {
        authorize(Resource.TradingSystem, Permission.TradeExecute) { user =>
          // Route protégée, utilisateur autorisé
          complete(s"Trade executed by ${user.username}")
        }
      }
    } ~
    path("api" / "portfolios") {
      get {
        authorize(Resource.Portfolio, Permission.PortfolioView) { user =>
          complete(s"Portfolio accessed by ${user.username}")
        }
      }
    } ~
    path("api" / "risk") {
      get {
        authorize(Resource.RiskEngine, Permission.RiskView) { user =>
          complete(s"Risk data accessed by ${user.username}")
        }
      }
    } ~
    path("api" / "audit") {
      get {
        authorize(Resource.AuditLogs, Permission.AuditView) { user =>
          complete(s"Audit logs accessed by ${user.username}")
        }
      }
    }
  }
}
```

### Reporting d'accès

Génération de rapports pour l'audit et la conformité :

```scala
package com.bank.security.reporting

import cats.effect.IO
import java.time.{Duration, Instant, LocalDate}

// Générateur de rapports d'accès
class AccessReportGenerator(
  accessLogger: AccessLogger,
  rbacManager: RBACManager
) {

  // Rapport d'accès utilisateur
  def generateUserAccessReport(
    userId: String,
    period: DateRange
  ): IO[UserAccessReport] = {
    for {
      accesses <- accessLogger.findUserAccesses(userId, period.start, period.end)
      permissions <- rbacManager.getUserPermissions(userId)
      
    } yield UserAccessReport(
      userId = userId,
      period = period,
      totalAccesses = accesses.size,
      grantedAccesses = accesses.count(_.granted),
      deniedAccesses = accesses.count(!_.granted),
      resourcesAccessed = accesses.map(_.resource).distinct,
      permissions = permissions,
      accessFrequency = calculateAccessFrequency(accesses),
      peakHours = calculatePeakHours(accesses)
    )
  }

  // Rapport d'accès ressource
  def generateResourceAccessReport(
    resource: String,
    period: DateRange
  ): IO[ResourceAccessReport] = {
    for {
      accesses <- accessLogger.findResourceAccesses(resource, period.start, period.end)
      
    } yield ResourceAccessReport(
      resource = resource,
      period = period,
      totalAccesses = accesses.size,
      uniqueUsers = accesses.map(_.userId).distinct.size,
      grantedAccesses = accesses.count(_.granted),
      deniedAccesses = accesses.count(!_.granted),
      topUsers = getTopUsers(accesses),
      accessPattern = analyzeAccessPattern(accesses)
    )
  }

  // Rapport de sécurité
  def generateSecurityReport(period: DateRange): IO[SecurityReport] = {
    for {
      deniedAccesses <- accessLogger.findDeniedAccesses(period.start, period.end)
      suspiciousAccesses <- accessLogger.detectSuspiciousAccess()
      
    } yield SecurityReport(
      period = period,
      totalDeniedAccesses = deniedAccesses.size,
      suspiciousActivities = suspiciousAccesses.size,
      topDeniedUsers = getTopDeniedUsers(deniedAccesses),
      suspiciousPatterns = suspiciousAccesses.map(_.pattern).distinct,
      recommendations = generateRecommendations(deniedAccesses, suspiciousAccesses)
    )
  }

  private def calculateAccessFrequency(accesses: List[AccessLog]): Map[String, Int] = {
    accesses.groupBy(_.resource).mapValues(_.size)
  }

  private def calculatePeakHours(accesses: List[AccessLog]): List[Int] = {
    accesses.map { log =>
      log.timestamp.atZone(java.time.ZoneId.systemDefault()).getHour
    }.groupBy(identity).mapValues(_.size).toList.sortBy(-_._2).take(5).map(_._1)
  }

  private def getTopUsers(accesses: List[AccessLog]): List[(String, Int)] = {
    accesses.groupBy(_.userId).mapValues(_.size).toList.sortBy(-_._2).take(10)
  }

  private def analyzeAccessPattern(accesses: List[AccessLog]): String = {
    // Analyser le pattern d'accès
    "Regular business hours" // Simplifié
  }

  private def getTopDeniedUsers(accesses: List[AccessLog]): List[(String, Int)] = {
    accesses.groupBy(_.userId).mapValues(_.size).toList.sortBy(-_._2).take(10)
  }

  private def generateRecommendations(
    deniedAccesses: List[AccessLog],
    suspiciousAccesses: List[SuspiciousAccess]
  ): List[String] = {
    val recommendations = scala.collection.mutable.ListBuffer[String]()
    
    if (deniedAccesses.size > 100) {
      recommendations += "High number of denied accesses. Review user permissions."
    }
    
    if (suspiciousAccesses.nonEmpty) {
      recommendations += "Suspicious access patterns detected. Investigate immediately."
    }
    
    recommendations.toList
  }
}

case class UserAccessReport(
  userId: String,
  period: DateRange,
  totalAccesses: Int,
  grantedAccesses: Int,
  deniedAccesses: Int,
  resourcesAccessed: List[String],
  permissions: Set[Permission],
  accessFrequency: Map[String, Int],
  peakHours: List[Int]
)

case class ResourceAccessReport(
  resource: String,
  period: DateRange,
  totalAccesses: Int,
  uniqueUsers: Int,
  grantedAccesses: Int,
  deniedAccesses: Int,
  topUsers: List[(String, Int)],
  accessPattern: String
)

case class SecurityReport(
  period: DateRange,
  totalDeniedAccesses: Int,
  suspiciousActivities: Int,
  topDeniedUsers: List[(String, Int)],
  suspiciousPatterns: List[String],
  recommendations: List[String]
)

case class DateRange(
  start: Instant,
  end: Instant
)
```

La journalisation des accès et le contrôle RBAC sont essentiels pour garantir la sécurité et la conformité dans un système bancaire, permettant de tracer tous les accès et de contrôler précisément qui peut faire quoi.

