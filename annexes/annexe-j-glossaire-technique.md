# Annexe J — Glossaire technique Scala/JVM

## Terminologie essentielle pour l'architecture bancaire avec Scala

Ce glossaire définit les termes techniques essentiels utilisés dans le développement de systèmes bancaires avec Scala et la JVM.

### Concepts Scala

#### A

**ADT (Algebraic Data Type)**
> Type de données algébrique combinant des types produits (case classes) et des types sommes (sealed traits). Exemple : `sealed trait AccountStatus; case object Active extends AccountStatus`

**Akka**
> Framework réactif pour la construction d'applications distribuées et concurrentes, utilisant le modèle d'acteurs.

**Akka Cluster**
> Extension d'Akka permettant la distribution d'acteurs sur plusieurs nœuds, avec gestion automatique de la découverte et de la tolérance aux pannes.

**Akka Persistence**
> Module Akka pour la persistance événementielle (Event Sourcing), permettant de reconstruire l'état à partir d'un journal d'événements.

**Akka Streams**
> Bibliothèque de traitement de flux réactifs basée sur Reactive Streams, permettant le traitement de données en streaming avec backpressure.

**Applicative**
> Type de classe dans Cats permettant d'appliquer une fonction dans un contexte (ex: `Option`, `Either`). Plus faible que `Monad`.

#### B

**Backpressure**
> Mécanisme permettant à un consommateur de signaler à un producteur qu'il ne peut pas traiter les données assez rapidement, évitant ainsi la surcharge mémoire.

**BigDecimal**
> Type Scala pour représenter des nombres décimaux avec précision arbitraire, essentiel pour les calculs financiers.

**Boxed Type**
> Type wrapper pour les primitives Java (ex: `java.lang.Integer` pour `int`). Scala évite souvent le boxing avec les value classes.

#### C

**Cats**
> Bibliothèque de programmation fonctionnelle pour Scala, fournissant des abstractions comme `Functor`, `Monad`, `Applicative`.

**Cats Effect**
> Bibliothèque pour la programmation fonctionnelle avec effets, fournissant `IO` pour les effets synchrones et asynchrones.

**Case Class**
> Classe Scala immuable par défaut avec méthodes `equals`, `hashCode`, `toString` et `copy` générées automatiquement.

**Cats Effect IO**
> Type de données pour représenter des effets (calculs avec effets de bord) de manière pure et composable.

**Circe**
> Bibliothèque JSON pour Scala basée sur la programmation fonctionnelle, utilisant des codecs dérivés automatiquement.

**Companion Object**
> Objet singleton associé à une classe du même nom, souvent utilisé pour les méthodes factory et les valeurs implicites.

**Composition**
> Principe de combinaison de petites fonctions pour créer des fonctions plus complexes, fondamental en programmation fonctionnelle.

**Covariance**
> Propriété d'un type générique où `List[Child]` est un sous-type de `List[Parent]` si `Child <: Parent`. Notée `+T`.

**CQRS (Command Query Responsibility Segregation)**
> Pattern architectural séparant les opérations de lecture (queries) et d'écriture (commands) dans des modèles différents.

#### D

**Doobie**
> Bibliothèque d'accès aux données pour Scala basée sur JDBC, utilisant la programmation fonctionnelle avec Cats Effect.

**Domain-Driven Design (DDD)**
> Approche de conception logicielle centrée sur le domaine métier, utilisant un langage ubiquitaire et des agrégats.

**Durabilité (ACID)**
> Propriété garantissant que les transactions validées persistent même en cas de panne système.

#### E

**Either**
> Type Scala représentant une valeur qui peut être soit `Left` (erreur) soit `Right` (succès), utilisé pour la gestion d'erreur fonctionnelle.

**Effect System**
> Système de types pour gérer les effets de bord de manière explicite et composable (ex: `IO`, `ZIO`).

**Event Sourcing**
> Pattern de persistance où l'état est reconstruit à partir d'un journal d'événements immuables.

**Exact Once Semantics**
> Garantie qu'un message est traité exactement une fois, sans duplication ni perte.

#### F

**FS2**
> Bibliothèque de streaming fonctionnel pour Scala, permettant le traitement de flux de données avec effets.

**Functor**
> Type de classe permettant d'appliquer une fonction à une valeur dans un contexte sans changer le contexte. Exemple : `List(1,2,3).map(_ * 2)`.

**Future**
> Type représentant une valeur qui sera disponible dans le futur, utilisé pour la programmation asynchrone.

