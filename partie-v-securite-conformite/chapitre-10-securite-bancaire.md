# Chapitre 10 — Sécurité bancaire

> ⚠️ **Note** : Ce fichier sert de point d'entrée pour le Chapitre 10. Le contenu détaillé est organisé en sections individuelles dans le dossier `chapitre-10/`.

## Vue d'ensemble

Ce chapitre couvre la sécurisation des systèmes bancaires : chiffrement, authentification mutuelle, gestion des secrets, et durcissement JVM.

## Sections

### [10.1. Chiffrement, TLS et authentification mutuelle](chapitre-10/10-1-chiffrement-tls-authentification-mutuelle.md)

L'implémentation du chiffrement au repos et en transit, TLS 1.3, et mTLS pour l'authentification mutuelle entre services.

### [10.2. Gestion des secrets et rotation des clés](chapitre-10/10-2-chiffrement-tls-authentification-mutuelle.md)

La gestion sécurisée des secrets avec HashiCorp Vault et la rotation automatique des clés de chiffrement.

### [10.3. OAuth2, JWT, et intégration Keycloak](chapitre-10/10-3-oauth2-jwt-integration-keycloak.md)

L'implémentation de l'authentification et de l'autorisation avec OAuth2, JWT, et l'intégration avec Keycloak.

### [10.4. Sécurisation des flux Kafka et REST](chapitre-10/10-4-securisation-flux-kafka-rest.md)

La sécurisation des communications : chiffrement Kafka, authentification SASL, et sécurisation des endpoints REST.

### [10.5. Tests de pénétration et durcissement JVM](chapitre-10/10-5-tests-penetration-durcissement-jvm.md)

Les pratiques de sécurité : tests de pénétration, durcissement de la configuration JVM, et gestion des vulnérabilités.

---

## Navigation

- [← Chapitre 9 : Observabilité et supervision](../partie-iv-infrastructure-exploitation/chapitre-9-observabilite-supervision.md)
- [→ Chapitre 11 : Conformité et audit](chapitre-11-conformite-audit.md)

