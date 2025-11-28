# Annexe N — Bibliographie et ressources d'apprentissage

## Références essentielles pour approfondir Scala et l'architecture bancaire

Cette annexe liste les ressources les plus importantes pour approfondir les concepts présentés dans ce livre.

### Livres sur Scala

#### Programmation fonctionnelle et Scala

1. **"Functional Programming in Scala"** par Paul Chiusano et Rúnar Bjarnason
   - Fondations de la programmation fonctionnelle
   - Monades, applicatives, traversables
   - Éditeur: Manning Publications

2. **"Scala with Cats"** par Noel Welsh et Dave Gurnell
   - Introduction complète à la bibliothèque Cats
   - Type classes et effets fonctionnels
   - Disponible gratuitement en ligne: https://www.scalawithcats.com/

3. **"Programming Scala"** par Dean Wampler et Alex Payne
   - Guide complet du langage Scala
   - Patterns et pratiques idiomatiques
   - Éditeur: O'Reilly Media

4. **"Scala: The Reactive Programming Language"** par Martin Odersky
   - Par le créateur de Scala
   - Concepts fondamentaux et design du langage

#### Architecture et systèmes distribués

5. **"Reactive Design Patterns"** par Roland Kuhn
   - Patterns réactifs avec Akka
   - Résilience et scalabilité
   - Éditeur: Manning Publications

6. **"Building Microservices"** par Sam Newman
   - Architecture microservices
   - Patterns et anti-patterns
   - Applicable à Scala avec Akka/http4s

7. **"Domain-Driven Design"** par Eric Evans
   - DDD appliqué aux systèmes complexes
   - Langage ubiquitaire et agrégats
   - Fondamental pour la modélisation bancaire

### Livres sur la finance et les systèmes bancaires

8. **"Banking Technology Handbook"** par Jessica Keyes
   - Technologies bancaires modernes
   - Architecture des systèmes financiers

9. **"The Banker's Handbook on Risk Management"** par John C. Hull
   - Gestion des risques financiers
   - Modèles de calcul de risque

10. **"Payment Systems in the U.S."** par Carol Coye Benson et Scott Loftesness
    - Systèmes de paiement
    - Standards et réglementations

### Documentation officielle

#### Scala et écosystème

- **Documentation Scala**: https://docs.scala-lang.org/
- **Scala School (Twitter)**: https://twitter.github.io/scala_school/
- **Scala Exercises**: https://www.scala-exercises.org/

#### Bibliothèques principales

- **Cats**: https://typelevel.org/cats/
- **Cats Effect**: https://typelevel.org/cats-effect/
- **Akka**: https://akka.io/docs/
- **http4s**: https://http4s.org/
- **Doobie**: https://tpolecat.github.io/doobie/
- **FS2**: https://fs2.io/
- **ZIO**: https://zio.dev/

#### Outils et frameworks

- **sbt**: https://www.scala-sbt.org/
- **ScalaTest**: https://www.scalatest.org/
- **Gatling**: https://gatling.io/
- **Spark**: https://spark.apache.org/

### Articles et blogs techniques

#### Blogs de référence

11. **Typelevel Blog**: https://typelevel.org/blog/
    - Articles sur Cats, Cats Effect, http4s
    - Best practices et patterns

12. **47 Degrees Blog**: https://www.47deg.com/blog/
    - Articles sur Scala, FP, architecture
    - Études de cas réels

13. **Lightbend Blog**: https://www.lightbend.com/blog
    - Akka, Scala, systèmes réactifs
    - Performance et scalabilité

#### Articles spécifiques

14. **"The Neophyte's Guide to Scala"** par Daniel Westheide
    - Série d'articles pour débutants
    - Disponible en ligne gratuitement

15. **"Effective Scala"** (Twitter)
    - Guide des bonnes pratiques Scala
    - https://twitter.github.io/effectivescala/

### Ressources vidéo

#### Cours en ligne

16. **Coursera - Functional Programming in Scala**
    - Par Martin Odersky
    - Fondations de la programmation fonctionnelle

17. **Rock the JVM - Scala Courses**
    - Cours complets sur Scala
    - https://rockthejvm.com/

18. **Typelevel Courses**
    - Cours sur Cats, Cats Effect, http4s
    - Programmation fonctionnelle avancée

#### Conférences

19. **Scala Days**
    - Conférence annuelle principale
    - Vidéos disponibles en ligne

20. **Typelevel Summit**
    - Conférence sur l'écosystème Typelevel
    - Talks techniques approfondis

### Standards et réglementations

#### PSD2

- **Directive PSD2**: https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:32015L2366
- **Guidelines EBA**: https://www.eba.europa.eu/regulation-and-policy/payment-services-and-electronic-money

#### Basel III

- **Accord de Bâle III**: https://www.bis.org/bcbs/basel3.htm
- **Calcul des ratios de capital**: Documentation BIS

#### GDPR

- **Règlement GDPR**: https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:32016R0679
- **Guide CNIL**: https://www.cnil.fr/fr/rgpd-de-quoi-parle-t-on

### Outils de développement

#### IDE et éditeurs

- **IntelliJ IDEA** avec plugin Scala
- **Metals** (LSP pour VS Code, Vim, etc.)
- **sbt**: Build tool officiel

#### Outils de profiling

- **JProfiler**: Profiling JVM
- **VisualVM**: Outil gratuit de monitoring
- **async-profiler**: Profiling async
- **JFR (Java Flight Recorder)**: Intégré à la JVM