#### G

**Garbage Collector (GC)**
> Mécanisme de la JVM qui libère automatiquement la mémoire non utilisée. Types : G1, ZGC, Parallel GC.

**Gatling**
> Framework de test de charge pour applications web, écrit en Scala.

**gRPC**
> Framework RPC développé par Google, utilisant Protocol Buffers pour la sérialisation.

#### H

**Higher-Kinded Type (HKT)**
> Type qui prend un autre type comme paramètre. Exemple : `F[_]` où `F` peut être `List`, `Option`, etc.

**http4s**
> Bibliothèque HTTP fonctionnelle pour Scala, basée sur Cats Effect.

**HList (Heterogeneous List)**
> Liste contenant des éléments de types différents, utilisée dans Shapeless pour la programmation générique.

#### I

**Idempotence**
> Propriété d'une opération qui peut être appliquée plusieurs fois sans changer le résultat au-delà de la première application.

**Immutability**
> Propriété d'un objet dont l'état ne peut pas être modifié après sa création. Fondamental en programmation fonctionnelle.

**Implicit**
> Mécanisme Scala permettant au compilateur de résoudre automatiquement des paramètres ou conversions de types.

**Invariant**
> Propriété d'un type générique où `List[Child]` n'est ni sous-type ni super-type de `List[Parent]`. Notée `T` sans `+` ou `-`.

**IO Monad**
> Type de données dans Cats Effect représentant un calcul avec effets de bord, évalué de manière paresseuse.

#### J

**JAR (Java Archive)**
> Format d'archive pour les classes Java et les ressources, utilisé pour distribuer des applications.

**JIT (Just-In-Time) Compilation**
> Compilation à la volée du bytecode Java en code machine natif pendant l'exécution pour optimiser les performances.

**JVM (Java Virtual Machine)**
> Machine virtuelle exécutant le bytecode Java/Scala, gérant la mémoire, le garbage collection et l'exécution.

**JVM Tuning**
> Optimisation des paramètres de la JVM (heap size, GC, etc.) pour améliorer les performances d'une application.

#### K

**Kafka**
> Plateforme de streaming distribuée utilisée pour la messagerie asynchrone et le traitement de flux de données.

**Kafka Streams**
> Bibliothèque pour le traitement de flux de données en temps réel avec Kafka, permettant des opérations comme `map`, `filter`, `join`.

**Kleisli**
> Fonction de type `A => F[B]` où `F` est un effet. Permet la composition de fonctions avec effets.

#### L

**Lazy Evaluation**
> Évaluation paresseuse où une expression n'est calculée que lorsque sa valeur est nécessaire.

**Ledger**
> Registre immuable et append-only pour enregistrer toutes les transactions financières.

**Lift**
> Opération transformant une valeur `A` en un contexte `F[A]`. Exemple : `Option.lift(f)` transforme `f: A => B` en `Option[A] => Option[B]`.

#### M

**Macro**
> Mécanisme Scala permettant la génération de code à la compilation, utilisé par des bibliothèques comme Circe pour la dérivation automatique.

**Monad**
> Type de classe permettant de chaîner des opérations dans un contexte, avec `flatMap` pour la composition.

**Monoid**
> Structure algébrique avec une opération associative et un élément neutre. Exemple : addition avec 0, concaténation avec chaîne vide.

**Monix**
> Bibliothèque réactive pour Scala fournissant `Observable` pour le streaming de données avec backpressure.

**MUnit**
> Framework de test moderne pour Scala, remplaçant ScalaTest dans certains contextes.

#### N

**Newtype**
> Bibliothèque permettant de créer des types wrapper sans overhead runtime, utilisée pour éviter les primitifs.

**Non-blocking**
> Opération qui ne bloque pas le thread d'exécution, utilisant des callbacks ou des futures.

#### O

**Option**
> Type Scala représentant une valeur optionnelle, soit `Some(value)` soit `None`. Alternative à `null`.

**Orphan Instance**
> Instance de type classe définie en dehors du companion object du type, souvent dans un objet séparé.

#### P

**Pattern Matching**
> Mécanisme Scala permettant de déstructurer des valeurs et de faire correspondre des patterns, plus puissant que `switch` en Java.

**Persistence Query**
> Module Akka permettant d'interroger les événements persistés, utilisé dans Event Sourcing.

**Polymorphisme**
> Capacité d'un type à prendre plusieurs formes. Scala supporte le polymorphisme paramétrique (génériques) et ad-hoc (type classes).

