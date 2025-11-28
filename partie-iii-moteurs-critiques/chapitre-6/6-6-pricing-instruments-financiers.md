# 6.6. Pricing d'instruments financiers

## Valorisation précise : l'art de déterminer la valeur juste

Dans les systèmes bancaires modernes, le pricing précis des instruments financiers est fondamental pour la gestion des risques, la valorisation des portefeuilles et la conformité réglementaire. Cette section présente les méthodes de pricing des principaux instruments financiers avec des implémentations Scala complètes.

> 💡 **Conseil** : Le pricing d'instruments financiers nécessite une compréhension approfondie des mathématiques financières et des modèles de valorisation. Les exemples présentés ici sont des implémentations de référence, mais doivent être adaptés selon les spécificités de votre institution.

---

## Pricing d'obligations

### Formule de valorisation d'obligation

**Formule générale** :

```
P = Σ(t=1 à n) [C / (1 + r)^t] + [F / (1 + r)^n]

où :
P = Prix de l'obligation
C = Coupon annuel
F = Valeur nominale (Face value)
r = Taux d'actualisation (yield to maturity)
n = Nombre de périodes jusqu'à l'échéance
t = Période (année)
```

**Exemple concret** :
- Obligation à 5 ans
- Valeur nominale : 1,000€
- Coupon annuel : 5% = 50€
- Taux d'actualisation : 4%

**Calcul étape par étape** :

```
P = 50/(1.04)^1 + 50/(1.04)^2 + 50/(1.04)^3 + 50/(1.04)^4 + 50/(1.04)^5 + 1000/(1.04)^5
P = 48.08 + 46.23 + 44.45 + 42.74 + 41.10 + 821.93
P = 1,044.53€
```

**Implémentation Scala** :

```scala
package com.bank.pricing

import scala.math.pow

case class Bond(
  faceValue: BigDecimal,           // Valeur nominale
  couponRate: Double,              // Taux de coupon (ex: 0.05 pour 5%)
  yearsToMaturity: Int,           // Années jusqu'à l'échéance
  couponFrequency: Int = 1         // Fréquence de paiement (1 = annuel, 2 = semestriel)
)

object BondPricing {
  
  /**
   * Prix d'une obligation avec coupons périodiques
   */
  def calculatePrice(
    bond: Bond,
    yieldToMaturity: Double
  ): BigDecimal = {
    
    val couponPayment = bond.faceValue * BigDecimal(bond.couponRate / bond.couponFrequency)
    val periods = bond.yearsToMaturity * bond.couponFrequency
    val periodYield = yieldToMaturity / bond.couponFrequency
    
    // Valeur actuelle des coupons
    val pvCoupons = (1 to periods).map { period =>
      couponPayment / BigDecimal(pow(1 + periodYield, period))
    }.sum
    
    // Valeur actuelle de la valeur nominale
    val pvFaceValue = bond.faceValue / BigDecimal(pow(1 + periodYield, periods))
    
    pvCoupons + pvFaceValue
  }
  
  /**
   * Yield to Maturity (YTM) par itération
   */
  def calculateYTM(
    bond: Bond,
    marketPrice: BigDecimal,
    tolerance: Double = 0.0001,
    maxIterations: Int = 100
  ): Double = {
    
    var lowerBound = 0.0
    var upperBound = 1.0
    
    // Trouver des bornes initiales
    while (calculatePrice(bond, upperBound) > marketPrice) {
      upperBound *= 2
    }
    
    // Méthode de bissection
    var iteration = 0
    while (iteration < maxIterations) {
      val mid = (lowerBound + upperBound) / 2
      val priceAtMid = calculatePrice(bond, mid)
      
      if (math.abs(priceAtMid.toDouble - marketPrice.toDouble) < tolerance) {
        return mid
      }
      
      if (priceAtMid > marketPrice) {
        lowerBound = mid
      } else {
        upperBound = mid
      }
      
      iteration += 1
    }
    
    (lowerBound + upperBound) / 2
  }
  
  /**
   * Exemple concret
   */
  def example(): Unit = {
    val bond = Bond(
      faceValue = BigDecimal(1000),
      couponRate = 0.05,
      yearsToMaturity = 5,
      couponFrequency = 1
    )
    
    val price = calculatePrice(bond, yieldToMaturity = 0.04)
    println(f"Prix de l'obligation : $price%.2f€")
    // Résultat : Prix de l'obligation : 1044.53€
    
    val ytm = calculateYTM(bond, marketPrice = BigDecimal(1044.53))
    println(f"Yield to Maturity : ${ytm * 100}%.2f%%")
    // Résultat : Yield to Maturity : 4.00%
  }
}
```

