# Diagrammes d'architecture

## Schémas visuels pour comprendre les systèmes bancaires avec Scala

Ce document contient les diagrammes d'architecture essentiels référencés dans le livre, créés avec Mermaid pour une visualisation claire des concepts.

---

## Architecture globale d'un système bancaire

### Vue d'ensemble du système

```mermaid
graph TB
    subgraph "Couche Présentation"
        Web[Web Application]
        Mobile[Mobile App]
        API_Client[API Clients]
    end
    
    subgraph "Couche API Gateway"
        Gateway[API Gateway<br/>Rate Limiting, Auth]
    end
    
    subgraph "Microservices"
        AccountService[Account Service]
        TransactionService[Transaction Service]
        RiskService[Risk Service]
        OrderService[Order Service]
        PaymentService[Payment Service]
    end
    
    subgraph "Messaging"
        Kafka[Kafka Cluster<br/>Event Streaming]
    end
    
    subgraph "Persistance"
        PostgreSQL[(PostgreSQL<br/>Accounts, Transactions)]
        EventStore[(Event Store<br/>Event Sourcing)]
    end
    
    subgraph "Cache"
        Redis[(Redis<br/>Cache Layer)]
    end
    
    subgraph "Monitoring"
        Prometheus[Prometheus]
        Grafana[Grafana]
    end
    
    Web --> Gateway
    Mobile --> Gateway
    API_Client --> Gateway
    
    Gateway --> AccountService
    Gateway --> TransactionService
    Gateway --> OrderService
    Gateway --> PaymentService
    
    AccountService --> PostgreSQL
    AccountService --> Redis
    AccountService --> Kafka
    
    TransactionService --> PostgreSQL
    TransactionService --> Kafka
    
    OrderService --> EventStore
    OrderService --> Kafka
    
    RiskService --> Kafka
    RiskService --> PostgreSQL
    
    Kafka --> RiskService
    
    AccountService --> Prometheus
    TransactionService --> Prometheus
    OrderService --> Prometheus
    Prometheus --> Grafana
```

> 💡 **Conseil** : Cette architecture suit le pattern microservices avec séparation claire des responsabilités. Chaque service peut être déployé et mis à l'échelle indépendamment.

---

## Flux de transaction bancaire

### Processus complet d'une transaction

```mermaid
sequenceDiagram
    participant Client
    participant API
    participant AccountService
    participant TransactionService
    participant Kafka
    participant RiskService
    participant DB
    
    Client->>API: POST /transactions
    API->>AccountService: Valider compte source
    AccountService->>DB: Vérifier solde
    DB-->>AccountService: Solde OK
    
    AccountService->>TransactionService: Créer transaction
    TransactionService->>DB: Enregistrer transaction (PENDING)
    TransactionService->>Kafka: Publier TransactionCreated
    
    Kafka->>RiskService: Consommer événement
    RiskService->>RiskService: Calculer risque
    RiskService->>Kafka: Publier RiskCalculated
    
    TransactionService->>DB: Mettre à jour solde compte source
    TransactionService->>DB: Mettre à jour solde compte destination
    TransactionService->>DB: Transaction COMPLETED
    
    TransactionService->>Kafka: Publier TransactionCompleted
    TransactionService-->>API: Réponse succès
    API-->>Client: Transaction réussie
```

> ⚠️ **Attention** : Dans un système réel, ces opérations doivent être atomiques ou utiliser le pattern Saga pour garantir la cohérence.

---

## Architecture Event Sourcing

### Flux Event Sourcing pour un compte

```mermaid
graph LR
    subgraph "Command Side"
        Command[Command<br/>Deposit/Withdraw]
        Handler[Command Handler]
        Aggregate[Account Aggregate]
        EventStore[(Event Store)]
    end
    
    subgraph "Query Side"
        ReadModel[(Read Model<br/>Account View)]
        Query[Query Handler]
        API[API Endpoint]
    end
    
    subgraph "Projection"
        Projector[Event Projector]
    end
    
    Command --> Handler
    Handler --> Aggregate
    Aggregate --> EventStore
    EventStore --> Projector
    Projector --> ReadModel
    Query --> ReadModel
    API --> Query
```

