# Chapitre 3 — Design du noyau fonctionnel

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 3. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-3/`.

## Vue d'ensemble

Ce chapitre explore l'application du Domain-Driven Design (DDD) aux systèmes bancaires avec Scala, en se concentrant sur la modélisation du domaine métier.

## Sections

### [3.1. DDD (Domain Driven Design) appliqué à la banque](chapitre-3/3-1-ddd-domaine-driven-design-applique-banque.md)

Comment appliquer DDD pour modéliser le domaine bancaire : bounded contexts, agrégats, et langage ubiquitaire.

### [3.2. Les agrégats : comptes, portefeuilles, ordres](chapitre-3/3-2-agregats-comptes-portefeuilles-ordres.md)

La modélisation des agrégats financiers avec Scala : comptes bancaires, portefeuilles d'investissement, et ordres de bourse.

### [3.3. Les invariants financiers et la validation fonctionnelle](chapitre-3/3-3-invariants-financiers-validation-fonctionnelle.md)

Comment garantir les invariants métier critiques (solde non négatif, limites de risque) avec le système de types de Scala.

### [3.4. Représentation des états avec les types Scala](chapitre-3/3-4-representation-etats-types-scala.md)

Utiliser les types algébriques de Scala (sealed traits, case classes) pour modéliser les états d'un compte ou d'une transaction.

### [3.5. Sérialisation et immutabilité des modèles](chapitre-3/3-5-serialisation-immutabilite-modeles.md)

Les stratégies de sérialisation pour les modèles immutables : Circe pour JSON, Avro pour Kafka, et la compatibilité avec les systèmes existants.

---

## Navigation

- [← Chapitre 2 : Concepts de base pour une architecture bancaire](../partie-i-fondations-techniques/chapitre-2-concepts-base-architecture-bancaire.md)
- [→ Chapitre 4 : Services et communications](chapitre-4-services-communications.md)