---

## Calcul de duration et convexité

### Duration (sensibilité au taux)

**Duration de Macaulay** :

```
D = Σ(t=1 à n) [t × C / (1 + r)^t] / P + [n × F / (1 + r)^n] / P

où :
D = Duration de Macaulay
C = Coupon
F = Valeur nominale
r = Taux d'actualisation
n = Nombre de périodes
P = Prix de l'obligation
```

**Duration modifiée** :

```
D_modifiée = D_Macaulay / (1 + r)

Variation du prix ≈ -D_modifiée × Δr × P
```

**Exemple concret** :
- Obligation : 1,000€ nominal, 5% coupon, 5 ans, prix 1,044.53€, YTM 4%

**Calcul de la Duration de Macaulay** :

```
D = [1×50/1.04 + 2×50/1.04² + 3×50/1.04³ + 4×50/1.04⁴ + 5×50/1.04⁵ + 5×1000/1.04⁵] / 1044.53
D = [48.08 + 92.46 + 133.35 + 170.96 + 205.50 + 4109.65] / 1044.53
D = 4759.00 / 1044.53 = 4.55 années
```

**Impact d'une hausse de taux de 1%** :

```
D_modifiée = 4.55 / 1.04 = 4.38
ΔP ≈ -4.38 × 0.01 × 1044.53 = -45.75€
Nouveau prix ≈ 1044.53 - 45.75 = 998.78€
```

**Implémentation Scala** :

```scala
package com.bank.pricing

object BondDuration {
  
  /**
   * Duration de Macaulay
   */
  def calculateMacaulayDuration(
    bond: Bond,
    yieldToMaturity: Double
  ): Double = {
    
    val price = BondPricing.calculatePrice(bond, yieldToMaturity)
    val couponPayment = bond.faceValue * BigDecimal(bond.couponRate / bond.couponFrequency)
    val periods = bond.yearsToMaturity * bond.couponFrequency
    val periodYield = yieldToMaturity / bond.couponFrequency
    
    // Somme pondérée des flux de trésorerie
    val weightedCashFlows = (1 to periods).map { period =>
      val pv = couponPayment / BigDecimal(pow(1 + periodYield, period))
      period * pv.toDouble
    }.sum
    
    // Dernier flux (coupon + nominal)
    val finalCashFlow = (bond.faceValue + couponPayment) / BigDecimal(pow(1 + periodYield, periods))
    val weightedFinal = periods * finalCashFlow.toDouble
    
    (weightedCashFlows + weightedFinal) / price.toDouble / bond.couponFrequency
  }
  
  /**
   * Duration modifiée
   */
  def calculateModifiedDuration(
    bond: Bond,
    yieldToMaturity: Double
  ): Double = {
    val macaulayDuration = calculateMacaulayDuration(bond, yieldToMaturity)
    macaulayDuration / (1 + yieldToMaturity / bond.couponFrequency)
  }
  
  /**
   * Estimation de la variation de prix
   */
  def estimatePriceChange(
    bond: Bond,
    yieldToMaturity: Double,
    yieldChange: Double
  ): BigDecimal = {
    val price = BondPricing.calculatePrice(bond, yieldToMaturity)
    val modifiedDuration = calculateModifiedDuration(bond, yieldToMaturity)
    
    -modifiedDuration * yieldChange * price
  }
}
```