**Formule de reconstruction d'état :**
```
État actuel = État initial + Σ(Événements appliqués)
```

> ✓ **Bonnes pratiques** : Utilisez des snapshots périodiques pour éviter de rejouer tous les événements à chaque fois.

---

## Architecture CQRS complète

### Séparation Command/Query

```mermaid
graph TB
    subgraph "Write Model"
        WriteAPI[Write API]
        CommandHandler[Command Handler]
        DomainModel[Domain Model]
        EventBus[Event Bus]
    end
    
    subgraph "Read Model"
        ReadAPI[Read API]
        QueryHandler[Query Handler]
        ReadDB[(Read Database<br/>Optimisé pour lectures)]
    end
    
    subgraph "Projection"
        Projection[Event Projector]
    end
    
    WriteAPI --> CommandHandler
    CommandHandler --> DomainModel
    DomainModel --> EventBus
    EventBus --> Projection
    Projection --> ReadDB
    ReadAPI --> QueryHandler
    QueryHandler --> ReadDB
```

**Avantages CQRS :**
- Optimisation indépendante des modèles de lecture/écriture
- Scalabilité horizontale
- Flexibilité dans le choix des technologies

---

## Architecture microservices avec Akka Cluster

### Distribution et sharding

```mermaid
graph TB
    subgraph "Cluster Node 1"
        Actor1[Actor Shard 1]
        Actor2[Actor Shard 2]
    end
    
    subgraph "Cluster Node 2"
        Actor3[Actor Shard 3]
        Actor4[Actor Shard 4]
    end
    
    subgraph "Cluster Node 3"
        Actor5[Actor Shard 5]
        Actor6[Actor Shard 6]
    end
    
    subgraph "Shard Coordinator"
        Coordinator[Shard Coordinator<br/>Routage des messages]
    end
    
    Coordinator --> Actor1
    Coordinator --> Actor2
    Coordinator --> Actor3
    Coordinator --> Actor4
    Coordinator --> Actor5
    Coordinator --> Actor6
```

**Formule de sharding :**
```
Shard ID = hash(Entity ID) % Nombre de shards
```

> 💡 **Conseil** : Le nombre de shards doit être un multiple du nombre de nœuds pour une distribution optimale.

---

## Pipeline de calcul de risque

### Flux de traitement temps réel

```mermaid
graph LR
    subgraph "Sources"
        MarketData[Market Data]
        Transactions[Transactions]
        Positions[Positions]
    end
    
    subgraph "Kafka Topics"
        MarketTopic[market-data]
        TransactionTopic[transactions]
        PositionTopic[positions]
    end
    
    subgraph "Kafka Streams"
        Join[Join Streams]
        Calculate[Calculate Risk]
        Aggregate[Aggregate by Portfolio]
    end
    
    subgraph "Output"
        RiskMetrics[Risk Metrics]
        Alerts[Alerts]
    end
    
    MarketData --> MarketTopic
    Transactions --> TransactionTopic
    Positions --> PositionTopic
    
    MarketTopic --> Join
    TransactionTopic --> Join
    PositionTopic --> Join
    
    Join --> Calculate
    Calculate --> Aggregate
    Aggregate --> RiskMetrics
    Aggregate --> Alerts
```

**Formule de calcul VaR :**
```
VaR(α) = -Quantile(α) des rendements × Valeur du portefeuille
```

---

## Architecture de déploiement Kubernetes

### Topologie de production