#### Outils de test

- **ScalaTest**: Framework de test
- **ScalaCheck**: Property-based testing
- **Gatling**: Tests de charge
- **TestContainers**: Tests d'intégration

### Communautés et forums

#### Forums en ligne

21. **Scala Users Mailing List**: https://groups.google.com/forum/#!forum/scala-user
22. **Stack Overflow - Scala Tag**: https://stackoverflow.com/questions/tagged/scala
23. **Reddit r/scala**: https://www.reddit.com/r/scala/
24. **Discord Scala**: Serveur Discord de la communauté

#### Meetups

- Rechercher les meetups Scala locaux
- Scala User Groups dans les grandes villes
- Typelevel meetups

### Ressources spécifiques aux systèmes bancaires

#### Architecture

25. **"Building Event-Driven Microservices"** par Adam Bellemare
    - Event sourcing et CQRS
    - Applicable aux systèmes bancaires

26. **"Designing Data-Intensive Applications"** par Martin Kleppmann
    - Architecture des systèmes de données
    - Réplication, partitionnement, transactions

#### Sécurité

27. **OWASP Top 10**: https://owasp.org/www-project-top-ten/
28. **NIST Cybersecurity Framework**: https://www.nist.gov/cyberframework

### Ressources pour approfondir

#### Programmation fonctionnelle avancée

- **"Category Theory for Programmers"** par Bartosz Milewski
- **"Learn You a Haskell"** (applicable à Scala)
- **Papers on Functional Programming**: https://www.cs.cmu.edu/~rwh/pfpl.html

#### Performance et optimisation

- **"Java Performance"** par Scott Oaks
- **"Optimizing Java"** par Benjamin J. Evans
- Articles sur l'optimisation JVM

### Checklist de ressources essentielles

#### Pour débuter avec Scala
- [ ] Documentation officielle Scala
- [ ] "Scala with Cats" (gratuit en ligne)
- [ ] Coursera - Functional Programming in Scala
- [ ] Typelevel Blog

#### Pour l'architecture bancaire
- [ ] "Domain-Driven Design" (Eric Evans)
- [ ] "Building Microservices" (Sam Newman)
- [ ] Documentation PSD2 et GDPR
- [ ] Standards de sécurité OWASP

#### Pour la production
- [ ] Documentation Akka
- [ ] Documentation Cats Effect
- [ ] Guide de troubleshooting JVM
- [ ] Best practices de monitoring

### Ressources en français

#### Livres traduits

- "Programmation fonctionnelle en Scala" (traduction disponible)
- "Design Driven par le Domaine" (Eric Evans)

#### Communautés francophones

- **Scala France**: Communauté française Scala
- **Meetups Scala Paris**: Rencontres régulières
- **Blogs techniques français**: Articles sur Scala

### Cours en ligne (complément)

#### Cours Scala
- **Coursera - Functional Programming in Scala** : Par Martin Odersky
- **Udemy - Scala & Functional Programming** : Divers instructeurs
- **Pluralsight - Scala Fundamentals** : Cours variés

#### Cours Architecture
- **Coursera - Cloud Computing** : Spécialisations diverses
- **edX - Microservices Architecture** : Cours variés
- **Udacity - Cloud DevOps** : Nanodegree program

#### Cours Machine Learning
- **Coursera - Machine Learning** : Par Andrew Ng
- **Fast.ai** : Deep Learning courses
- **Kaggle Learn** : https://www.kaggle.com/learn

### Certifications

#### Certifications Techniques
- **Lightbend Scala Certification**
- **Databricks Spark Certification**
- **Confluent Kafka Certification**
- **Kubernetes Certifications (CKA, CKAD)**

#### Certifications Finance
- **FRM (Financial Risk Manager)**
- **CFA (Chartered Financial Analyst)**
- **PRM (Professional Risk Manager)**

### Projets open source à étudier

#### Projets Scala
- **Akka** : https://github.com/akka/akka
- **Cats** : https://github.com/typelevel/cats
- **Cats Effect** : https://github.com/typelevel/cats-effect
- **ZIO** : https://github.com/zio/zio

#### Projets Finance
- **QuantLib** : https://www.quantlib.org/
- **TA-Lib** : https://ta-lib.org/
- **OpenGamma** : https://www.opengamma.com/

### Conférences

#### Conférences Scala
- **Scala Days** : https://www.scaladays.org/
- **Scala World** : https://scala.world/
- **Scala eXchange** : https://skillsmatter.com/conferences

#### Conférences Finance Tech
- **Quant Conference** : Divers événements
- **FinTech Conferences** : Événements régionaux
- **Risk Management Conferences** : Événements spécialisés

### Pratique et projets

#### Projets d'entraînement
- Construire un système de trading simple
- Implémenter un moteur de matching d'ordres
- Créer un système de détection de fraude
- Développer une API Open Banking

#### Contributions open source
- Contribuer à des projets Scala
- Améliorer la documentation
- Créer des bibliothèques utilitaires

### Mise à jour continue

Les technologies évoluent rapidement. Pour rester à jour :

1. **Suivre les releases** des bibliothèques principales
2. **Lire les changelogs** des nouvelles versions
3. **Participer aux conférences** (Scala Days, Typelevel Summit)
4. **Rejoindre les communautés** en ligne
5. **Contribuer aux projets open source**

Cette bibliographie fournit une base solide pour approfondir tous les aspects de l'architecture bancaire avec Scala.