### Convexité

**Formule de convexité** :

```
Convexité = Σ(t=1 à n) [t × (t + 1) × C / (1 + r)^(t+2)] / P + 
            [n × (n + 1) × F / (1 + r)^(n+2)] / P

Ajustement de convexité = 0.5 × Convexité × (Δr)² × P
```

**Variation totale du prix** :

```
ΔP ≈ -D_modifiée × Δr × P + 0.5 × Convexité × (Δr)² × P
```

**Implémentation Scala** :

```scala
package com.bank.pricing

object BondConvexity {
  
  /**
   * Calcul de la convexité
   */
  def calculateConvexity(
    bond: Bond,
    yieldToMaturity: Double
  ): Double = {
    
    val price = BondPricing.calculatePrice(bond, yieldToMaturity)
    val couponPayment = bond.faceValue * BigDecimal(bond.couponRate / bond.couponFrequency)
    val periods = bond.yearsToMaturity * bond.couponFrequency
    val periodYield = yieldToMaturity / bond.couponFrequency
    
    // Somme des termes de convexité pour les coupons
    val convexityCoupons = (1 to periods).map { period =>
      val pv = couponPayment / BigDecimal(pow(1 + periodYield, period + 2))
      period * (period + 1) * pv.toDouble
    }.sum
    
    // Terme de convexité pour le nominal
    val finalCashFlow = (bond.faceValue + couponPayment) / BigDecimal(pow(1 + periodYield, periods + 2))
    val convexityFinal = periods * (periods + 1) * finalCashFlow.toDouble
    
    (convexityCoupons + convexityFinal) / price.toDouble / pow(bond.couponFrequency, 2)
  }
  
  /**
   * Estimation précise de la variation de prix avec convexité
   */
  def estimatePriceChangeWithConvexity(
    bond: Bond,
    yieldToMaturity: Double,
    yieldChange: Double
  ): BigDecimal = {
    val price = BondPricing.calculatePrice(bond, yieldToMaturity)
    val modifiedDuration = BondDuration.calculateModifiedDuration(bond, yieldToMaturity)
    val convexity = calculateConvexity(bond, yieldToMaturity)
    
    val durationEffect = -modifiedDuration * yieldChange * price
    val convexityEffect = 0.5 * convexity * pow(yieldChange, 2) * price
    
    durationEffect + BigDecimal(convexityEffect)
  }
  
  /**
   * Exemple concret
   */
  def example(): Unit = {
    val bond = Bond(
      faceValue = BigDecimal(1000),
      couponRate = 0.05,
      yearsToMaturity = 5,
      couponFrequency = 1
    )
    
    val ytm = 0.04
    val price = BondPricing.calculatePrice(bond, ytm)
    val duration = BondDuration.calculateMacaulayDuration(bond, ytm)
    val modifiedDuration = BondDuration.calculateModifiedDuration(bond, ytm)
    val convexity = calculateConvexity(bond, ytm)
    
    println(f"Prix initial : $price%.2f€")
    println(f"Duration Macaulay : $duration%.2f années")
    println(f"Duration modifiée : $modifiedDuration%.2f")
    println(f"Convexité : $convexity%.2f")
    
    // Impact d'une hausse de taux de 1%
    val yieldChange = 0.01
    val priceChangeDuration = BondDuration.estimatePriceChange(bond, ytm, yieldChange)
    val priceChangeConvexity = estimatePriceChangeWithConvexity(bond, ytm, yieldChange)
    
    println(f"\nVariation de prix (duration seule) : $priceChangeDuration%.2f€")
    println(f"Variation de prix (duration + convexité) : $priceChangeConvexity%.2f€")
    println(f"Nouveau prix estimé : ${price + priceChangeConvexity}%.2f€")
  }
}
```

