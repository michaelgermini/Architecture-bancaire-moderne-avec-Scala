# Chapitre 12 — Performance et tuning

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 12. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-12/`.

## Vue d'ensemble

Ce chapitre couvre l'optimisation des performances pour les systèmes bancaires : profiling JVM, garbage collection, load testing, et patterns de performance.

## Sections

### [12.1. Profiling de JVM (async-profiler, flight recorder)](chapitre-12/12-1-profiling-jvm-async-profiler-flight-recorder.md)

Les outils de profiling pour identifier les goulots d'étranglement : async-profiler, Java Flight Recorder (JFR), et analyse des profils.

### [12.2. Garbage collectors (G1, ZGC)](chapitre-12/12-2-garbage-collectors.md)

Le choix et le tuning des garbage collectors pour les applications bancaires : G1 GC pour la latence prévisible, ZGC pour les très faibles pauses.

### [12.3. Load testing avec Gatling](chapitre-12/12-3-load-testing-gatling.md)

L'implémentation de tests de charge avec Gatling pour valider les performances sous charge et identifier les limites.

### [12.4. Optimisation Kafka (partitions, acks, batchs)](chapitre-12/12-4-optimisation-kafka-partitions-acks-batchs.md)

L'optimisation de Kafka pour maximiser le débit : nombre de partitions, garanties de livraison, et taille des batches.

### [12.5. Design patterns pour performance (bulkhead, circuit breaker)](chapitre-12/12-5-design-patterns-performance-bulkhead-circuit-breaker.md)

Les patterns architecturaux pour améliorer les performances et la résilience : bulkhead pour l'isolation, circuit breaker pour éviter les cascades.

---

## Navigation

- [← Chapitre 11 : Conformité et audit](../partie-v-securite-conformite/chapitre-11-conformite-audit.md)
- [→ Chapitre 13 : Résilience et tests](chapitre-13-resilience-tests.md)

