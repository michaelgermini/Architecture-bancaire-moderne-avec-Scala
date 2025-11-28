# 14.5. Connecteurs DeFi et blockchain

## La finance décentralisée : intégrer les protocoles blockchain

La finance décentralisée (DeFi) et les blockchains représentent une évolution majeure de l'écosystème financier. Les banques modernes doivent pouvoir interagir avec ces protocoles pour offrir des services hybrides combinant finance traditionnelle et finance décentralisée.

### Architecture de connecteurs blockchain

Connecteurs pour interagir avec différentes blockchains :

```scala
package com.bank.blockchain.connectors

import cats.effect.IO
import java.math.BigInteger
import org.web3j.protocol.Web3j
import org.web3j.protocol.http.HttpService
import org.web3j.crypto.{Credentials, WalletUtils}
import org.web3j.tx.gas.DefaultGasProvider

// Client blockchain générique
trait BlockchainClient {
  def getBalance(address: String): IO[BigDecimal]
  def sendTransaction(from: String, to: String, amount: BigDecimal): IO[String]
  def getTransactionStatus(txHash: String): IO[TransactionStatus]
  def estimateGas(transaction: Transaction): IO[BigInteger]
}

// Client Ethereum
class EthereumClient(
  rpcUrl: String,
  credentials: Credentials
) extends BlockchainClient {

  private val web3j = Web3j.build(new HttpService(rpcUrl))

  def getBalance(address: String): IO[BigDecimal] = {
    IO.fromFuture(IO {
      val balance = web3j.ethGetBalance(address, org.web3j.protocol.core.methods.request.EthBlockParameterName.LATEST).send()
      val balanceWei = balance.getBalance
      BigDecimal(balanceWei).divide(BigDecimal(10).pow(18)) // Convertir de Wei en Ether
    })
  }

  def sendTransaction(
    from: String,
    to: String,
    amount: BigDecimal
  ): IO[String] = {
    for {
      // Convertir en Wei
      amountWei = amount.multiply(BigDecimal(10).pow(18)).toBigInteger()
      
      // Estimer le gas
      gasPrice <- estimateGasPrice()
      gasLimit = DefaultGasProvider.GAS_LIMIT
      
      // Créer la transaction
      transaction <- IO.fromFuture(IO {
        val rawTransaction = org.web3j.tx.RawTransactionManager(web3j, credentials)
        rawTransaction.sendTransaction(gasPrice, gasLimit, to, "", amountWei)
      })
      
    } yield transaction.getTransactionHash()
  }

  def getTransactionStatus(txHash: String): IO[TransactionStatus] = {
    IO.fromFuture(IO {
      val receipt = web3j.ethGetTransactionReceipt(txHash).send()
      if (receipt.getTransactionReceipt.isPresent) {
        val status = receipt.getTransactionReceipt.get().getStatus
        if (status == "0x1") TransactionStatus.Confirmed
        else TransactionStatus.Failed
      } else {
        TransactionStatus.Pending
      }
    })
  }

  def estimateGas(transaction: Transaction): IO[BigInteger] = {
    IO.fromFuture(IO {
      val ethEstimateGas = web3j.ethEstimateGas(
        org.web3j.protocol.core.methods.request.Transaction.createEthCallTransaction(
          transaction.from,
          transaction.to,
          transaction.data.getOrElse("")
        )
      ).send()
      ethEstimateGas.getAmountUsed
    })
  }

  private def estimateGasPrice(): IO[BigInteger] = {
    IO.fromFuture(IO {
      web3j.ethGasPrice().send().getGasPrice
    })
  }
}

// Client Bitcoin
class BitcoinClient(
  rpcUrl: String,
  rpcUser: String,
  rpcPassword: String
) extends BlockchainClient {

  def getBalance(address: String): IO[BigDecimal] = {
    IO {
      // Utiliser l'API RPC Bitcoin
      // Simplifié ici
      BigDecimal(0)
    }
  }

  def sendTransaction(
    from: String,
    to: String,
    amount: BigDecimal
  ): IO[String] = {
    IO {
      // Créer et signer une transaction Bitcoin
      // Simplifié ici
      "tx-hash"
    }
  }

  def getTransactionStatus(txHash: String): IO[TransactionStatus] = {
    IO {
      // Vérifier le statut de la transaction
      TransactionStatus.Confirmed
    }
  }

  def estimateGas(transaction: Transaction): IO[BigInteger] = {
    IO {
      // Bitcoin n'utilise pas de gas, retourner les frais estimés
      BigInteger.valueOf(1000)
    }
  }
}

case class Transaction(
  from: String,
  to: String,
  amount: BigDecimal,
  data: Option[String] = None
)

sealed trait TransactionStatus
object TransactionStatus {
  case object Pending extends TransactionStatus
  case object Confirmed extends TransactionStatus
  case object Failed extends TransactionStatus
}
```

### Connecteurs DeFi

Connecteurs pour les protocoles DeFi populaires :