**Predef**
> Objet Scala préchargé contenant des définitions communes comme `println`, `assert`, et des conversions implicites.

**Projection**
> Opération de transformation d'un type vers un autre, souvent utilisée avec les types dépendants.

#### R

**Reactive Streams**
> Spécification pour le streaming asynchrone avec backpressure, implémentée par Akka Streams, Monix, etc.

**Refined Types**
> Bibliothèque permettant de créer des types raffinés avec des prédicats validés à la compilation.

**Referential Transparency**
> Propriété d'une expression qui peut être remplacée par sa valeur sans changer le comportement du programme.

**Resource**
> Type dans Cats Effect pour gérer des ressources avec garantie de libération, similaire à `try-with-resources` en Java.

#### S

**sbt (Scala Build Tool)**
> Outil de build pour Scala, utilisant un DSL Scala pour définir les projets et dépendances.

**ScalaCheck**
> Bibliothèque de property-based testing, générant automatiquement des données de test.

**ScalaTest**
> Framework de test populaire pour Scala avec plusieurs styles de tests (FlatSpec, FunSpec, etc.).

**Sealed Trait**
> Trait dont toutes les implémentations doivent être dans le même fichier, permettant un pattern matching exhaustif.

**Shapeless**
> Bibliothèque pour la programmation générique en Scala, utilisant les HList et les types dépendants.

**Sharding**
> Technique de partitionnement des données ou des acteurs sur plusieurs nœuds pour la scalabilité.

**Slick**
> ORM fonctionnel pour Scala, permettant des requêtes typesafe avec génération de SQL.

**Stream**
> Séquence de données pouvant être traitées de manière paresseuse et potentiellement infinie.

**Structural Types**
> Types définis par leur structure (méthodes) plutôt que par leur nom, utilisant la réflexion.

#### T

**Tagless Final**
> Style de programmation où les effets sont abstraits via des type classes plutôt que des types concrets comme `IO`.

**Tail Recursion**
> Récursion où l'appel récursif est la dernière opération, optimisée par le compilateur Scala en boucle.

**Trait**
> Construct Scala similaire à une interface Java mais pouvant contenir des implémentations de méthodes.

**Try**
> Type Scala représentant un calcul qui peut échouer, soit `Success(value)` soit `Failure(exception)`.

**Type Class**
> Pattern permettant d'ajouter des comportements à des types existants sans modifier leur définition (ad-hoc polymorphism).

**Type Erasure**
> Processus de la JVM où les informations de type générique sont effacées à l'exécution, limitant le pattern matching sur les génériques.

**Type Inference**
> Capacité du compilateur Scala à déduire automatiquement les types sans annotation explicite.

#### U

**Unapply**
> Méthode permettant l'extraction de valeurs dans le pattern matching, définie dans le companion object.

**UnapplySeq**
> Variante d'`unapply` permettant d'extraire une séquence de valeurs de longueur variable.

**Unit**
> Type Scala équivalent à `void` en Java, représentant l'absence de valeur significative.

#### V

**Value Class**
> Classe wrapper pour éviter l'allocation d'objets à l'exécution, utilisée pour les types wrapper comme `Meter`, `Kilogram`.

**Variance**
> Relation entre types génériques. Scala supporte la covariance (`+`), la contravariance (`-`) et l'invariance.

#### W

**Wartremover**
> Plugin Scala détectant les patterns de code problématiques ou non idiomatiques.

**Wildcard Type**
> Type générique utilisant `_` comme placeholder, ex: `List[_]` pour `List[Any]`.

#### Z

**ZIO**
> Bibliothèque pour la programmation asynchrone et concurrente en Scala, fournissant des effets typés avec gestion d'erreur intégrée.

**ZIO Streams**
> Module ZIO pour le traitement de flux de données avec effets typés.

### Concepts JVM

#### Garbage Collection

**G1 GC (Garbage First)**
> Garbage collector conçu pour les applications avec de grandes heaps, minimisant les pauses avec des objectifs de latence configurables.

**ZGC (Z Garbage Collector)**
> Garbage collector à faible latence capable de gérer des heaps de plusieurs téraoctets avec des pauses inférieures à 10ms.

**Parallel GC**
> Garbage collector utilisant plusieurs threads pour le nettoyage, optimisé pour le débit plutôt que la latence.

**CMS (Concurrent Mark Sweep)**
> Garbage collector concurrent maintenant des pauses courtes, déprécié depuis Java 9.

#### Performance JVM

