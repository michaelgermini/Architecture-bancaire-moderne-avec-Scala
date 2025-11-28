# Annexe T — Index complet des sujets

## Index détaillé de tous les sujets traités dans le livre

Cet index permet de retrouver rapidement n'importe quel sujet traité dans le livre, organisé par thème et référencé par chapitre et section.

> 💡 **Note** : Cet index a été enrichi avec les références supplémentaires pour faciliter la navigation dans tout le livre.

### Architecture et Design

**Architecture microservices**
- Chapitre 4.1 : Pourquoi et comment structurer les microservices
- Annexe L : Patterns d'architecture (CQRS, Event Sourcing, Saga)

**Domain-Driven Design (DDD)**
- Chapitre 3.1 : DDD appliqué à la banque
- Chapitre 3.2 : Agrégats (comptes, portefeuilles, ordres)
- Annexe F : Exemples de domain models

**Event-Driven Architecture**
- Chapitre 4.3 : Messaging asynchrone avec Kafka
- Chapitre 7.1 : Event Sourcing et ledger immuable
- Annexe B : Schémas Kafka

**Architecture réactive**
- Chapitre 2.4 : CQRS, Event Sourcing, Actor Model
- Chapitre 4.2 : APIs REST/gRPC avec Akka HTTP et http4s

### Scala et Programmation

**Fondamentaux Scala**
- Chapitre 1.2 : Scala sur JVM
- Chapitre 1.3 : Paradigmes objet-fonctionnel-réactif
- Annexe J : Glossaire technique Scala/JVM

**Programmation fonctionnelle**
- Chapitre 1.3 : Programmation fonctionnelle
- Chapitre 3.3 : Invariants financiers et validation fonctionnelle
- Annexe F : Exemples avec Cats Effect
- Annexe L : Tagless Final, Free Monad

**Types et sécurité de type**
- Chapitre 3.4 : Représentation des états avec types Scala
- Chapitre 3.5 : Sérialisation et immutabilité
- Annexe F : Types raffinés avec Refined

**Concurrence avec Akka**
- Chapitre 5.2 : Akka Cluster et sharding
- Chapitre 5.3 : Traitement concurrent et cohérence
- Annexe F : Event Sourcing avec Akka Persistence

**Streams et traitement asynchrone**
- Chapitre 4.3 : Kafka Streams
- Chapitre 6.2 : Pipeline temps réel avec Akka Streams
- Annexe F : FS2 Kafka

### Systèmes Bancaires

**Comptes et portefeuilles**
- Chapitre 3.2 : Agrégats comptes et portefeuilles
- Annexe F : Modèles de compte complets
- Annexe R : Schémas de base de données

**Transactions**
- Chapitre 3.2 : Modélisation des transactions
- Chapitre 7.3 : Mécanismes de règlement
- Annexe R : Table transactions

**Moteur de matching d'ordres**
- Chapitre 5.1 : Introduction au moteur d'ordres
- Chapitre 5.4 : Exemple complet en Scala
- Chapitre 5.5 : Optimisations de latence

**Gestion des risques**
- Chapitre 6.1 : Types de risque (marché, crédit, liquidité)
- Chapitre 6.2 : Pipeline de calcul temps réel
- Chapitre 6.3 : Batch risk avec Spark
- Annexe I : Basel III et ratios de capital

**Ledger immuable**
- Chapitre 7.1 : Principe du ledger immuable
- Chapitre 7.2 : Ledger append-only
- Annexe F : Event Sourcing implémentation

### Performance et Scalabilité

**Profiling JVM**
- Chapitre 12.1 : Profiling avec async-profiler, JFR
- Annexe Q : Optimisation JVM détaillée
- Annexe M : Troubleshooting performance

**Optimisation Kafka**
- Chapitre 12.4 : Optimisation Kafka (partitions, acks, batchs)
- Annexe M : Problèmes Kafka et solutions

**Load testing**
- Chapitre 12.3 : Load testing avec Gatling
- Annexe K : Tests de performance

**Design patterns de performance**
- Chapitre 12.5 : Bulkhead, circuit breaker
- Annexe L : Patterns de performance (caching, batch)

**Scalabilité horizontale**
- Chapitre 2.5 : Latence, débit et cohérence
- Chapitre 4.1 : Microservices pour scalabilité
- Chapitre 5.2 : Akka Cluster Sharding

### Résilience et Fiabilité

**Tests de résilience**
- Chapitre 13.1 : Tests unitaires avec ScalaTest
- Chapitre 13.3 : Chaos engineering
- Annexe K : Guide de tests complets

**Circuit breaker**
- Chapitre 12.5 : Design patterns pour résilience
- Annexe L : Circuit Breaker Pattern

**Bulkhead pattern**
- Chapitre 12.5 : Isolation des ressources
- Annexe L : Bulkhead Pattern

**Redondance multi-datacenter**
- Chapitre 13.4 : Réplication et redondance
- Annexe S : Disaster recovery

**Simulation de pannes**
- Chapitre 13.5 : Simulation et reprise automatique
- Annexe K : Chaos engineering

### Infrastructure et Déploiement

**Docker et conteneurisation**
- Chapitre 8.1 : Conteneurisation avec Docker et JLink
- Annexe A : Configuration Docker complète

**Kubernetes**
- Chapitre 8.2 : Déploiement sur Kubernetes
- Annexe C : Templates Kubernetes YAML

**CI/CD**
- Chapitre 8.3 : CI/CD avec sbt, Jenkins, GitHub Actions
- Annexe O : Pipelines CI/CD complets

