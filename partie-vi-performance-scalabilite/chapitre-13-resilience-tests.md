# Chapitre 13 — Résilience et tests

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 13. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-13/`.

## Vue d'ensemble

Ce chapitre présente les stratégies de test et de résilience pour les systèmes bancaires : tests unitaires, intégration, chaos engineering, et redondance.

## Sections

### [13.1. Tests unitaires avec ScalaTest et ScalaCheck](chapitre-13/13-1-resilience-tests.md)

L'écriture de tests unitaires avec ScalaTest et property-based testing avec ScalaCheck pour garantir la robustesse du code.

### [13.2. Tests de charge et d'intégration Kafka](chapitre-13/13-2-tests-unitaires-scalatest-scalacheck.md)

Les tests d'intégration avec Kafka : TestContainers pour les tests locaux, et tests de charge pour valider le débit.

### [13.3. Chaos engineering avec Chaos Mesh](chapitre-13/13-3-chaos-engineering-chaos-mesh.md)

L'implémentation du chaos engineering pour tester la résilience du système face aux pannes et aux dégradations.

### [13.4. Redondance et réplication multi-datacenter](chapitre-13/13-4-redondance-replication-multi-datacenter.md)

Les stratégies de redondance et de réplication pour garantir la disponibilité en cas de panne d'un datacenter.

### [13.5. Simulation de pannes et reprise automatique](chapitre-13/13-5-simulation-pannes-reprise-automatique.md)

Les mécanismes de détection de pannes, basculement automatique, et reprise après incident.

---

## Navigation

- [← Chapitre 12 : Performance et tuning](chapitre-12-performance-tuning.md)
- [→ Chapitre 14 : Open Banking et APIs](../partie-vii-extensions-innovation/chapitre-14-open-banking-apis.md)

