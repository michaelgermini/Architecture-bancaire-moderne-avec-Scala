# Annexe A — Exemples de configuration sbt et Docker

## Configuration sbt pour les projets Scala bancaires

### Structure de base d'un projet bancaire

```scala
// project/build.properties
sbt.version=1.8.2

// build.sbt
ThisBuild / scalaVersion := "2.13.8"
ThisBuild / organization := "com.bank"
ThisBuild / version := "1.0.0"

// Versions des dépendances
val AkkaVersion = "2.6.20"
val AkkaHttpVersion = "10.2.10"
val CirceVersion = "0.14.3"
val DoobieVersion = "1.0.0-RC1"
val ScalaTestVersion = "3.2.15"
val LogbackVersion = "1.4.7"

// Projet principal
lazy val bankingEngine = (project in file("."))
  .settings(
    name := "banking-engine",

    // Dépendances
    libraryDependencies ++= Seq(
      // Akka ecosystem
      "com.typesafe.akka" %% "akka-actor" % AkkaVersion,
      "com.typesafe.akka" %% "akka-stream" % AkkaVersion,
      "com.typesafe.akka" %% "akka-cluster" % AkkaVersion,
      "com.typesafe.akka" %% "akka-cluster-sharding" % AkkaVersion,

      // HTTP
      "com.typesafe.akka" %% "akka-http" % AkkaHttpVersion,
      "de.heikoseeberger" %% "akka-http-circe" % "1.39.2",

      // JSON
      "io.circe" %% "circe-core" % CirceVersion,
      "io.circe" %% "circe-generic" % CirceVersion,
      "io.circe" %% "circe-parser" % CirceVersion,

      // Base de données
      "org.tpolecat" %% "doobie-core" % DoobieVersion,
      "org.tpolecat" %% "doobie-postgres" % DoobieVersion,
      "org.tpolecat" %% "doobie-hikari" % DoobieVersion,

      // Tests
      "org.scalatest" %% "scalatest" % ScalaTestVersion % Test,
      "com.typesafe.akka" %% "akka-testkit" % AkkaVersion % Test,
      "com.typesafe.akka" %% "akka-stream-testkit" % AkkaVersion % Test,

      // Logging
      "ch.qos.logback" % "logback-classic" % LogbackVersion,
      "com.typesafe.akka" %% "akka-slf4j" % AkkaVersion
    ),

    // Configuration de compilation
    scalacOptions ++= Seq(
      "-deprecation",
      "-encoding", "UTF-8",
      "-feature",
      "-unchecked",
      "-Xfatal-warnings",
      "-Ywarn-dead-code",
      "-Ywarn-numeric-widen",
      "-Ywarn-value-discard",
      "-Ywarn-unused"
    ),

    // Fork pour éviter les conflits de classpath
    fork := true,

    // Configuration de test
    Test / parallelExecution := false,
    Test / testOptions += Tests.Argument("-oD"),

    // Génération de JAR exécutable
    assembly / mainClass := Some("com.bank.BankingEngineMain"),
    assembly / assemblyJarName := "banking-engine.jar",

    // Exclusion des conflits de dépendances
    assembly / assemblyMergeStrategy := {
      case PathList("META-INF", xs @ _*) => MergeStrategy.discard
      case x => MergeStrategy.first
    }
  )

// Module séparé pour le domain model
lazy val domain = (project in file("domain"))
  .settings(
    name := "banking-domain",
    libraryDependencies ++= Seq(
      // Cats pour la programmation fonctionnelle
      "org.typelevel" %% "cats-core" % "2.8.0",
      "org.typelevel" %% "cats-effect" % "3.3.14",

      // Newtype pour les types sécurisés
      "io.estatico" %% "newtype" % "0.4.4",

      // Refined pour les types raffinés
      "eu.timepit" %% "refined" % "0.10.1"
    )
  )

// Module pour les APIs
lazy val api = (project in file("api"))
  .dependsOn(domain)
  .settings(
    name := "banking-api"
  )

// Agrégation des modules
lazy val root = (project in file("."))
  .aggregate(domain, api, bankingEngine)
  .dependsOn(domain, api, bankingEngine)
```

### Configuration Docker pour le déploiement

#### Dockerfile pour l'application Scala

```dockerfile
# Multi-stage build pour optimiser la taille de l'image

# Stage 1: Build de l'application
FROM hseeberger/scala-sbt:11.0.14.1_1.6.2_2.13.8 AS build

# Création du répertoire de travail
WORKDIR /app

# Copie des fichiers de configuration
COPY build.sbt ./
COPY project/ project/

# Téléchargement des dépendances (mise en cache des layers Docker)
RUN sbt update

# Copie du code source
COPY src/ src/

# Build de l'application
RUN sbt assembly

# Stage 2: Image de production
FROM openjdk:11-jre-slim

# Installation des outils nécessaires
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        curl \
        dumb-init && \
    rm -rf /var/lib/apt/lists/*

# Création d'un utilisateur non-root
RUN groupadd -r banking && useradd -r -g banking banking

# Création des répertoires nécessaires
RUN mkdir -p /app /app/logs /app/config
RUN chown -R banking:banking /app

# Copie du JAR depuis le stage de build
COPY --from=build /app/target/scala-2.13/banking-engine.jar /app/

# Copie des scripts et configuration
COPY docker-entrypoint.sh /app/
COPY application.conf /app/config/

# Permissions
RUN chmod +x /app/docker-entrypoint.sh && \
    chown banking:banking /app/banking-engine.jar

# Changement d'utilisateur
USER banking

# Exposition du port
EXPOSE 8080

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -f http://localhost:8080/health || exit 1

# Point d'entrée
ENTRYPOINT ["/usr/bin/dumb-init", "--", "/app/docker-entrypoint.sh"]
```

