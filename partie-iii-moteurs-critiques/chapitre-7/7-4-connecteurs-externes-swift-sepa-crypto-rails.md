# 7.4. Connecteurs externes (SWIFT, SEPA, crypto-rails)

## Les ponts vers le monde extérieur : intégrer les systèmes de paiement

Dans un système bancaire moderne, le ledger interne doit communiquer avec de nombreux systèmes externes pour effectuer les règlements et les transferts. Ces connecteurs sont les interfaces critiques qui permettent à la banque d'interagir avec le réseau financier mondial : SWIFT pour les transferts internationaux, SEPA pour les paiements européens, et les crypto-rails pour les paiements en cryptomonnaies.

### Architecture des connecteurs

Les connecteurs externes doivent être robustes, résilients et capables de gérer les pannes réseau, les timeouts, et les retries :

```scala
package com.bank.ledger.connectors

import akka.actor.typed.{ActorRef, Behavior}
import akka.actor.typed.scaladsl.{Behaviors, ActorContext}
import akka.pattern.retry
import cats.effect.IO
import cats.effect.unsafe.implicits.global
import scala.concurrent.duration._
import java.time.Instant

// Interface commune pour les connecteurs
trait PaymentConnector {
  def sendPayment(payment: Payment): IO[PaymentResult]
  def getStatus(paymentId: PaymentId): IO[PaymentStatus]
  def cancelPayment(paymentId: PaymentId): IO[CancelResult]
}

sealed trait PaymentResult
object PaymentResult {
  case class Success(paymentId: PaymentId, confirmationCode: String, timestamp: Instant) extends PaymentResult
  case class Pending(paymentId: PaymentId, estimatedCompletion: Instant) extends PaymentResult
  case class Failure(paymentId: PaymentId, reason: String, retryable: Boolean) extends PaymentResult
}

sealed trait PaymentStatus
object PaymentStatus {
  case object Pending extends PaymentStatus
  case object Processing extends PaymentStatus
  case object Completed extends PaymentStatus
  case object Failed extends PaymentStatus
  case object Cancelled extends PaymentStatus
}
```

### Connecteur SWIFT

SWIFT (Society for Worldwide Interbank Financial Telecommunication) est le réseau standard pour les transferts internationaux :

