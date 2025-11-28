# Chapitre 6 — Le calcul du risque

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 6. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-6/`.

## Vue d'ensemble

Ce chapitre couvre les systèmes de calcul de risque pour les institutions bancaires : risques de marché, de crédit et de liquidité, avec traitement temps réel et batch.

## Sections

### [6.1. Types de risque (marché, crédit, liquidité)](chapitre-6/6-1-types-risque-marche-credit-liquidite.md)

Les différents types de risques financiers et leurs caractéristiques : VaR, stress testing, et limites de risque.

### [6.2. Pipeline de calcul temps réel (Akka Streams / Kafka Streams)](chapitre-6/6-2-pipeline-calcul-temps-reel-akka-streams-kafka-streams.md)

L'implémentation d'un pipeline de calcul de risque en temps réel avec Akka Streams et Kafka Streams.

### [6.3. Batch risk avec Apache Spark](chapitre-6/6-3-batch-risk-apache-spark.md)

Le calcul de risque en batch avec Apache Spark pour les calculs complexes nécessitant des données historiques complètes.

### [6.4. Scoring, alertes et agrégation](chapitre-6/6-4-scoring-alertes-agregation.md)

Les systèmes de scoring de risque, génération d'alertes, et agrégation des risques par portefeuille ou client.

### [6.5. Détection d'anomalies et Machine Learning](chapitre-6/6-5-detection-anomalies-machine-learning.md)

L'utilisation du Machine Learning pour la détection d'anomalies et la prédiction de risques avec Spark MLlib.

### [6.6. Pricing d'instruments financiers](chapitre-6/6-6-pricing-instruments-financiers.md)

La valorisation précise des instruments financiers : pricing d'obligations, calcul de duration et convexité, et pricing de swaps.

---

## Navigation

- [← Chapitre 5 : Le moteur d'ordres](chapitre-5-moteur-ordres.md)
- [→ Chapitre 7 : Le ledger et le règlement](chapitre-7-ledger-reglement.md)

