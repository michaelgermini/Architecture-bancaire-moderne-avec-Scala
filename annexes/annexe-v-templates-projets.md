# Annexe V — Templates de projets

## Templates prêts à l'emploi pour démarrer rapidement

Cette annexe fournit des templates complets et fonctionnels pour créer rapidement des projets bancaires avec Scala. Chaque template inclut une configuration complète, des exemples de code et des instructions de déploiement.

> 💡 **Conseil** : Utilisez ces templates comme point de départ et adaptez-les selon vos besoins spécifiques.

---

## Template 1 : Microservice bancaire de base avec sbt

### Structure du projet

```
microservice-bancaire/
├── build.sbt
├── project/
│   ├── build.properties
│   └── plugins.sbt
├── src/
│   ├── main/
│   │   ├── scala/
│   │   │   └── com/bank/
│   │   │       ├── Main.scala
│   │   │       ├── config/
│   │   │       │   └── AppConfig.scala
│   │   │       ├── domain/
│   │   │       │   └── Account.scala
│   │   │       ├── repository/
│   │   │       │   └── AccountRepository.scala
│   │   │       ├── service/
│   │   │       │   └── AccountService.scala
│   │   │       └── http/
│   │   │           └── AccountRoutes.scala
│   │   └── resources/
│   │       ├── application.conf
│   │       └── logback.xml
│   └── test/
│       └── scala/
│           └── com/bank/
│               └── AccountServiceTest.scala
├── docker/
│   └── Dockerfile
└── README.md
```

### build.sbt

```scala
ThisBuild / scalaVersion := "2.13.12"
ThisBuild / organization := "com.bank"
ThisBuild / version := "1.0.0-SNAPSHOT"

lazy val root = (project in file("."))
  .settings(
    name := "microservice-bancaire",
    
    libraryDependencies ++= Seq(
      // HTTP Server
      "org.http4s" %% "http4s-ember-server" % "0.23.18",
      "org.http4s" %% "http4s-dsl" % "0.23.18",
      "org.http4s" %% "http4s-circe" % "0.23.18",
      
      // JSON
      "io.circe" %% "circe-core" % "0.14.5",
      "io.circe" %% "circe-generic" % "0.14.5",
      "io.circe" %% "circe-parser" % "0.14.5",
      
      // Database
      "org.tpolecat" %% "doobie-core" % "1.0.0-RC2",
      "org.tpolecat" %% "doobie-postgres" % "1.0.0-RC2",
      "org.tpolecat" %% "doobie-hikari" % "1.0.0-RC2",
      
      // Effects
      "org.typelevel" %% "cats-effect" % "3.5.0",
      
      // Config
      "com.github.pureconfig" %% "pureconfig" % "0.17.4",
      "com.github.pureconfig" %% "pureconfig-cats-effect" % "0.17.4",
      
      // Logging
      "org.typelevel" %% "log4cats-slf4j" % "2.6.0",
      "ch.qos.logback" % "logback-classic" % "1.4.11",
      
      // Metrics
      "org.http4s" %% "http4s-prometheus-metrics" % "0.23.18",
      
      // Tests
      "org.scalameta" %% "munit" % "0.7.29" % Test,
      "org.typelevel" %% "munit-cats-effect-3" % "1.0.7" % Test,
      "com.dimafeng" %% "testcontainers-scala-postgresql" % "0.40.12" % Test
    ),
    
    // Plugins
    addCompilerPlugin("org.typelevel" % "kind-projector" % "0.13.2" cross CrossVersion.full)
  )
```

### project/plugins.sbt

```scala
addSbtPlugin("com.github.sbt" % "sbt-native-packager" % "1.9.16")
addSbtPlugin("org.scalameta" % "sbt-scalafmt" % "2.5.0")
addSbtPlugin("com.timushev.sbt" % "sbt-updates" % "0.6.3")
addSbtPlugin("org.scoverage" % "sbt-scoverage" % "2.0.7")
```

### src/main/scala/com/bank/Main.scala

