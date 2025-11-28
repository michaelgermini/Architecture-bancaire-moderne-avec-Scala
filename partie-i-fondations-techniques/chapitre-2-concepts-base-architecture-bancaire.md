# Chapitre 2 — Concepts de base pour une architecture bancaire

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 2. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-2/`.

## Vue d'ensemble

Ce chapitre présente les concepts fondamentaux des architectures bancaires modernes : transactions, comptes, ordres, et les patterns architecturaux essentiels.

## Sections

### [2.1. Vue globale d'un système bancaire moderne](chapitre-2/2-1-vue-globale-dun-systeme-bancaire-moderne.md)

Une vue d'ensemble de l'architecture d'un système bancaire moderne, ses composants principaux et leurs interactions.

### [2.2. Transactions, comptes, ordres et règlements](chapitre-2/2-2-transactions-comptes-ordres-reglements.md)

Les concepts métier fondamentaux : transactions financières, gestion des comptes, ordres de bourse, et processus de règlement.

### [2.3. ACID, Eventual Consistency et modèles distribués](chapitre-2/2-3-acid-eventual-consistency-modeles-distribues.md)

Les garanties de cohérence dans les systèmes distribués : ACID pour les transactions critiques, eventual consistency pour la scalabilité.

### [2.4. CQRS, Event Sourcing, Actor Model](chapitre-2/2-4-cqrs-event-sourcing-actor-model.md)

Les patterns architecturaux modernes pour les systèmes bancaires : CQRS pour séparer lecture/écriture, Event Sourcing pour l'audit, Actor Model pour la concurrence.

### [2.5. Latence, débit et cohérence — le triangle d'architecture](chapitre-2/2-5-latence-debit-coherence-triangle-darchitecture.md)

Les trade-offs fondamentaux en architecture distribuée : optimiser la latence, maximiser le débit, ou garantir la cohérence.

---

## Navigation

- [← Chapitre 1 : Introduction à Scala dans le monde bancaire](chapitre-1-introduction-scala-monde-bancaire.md)
- [→ Chapitre 3 : Design du noyau fonctionnel](../partie-ii-conception-coeur-systeme/chapitre-3-design-noyau-fonctionnel.md)

