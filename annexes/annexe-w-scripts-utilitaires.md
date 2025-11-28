# Annexe W — Scripts utilitaires

## Scripts pour automatiser les tâches courantes

Cette annexe fournit une collection de scripts utilitaires pour faciliter le développement, le déploiement et la maintenance des systèmes bancaires Scala.

> 💡 **Conseil** : Ces scripts sont conçus pour être modulaires et réutilisables. Adaptez-les selon vos besoins spécifiques.

---

## Scripts de génération de code

### 1. Générateur de microservice

**Script** : `scripts/generate-microservice.sh`

```bash
#!/bin/bash
# Génère la structure de base d'un nouveau microservice

set -e

SERVICE_NAME=$1
if [ -z "$SERVICE_NAME" ]; then
    echo "Usage: $0 <service-name>"
    exit 1
fi

# Normaliser le nom (kebab-case)
SERVICE_NAME=$(echo "$SERVICE_NAME" | tr '[:upper:]' '[:lower:]' | tr '_' '-')
PACKAGE_NAME=$(echo "$SERVICE_NAME" | tr '-' '_')
CLASS_NAME=$(echo "$SERVICE_NAME" | sed 's/-\([a-z]\)/\U\1/g' | sed 's/^\([a-z]\)/\U\1/')

echo "📦 Génération du microservice: $SERVICE_NAME"
echo "   Package: com.bank.$PACKAGE_NAME"
echo "   Classe principale: ${CLASS_NAME}Service"

# Créer la structure de dossiers
mkdir -p "$SERVICE_NAME/src/main/scala/com/bank/$PACKAGE_NAME"
mkdir -p "$SERVICE_NAME/src/main/resources"
mkdir -p "$SERVICE_NAME/src/test/scala/com/bank/$PACKAGE_NAME"
mkdir -p "$SERVICE_NAME/docker"
mkdir -p "$SERVICE_NAME/k8s"

# Créer build.sbt
cat > "$SERVICE_NAME/build.sbt" <<EOF
ThisBuild / scalaVersion := "2.13.12"
ThisBuild / organization := "com.bank"
ThisBuild / version := "1.0.0-SNAPSHOT"

lazy val root = (project in file("."))
  .settings(
    name := "$SERVICE_NAME",
    libraryDependencies ++= Seq(
      "org.http4s" %% "http4s-ember-server" % "0.23.18",
      "org.http4s" %% "http4s-dsl" % "0.23.18",
      "org.typelevel" %% "cats-effect" % "3.5.0",
      "org.scalameta" %% "munit" % "0.7.29" % Test
    )
  )
EOF

# Créer Main.scala
cat > "$SERVICE_NAME/src/main/scala/com/bank/$PACKAGE_NAME/Main.scala" <<EOF
package com.bank.$PACKAGE_NAME

import cats.effect.{IO, IOApp}
import org.http4s.ember.server.EmberServerBuilder
import com.comcast.ip4s.*

object Main extends IOApp.Simple {
  def run: IO[Unit] = {
    EmberServerBuilder.default[IO]
      .withHost(host"0.0.0.0")
      .withPort(port"8080")
      .withHttpApp(org.http4s.dsl.io.HttpRoutes.of[IO] {
        case GET -> Root / "health" => 
          org.http4s.Response[IO](org.http4s.Status.Ok)
            .withEntity("OK")
      }.orNotFound)
      .build
      .useForever
  }
}
EOF

# Créer Dockerfile
cat > "$SERVICE_NAME/docker/Dockerfile" <<EOF
FROM eclipse-temurin:17-jre-alpine
WORKDIR /app
COPY target/universal/stage/bin/$SERVICE_NAME /app/bin/
COPY target/universal/stage/lib /app/lib/
EXPOSE 8080
ENTRYPOINT ["/app/bin/$SERVICE_NAME"]
EOF

echo "✅ Microservice $SERVICE_NAME créé avec succès!"
echo "   cd $SERVICE_NAME && sbt run"
```

### 2. Générateur de repository Doobie

**Script** : `scripts/generate-repository.sh`