```scala
package com.bank

import cats.effect.{IO, IOApp}
import org.http4s.ember.server.EmberServerBuilder
import com.comcast.ip4s.*
import com.bank.http.AccountRoutes
import com.bank.config.AppConfig

object Main extends IOApp.Simple {
  def run: IO[Unit] = {
    for {
      config <- AppConfig.load[IO]
      routes = AccountRoutes.routes[IO]
      _ <- EmberServerBuilder.default[IO]
        .withHost(host"0.0.0.0")
        .withPort(port"8080")
        .withHttpApp(routes)
        .build
        .useForever
    } yield ()
  }
}
```

### src/main/resources/application.conf

```hocon
app {
  name = "microservice-bancaire"
  version = "1.0.0"
  
  server {
    host = "0.0.0.0"
    port = 8080
  }
  
  database {
    url = "jdbc:postgresql://localhost:5432/bank"
    user = "bank_user"
    password = "bank_password"
    pool-size = 10
  }
  
  logging {
    level = "INFO"
  }
}
```

---

## Template 2 : Microservice avec Docker Compose

### docker-compose.yml

```yaml
version: '3.8'

services:
  postgres:
    image: postgres:15-alpine
    environment:
      POSTGRES_DB: bank
      POSTGRES_USER: bank_user
      POSTGRES_PASSWORD: bank_password
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U bank_user"]
      interval: 10s
      timeout: 5s
      retries: 5

  microservice:
    build:
      context: .
      dockerfile: docker/Dockerfile
    ports:
      - "8080:8080"
    environment:
      - DB_URL=jdbc:postgresql://postgres:5432/bank
      - DB_USER=bank_user
      - DB_PASSWORD=bank_password
    depends_on:
      postgres:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:8080/health"]
      interval: 30s
      timeout: 10s
      retries: 3

  prometheus:
    image: prom/prometheus:latest
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml
      - prometheus_data:/prometheus

  grafana:
    image: grafana/grafana:latest
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=admin
    volumes:
      - grafana_data:/var/lib/grafana

volumes:
  postgres_data:
  prometheus_data:
  grafana_data:
```

### docker/Dockerfile

```dockerfile
FROM eclipse-temurin:17-jre-alpine

WORKDIR /app

# Copier l'application
COPY target/universal/stage/bin/microservice-bancaire /app/bin/
COPY target/universal/stage/lib /app/lib/

# Exposer le port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=10s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://localhost:8080/health || exit 1

# Lancer l'application
ENTRYPOINT ["/app/bin/microservice-bancaire"]
```

---

## Template 3 : Déploiement Kubernetes

### k8s/deployment.yaml

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: microservice-bancaire
  labels:
    app: microservice-bancaire
spec:
  replicas: 3
  selector:
    matchLabels:
      app: microservice-bancaire
  template:
    metadata:
      labels:
        app: microservice-bancaire
    spec:
      containers:
      - name: microservice
        image: bank/microservice-bancaire:1.0.0
        ports:
        - containerPort: 8080
        env:
        - name: DB_URL
          valueFrom:
            secretKeyRef:
              name: db-credentials
              key: url
        - name: DB_USER
          valueFrom:
            secretKeyRef:
              name: db-credentials
              key: user
        - name: DB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: db-credentials
              key: password
        resources:
          requests:
            memory: "512Mi"
            cpu: "500m"
          limits:
            memory: "1Gi"
            cpu: "1000m"
        livenessProbe:
          httpGet:
            path: /health/liveness
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
        readinessProbe:
          httpGet:
            path: /health/readiness
            port: 8080
          initialDelaySeconds: 5
          periodSeconds: 5
---
apiVersion: v1
kind: Service
metadata:
  name: microservice-bancaire
spec:
  selector:
    app: microservice-bancaire
  ports:
  - port: 80
    targetPort: 8080
  type: LoadBalancer
---
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: microservice-bancaire-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: microservice-bancaire
  minReplicas: 3
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
  - type: Resource
    resource:
      name: memory
      target:
        type: Utilization
        averageUtilization: 80