```mermaid
graph TB
    subgraph "Load Balancer"
        LB[Load Balancer]
    end
    
    subgraph "Kubernetes Cluster"
        subgraph "Namespace: banking-prod"
            subgraph "Deployment: Account Service"
                Pod1[Pod 1]
                Pod2[Pod 2]
                Pod3[Pod 3]
            end
            
            subgraph "Deployment: Transaction Service"
                Pod4[Pod 4]
                Pod5[Pod 5]
            end
        end
        
        subgraph "StatefulSet: PostgreSQL"
            DB1[Primary]
            DB2[Replica 1]
            DB3[Replica 2]
        end
        
        subgraph "StatefulSet: Kafka"
            Kafka1[Broker 1]
            Kafka2[Broker 2]
            Kafka3[Broker 3]
        end
    end
    
    LB --> Pod1
    LB --> Pod2
    LB --> Pod3
    
    Pod1 --> DB1
    Pod2 --> DB1
    Pod3 --> DB1
    
    Pod1 --> Kafka1
    Pod2 --> Kafka2
    Pod3 --> Kafka3
    
    DB1 --> DB2
    DB1 --> DB3
```

---

## Flux de sécurité mTLS

### Authentification mutuelle entre services

```mermaid
sequenceDiagram
    participant ServiceA
    participant ServiceB
    participant CA[Certificate Authority]
    
    Note over ServiceA,CA: Phase 1: Configuration initiale
    CA->>ServiceA: Certificat client A
    CA->>ServiceB: Certificat serveur B
    CA->>ServiceA: Truststore (certificats autorisés)
    CA->>ServiceB: Truststore (certificats autorisés)
    
    Note over ServiceA,ServiceB: Phase 2: Communication sécurisée
    ServiceA->>ServiceB: Requête HTTPS avec certificat client
    ServiceB->>ServiceB: Valider certificat ServiceA
    ServiceB->>ServiceA: Réponse avec certificat serveur
    ServiceA->>ServiceA: Valider certificat ServiceB
    ServiceA->>ServiceB: Communication chiffrée établie
```

> ⚠️ **Attention** : Les certificats doivent être renouvelés avant expiration pour éviter les interruptions de service.

---

## Architecture de disaster recovery

### Stratégie multi-région

```mermaid
graph TB
    subgraph "Région A - Primary"
        PrimaryDB[(PostgreSQL Primary)]
        PrimaryApp[Application Pods]
        PrimaryKafka[Kafka Cluster]
    end
    
    subgraph "Région B - Secondary"
        ReplicaDB[(PostgreSQL Replica)]
        StandbyApp[Standby Pods]
        ReplicaKafka[Kafka Replica]
    end
    
    subgraph "Backup Storage"
        S3[(S3 Backup<br/>Daily Snapshots)]
    end
    
    PrimaryDB -->|Streaming Replication| ReplicaDB
    PrimaryKafka -->|Mirroring| ReplicaKafka
    PrimaryDB -->|Daily Backup| S3
    
    PrimaryApp -.->|Health Check| PrimaryDB
    StandbyApp -.->|Standby| ReplicaDB
```

**Formule RTO/RPO :**
```
RTO (Recovery Time Objective) = Temps max pour restaurer le service
RPO (Recovery Point Objective) = Perte de données maximale acceptable
```

---

## Flux de monitoring et alertes

### Pipeline d'observabilité

```mermaid
graph LR
    subgraph "Applications"
        App1[Account Service]
        App2[Transaction Service]
    end
    
    subgraph "Collecte"
        Prometheus[Prometheus<br/>Scraping métriques]
        OTEL[OpenTelemetry<br/>Tracing]
    end
    
    subgraph "Stockage"
        TSDB[(Time Series DB)]
        TraceDB[(Trace Storage)]
    end
    
    subgraph "Visualisation"
        Grafana[Grafana<br/>Dashboards]
        Jaeger[Jaeger<br/>Trace Viewer]
    end
    
    subgraph "Alerting"
        AlertManager[Alertmanager]
        Slack[Slack]
        PagerDuty[PagerDuty]
    end
    
    App1 --> Prometheus
    App2 --> Prometheus
    App1 --> OTEL
    App2 --> OTEL
    
    Prometheus --> TSDB
    OTEL --> TraceDB
    
    TSDB --> Grafana
    TraceDB --> Jaeger
    
    Prometheus --> AlertManager
    AlertManager --> Slack
    AlertManager --> PagerDuty
```