#### Script d'entrée Docker

```bash
#!/bin/bash
set -e

# Fonction de logging
log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] $@"
}

# Attente de la disponibilité de la base de données
if [ -n "$DB_HOST" ]; then
    log "Waiting for database at $DB_HOST:$DB_PORT..."
    while ! nc -z $DB_HOST $DB_PORT; do
        sleep 1
    done
    log "Database is available"
fi

# Attente de la disponibilité des services externes
if [ -n "$KAFKA_HOST" ]; then
    log "Waiting for Kafka at $KAFKA_HOST:$KAFKA_PORT..."
    while ! nc -z $KAFKA_HOST $KAFKA_PORT; do
        sleep 1
    done
    log "Kafka is available"
fi

# Configuration JVM optimisée pour les applications bancaires
JVM_OPTS="
    -Xmx${JVM_MAX_HEAP:-2g}
    -Xms${JVM_MIN_HEAP:-512m}
    -XX:+UseG1GC
    -XX:MaxGCPauseMillis=100
    -XX:+PrintGCDetails
    -XX:+PrintGCDateStamps
    -XX:+PrintGCTimeStamps
    -Xloggc:/app/logs/gc.log
    -XX:+UseGCLogFileRotation
    -XX:NumberOfGCLogFiles=10
    -XX:GCLogFileSize=10M
    -Djava.security.egd=file:/dev/./urandom
    -Dconfig.file=/app/config/application.conf
    -Dlogback.configurationFile=/app/config/logback.xml
"

# Démarrage de l'application
log "Starting Banking Engine with JVM options: $JVM_OPTS"
exec java $JVM_OPTS -jar /app/banking-engine.jar
```

#### Configuration Docker Compose pour le développement

```yaml
version: '3.8'

services:
  banking-engine:
    build:
      context: ..
      dockerfile: Dockerfile
    ports:
      - "8080:8080"
    environment:
      - DB_HOST=postgres
      - DB_PORT=5432
      - DB_NAME=banking
      - DB_USER=banking
      - DB_PASSWORD=banking
      - KAFKA_HOST=kafka
      - KAFKA_PORT=9092
      - REDIS_HOST=redis
      - REDIS_PORT=6379
      - JVM_MAX_HEAP=1g
    depends_on:
      - postgres
      - kafka
      - redis
    volumes:
      - ./logs:/app/logs
      - ./config:/app/config:ro
    networks:
      - banking-network
    restart: unless-stopped

  postgres:
    image: postgres:14-alpine
    environment:
      - POSTGRES_DB=banking
      - POSTGRES_USER=banking
      - POSTGRES_PASSWORD=banking
    ports:
      - "5432:5432"
    volumes:
      - postgres_data:/var/lib/postgresql/data
      - ./init-db.sql:/docker-entrypoint-initdb.d/init-db.sql
    networks:
      - banking-network
    restart: unless-stopped

  kafka:
    image: confluentinc/cp-kafka:7.2.0
    ports:
      - "9092:9092"
    environment:
      - KAFKA_BROKER_ID=1
      - KAFKA_ZOOKEEPER_CONNECT=zookeeper:2181
      - KAFKA_ADVERTISED_LISTENERS=PLAINTEXT://kafka:29092,PLAINTEXT_HOST://localhost:9092
      - KAFKA_LISTENER_SECURITY_PROTOCOL_MAP=PLAINTEXT:PLAINTEXT,PLAINTEXT_HOST:PLAINTEXT
      - KAFKA_INTER_BROKER_LISTENER_NAME=PLAINTEXT
      - KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1
      - KAFKA_TRANSACTION_STATE_LOG_MIN_ISR=1
      - KAFKA_TRANSACTION_STATE_LOG_REPLICATION_FACTOR=1
    depends_on:
      - zookeeper
    networks:
      - banking-network
    restart: unless-stopped

  zookeeper:
    image: confluentinc/cp-zookeeper:7.2.0
    environment:
      - ZOOKEEPER_CLIENT_PORT=2181
      - ZOOKEEPER_TICK_TIME=2000
    networks:
      - banking-network
    restart: unless-stopped

  redis:
    image: redis:7-alpine
    ports:
      - "6379:6379"
    volumes:
      - redis_data:/data
    networks:
      - banking-network
    restart: unless-stopped

volumes:
  postgres_data:
  redis_data:

networks:
  banking-network:
    driver: bridge
```