> ⚠️ **Attention** : La convexité devient importante pour les variations importantes de taux (> 1%). Pour les petites variations, la duration seule est généralement suffisante.

---

## Pricing de swaps

### Swap de taux d'intérêt (Interest Rate Swap)

**Valuation d'un swap** :

```
V_swap = V_fixed_leg - V_floating_leg

où :
V_fixed_leg = Valeur actuelle des paiements fixes
V_floating_leg = Valeur actuelle des paiements flottants
```

**Exemple concret** :
- Notional : 10,000,000€
- Swap 5 ans
- Taux fixe : 3% annuel
- Taux flottant : EURIBOR 6M + 0.5%
- Taux EURIBOR actuel : 2.5%

**Calcul de la valeur du swap** :

```
Taux flottant effectif = 2.5% + 0.5% = 3.0%

Paiement fixe annuel = 10,000,000 × 3% = 300,000€
Paiement flottant annuel = 10,000,000 × 3% = 300,000€

Si les taux sont égaux, V_swap ≈ 0€
```

**Si EURIBOR monte à 3.5%** :

```
Taux flottant effectif = 3.5% + 0.5% = 4.0%

V_fixed_leg = 300,000 × PV_factor(3%, 5 ans) = 1,372,000€
V_floating_leg = 400,000 × PV_factor(4%, 5 ans) = 1,782,000€

V_swap = 1,372,000 - 1,782,000 = -410,000€
```

**Implémentation Scala** :