**JIT Compilation**
> Compilation Just-In-Time transformant le bytecode en code machine natif pendant l'exécution pour optimiser les performances.

**JFR (Java Flight Recorder)**
> Outil de profiling intégré à la JVM permettant d'enregistrer des événements détaillés avec un overhead minimal.

**JMH (Java Microbenchmark Harness)**
> Framework pour créer des micro-benchmarks fiables, éliminant les pièges de mesure de performance.

**Async Profiler**
> Outil de profiling externe permettant l'analyse des performances CPU et mémoire sans instrumentation du code.

#### Sécurité JVM

**ClassLoader**
> Mécanisme de la JVM chargeant les classes depuis différents emplacements, permettant l'isolation et la sécurité.

**Security Manager**
> Composant de la JVM contrôlant les permissions d'accès aux ressources, déprécié depuis Java 17.

**Bytecode Verification**
> Processus vérifiant la validité du bytecode avant l'exécution pour garantir la sécurité de la JVM.

### Concepts généraux d'architecture

#### A

**API Gateway**
> Point d'entrée unique qui route les requêtes vers les microservices appropriés, gérant l'authentification, le rate limiting et le load balancing.

**Aggregate (DDD)**
> En Domain-Driven Design, une agrégation d'entités et de value objects avec une frontière de cohérence. Les agrégats garantissent l'intégrité des données.

**Asynchronous**
> Opération qui ne bloque pas le thread d'exécution, permettant la concurrence et améliorant le débit.

#### B

**Bounded Context (DDD)**
> En Domain-Driven Design, une frontière explicite où un modèle de domaine particulier s'applique. Différents contextes peuvent avoir des modèles différents pour le même concept.

**Broker (Kafka)**
> Dans Kafka, un serveur qui stocke et distribue les messages. Un cluster Kafka contient plusieurs brokers pour la redondance.

**Bulkhead Pattern**
> Pattern d'isolation des ressources pour éviter qu'un problème dans une partie du système ne se propage à d'autres parties.

#### C

**Circuit Breaker**
> Pattern qui interrompt les appels à un service défaillant pour éviter les cascades d'erreurs, permettant au système de récupérer.

**Consistency**
> Dans les systèmes distribués, garantie que tous les nœuds voient les mêmes données. Différents niveaux : forte, éventuelle, causale.

**Consumer (Kafka)**
> Dans Kafka, une application qui lit les messages depuis les topics. Les consumers peuvent être organisés en groupes pour le parallélisme.

#### D

**Data Drift**
> Changement dans la distribution des données d'entrée d'un modèle ML au fil du temps, nécessitant une réévaluation et un retraining.

**DeFi (Decentralized Finance)**
> Services financiers construits sur des blockchains, permettant des transactions sans intermédiaires traditionnels.

**Docker**
> Plateforme de conteneurisation pour empaqueter et déployer des applications de manière portable et isolée.

#### E

**Exactly-Once Semantics**
> Garantie qu'un message est traité exactement une fois, sans duplication ni perte. Difficile à garantir dans les systèmes distribués.

#### F

**Feature Engineering**
> Processus de création de features à partir de données brutes pour le Machine Learning, transformant les données en représentations utiles.

**Fault Tolerance**
> Capacité d'un système à continuer de fonctionner malgré les défaillances de composants individuels.

#### G

**Guaranteed Delivery**
> Garantie qu'un message sera livré, même en cas de défaillance temporaire du système.

#### H

**Hot Standby**
> Système de secours prêt à prendre le relais immédiatement en cas de défaillance du système principal.

**HTTP/2**
> Version améliorée du protocole HTTP avec multiplexage, compression d'en-têtes et push de serveur.

#### I

**Isolation Forest**
> Algorithme ML pour détecter les anomalies en identifiant les points isolés dans l'espace des features.

#### K

**Kubernetes**
> Orchestrateur de conteneurs pour automatiser le déploiement, le scaling et la gestion des applications conteneurisées.

#### L

**Latency**
> Temps de réponse d'un système, mesuré en millisecondes. Critique pour les systèmes bancaires en temps réel.

**Load Balancing**
> Distribution de la charge entre plusieurs serveurs pour améliorer les performances et la disponibilité.

#### M

**Microservices**
> Architecture où une application est composée de services indépendants, chacun gérant un domaine fonctionnel spécifique.

**MLOps**
> Pratiques DevOps appliquées au Machine Learning : versioning des modèles, déploiement automatisé, monitoring.

