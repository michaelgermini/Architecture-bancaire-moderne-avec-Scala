# Diagrammes intégrés dans les chapitres

## Liste des diagrammes Mermaid intégrés dans le livre

Ce document liste tous les diagrammes Mermaid qui ont été intégrés directement dans les chapitres du livre pour améliorer la compréhension visuelle.

---

## Diagrammes intégrés par chapitre

### Partie I — Fondations techniques

#### Chapitre 2.1 — Vue globale d'un système bancaire moderne
- ✅ **Architecture globale d'un système bancaire** (graph TB)
  - Couche présentation, API Gateway, microservices, messaging, persistance, cache, monitoring
  - Localisation : Début de la section "Architecture globale"

---

### Partie II — Conception du cœur du système

#### Chapitre 3.1 — DDD appliqué à la banque
- ✅ **Architecture CQRS** (graph TB)
  - Write Model, Read Model, Projection
  - Localisation : Avant la section "Bounded Contexts"

#### Chapitre 4.1 — Microservices : pourquoi et comment les structurer
- ✅ **Architecture microservices avec Akka Cluster** (graph TB)
  - Distribution des shards sur plusieurs nœuds
  - Localisation : Avant la section "Principes fondamentaux"

#### Chapitre 4.3 — Messaging asynchrone avec Kafka et Streams
- ✅ **Flux de transaction bancaire avec Kafka** (sequenceDiagram)
  - Séquence complète d'une transaction avec tous les services
  - Localisation : Avant la section "Topics et partitions"

---

### Partie III — Moteurs critiques

#### Chapitre 6.2 — Pipeline de calcul temps réel
- ✅ **Pipeline de calcul de risque temps réel** (graph LR)
  - Sources, Kafka Topics, Kafka Streams, Output
  - Localisation : Avant la section "Architecture des pipelines temps réel"

#### Chapitre 7.1 — Principe d'un ledger immuable (Event Sourcing)
- ✅ **Architecture Event Sourcing** (graph LR)
  - Command Side, Query Side, Projection
  - Localisation : Après l'introduction, avant "Les fondements de l'immuabilité"

---

### Partie IV — Infrastructure et exploitation

#### Chapitre 8.2 — Déploiement sur Kubernetes
- ✅ **Architecture de déploiement Kubernetes** (graph TB)
  - Load Balancer, Deployments, StatefulSets, Pods
  - Localisation : Avant la section "L'Écosystème Kubernetes"

---

## Statistiques

- **Total de diagrammes intégrés** : 7
- **Types de diagrammes** :
  - Graph (architecture) : 5
  - Sequence (flux) : 1
  - Flowchart : 1

---

## Diagrammes disponibles dans DIAGRAMMES_ARCHITECTURE.md

Le fichier `DIAGRAMMES_ARCHITECTURE.md` contient des diagrammes supplémentaires qui peuvent être référencés ou intégrés dans d'autres chapitres :

1. Architecture globale d'un système bancaire
2. Flux de transaction bancaire
3. Architecture Event Sourcing
4. Architecture CQRS complète
5. Architecture microservices avec Akka Cluster
6. Pipeline de calcul de risque
7. Architecture de déploiement Kubernetes
8. Flux de sécurité mTLS
9. Architecture de disaster recovery
10. Flux de monitoring et alertes
11. Diagramme de décision : Choix d'architecture

---

## Recommandations pour intégration future

### Chapitres à enrichir avec des diagrammes

1. **Chapitre 2.2** — Transactions, comptes, ordres et règlements
   - Diagramme de flux de transaction
   - Diagramme de modèle de données (ER simplifié)

2. **Chapitre 2.4** — CQRS, Event Sourcing, Actor Model
   - Diagramme comparatif des patterns
   - Diagramme Actor Model

3. **Chapitre 5.2** — Akka Cluster et sharding des ordres
   - Diagramme de sharding détaillé
   - Diagramme de distribution des ordres

4. **Chapitre 9.2** — Metrics Prometheus & alertes Grafana
   - Diagramme de pipeline de monitoring
   - Diagramme de flux d'alertes

5. **Chapitre 10.1** — Chiffrement, TLS et authentification mutuelle
   - Diagramme de flux mTLS
   - Diagramme de gestion des certificats

---

## Format des diagrammes

Tous les diagrammes utilisent le format Mermaid, qui est :
- Supporté par GitHub
- Supporté par de nombreux outils de documentation
- Lisible en texte brut
- Facilement modifiable

### Exemple de syntaxe

```mermaid
graph TB
    A[Start] --> B{Decision}
    B -->|Yes| C[Action 1]
    B -->|No| D[Action 2]
```

---

**Dernière mise à jour** : Diagrammes intégrés dans 7 chapitres clés