---

## Diagramme de décision : Choix d'architecture

### Quand utiliser quel pattern ?

```mermaid
graph TD
    Start[Besoin d'une nouvelle fonctionnalité]
    Start --> Q1{Volume de données<br/>très élevé?}
    
    Q1 -->|Oui| Q2{Besoin d'audit<br/>complet?}
    Q1 -->|Non| Monolith[Architecture Monolithique]
    
    Q2 -->|Oui| EventSourcing[Event Sourcing]
    Q2 -->|Non| Q3{Reads >> Writes?}
    
    Q3 -->|Oui| CQRS[CQRS Pattern]
    Q3 -->|Non| Microservices[Microservices Standard]
    
    EventSourcing --> Q4{Besoin de performance<br/>lecture élevée?}
    Q4 -->|Oui| CQRS_ES[CQRS + Event Sourcing]
    Q4 -->|Non| EventSourcing
```

> 💡 **Conseil** : Commencez simple (monolithique) et évoluez vers des patterns plus complexes seulement si nécessaire. La complexité a un coût.

---

## Graphiques de performance

### Latence P50, P95, P99

```mermaid
graph LR
    subgraph "Latence (ms)"
        P50[P50: 10ms<br/>Médiane]
        P95[P95: 50ms<br/>95% des requêtes]
        P99[P99: 200ms<br/>99% des requêtes]
    end
    
    subgraph "Seuils"
        Target[< 20ms<br/>Cible]
        Warning[20-100ms<br/>Attention]
        Critical[> 100ms<br/>Critique]
    end
    
    P50 -->|✅| Target
    P95 -->|⚠️| Warning
    P99 -->|❌| Critical
```

**Formule de calcul** :
```
P50 = Médiane des latences
P95 = 95ème percentile
P99 = 99ème percentile
```

### Throughput (requêtes/seconde)

```mermaid
graph TB
    subgraph "Throughput par service"
        Account[Account Service<br/>5,000 req/s]
        Transaction[Transaction Service<br/>10,000 req/s]
        Risk[Risk Service<br/>1,000 req/s]
    end
    
    subgraph "Capacité totale"
        Total[Total: 16,000 req/s<br/>Capacité max: 20,000 req/s]
    end
    
    Account --> Total
    Transaction --> Total
    Risk --> Total
    
    Total -->|Utilisation: 80%| Status[✅ Système sain]
```

---

## Courbes de scalabilité

### Scalabilité horizontale

```mermaid
graph LR
    subgraph "Instances"
        I1[1 instance<br/>1,000 req/s]
        I2[2 instances<br/>2,000 req/s]
        I3[4 instances<br/>4,000 req/s]
        I4[8 instances<br/>8,000 req/s]
    end
    
    I1 -->|x2| I2
    I2 -->|x2| I3
    I3 -->|x2| I4
    
    subgraph "Efficacité"
        Linear[Scalabilité linéaire<br/>Efficacité: 100%]
    end
    
    I4 --> Linear
```

**Formule d'efficacité** :
```
Efficacité = (Throughput réel / Throughput théorique) × 100%
Throughput théorique = Throughput_1_instance × Nombre_instances
```

### Scalabilité avec saturation

```mermaid
graph TB
    subgraph "Courbe de performance"
        Zone1[Zone linéaire<br/>1-4 instances<br/>Efficacité: 95-100%]
        Zone2[Zone de saturation<br/>5-8 instances<br/>Efficacité: 80-95%]
        Zone3[Zone de dégradation<br/>9+ instances<br/>Efficacité: < 80%]
    end
    
    Zone1 -->|Ajout instances| Zone2
    Zone2 -->|Ajout instances| Zone3
    
    Zone3 -->|⚠️| Alert[Optimisation nécessaire]
```