**Configuration et secrets**
- Chapitre 8.4 : Gestion de configuration (Vault, Consul)
- Annexe P : Gestion des secrets avec Vault

**Migration et rollback**
- Chapitre 8.5 : Stratégies de migration et rollback
- Annexe H : Migration Java vers Scala

### Observabilité

**Logging structuré**
- Chapitre 9.1 : Logging structuré et corrélation
- Annexe G : Logging avec Log4cats

**Métriques**
- Chapitre 9.2 : Metrics Prometheus & alertes Grafana
- Annexe G : Configuration Prometheus complète

**Distributed tracing**
- Chapitre 9.3 : Tracing avec OpenTelemetry
- Annexe G : OpenTelemetry avec Scala

**SLOs et SLIs**
- Chapitre 9.4 : SLOs, SLIs et monitoring proactif
- Annexe G : Configuration des alertes

**Monitoring proactif**
- Chapitre 9.5 : Post-mortems et culture de résilience
- Annexe M : Troubleshooting guide

### Sécurité

**Chiffrement TLS et mTLS**
- Chapitre 10.1 : Chiffrement, TLS et authentification mutuelle
- Annexe P : Configuration mTLS avancée

**Gestion des secrets**
- Chapitre 10.2 : Gestion des secrets et rotation
- Annexe P : Intégration Vault

**OAuth2 et JWT**
- Chapitre 10.3 : OAuth2, JWT, intégration Keycloak
- Annexe P : Implémentation OAuth2

**Sécurisation des flux**
- Chapitre 10.4 : Sécurisation Kafka et REST
- Annexe P : Rate limiting, IP whitelisting

**Tests de pénétration**
- Chapitre 10.5 : Tests de pénétration et durcissement JVM
- Annexe P : Audit de sécurité

### Conformité et Audit

**GDPR**
- Chapitre 11.1 : GDPR et conservation des données
- Annexe I : Implémentation GDPR complète

**Politique de rétention**
- Chapitre 11.2 : Rétention et anonymisation
- Annexe I : Anonymisation/pseudonymisation

**Registres immuables**
- Chapitre 11.3 : Registres immuables et preuves cryptographiques
- Chapitre 7.1 : Event Sourcing

**Journalisation des accès**
- Chapitre 11.4 : Journalisation et contrôle RBAC
- Annexe P : Audit de sécurité

**Reporting et certification**
- Chapitre 11.5 : Reporting et certification
- Annexe I : Checklist de conformité

### Extensions et Innovation

**Open Banking**
- Chapitre 14.1 : Standards PSD2 et API ouvertes
- Annexe I : Implémentation PSD2

**APIs ouvertes**
- Chapitre 14.2 : Sécurisation des endpoints publics
- Chapitre 14.3 : Sandbox et environnement de test

**Migration et modernisation**
- Chapitre 14.6 : Stratégies de migration legacy
- Chapitre 14.7 : Gestion de la dette technique

**Machine Learning**
- Chapitre 15.1 : Scala + Spark MLlib
- Chapitre 15.2 : Détection de fraude
- Chapitre 15.3 : Streaming ML

**MLOps**
- Chapitre 15.4 : MLOps dans environnement bancaire
- Chapitre 15.5 : Gouvernance des modèles

**Innovation et culture**
- Chapitre 15.6 : Culture d'innovation continue
- Chapitre 15.7 : Mesure de l'impact de l'innovation

### Études de Cas

**Banque d'investissement**
- Chapitre 16.1 : Moteur de trading
- Chapitre 1.5 : Cas d'usage réels (Goldman Sachs)

**Banque de détail**
- Chapitre 16.2 : Gestion des comptes temps réel
- Chapitre 1.5 : ING, Barclays

**Néobanque**
- Chapitre 16.3 : Architecture 100% Scala cloud-native

**Fintech**
- Chapitre 16.4 : APIs open banking et microservices

**Leçons apprises**
- Chapitre 16.5 : Leçons et coûts cachés

### Perspectives

**Scala 3**
- Chapitre 17.1 : Scala 3 et nouvelle génération d'outils

**Cloud et serverless**
- Chapitre 17.2 : Cloud, serverless et multi-runtime

**Web3 et DeFi**
- Chapitre 17.3 : Protocoles financiers décentralisés

**IA générative**
- Chapitre 17.4 : Systèmes bancaires autonomes

**Avenir de Scala**
- Chapitre 17.5 : L'avenir du langage Scala dans la finance

### Annexes par Thème

**Configuration et Déploiement**
- Annexe A : Configuration sbt et Docker
- Annexe C : Templates Kubernetes
- Annexe O : Pipelines CI/CD

**Données et Messaging**
- Annexe B : Schémas Kafka
- Annexe R : Modèles de données

**Code et Patterns**
- Annexe F : Exemples de code Scala
- Annexe L : Patterns d'architecture

**Tests et Qualité**
- Annexe K : Guide de tests complets

**Sécurité et Conformité**
- Annexe I : Standards et réglementations
- Annexe P : Sécurité avancée

**Performance et Troubleshooting**
- Annexe Q : Optimisation JVM
- Annexe M : Guide de troubleshooting

**Migration et Références**
- Annexe H : Migration Java vers Scala
- Annexe D : Correspondance librairies
- Annexe N : Bibliographie

**Glossaires**
- Annexe E : Lexique financier
- Annexe J : Glossaire technique

**Opérations**
- Annexe G : Monitoring et observabilité
- Annexe S : Disaster recovery

Cet index complet permet de naviguer efficacement dans tout le contenu du livre.