```bash
#!/bin/bash
# Génère un repository Doobie pour une entité

ENTITY_NAME=$1
if [ -z "$ENTITY_NAME" ]; then
    echo "Usage: $0 <EntityName>"
    exit 1
fi

ENTITY_LOWER=$(echo "$ENTITY_NAME" | tr '[:upper:]' '[:lower:]')
TABLE_NAME="${ENTITY_LOWER}s"

cat > "src/main/scala/com/bank/repository/${ENTITY_NAME}Repository.scala" <<EOF
package com.bank.repository

import cats.effect.IO
import doobie.*
import doobie.implicits.*
import doobie.postgres.implicits.*
import com.bank.domain.$ENTITY_NAME

trait ${ENTITY_NAME}Repository[F[_]] {
  def findById(id: UUID): F[Option[$ENTITY_NAME]]
  def findAll: F[List[$ENTITY_NAME]]
  def save(entity: $ENTITY_NAME): F[$ENTITY_NAME]
  def delete(id: UUID): F[Boolean]
}

class Doobie${ENTITY_NAME}Repository(transactor: Transactor[IO]) 
  extends ${ENTITY_NAME}Repository[IO] {
  
  def findById(id: UUID): IO[Option[$ENTITY_NAME]] = {
    sql"SELECT * FROM $TABLE_NAME WHERE id = \$id"
      .query[$ENTITY_NAME]
      .option
      .transact(transactor)
  }
  
  def findAll: IO[List[$ENTITY_NAME]] = {
    sql"SELECT * FROM $TABLE_NAME"
      .query[$ENTITY_NAME]
      .to[List]
      .transact(transactor)
  }
  
  def save(entity: $ENTITY_NAME): IO[$ENTITY_NAME] = {
    sql"""
      INSERT INTO $TABLE_NAME (id, ...) 
      VALUES (\${entity.id}, ...)
      ON CONFLICT (id) DO UPDATE SET ...
    """
      .update
      .withUniqueGeneratedKeys[$ENTITY_NAME]("id", "...")
      .transact(transactor)
  }
  
  def delete(id: UUID): IO[Boolean] = {
    sql"DELETE FROM $TABLE_NAME WHERE id = \$id"
      .update
      .run
      .transact(transactor)
      .map(_ > 0)
  }
}
EOF

echo "✅ Repository généré: ${ENTITY_NAME}Repository.scala"
```

---

## Scripts de migration de données

### 3. Script de migration PostgreSQL avec Flyway

**Script** : `scripts/migrate-database.sh`

```bash
#!/bin/bash
# Exécute les migrations de base de données avec Flyway

set -e

DB_URL=${DB_URL:-"jdbc:postgresql://localhost:5432/bank"}
DB_USER=${DB_USER:-"bank_user"}
DB_PASSWORD=${DB_PASSWORD:-"bank_password"}
MIGRATIONS_DIR=${MIGRATIONS_DIR:-"db/migration"}

echo "🔄 Exécution des migrations..."
echo "   Base de données: $DB_URL"
echo "   Répertoire: $MIGRATIONS_DIR"

# Vérifier que Flyway est installé
if ! command -v flyway &> /dev/null; then
    echo "❌ Flyway n'est pas installé"
    echo "   Téléchargez depuis: https://flywaydb.org/documentation/usage/commandline/"
    exit 1
fi

# Exécuter les migrations
flyway -url="$DB_URL" \
       -user="$DB_USER" \
       -password="$DB_PASSWORD" \
       -locations="filesystem:$MIGRATIONS_DIR" \
       migrate

echo "✅ Migrations terminées avec succès"
```

### 4. Script de backup PostgreSQL

**Script** : `scripts/backup-database.sh`