#### Configuration Kubernetes pour la production

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: banking-engine
  namespace: banking
  labels:
    app: banking-engine
spec:
  replicas: 3
  selector:
    matchLabels:
      app: banking-engine
  template:
    metadata:
      labels:
        app: banking-engine
    spec:
      containers:
      - name: banking-engine
        image: banking-registry/banking-engine:1.0.0
        ports:
        - containerPort: 8080
          name: http
        env:
        - name: DB_HOST
          valueFrom:
            secretKeyRef:
              name: db-secret
              key: host
        - name: DB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: db-secret
              key: password
        - name: KAFKA_BOOTSTRAP_SERVERS
          value: "kafka-cluster:9092"
        - name: REDIS_HOST
          value: "redis-cluster:6379"
        - name: JVM_MAX_HEAP
          value: "4g"
        resources:
          requests:
            memory: "2Gi"
            cpu: "1000m"
          limits:
            memory: "8Gi"
            cpu: "4000m"
        livenessProbe:
          httpGet:
            path: /health
            port: http
          initialDelaySeconds: 60
          periodSeconds: 30
          timeoutSeconds: 10
          failureThreshold: 3
        readinessProbe:
          httpGet:
            path: /ready
            port: http
          initialDelaySeconds: 30
          periodSeconds: 10
          timeoutSeconds: 5
        volumeMounts:
        - name: config-volume
          mountPath: /app/config
          readOnly: true
        - name: logs-volume
          mountPath: /app/logs
      volumes:
      - name: config-volume
        configMap:
          name: banking-config
      - name: logs-volume
        emptyDir: {}
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        fsGroup: 2000

---
apiVersion: v1
kind: Service
metadata:
  name: banking-engine
  namespace: banking
spec:
  selector:
    app: banking-engine
  ports:
  - port: 80
    targetPort: 8080
    name: http
  type: ClusterIP

---
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: banking-engine
  namespace: banking
  annotations:
    kubernetes.io/ingress.class: "nginx"
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
spec:
  tls:
  - hosts:
    - api.banking.com
    secretName: banking-tls
  rules:
  - host: api.banking.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: banking-engine
            port:
              number: 80
```

### Scripts de déploiement et CI/CD

#### Script de build et déploiement

```bash
#!/bin/bash
set -e

# Configuration
APP_NAME="banking-engine"
VERSION=$(date +%Y%m%d-%H%M%S)
REGISTRY="banking-registry.azurecr.io"

echo "Building $APP_NAME version $VERSION"

# Build avec sbt
sbt clean assembly

# Build de l'image Docker
docker build -t $REGISTRY/$APP_NAME:$VERSION .
docker tag $REGISTRY/$APP_NAME:$VERSION $REGISTRY/$APP_NAME:latest

# Push vers le registry
docker push $REGISTRY/$APP_NAME:$VERSION
docker push $REGISTRY/$APP_NAME:latest

# Déploiement sur Kubernetes
kubectl set image deployment/$APP_NAME banking-engine=$REGISTRY/$APP_NAME:$VERSION
kubectl rollout status deployment/$APP_NAME

echo "Deployment completed successfully"
```

#### Pipeline GitHub Actions

```yaml
name: Banking Engine CI/CD

on:
  push:
    branches: [ main, develop ]
  pull_request:
    branches: [ main ]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
    - uses: actions/checkout@v3
    - name: Set up JDK 11
      uses: actions/setup-java@v3
      with:
        java-version: '11'
        distribution: 'temurin'

    - name: Cache SBT
      uses: actions/cache@v3
      with:
        path: |
          ~/.sbt
          ~/.ivy2/cache
        key: ${{ runner.os }}-sbt-${{ hashFiles('**/build.sbt') }}

    - name: Run tests
      run: sbt test

    - name: Run integration tests
      run: sbt it:test

    - name: Generate coverage report
      run: sbt coverageReport

    - name: Upload coverage to Codecov
      uses: codecov/codecov-action@v3
      with:
        file: ./target/scala-2.13/scoverage-report/scoverage.xml

  build-and-deploy:
    needs: test
    runs-on: ubuntu-latest
    if: github.ref == 'refs/heads/main'
    steps:
    - uses: actions/checkout@v3

    - name: Build and push Docker image
      run: ./build-and-deploy.sh

    - name: Deploy to staging
      run: |
        kubectl config use-context staging
        kubectl apply -f k8s/staging/
        kubectl rollout status deployment/banking-engine

    - name: Run smoke tests
      run: |
        kubectl port-forward svc/banking-engine 8080:80 &
        sleep 10
        curl -f http://localhost:8080/health

    - name: Deploy to production
      if: success()
      run: |
        kubectl config use-context production
        kubectl apply -f k8s/production/
        kubectl rollout status deployment/banking-engine
```

Cette configuration fournit une base solide pour développer, tester et déployer des applications bancaires Scala dans des environnements professionnels.