```scala
package com.bank.defi.connectors

import cats.effect.IO
import org.web3j.abi.FunctionEncoder
import org.web3j.abi.datatypes.Function
import java.math.BigInteger

// Client Uniswap (DEX)
class UniswapClient(
  ethereumClient: EthereumClient,
  uniswapRouterAddress: String = "0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D"
) {

  // Échanger des tokens
  def swapTokens(
    tokenIn: String,
    tokenOut: String,
    amountIn: BigDecimal,
    minAmountOut: BigDecimal,
    deadline: Long
  ): IO[String] = {
    for {
      // Encoder la fonction swap
      swapFunction = new Function(
        "swapExactTokensForTokens",
        List(
          new org.web3j.abi.datatypes.generated.Uint256(amountIn.multiply(BigDecimal(10).pow(18)).toBigInteger()),
          new org.web3j.abi.datatypes.generated.Uint256(minAmountOut.multiply(BigDecimal(10).pow(18)).toBigInteger()),
          new org.web3j.abi.datatypes.DynamicArray[org.web3j.abi.datatypes.Address](
            List(
              new org.web3j.abi.datatypes.Address(tokenIn),
              new org.web3j.abi.datatypes.Address(tokenOut)
            )
          ),
          new org.web3j.abi.datatypes.Address(ethereumClient.getAddress()),
          new org.web3j.abi.datatypes.generated.Uint256(BigInteger.valueOf(deadline))
        ),
        List.empty
      )
      
      encodedFunction = FunctionEncoder.encode(swapFunction)
      
      // Envoyer la transaction
      txHash <- ethereumClient.sendTransaction(
        from = ethereumClient.getAddress(),
        to = uniswapRouterAddress,
        amount = BigDecimal(0),
        data = Some(encodedFunction)
      )
      
    } yield txHash
  }

  // Obtenir le prix d'un token
  def getTokenPrice(tokenAddress: String): IO[BigDecimal] = {
    IO {
      // Appeler la fonction getAmountsOut d'Uniswap
      // Simplifié ici
      BigDecimal(100)
    }
  }
}

// Client Aave (lending)
class AaveClient(
  ethereumClient: EthereumClient,
  aaveLendingPoolAddress: String
) {

  // Déposer des tokens pour prêter
  def deposit(
    tokenAddress: String,
    amount: BigDecimal
  ): IO[String] = {
    for {
      // Encoder la fonction deposit
      depositFunction = new Function(
        "deposit",
        List(
          new org.web3j.abi.datatypes.Address(tokenAddress),
          new org.web3j.abi.datatypes.generated.Uint256(amount.multiply(BigDecimal(10).pow(18)).toBigInteger()),
          new org.web3j.abi.datatypes.Address(ethereumClient.getAddress()),
          new org.web3j.abi.datatypes.generated.Uint16(0)
        ),
        List.empty
      )
      
      encodedFunction = FunctionEncoder.encode(depositFunction)
      
      txHash <- ethereumClient.sendTransaction(
        from = ethereumClient.getAddress(),
        to = aaveLendingPoolAddress,
        amount = BigDecimal(0),
        data = Some(encodedFunction)
      )
      
    } yield txHash
  }

  // Emprunter des tokens
  def borrow(
    tokenAddress: String,
    amount: BigDecimal,
    interestRateMode: Int = 2 // Variable rate
  ): IO[String] = {
    IO {
      // Encoder et envoyer la transaction de borrow
      "tx-hash"
    }
  }

  // Obtenir le taux d'intérêt
  def getInterestRate(tokenAddress: String): IO[BigDecimal] = {
    IO {
      // Appeler la fonction getReserveData d'Aave
      BigDecimal(0.05) // 5% APY
    }
  }
}

// Client Compound (lending)
class CompoundClient(
  ethereumClient: EthereumClient
) {

  // Mint des cTokens (déposer)
  def mint(ctokenAddress: String, amount: BigDecimal): IO[String] = {
    IO {
      // Mint des cTokens
      "tx-hash"
    }
  }

  // Racheter des cTokens (retirer)
  def redeem(ctokenAddress: String, cTokenAmount: BigDecimal): IO[String] = {
    IO {
      // Racheter les cTokens
      "tx-hash"
    }
  }
}
```

### Intégration hybride traditionnel/DeFi

Combiner finance traditionnelle et DeFi :