```bash
#!/bin/bash
# Sauvegarde d'une base de données PostgreSQL

set -e

DB_NAME=${DB_NAME:-"bank"}
DB_USER=${DB_USER:-"bank_user"}
DB_HOST=${DB_HOST:-"localhost"}
BACKUP_DIR=${BACKUP_DIR:-"./backups"}
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
BACKUP_FILE="$BACKUP_DIR/${DB_NAME}_${TIMESTAMP}.sql.gz"

mkdir -p "$BACKUP_DIR"

echo "💾 Sauvegarde de la base de données: $DB_NAME"
echo "   Fichier: $BACKUP_FILE"

# Créer la sauvegarde
PGPASSWORD="$DB_PASSWORD" pg_dump \
    -h "$DB_HOST" \
    -U "$DB_USER" \
    -d "$DB_NAME" \
    --clean \
    --if-exists \
    | gzip > "$BACKUP_FILE"

# Vérifier la taille du fichier
FILE_SIZE=$(du -h "$BACKUP_FILE" | cut -f1)
echo "✅ Sauvegarde créée: $BACKUP_FILE ($FILE_SIZE)"

# Nettoyer les anciennes sauvegardes (garder les 30 derniers jours)
find "$BACKUP_DIR" -name "${DB_NAME}_*.sql.gz" -mtime +30 -delete
echo "🧹 Anciennes sauvegardes nettoyées (>30 jours)"
```

### 5. Script de restauration PostgreSQL

**Script** : `scripts/restore-database.sh`

```bash
#!/bin/bash
# Restaure une base de données PostgreSQL depuis une sauvegarde

set -e

BACKUP_FILE=$1
if [ -z "$BACKUP_FILE" ]; then
    echo "Usage: $0 <backup-file.sql.gz>"
    exit 1
fi

DB_NAME=${DB_NAME:-"bank"}
DB_USER=${DB_USER:-"bank_user"}
DB_HOST=${DB_HOST:-"localhost"}

if [ ! -f "$BACKUP_FILE" ]; then
    echo "❌ Fichier de sauvegarde non trouvé: $BACKUP_FILE"
    exit 1
fi

echo "⚠️  ATTENTION: Cette opération va écraser la base de données $DB_NAME"
read -p "Continuer? (yes/no): " CONFIRM

if [ "$CONFIRM" != "yes" ]; then
    echo "❌ Opération annulée"
    exit 1
fi

echo "🔄 Restauration de la base de données..."

# Restaurer depuis la sauvegarde
gunzip -c "$BACKUP_FILE" | \
    PGPASSWORD="$DB_PASSWORD" psql \
    -h "$DB_HOST" \
    -U "$DB_USER" \
    -d "$DB_NAME"

echo "✅ Restauration terminée avec succès"
```

---

## Scripts de monitoring

### 6. Script de vérification de santé des services

**Script** : `scripts/health-check.sh`

```bash
#!/bin/bash
# Vérifie la santé de tous les microservices

set -e

SERVICES=(
    "http://localhost:8080/health"
    "http://localhost:8081/health"
    "http://localhost:8082/health"
)

ALL_HEALTHY=true

echo "🏥 Vérification de la santé des services..."
echo ""

for SERVICE in "${SERVICES[@]}"; do
    SERVICE_NAME=$(echo "$SERVICE" | cut -d'/' -f3 | cut -d':' -f1)
    
    if curl -f -s "$SERVICE" > /dev/null; then
        echo "✅ $SERVICE_NAME: Healthy"
    else
        echo "❌ $SERVICE_NAME: Unhealthy"
        ALL_HEALTHY=false
    fi
done

echo ""

if [ "$ALL_HEALTHY" = true ]; then
    echo "✅ Tous les services sont en bonne santé"
    exit 0
else
    echo "❌ Certains services sont en panne"
    exit 1
fi
```

### 7. Script de collecte de métriques Prometheus

**Script** : `scripts/collect-metrics.sh`

```bash
#!/bin/bash
# Collecte et exporte les métriques Prometheus

PROMETHEUS_URL=${PROMETHEUS_URL:-"http://localhost:9090"}
METRICS_DIR=${METRICS_DIR:-"./metrics"}
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")

mkdir -p "$METRICS_DIR"

echo "📊 Collecte des métriques Prometheus..."

# Exporter toutes les métriques
curl -s "$PROMETHEUS_URL/api/v1/query?query=up" | \
    jq '.' > "$METRICS_DIR/metrics_${TIMESTAMP}.json"

# Exporter les métriques spécifiques
METRICS=(
    "http_requests_total"
    "http_request_duration_seconds"
    "jvm_memory_used_bytes"
    "jvm_gc_collection_seconds"
)

for METRIC in "${METRICS[@]}"; do
    echo "   Collecte: $METRIC"
    curl -s "$PROMETHEUS_URL/api/v1/query?query=$METRIC" | \
        jq '.' > "$METRICS_DIR/${METRIC}_${TIMESTAMP}.json"
done

echo "✅ Métriques exportées dans: $METRICS_DIR"
```