```scala
package com.bank.pricing

import java.time.LocalDate
import java.time.temporal.ChronoUnit

case class InterestRateSwap(
  notional: BigDecimal,
  fixedRate: Double,
  floatingSpread: Double,        // Spread au-dessus du taux de référence
  referenceRate: Double,         // Taux de référence actuel (ex: EURIBOR)
  startDate: LocalDate,
  maturityDate: LocalDate,
  paymentFrequency: Int = 2      // 2 = semestriel
)

object SwapPricing {
  
  /**
   * Calcul de la valeur d'un swap
   */
  def calculateSwapValue(
    swap: InterestRateSwap,
    discountCurve: Map[Int, Double]  // Courbe de taux d'actualisation par période
  ): BigDecimal = {
    
    val fixedLegValue = calculateFixedLegValue(swap, discountCurve)
    val floatingLegValue = calculateFloatingLegValue(swap, discountCurve)
    
    fixedLegValue - floatingLegValue
  }
  
  /**
   * Valeur de la jambe fixe
   */
  private def calculateFixedLegValue(
    swap: InterestRateSwap,
    discountCurve: Map[Int, Double]
  ): BigDecimal = {
    
    val periods = calculatePeriods(swap)
    val couponPayment = swap.notional * BigDecimal(swap.fixedRate / swap.paymentFrequency)
    
    periods.zipWithIndex.map { case (periodDate, index) =>
      val period = index + 1
      val discountRate = discountCurve.getOrElse(period, swap.fixedRate)
      val pvFactor = 1.0 / pow(1 + discountRate / swap.paymentFrequency, period)
      
      couponPayment * BigDecimal(pvFactor)
    }.sum
  }
  
  /**
   * Valeur de la jambe flottante
   */
  private def calculateFloatingLegValue(
    swap: InterestRateSwap,
    discountCurve: Map[Int, Double]
  ): BigDecimal = {
    
    val periods = calculatePeriods(swap)
    val floatingRate = swap.referenceRate + swap.floatingSpread
    val couponPayment = swap.notional * BigDecimal(floatingRate / swap.paymentFrequency)
    
    periods.zipWithIndex.map { case (periodDate, index) =>
      val period = index + 1
      val discountRate = discountCurve.getOrElse(period, floatingRate)
      val pvFactor = 1.0 / pow(1 + discountRate / swap.paymentFrequency, period)
      
      couponPayment * BigDecimal(pvFactor)
    }.sum
  }
  
  /**
   * Calcul des périodes de paiement
   */
  private def calculatePeriods(swap: InterestRateSwap): List[LocalDate] = {
    val monthsBetween = ChronoUnit.MONTHS.between(swap.startDate, swap.maturityDate)
    val periodMonths = 12 / swap.paymentFrequency
    
    (0 to monthsBetween.toInt by periodMonths).map { months =>
      swap.startDate.plusMonths(months)
    }.toList.filter(_ <= swap.maturityDate)
  }
  
  /**
   * Calcul du taux fixe équivalent (parité)
   */
  def calculateParRate(
    swap: InterestRateSwap,
    discountCurve: Map[Int, Double]
  ): Double = {
    
    val periods = calculatePeriods(swap)
    val floatingLegValue = calculateFloatingLegValue(swap, discountCurve)
    
    // Somme des facteurs d'actualisation
    val sumPVFactors = periods.zipWithIndex.map { case (_, index) =>
      val period = index + 1
      val discountRate = discountCurve.getOrElse(period, swap.referenceRate)
      1.0 / pow(1 + discountRate / swap.paymentFrequency, period)
    }.sum
    
    // Taux fixe qui égalise les deux jambes
    (floatingLegValue / swap.notional / BigDecimal(sumPVFactors)).toDouble * swap.paymentFrequency
  }
  
  /**
   * Exemple concret
   */
  def example(): Unit = {
    val swap = InterestRateSwap(
      notional = BigDecimal(10_000_000),
      fixedRate = 0.03,
      floatingSpread = 0.005,
      referenceRate = 0.025,
      startDate = LocalDate.of(2024, 1, 1),
      maturityDate = LocalDate.of(2029, 1, 1),
      paymentFrequency = 2
    )
    
    // Courbe de taux simplifiée (en pratique, utiliser une courbe complète)
    val discountCurve = Map(
      1 -> 0.025,
      2 -> 0.026,
      3 -> 0.027,
      4 -> 0.028,
      5 -> 0.029,
      6 -> 0.030,
      7 -> 0.031,
      8 -> 0.032,
      9 -> 0.033,
      10 -> 0.034
    )
    
    val swapValue = calculateSwapValue(swap, discountCurve)
    println(f"Valeur du swap : $swapValue%.2f€")
    
    val parRate = calculateParRate(swap, discountCurve)
    println(f"Taux fixe de parité : ${parRate * 100}%.2f%%")
  }
}
```

> 💡 **Conseil** : En pratique, utilisez une courbe de taux complète (yield curve) pour un pricing précis. Les courbes sont généralement construites à partir des prix de marché des obligations et swaps.

---

## Tableau récapitulatif des méthodes de pricing

| Instrument | Méthode principale | Complexité | Précision |
|------------|-------------------|------------|-----------|
| **Obligations** | Actualisation des flux | Faible | ⭐⭐⭐⭐⭐ |
| **Duration** | Calcul analytique | Faible | ⭐⭐⭐⭐ |
| **Convexité** | Calcul analytique | Moyenne | ⭐⭐⭐⭐⭐ |
| **Swaps** | Actualisation des jambes | Moyenne | ⭐⭐⭐⭐ |
| **Options** | Black-Scholes (voir Annexe U) | Élevée | ⭐⭐⭐⭐ |

> ✓ **Bonnes pratiques** :
> - Valider les calculs avec des données de marché réelles
> - Utiliser des courbes de taux à jour
> - Implémenter des tests unitaires pour chaque formule
> - Monitorer les écarts entre prix théoriques et prix de marché
> - Documenter les hypothèses et limitations de chaque modèle

---

Ces méthodes de pricing sont essentielles pour la valorisation précise des instruments financiers dans les systèmes bancaires modernes.