```scala
package com.bank.ledger.connectors.swift

import com.bank.ledger.connectors.{PaymentConnector, PaymentResult, PaymentStatus}
import cats.effect.IO
import java.time.Instant

// Message SWIFT MT103 (transfert de fonds)
case class SwiftMT103(
  senderBIC: String,
  receiverBIC: String,
  transactionReference: String,
  valueDate: Instant,
  currency: Currency,
  amount: BigDecimal,
  orderingCustomer: CustomerInfo,
  beneficiaryCustomer: CustomerInfo,
  remittanceInfo: String,
  charges: ChargeBearer
)

case class CustomerInfo(
  name: String,
  address: String,
  account: String,
  bankBIC: Option[String] = None
)

sealed trait ChargeBearer
object ChargeBearer {
  case object Sender extends ChargeBearer // SHA
  case object Receiver extends ChargeBearer // BEN
  case object Shared extends ChargeBearer // OUR
}

// Connecteur SWIFT
class SwiftConnector(
  swiftGateway: SwiftGateway,
  retryPolicy: RetryPolicy
) extends PaymentConnector {

  def sendPayment(payment: Payment): IO[PaymentResult] = {
    val swiftMessage = convertToSwiftMT103(payment)
    
    retryPolicy.retry(
      swiftGateway.sendMT103(swiftMessage),
      maxRetries = 3,
      delay = 5.seconds
    ).attempt.flatMap {
      case Right(response) =>
        response match {
          case SwiftResponse.Accepted(ref, confirmation) =>
            IO.pure(PaymentResult.Success(
              payment.id,
              confirmation,
              Instant.now()
            ))
          case SwiftResponse.Pending(ref, estimatedTime) =>
            IO.pure(PaymentResult.Pending(
              payment.id,
              estimatedTime
            ))
          case SwiftResponse.Rejected(reason) =>
            IO.pure(PaymentResult.Failure(
              payment.id,
              reason,
              retryable = false
            ))
        }
      case Left(error) =>
        IO.pure(PaymentResult.Failure(
          payment.id,
          s"SWIFT gateway error: ${error.getMessage}",
          retryable = true
        ))
    }
  }

  def getStatus(paymentId: PaymentId): IO[PaymentStatus] = {
    retryPolicy.retry(
      swiftGateway.getStatus(paymentId.value),
      maxRetries = 2,
      delay = 2.seconds
    ).map {
      case SwiftStatus.Pending => PaymentStatus.Pending
      case SwiftStatus.Processing => PaymentStatus.Processing
      case SwiftStatus.Completed => PaymentStatus.Completed
      case SwiftStatus.Failed => PaymentStatus.Failed
    }
  }

  def cancelPayment(paymentId: PaymentId): IO[CancelResult] = {
    retryPolicy.retry(
      swiftGateway.cancelMT103(paymentId.value),
      maxRetries = 2,
      delay = 2.seconds
    ).map {
      case SwiftCancelResponse.Cancelled => CancelResult.Cancelled(paymentId)
      case SwiftCancelResponse.AlreadyProcessed => CancelResult.AlreadyProcessed(paymentId)
      case SwiftCancelResponse.NotFound => CancelResult.NotFound(paymentId)
    }
  }

  private def convertToSwiftMT103(payment: Payment): SwiftMT103 = {
    SwiftMT103(
      senderBIC = payment.fromAccount.bankBIC,
      receiverBIC = payment.toAccount.bankBIC,
      transactionReference = payment.id.value,
      valueDate = payment.valueDate,
      currency = payment.currency,
      amount = payment.amount,
      orderingCustomer = CustomerInfo(
        name = payment.fromAccount.customerName,
        address = payment.fromAccount.address,
        account = payment.fromAccount.accountNumber,
        bankBIC = Some(payment.fromAccount.bankBIC)
      ),
      beneficiaryCustomer = CustomerInfo(
        name = payment.toAccount.customerName,
        address = payment.toAccount.address,
        account = payment.toAccount.accountNumber,
        bankBIC = Some(payment.toAccount.bankBIC)
      ),
      remittanceInfo = payment.reference,
      charges = payment.chargeBearer
    )
  }
}

// Interface avec la passerelle SWIFT
trait SwiftGateway {
  def sendMT103(message: SwiftMT103): IO[SwiftResponse]
  def getStatus(reference: String): IO[SwiftStatus]
  def cancelMT103(reference: String): IO[SwiftCancelResponse]
}

sealed trait SwiftResponse
object SwiftResponse {
  case class Accepted(reference: String, confirmation: String) extends SwiftResponse
  case class Pending(reference: String, estimatedCompletion: Instant) extends SwiftResponse
  case class Rejected(reason: String) extends SwiftResponse
}

sealed trait SwiftStatus
object SwiftStatus {
  case object Pending extends SwiftStatus
  case object Processing extends SwiftStatus
  case object Completed extends SwiftStatus
  case object Failed extends SwiftStatus
}

sealed trait SwiftCancelResponse
object SwiftCancelResponse {
  case object Cancelled extends SwiftCancelResponse
  case object AlreadyProcessed extends SwiftCancelResponse
  case object NotFound extends SwiftCancelResponse
}
```

### Connecteur SEPA

SEPA (Single Euro Payments Area) est le système standardisé pour les paiements en euros dans l'Union européenne :