---

## Scripts de déploiement

### 8. Script de déploiement Kubernetes

**Script** : `scripts/deploy-k8s.sh`

```bash
#!/bin/bash
# Déploie une application sur Kubernetes

set -e

NAMESPACE=${NAMESPACE:-"bank"}
IMAGE_TAG=${IMAGE_TAG:-"latest"}
K8S_DIR=${K8S_DIR:-"k8s"}

echo "🚀 Déploiement sur Kubernetes..."
echo "   Namespace: $NAMESPACE"
echo "   Image tag: $IMAGE_TAG"

# Créer le namespace s'il n'existe pas
kubectl create namespace "$NAMESPACE" --dry-run=client -o yaml | kubectl apply -f -

# Appliquer les manifests avec substitution de l'image tag
for FILE in "$K8S_DIR"/*.yaml; do
    if [ -f "$FILE" ]; then
        echo "   Application: $FILE"
        sed "s|IMAGE_TAG|$IMAGE_TAG|g" "$FILE" | kubectl apply -f -
    fi
done

# Attendre que le déploiement soit prêt
echo "⏳ Attente du déploiement..."
kubectl wait --for=condition=available \
    --timeout=300s \
    deployment/microservice-bancaire \
    -n "$NAMESPACE"

echo "✅ Déploiement terminé avec succès"
```

### 9. Script de rollback Kubernetes

**Script** : `scripts/rollback-k8s.sh`

```bash
#!/bin/bash
# Effectue un rollback d'un déploiement Kubernetes

set -e

DEPLOYMENT_NAME=${1:-"microservice-bancaire"}
NAMESPACE=${NAMESPACE:-"bank"}

echo "⏪ Rollback du déploiement: $DEPLOYMENT_NAME"

# Lister les revisions
echo "📋 Revisions disponibles:"
kubectl rollout history deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE"

# Rollback vers la revision précédente
kubectl rollout undo deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE"

# Attendre que le rollback soit terminé
kubectl rollout status deployment/"$DEPLOYMENT_NAME" -n "$NAMESPACE"

echo "✅ Rollback terminé avec succès"
```

---

## Scripts utilitaires généraux

### 10. Script de nettoyage des ressources

**Script** : `scripts/cleanup.sh`

```bash
#!/bin/bash
# Nettoie les ressources temporaires et les caches

echo "🧹 Nettoyage des ressources..."

# Nettoyer les builds sbt
echo "   Nettoyage des builds sbt..."
find . -name "target" -type d -exec rm -rf {} + 2>/dev/null || true

# Nettoyer les images Docker non utilisées
echo "   Nettoyage des images Docker..."
docker image prune -f

# Nettoyer les conteneurs arrêtés
echo "   Nettoyage des conteneurs..."
docker container prune -f

# Nettoyer les volumes non utilisés
echo "   Nettoyage des volumes..."
docker volume prune -f

echo "✅ Nettoyage terminé"
```

---

## Utilisation des scripts

### Installation

```bash
# Rendre les scripts exécutables
chmod +x scripts/*.sh

# Ajouter au PATH (optionnel)
export PATH="$PATH:$(pwd)/scripts"
```

### Exemples d'utilisation

```bash
# Générer un nouveau microservice
./scripts/generate-microservice.sh payment-service

# Migrer la base de données
./scripts/migrate-database.sh

# Sauvegarder la base de données
./scripts/backup-database.sh

# Vérifier la santé des services
./scripts/health-check.sh

# Déployer sur Kubernetes
./scripts/deploy-k8s.sh

# Rollback en cas de problème
./scripts/rollback-k8s.sh
```

> ✓ **Bonnes pratiques** :
> - Testez les scripts dans un environnement de développement avant la production
> - Documentez les variables d'environnement requises
> - Ajoutez des validations d'entrée pour éviter les erreurs
> - Implémentez la journalisation pour le debugging
> - Versionnez les scripts avec le code source

---

Ces scripts facilitent les opérations courantes et réduisent les erreurs manuelles dans les systèmes bancaires.

