# Chapitre 5 — Le moteur d'ordres

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 5. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-5/`.

## Vue d'ensemble

Ce chapitre présente l'implémentation d'un moteur d'appariement d'ordres (Order Matching Engine) pour le trading haute fréquence avec Scala et Akka.

## Sections

### [5.1. Introduction à un Order Matching Engine](chapitre-5/5-1-introduction-moteur-appariement-ordres.md)

Les principes fondamentaux d'un moteur d'appariement d'ordres : types d'ordres, règles de matching, et priorités.

### [5.2. Akka Cluster et sharding des ordres](chapitre-5/5-2-akka-cluster-sharding-ordres.md)

L'utilisation d'Akka Cluster pour distribuer le traitement des ordres sur plusieurs nœuds avec le sharding.

### [5.3. Traitement concurrent et cohérence interne](chapitre-5/5-3-traitement-concurrent-coherence-interne.md)

Comment garantir la cohérence dans un environnement hautement concurrent tout en maximisant le débit.

### [5.4. Exemple complet d'un moteur d'appariement en Scala](chapitre-5/5-4-exemple-complet-moteur-appariement-scala.md)

Une implémentation complète d'un moteur d'appariement avec Akka, incluant le code source et les tests.

### [5.5. Optimisations de latence et performance JVM](chapitre-5/5-5-optimisations-latence-performance-jvm.md)

Les techniques d'optimisation pour atteindre des latences sub-millisecondes : allocation zéro, cache, et tuning JVM.

---

## Navigation

- [← Chapitre 4 : Services et communications](../partie-ii-conception-coeur-systeme/chapitre-4-services-communications.md)
- [→ Chapitre 6 : Le calcul du risque](chapitre-6-calcul-risque.md)