```scala
package com.bank.ledger.connectors.sepa

import com.bank.ledger.connectors.{PaymentConnector, PaymentResult, PaymentStatus}
import cats.effect.IO
import java.time.{Instant, LocalDate}
import javax.xml.datatype.DatatypeFactory

// Message SEPA Credit Transfer (pain.001)
case class SepaCreditTransfer(
  messageId: String,
  creationDateTime: Instant,
  numberOfTransactions: Int,
  controlSum: BigDecimal,
  initiatingParty: PartyIdentification,
  paymentInformation: PaymentInformation
)

case class PaymentInformation(
  paymentInformationId: String,
  paymentMethod: String,
  requestedExecutionDate: LocalDate,
  debtor: PartyIdentification,
  debtorAccount: AccountIdentification,
  debtorAgent: FinancialInstitutionIdentification,
  creditTransferTransactionInformation: List[CreditTransferTransactionInformation]
)

case class CreditTransferTransactionInformation(
  paymentId: String,
  amount: Amount,
  creditor: PartyIdentification,
  creditorAccount: AccountIdentification,
  creditorAgent: FinancialInstitutionIdentification,
  remittanceInformation: String
)

case class Amount(currency: Currency, value: BigDecimal)
case class PartyIdentification(name: String, id: Option[String] = None)
case class AccountIdentification(iban: String)
case class FinancialInstitutionIdentification(bic: String)

// Connecteur SEPA
class SepaConnector(
  sepaGateway: SepaGateway,
  xmlSerializer: SepaXmlSerializer
) extends PaymentConnector {

  def sendPayment(payment: Payment): IO[PaymentResult] = {
    val sepaMessage = convertToSepaCreditTransfer(payment)
    val xmlMessage = xmlSerializer.serialize(sepaMessage)
    
    sepaGateway.sendCreditTransfer(xmlMessage).attempt.flatMap {
      case Right(response) =>
        response match {
          case SepaResponse.Accepted(messageId, confirmation) =>
            IO.pure(PaymentResult.Success(
              payment.id,
              confirmation,
              Instant.now()
            ))
          case SepaResponse.Rejected(reason, errors) =>
            IO.pure(PaymentResult.Failure(
              payment.id,
              s"SEPA rejection: $reason. Errors: ${errors.mkString(", ")}",
              retryable = errors.exists(_.isRetryable)
            ))
        }
      case Left(error) =>
        IO.pure(PaymentResult.Failure(
          payment.id,
          s"SEPA gateway error: ${error.getMessage}",
          retryable = true
        ))
    }
  }

  def getStatus(paymentId: PaymentId): IO[PaymentStatus] = {
    sepaGateway.getStatus(paymentId.value).map {
      case SepaStatus.Pending => PaymentStatus.Pending
      case SepaStatus.Processing => PaymentStatus.Processing
      case SepaStatus.Completed => PaymentStatus.Completed
      case SepaStatus.Failed => PaymentStatus.Failed
    }
  }

  def cancelPayment(paymentId: PaymentId): IO[CancelResult] = {
    // SEPA ne supporte pas l'annulation directe pour les paiements déjà soumis
    // On doit utiliser un paiement de retour (return)
    sepaGateway.initiateReturn(paymentId.value).map {
      case SepaReturnResponse.ReturnInitiated => CancelResult.Cancelled(paymentId)
      case SepaReturnResponse.AlreadySettled => CancelResult.AlreadyProcessed(paymentId)
      case SepaReturnResponse.NotFound => CancelResult.NotFound(paymentId)
    }
  }

  private def convertToSepaCreditTransfer(payment: Payment): SepaCreditTransfer = {
    SepaCreditTransfer(
      messageId = s"MSG-${payment.id.value}",
      creationDateTime = Instant.now(),
      numberOfTransactions = 1,
      controlSum = payment.amount,
      initiatingParty = PartyIdentification(
        name = payment.fromAccount.customerName,
        id = Some(payment.fromAccount.customerId)
      ),
      paymentInformation = PaymentInformation(
        paymentInformationId = s"PMT-${payment.id.value}",
        paymentMethod = "TRF",
        requestedExecutionDate = LocalDate.now().plusDays(1), // T+1
        debtor = PartyIdentification(
          name = payment.fromAccount.customerName,
          id = Some(payment.fromAccount.customerId)
        ),
        debtorAccount = AccountIdentification(iban = payment.fromAccount.iban),
        debtorAgent = FinancialInstitutionIdentification(bic = payment.fromAccount.bic),
        creditTransferTransactionInformation = List(
          CreditTransferTransactionInformation(
            paymentId = payment.id.value,
            amount = Amount(payment.currency, payment.amount),
            creditor = PartyIdentification(
              name = payment.toAccount.customerName,
              id = Some(payment.toAccount.customerId)
            ),
            creditorAccount = AccountIdentification(iban = payment.toAccount.iban),
            creditorAgent = FinancialInstitutionIdentification(bic = payment.toAccount.bic),
            remittanceInformation = payment.reference
          )
        )
      )
    )
  }
}

// Sérialisation XML SEPA
trait SepaXmlSerializer {
  def serialize(transfer: SepaCreditTransfer): String
  def deserialize(xml: String): Either[ParseError, SepaCreditTransfer]
}

// Interface avec la passerelle SEPA
trait SepaGateway {
  def sendCreditTransfer(xml: String): IO[SepaResponse]
  def getStatus(paymentId: String): IO[SepaStatus]
  def initiateReturn(paymentId: String): IO[SepaReturnResponse]
}

sealed trait SepaResponse
object SepaResponse {
  case class Accepted(messageId: String, confirmation: String) extends SepaResponse
  case class Rejected(reason: String, errors: List[SepaError]) extends SepaResponse
}

case class SepaError(code: String, message: String, isRetryable: Boolean)

sealed trait SepaStatus
object SepaStatus {
  case object Pending extends SepaStatus
  case object Processing extends SepaStatus
  case object Completed extends SepaStatus
  case object Failed extends SepaStatus
}

sealed trait SepaReturnResponse
object SepaReturnResponse {
  case object ReturnInitiated extends SepaReturnResponse
  case object AlreadySettled extends SepaReturnResponse
  case object NotFound extends SepaReturnResponse
}
```