**Model Registry**
> Système de gestion des versions de modèles ML, permettant le tracking, le versioning et la gouvernance.

**Monolith**
> Application monolithique où tous les composants sont dans un seul déploiement, opposé à l'architecture microservices.

#### N

**NoSQL**
> Bases de données non relationnelles pour gérer de grandes quantités de données non structurées ou semi-structurées.

#### O

**Observability**
> Capacité à comprendre l'état interne d'un système à partir de ses sorties : logs, métriques, traces.

**Open Banking**
> Initiative permettant aux clients de partager leurs données bancaires via des APIs sécurisées, réglementée par PSD2.

**Orchestration**
> Coordination de plusieurs services pour accomplir une tâche complexe, souvent utilisée dans les workflows distribués.

#### P

**Partition (Kafka)**
> Dans Kafka, division d'un topic pour permettre le parallélisme. Chaque partition est ordonnée et répliquée.

**Producer (Kafka)**
> Dans Kafka, une application qui écrit des messages dans les topics. Les producers peuvent spécifier la partition ou laisser Kafka décider.

**Prometheus**
> Système de monitoring et d'alerte open source, collectant des métriques temporelles et permettant des requêtes puissantes.

#### Q

**Quorum**
> Nombre minimum de réplicas nécessaires pour une opération dans un système distribué, garantissant la cohérence.

#### R

**Rate Limiting**
> Contrôle du nombre de requêtes qu'un client peut faire dans une période donnée, protégeant contre la surcharge.

**Reactive**
> Système qui répond aux événements de manière asynchrone et non bloquante, suivant les principes réactifs.

**Replication**
> Copie des données sur plusieurs nœuds pour la disponibilité et la tolérance aux pannes.

**Resilience**
> Capacité d'un système à récupérer rapidement après une défaillance et à maintenir ses fonctionnalités essentielles.

#### S

**Scalability**
> Capacité d'un système à gérer une charge croissante en ajoutant des ressources (scalabilité horizontale) ou en améliorant les ressources existantes (scalabilité verticale).

**Schema Registry**
> Registre centralisé pour les schémas de données dans Kafka, permettant l'évolution des schémas et la compatibilité.

**Service Mesh**
> Infrastructure dédiée à la gestion de la communication entre services : routage, sécurité, observabilité.

**SHAP Values**
> Valeurs expliquant la contribution de chaque feature à une prédiction ML, important pour l'explicabilité des modèles.

**Streaming**
> Traitement continu de données en temps réel, opposé au traitement par batch.

#### T

**Topic (Kafka)**
> Dans Kafka, catégorie ou flux de messages. Les topics sont partitionnés et répliqués pour la scalabilité et la disponibilité.

**Transaction**
> Opération atomique qui garantit la cohérence des données, soit toutes les opérations réussissent, soit aucune.

**Type Safety**
> Garantie au niveau du type que certaines erreurs ne peuvent pas se produire, fournie par le système de types de Scala.

#### U

**Uptime**
> Temps pendant lequel un système est disponible, généralement exprimé en pourcentage (ex: 99.9% uptime).

#### V

**Value Object (DDD)**
> En Domain-Driven Design, objet immuable défini uniquement par ses attributs, sans identité propre.

**VaR (Value at Risk)**
> Mesure statistique du risque de perte d'un portefeuille sur un horizon donné avec un niveau de confiance spécifié.

**Versioning**
> Gestion des versions d'APIs ou de modèles pour maintenir la compatibilité tout en permettant l'évolution.

#### W

**Watermark**
> Dans le streaming, marqueur temporel pour gérer les données tardives et déclencher les calculs de fenêtres.

**WebSocket**
> Protocole de communication bidirectionnelle pour les applications temps réel, permettant la communication push.

#### X

**XSS (Cross-Site Scripting)**
> Vulnérabilité de sécurité où du code malveillant est injecté dans une page web et exécuté dans le navigateur d'un utilisateur.

#### Y

**YAML**
> Format de sérialisation de données lisible par l'homme, utilisé pour la configuration (Kubernetes, Docker Compose, etc.).

#### Z

**Zero-Downtime Deployment**
> Déploiement sans interruption de service, utilisant des techniques comme le blue-green deployment ou le rolling update.

**Zookeeper**
> Service de coordination distribué utilisé par Kafka pour la gestion des métadonnées et la coordination des brokers.

---

Ce glossaire couvre les termes essentiels pour comprendre et développer des systèmes bancaires avec Scala et la JVM.