```

### k8s/ingress.yaml

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: microservice-bancaire-ingress
  annotations:
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
spec:
  ingressClassName: nginx
  tls:
  - hosts:
    - api.bank.example.com
    secretName: microservice-bancaire-tls
  rules:
  - host: api.bank.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: microservice-bancaire
            port:
              number: 80
```

---

## Template 4 : CI/CD avec GitHub Actions

### .github/workflows/ci.yml

```yaml
name: CI

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main ]

jobs:
  test:
    runs-on: ubuntu-latest
    
    services:
      postgres:
        image: postgres:15-alpine
        env:
          POSTGRES_DB: bank_test
          POSTGRES_USER: test_user
          POSTGRES_PASSWORD: test_password
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
        ports:
          - 5432:5432
    
    steps:
    - uses: actions/checkout@v3
    
    - name: Set up JDK 17
      uses: actions/setup-java@v3
      with:
        java-version: '17'
        distribution: 'temurin'
    
    - name: Cache sbt dependencies
      uses: actions/cache@v3
      with:
        path: |
          ~/.sbt
          ~/.ivy2/cache
        key: ${{ runner.os }}-sbt-${{ hashFiles('**/*.sbt') }}
    
    - name: Run tests
      run: sbt test
    
    - name: Generate coverage report
      run: sbt coverage test coverageReport
    
    - name: Upload coverage to Codecov
      uses: codecov/codecov-action@v3
      with:
        files: target/scala-2.13/scoverage-report/scoverage.xml

  build:
    needs: test
    runs-on: ubuntu-latest
    
    steps:
    - uses: actions/checkout@v3
    
    - name: Set up JDK 17
      uses: actions/setup-java@v3
      with:
        java-version: '17'
        distribution: 'temurin'
    
    - name: Build application
      run: sbt universal:packageBin
    
    - name: Build Docker image
      run: |
        docker build -t bank/microservice-bancaire:${{ github.sha }} -f docker/Dockerfile .
        docker tag bank/microservice-bancaire:${{ github.sha }} bank/microservice-bancaire:latest
    
    - name: Push to registry
      if: github.event_name == 'push'
      run: |
        echo "${{ secrets.DOCKER_PASSWORD }}" | docker login -u "${{ secrets.DOCKER_USERNAME }}" --password-stdin
        docker push bank/microservice-bancaire:${{ github.sha }}
        docker push bank/microservice-bancaire:latest

  deploy:
    needs: build
    if: github.ref == 'refs/heads/main'
    runs-on: ubuntu-latest
    
    steps:
    - uses: actions/checkout@v3
    
    - name: Deploy to Kubernetes
      uses: azure/k8s-deploy@v4
      with:
        manifests: |
          k8s/deployment.yaml
          k8s/service.yaml
          k8s/ingress.yaml
        images: |
          bank/microservice-bancaire:${{ github.sha }}
        kubectl-version: 'latest'
```

---

## Utilisation des templates

### 1. Créer un nouveau projet depuis le template

```bash
# Cloner le template
git clone <template-repo> mon-projet-bancaire
cd mon-projet-bancaire

# Personnaliser la configuration
# Modifier build.sbt, application.conf, etc.

# Lancer les tests
sbt test

# Démarrer avec Docker Compose
docker-compose up -d

# Déployer sur Kubernetes
kubectl apply -f k8s/
```

### 2. Personnalisation

- **Modifier le nom du projet** : Changer `microservice-bancaire` dans `build.sbt`
- **Ajouter des dépendances** : Ajouter dans `libraryDependencies`
- **Configurer la base de données** : Modifier `application.conf`
- **Ajouter des routes** : Créer de nouveaux fichiers dans `http/`

> ✓ **Bonnes pratiques** :
> - Utilisez des variables d'environnement pour les secrets
> - Configurez des health checks pour tous les services
> - Implémentez des métriques Prometheus
> - Ajoutez des tests d'intégration avec TestContainers
> - Documentez les APIs avec Tapir/OpenAPI

---

Ces templates fournissent une base solide pour démarrer rapidement un projet bancaire avec Scala.