### Connecteur crypto-rails

Pour les paiements en cryptomonnaies, les connecteurs doivent gérer les blockchains et les wallets :

```scala
package com.bank.ledger.connectors.crypto

import com.bank.ledger.connectors.{PaymentConnector, PaymentResult, PaymentStatus}
import cats.effect.IO
import java.time.Instant
import scala.util.Try

// Transaction blockchain
case class CryptoTransaction(
  fromAddress: String,
  toAddress: String,
  amount: BigDecimal,
  currency: CryptoCurrency,
  networkFee: BigDecimal,
  gasPrice: Option[BigDecimal] = None, // Pour Ethereum
  gasLimit: Option[BigDecimal] = None
)

sealed trait CryptoCurrency
object CryptoCurrency {
  case object Bitcoin extends CryptoCurrency
  case object Ethereum extends CryptoCurrency
  case object USDC extends CryptoCurrency
  case object USDT extends CryptoCurrency
}

// Connecteur crypto générique
class CryptoConnector(
  blockchainClient: BlockchainClient,
  walletManager: WalletManager,
  feeEstimator: FeeEstimator
) extends PaymentConnector {

  def sendPayment(payment: Payment): IO[PaymentResult] = {
    for {
      cryptoCurrency <- IO.fromOption(
        CryptoCurrency.fromString(payment.currency.code)
      )(new IllegalArgumentException(s"Unsupported crypto currency: ${payment.currency.code}"))
      
      // Obtenir le wallet source
      sourceWallet <- walletManager.getWallet(payment.fromAccount.id, cryptoCurrency)
      
      // Estimer les frais
      estimatedFee <- feeEstimator.estimateFee(
        cryptoCurrency,
        payment.amount,
        priority = FeePriority.Medium
      )
      
      // Vérifier le solde disponible
      availableBalance <- blockchainClient.getBalance(sourceWallet.address, cryptoCurrency)
      totalRequired = payment.amount + estimatedFee
      
      _ <- if (availableBalance < totalRequired) {
        IO.raiseError(new InsufficientFundsException(
          s"Insufficient balance. Available: $availableBalance, Required: $totalRequired"
        ))
      } else {
        IO.unit
      }
      
      // Créer la transaction
      transaction = CryptoTransaction(
        fromAddress = sourceWallet.address,
        toAddress = payment.toAccount.cryptoAddress.getOrElse(
          throw new IllegalArgumentException("Destination account has no crypto address")
        ),
        amount = payment.amount,
        currency = cryptoCurrency,
        networkFee = estimatedFee
      )
      
      // Signer la transaction
      signedTransaction <- walletManager.signTransaction(sourceWallet, transaction)
      
      // Soumettre à la blockchain
      txHash <- blockchainClient.broadcastTransaction(signedTransaction)
      
      // Attendre la confirmation (pour certaines cryptos)
      _ <- if (cryptoCurrency == CryptoCurrency.Bitcoin) {
        blockchainClient.waitForConfirmation(txHash, confirmations = 1)
      } else {
        IO.unit
      }
      
    } yield PaymentResult.Success(
      payment.id,
      txHash,
      Instant.now()
    )
  }.handleErrorWith { error =>
    IO.pure(PaymentResult.Failure(
      payment.id,
      error.getMessage,
      retryable = isRetryableError(error)
    ))
  }

  def getStatus(paymentId: PaymentId): IO[PaymentStatus] = {
    for {
      txHash <- IO.fromOption(
        getTransactionHash(paymentId)
      )(new IllegalArgumentException(s"Payment $paymentId not found"))
      
      txStatus <- blockchainClient.getTransactionStatus(txHash)
      
    } yield txStatus match {
      case TransactionStatus.Pending => PaymentStatus.Pending
      case TransactionStatus.Confirmed => PaymentStatus.Completed
      case TransactionStatus.Failed => PaymentStatus.Failed
    }
  }

  def cancelPayment(paymentId: PaymentId): IO[CancelResult] = {
    // Les transactions blockchain ne peuvent généralement pas être annulées
    // On peut seulement essayer de remplacer par une transaction avec des frais plus élevés (RBF)
    IO.pure(CancelResult.AlreadyProcessed(paymentId))
  }

  private def isRetryableError(error: Throwable): Boolean = {
    error match {
      case _: NetworkException => true
      case _: TimeoutException => true
      case _: InsufficientFundsException => false
      case _ => false
    }
  }

  private def getTransactionHash(paymentId: PaymentId): Option[String] = {
    // Récupérer depuis le repository
    None
  }
}

// Client blockchain
trait BlockchainClient {
  def getBalance(address: String, currency: CryptoCurrency): IO[BigDecimal]
  def broadcastTransaction(transaction: SignedTransaction): IO[String] // Retourne le hash
  def getTransactionStatus(txHash: String): IO[TransactionStatus]
  def waitForConfirmation(txHash: String, confirmations: Int): IO[Unit]
  def estimateFee(currency: CryptoCurrency, priority: FeePriority): IO[BigDecimal]
}

sealed trait TransactionStatus
object TransactionStatus {
  case object Pending extends TransactionStatus
  case object Confirmed extends TransactionStatus
  case object Failed extends TransactionStatus
}

sealed trait FeePriority
object FeePriority {
  case object Low extends FeePriority
  case object Medium extends FeePriority
  case object High extends FeePriority
}

// Gestionnaire de wallets
trait WalletManager {
  def getWallet(accountId: AccountId, currency: CryptoCurrency): IO[CryptoWallet]
  def signTransaction(wallet: CryptoWallet, transaction: CryptoTransaction): IO[SignedTransaction]
  def createWallet(accountId: AccountId, currency: CryptoCurrency): IO[CryptoWallet]
}

case class CryptoWallet(
  accountId: AccountId,
  address: String,
  currency: CryptoCurrency,
  publicKey: String,
  // La clé privée ne doit jamais être stockée en clair
  encryptedPrivateKey: String
)

case class SignedTransaction(
  transaction: CryptoTransaction,
  signature: String,
  txHash: String
)

// Estimateur de frais
trait FeeEstimator {
  def estimateFee(
    currency: CryptoCurrency,
    amount: BigDecimal,
    priority: FeePriority
  ): IO[BigDecimal]
}
```

### Orchestrateur de connecteurs

Un orchestrateur gère le routage vers le bon connecteur selon le type de paiement :

```scala
package com.bank.ledger.connectors

import cats.effect.IO

class PaymentConnectorOrchestrator(
  swiftConnector: SwiftConnector,
  sepaConnector: SepaConnector,
  cryptoConnector: CryptoConnector
) {

  def routePayment(payment: Payment): IO[PaymentResult] = {
    selectConnector(payment).sendPayment(payment)
  }

  private def selectConnector(payment: Payment): PaymentConnector = {
    payment match {
      case p if p.currency.code.startsWith("CRYPTO_") => cryptoConnector
      case p if p.fromAccount.bic.startsWith("EU") && p.toAccount.bic.startsWith("EU") && p.currency == Currency.EUR =>
        sepaConnector
      case _ => swiftConnector
    }
  }
}
```

Les connecteurs externes sont les interfaces critiques qui permettent au système bancaire d'interagir avec le monde extérieur, garantissant que les paiements sont traités de manière fiable et conforme aux standards internationaux.

