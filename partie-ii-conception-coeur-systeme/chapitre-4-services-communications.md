# Chapitre 4 — Services et communications

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 4. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-4/`.

## Vue d'ensemble

Ce chapitre couvre l'architecture microservices pour les systèmes bancaires : structuration des services, communication synchrone et asynchrone, et garanties de livraison.

## Sections

### [4.1. Microservices : pourquoi et comment les structurer](chapitre-4/4-1-microservices-pourquoi-comment-les-structurer.md)

Les principes de l'architecture microservices appliqués à la banque : découpage par domaine métier, indépendance de déploiement, et gestion de la complexité.

### [4.2. APIs REST/gRPC avec Akka HTTP et http4s](chapitre-4/4-2-apis-rest-grpc-akka-http-http4s.md)

L'implémentation d'APIs pour les microservices bancaires : REST avec Akka HTTP, gRPC pour la performance, et http4s pour la programmation fonctionnelle.

### [4.3. Messaging asynchrone avec Kafka et Streams](chapitre-4/4-3-messaging-asynchrone-kafka-streams.md)

La communication asynchrone entre services avec Kafka : publication d'événements métier, Kafka Streams pour le traitement temps réel, et garanties de livraison.

### [4.4. Garanties de livraison : at-most-once, at-least-once, exactly-once](chapitre-4/4-4-garanties-livraison-at-most-once-at-least-once-exactly-once.md)

Les différents niveaux de garanties de livraison dans les systèmes distribués et comment les implémenter avec Kafka.

### [4.5. Idempotence et cohérence transactionnelle](chapitre-4/4-5-idempotence-coherence-transactionnelle.md)

Comment garantir l'idempotence des opérations et maintenir la cohérence transactionnelle dans une architecture distribuée.

---

## Navigation

- [← Chapitre 3 : Design du noyau fonctionnel](chapitre-3-design-noyau-fonctionnel.md)
- [→ Chapitre 5 : Le moteur d'ordres](../partie-iii-moteurs-critiques/chapitre-5-moteur-ordres.md)