```scala
package com.bank.defi.hybrid

import cats.effect.IO
import java.time.Instant

// Service hybride traditionnel/DeFi
class HybridFinanceService(
  traditionalBanking: TraditionalBankingService,
  defiConnector: DeFiConnector
) {

  // Comparer les taux d'intérêt
  def compareInterestRates(amount: BigDecimal): IO[InterestRateComparison] = {
    for {
      // Taux bancaire traditionnel
      bankRate <- traditionalBanking.getSavingsRate()
      
      // Taux DeFi (Aave)
      aaveRate <- defiConnector.getAaveRate("USDC")
      
      // Taux Compound
      compoundRate <- defiConnector.getCompoundRate("USDC")
      
    } yield InterestRateComparison(
      amount = amount,
      bankRate = bankRate,
      aaveRate = aaveRate,
      compoundRate = compoundRate,
      bestOption = findBestOption(bankRate, aaveRate, compoundRate),
      comparedAt = Instant.now()
    )
  }

  // Optimiser les placements
  def optimizeYield(amount: BigDecimal): IO[YieldOptimization] = {
    for {
      comparison <- compareInterestRates(amount)
      
      // Recommander la meilleure option
      recommendation = if (comparison.bestOption == "defi") {
        YieldRecommendation(
          strategy = "DeFi Lending",
          platform = "Aave",
          expectedYield = comparison.aaveRate,
          riskLevel = RiskLevel.Medium,
          steps = List(
            "1. Convert EUR to USDC",
            "2. Deposit USDC to Aave",
            "3. Earn interest"
          )
        )
      } else {
        YieldRecommendation(
          strategy = "Traditional Savings",
          platform = "Bank Savings Account",
          expectedYield = comparison.bankRate,
          riskLevel = RiskLevel.Low,
          steps = List("1. Deposit to savings account")
        )
      }
      
    } yield YieldOptimization(
      amount = amount,
      recommendation = recommendation,
      comparison = comparison
    )
  }

  private def findBestOption(
    bankRate: BigDecimal,
    aaveRate: BigDecimal,
    compoundRate: BigDecimal
  ): String = {
    val rates = Map(
      "bank" -> bankRate,
      "aave" -> aaveRate,
      "compound" -> compoundRate
    )
    rates.maxBy(_._2)._1
  }
}

case class InterestRateComparison(
  amount: BigDecimal,
  bankRate: BigDecimal,
  aaveRate: BigDecimal,
  compoundRate: BigDecimal,
  bestOption: String,
  comparedAt: Instant
)

case class YieldOptimization(
  amount: BigDecimal,
  recommendation: YieldRecommendation,
  comparison: InterestRateComparison
)

case class YieldRecommendation(
  strategy: String,
  platform: String,
  expectedYield: BigDecimal,
  riskLevel: RiskLevel,
  steps: List[String]
)

sealed trait RiskLevel
object RiskLevel {
  case object Low extends RiskLevel
  case object Medium extends RiskLevel
  case object High extends RiskLevel
}
```

### Gestion des risques DeFi

Gérer les risques spécifiques à DeFi :

```scala
package com.bank.defi.risk

import cats.effect.IO
import java.time.Instant

// Gestionnaire de risques DeFi
class DeFiRiskManager(
  smartContractAuditor: SmartContractAuditor,
  liquidityChecker: LiquidityChecker,
  oracleValidator: OracleValidator
) {

  // Évaluer les risques d'un protocole DeFi
  def assessProtocolRisk(protocol: DeFiProtocol): IO[ProtocolRiskAssessment] = {
    for {
      // Audit du smart contract
      contractRisk <- smartContractAuditor.audit(protocol.contractAddress)
      
      // Vérifier la liquidité
      liquidityRisk <- liquidityChecker.checkLiquidity(protocol)
      
      // Valider les oracles
      oracleRisk <- oracleValidator.validateOracles(protocol)
      
      // Calculer le risque global
      overallRisk = calculateOverallRisk(contractRisk, liquidityRisk, oracleRisk)
      
    } yield ProtocolRiskAssessment(
      protocol = protocol,
      contractRisk = contractRisk,
      liquidityRisk = liquidityRisk,
      oracleRisk = oracleRisk,
      overallRisk = overallRisk,
      assessedAt = Instant.now()
    )
  }

  private def calculateOverallRisk(
    contractRisk: RiskScore,
    liquidityRisk: RiskScore,
    oracleRisk: RiskScore
  ): RiskScore = {
    // Moyenne pondérée des risques
    val weightedScore = (contractRisk.score * 0.5) + 
                        (liquidityRisk.score * 0.3) + 
                        (oracleRisk.score * 0.2)
    RiskScore(weightedScore.toInt)
  }
}

case class DeFiProtocol(
  name: String,
  contractAddress: String,
  chain: Blockchain
)

sealed trait Blockchain
object Blockchain {
  case object Ethereum extends Blockchain
  case object Polygon extends Blockchain
  case object BinanceSmartChain extends Blockchain
}

case class ProtocolRiskAssessment(
  protocol: DeFiProtocol,
  contractRisk: RiskScore,
  liquidityRisk: RiskScore,
  oracleRisk: RiskScore,
  overallRisk: RiskScore,
  assessedAt: Instant
)

case class RiskScore(score: Int) // 0-100
```

Les connecteurs DeFi et blockchain permettent aux banques d'intégrer les protocoles de finance décentralisée, offrant de nouveaux services et opportunités dans l'écosystème financier moderne.