---

## Diagrammes de décision

### Choix de l'effect system (Cats Effect vs ZIO)

```mermaid
graph TD
    Start{Choisir un<br/>Effect System}
    
    Start -->|Écosystème Typelevel| CatsEffect[Cats Effect]
    Start -->|Écosystème ZIO| ZIO[ZIO]
    
    CatsEffect -->|Avantages| CE1[Intégration Cats]
    CatsEffect -->|Avantages| CE2[Large communauté]
    CatsEffect -->|Avantages| CE3[Composabilité]
    
    ZIO -->|Avantages| Z1[API unifiée]
    ZIO -->|Avantages| Z2[Performance]
    ZIO -->|Avantages| Z3[Outils intégrés]
    
    CE1 --> Decision1[✅ Cats Effect]
    Z1 --> Decision2[✅ ZIO]
    
    Decision1 -->|Si| Condition1[Projet Typelevel existant]
    Decision2 -->|Si| Condition2[Nouveau projet]
```

### Choix de la stratégie de persistance

```mermaid
graph TD
    Start{Besoin de<br/>persistance?}
    
    Start -->|Oui| Audit{Besoin d'audit<br/>complet?}
    
    Audit -->|Oui| EventSourcing[Event Sourcing]
    Audit -->|Non| Traditional{Requêtes<br/>complexes?}
    
    Traditional -->|Oui| SQL[SQL Database<br/>PostgreSQL]
    Traditional -->|Non| NoSQL{Données<br/>non structurées?}
    
    NoSQL -->|Oui| MongoDB[MongoDB]
    NoSQL -->|Non| Cache{Besoin de<br/>cache rapide?}
    
    Cache -->|Oui| Redis[Redis]
    Cache -->|Non| SQL
    
    EventSourcing -->|Avec| CQRS[CQRS Pattern]
```

---

## Matrices de compatibilité

### Compatibilité Scala / JVM

| Scala Version | JVM 8 | JVM 11 | JVM 17 | JVM 21 |
|---------------|-------|--------|--------|--------|
| **Scala 2.13** | ✅ | ✅ | ✅ | ✅ |
| **Scala 3** | ❌ | ✅ | ✅ | ✅ |

### Matrice de performance (latence)

| Pattern | Latence P50 | Latence P99 | Throughput | Complexité |
|---------|-------------|-------------|------------|------------|
| **CQRS** | 5ms | 20ms | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ |
| **Event Sourcing** | 10ms | 50ms | ⭐⭐⭐⭐ | ⭐⭐⭐⭐⭐ |
| **Saga Pattern** | 50ms | 200ms | ⭐⭐⭐ | ⭐⭐⭐ |
| **Circuit Breaker** | 1ms | 5ms | ⭐⭐⭐⭐⭐ | ⭐ |
| **Bulkhead** | 2ms | 10ms | ⭐⭐⭐⭐⭐ | ⭐⭐ |

### Matrice de résilience

| Pattern | Disponibilité | Récupération | Isolation | Observabilité |
|---------|---------------|--------------|-----------|---------------|
| **Circuit Breaker** | ⭐⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐⭐ |
| **Bulkhead** | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐⭐ |
| **Retry** | ⭐⭐⭐ | ⭐⭐⭐⭐⭐ | ⭐⭐ | ⭐⭐⭐ |
| **Timeout** | ⭐⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐ | ⭐⭐⭐⭐ |
| **Health Check** | ⭐⭐⭐⭐ | ⭐⭐⭐⭐ | ⭐⭐ | ⭐⭐⭐⭐⭐ |

---

Ces diagrammes fournissent une visualisation claire des architectures présentées dans le livre et facilitent la compréhension des concepts complexes.

