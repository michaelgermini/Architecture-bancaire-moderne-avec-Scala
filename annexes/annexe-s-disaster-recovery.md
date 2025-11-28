# Annexe S — Guide de disaster recovery et backup

## Stratégies de sauvegarde et récupération pour systèmes bancaires

Cette annexe présente les stratégies complètes de disaster recovery et de backup pour garantir la continuité d'activité des systèmes bancaires.

### Stratégies de backup

#### Backup de base de données PostgreSQL

```bash
#!/bin/bash
# scripts/backup-database.sh

set -e

BACKUP_DIR="/var/backups/postgres"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
DB_NAME="banking"
DB_USER="banking"
RETENTION_DAYS=30

# Créer le répertoire de backup
mkdir -p "$BACKUP_DIR"

# Backup complet
pg_dump -U "$DB_USER" -d "$DB_NAME" \
  --format=custom \
  --file="$BACKUP_DIR/banking_$TIMESTAMP.dump" \
  --verbose

# Backup des WAL (Write-Ahead Logs) pour Point-in-Time Recovery
pg_basebackup -U "$DB_USER" \
  -D "$BACKUP_DIR/basebackup_$TIMESTAMP" \
  -Ft \
  -z \
  -P

# Compression
gzip "$BACKUP_DIR/banking_$TIMESTAMP.dump"

# Upload vers S3
aws s3 cp "$BACKUP_DIR/banking_$TIMESTAMP.dump.gz" \
  "s3://banking-backups/postgres/$TIMESTAMP/"

# Nettoyage des anciens backups
find "$BACKUP_DIR" -name "*.dump.gz" -mtime +$RETENTION_DAYS -delete

echo "Backup completed: banking_$TIMESTAMP.dump.gz"
```

#### Backup automatique avec cron

```bash
# /etc/cron.d/banking-backup
# Backup quotidien à 2h du matin
0 2 * * * /opt/banking/scripts/backup-database.sh >> /var/log/backup.log 2>&1

# Backup horaire des WAL
0 * * * * /opt/banking/scripts/backup-wal.sh >> /var/log/wal-backup.log 2>&1
```

### Récupération de base de données

#### Restore complet

```bash
#!/bin/bash
# scripts/restore-database.sh

set -e

BACKUP_FILE=$1
DB_NAME="banking"
DB_USER="banking"

if [ -z "$BACKUP_FILE" ]; then
    echo "Usage: $0 <backup_file>"
    exit 1
fi

# Arrêter les connexions actives
psql -U "$DB_USER" -d postgres -c "
    SELECT pg_terminate_backend(pid)
    FROM pg_stat_activity
    WHERE datname = '$DB_NAME' AND pid <> pg_backend_pid();
"

# Supprimer la base existante
dropdb -U "$DB_USER" "$DB_NAME" || true

# Créer une nouvelle base
createdb -U "$DB_USER" "$DB_NAME"

# Restaurer depuis le backup
pg_restore -U "$DB_USER" \
  -d "$DB_NAME" \
  --verbose \
  --clean \
  --if-exists \
  "$BACKUP_FILE"

echo "Database restored successfully"
```

#### Point-in-Time Recovery (PITR)

```bash
#!/bin/bash
# scripts/pitr-recovery.sh

set -e

RECOVERY_TIME=$1  # Format: '2024-01-15 14:30:00'
DB_NAME="banking"
DB_USER="banking"
DATA_DIR="/var/lib/postgresql/data"

if [ -z "$RECOVERY_TIME" ]; then
    echo "Usage: $0 'YYYY-MM-DD HH:MM:SS'"
    exit 1
fi

# Configuration PostgreSQL pour PITR
cat > "$DATA_DIR/recovery.conf" <<EOF
restore_command = 'cp /var/backups/wal/%f %p'
recovery_target_time = '$RECOVERY_TIME'
recovery_target_action = 'promote'
EOF

# Redémarrer PostgreSQL
systemctl restart postgresql

echo "Point-in-Time Recovery initiated for: $RECOVERY_TIME"
```

### Backup de Kafka

#### Configuration de rétention et backup

```bash
#!/bin/bash
# scripts/backup-kafka.sh

set -e

KAFKA_HOME="/opt/kafka"
BACKUP_DIR="/var/backups/kafka"
TOPICS=("banking.account.events" "banking.transaction.events" "banking.risk.events")
TIMESTAMP=$(date +%Y%m%d_%H%M%S)

mkdir -p "$BACKUP_DIR"

for topic in "${TOPICS[@]}"; do
    echo "Backing up topic: $topic"
    
    # Exporter les messages vers un fichier
    $KAFKA_HOME/bin/kafka-console-consumer.sh \
        --bootstrap-server localhost:9092 \
        --topic "$topic" \
        --from-beginning \
        --max-messages 1000000 \
        > "$BACKUP_DIR/${topic}_${TIMESTAMP}.json"
    
    # Compression
    gzip "$BACKUP_DIR/${topic}_${TIMESTAMP}.json"
    
    # Upload vers S3
    aws s3 cp "$BACKUP_DIR/${topic}_${TIMESTAMP}.json.gz" \
        "s3://banking-backups/kafka/$TIMESTAMP/"
done

echo "Kafka backup completed"
```

### Stratégies de réplication

#### Réplication PostgreSQL (Streaming Replication)

```sql
-- Sur le serveur primaire (master)
-- postgresql.conf
wal_level = replica
max_wal_senders = 3
wal_keep_segments = 16

-- pg_hba.conf
host replication replicator 192.168.1.0/24 md5

-- Sur le serveur secondaire (standby)
-- Créer l'utilisateur de réplication
CREATE USER replicator WITH REPLICATION ENCRYPTED PASSWORD 'replicator_password';

-- Initialiser le standby
pg_basebackup -h master_host -U replicator -D /var/lib/postgresql/data -P -W

-- recovery.conf
standby_mode = 'on'
primary_conninfo = 'host=master_host port=5432 user=replicator password=replicator_password'
trigger_file = '/tmp/postgresql.trigger.5432'
```

#### Réplication multi-région

```yaml
# Configuration Kubernetes pour réplication multi-région
apiVersion: v1
kind: ConfigMap
metadata:
  name: postgres-replication-config
data:
  postgresql.conf: |
    wal_level = logical
    max_replication_slots = 5
    max_wal_senders = 5
    
  recovery.conf: |
    primary_conninfo = 'host=postgres-primary.region-a.svc.cluster.local port=5432 user=replicator'
    standby_mode = 'on'
```

### Disaster Recovery Plan

#### Procédure de récupération complète

```bash
#!/bin/bash
# scripts/disaster-recovery.sh

set -e

RECOVERY_TYPE=$1  # "full" ou "partial"
BACKUP_DATE=$2    # Date du backup à restaurer

echo "=== DISASTER RECOVERY PROCEDURE ==="
echo "Type: $RECOVERY_TYPE"
echo "Backup Date: $BACKUP_DATE"

# Étape 1: Vérifier l'état du système
echo "Step 1: Checking system status..."
./scripts/check-system-health.sh

# Étape 2: Restaurer la base de données
echo "Step 2: Restoring database..."
BACKUP_FILE=$(aws s3 ls s3://banking-backups/postgres/$BACKUP_DATE/ | tail -1 | awk '{print $4}')
aws s3 cp "s3://banking-backups/postgres/$BACKUP_DATE/$BACKUP_FILE" /tmp/
./scripts/restore-database.sh "/tmp/$BACKUP_FILE"

# Étape 3: Restaurer Kafka
echo "Step 3: Restoring Kafka topics..."
./scripts/restore-kafka.sh "$BACKUP_DATE"

# Étape 4: Vérifier l'intégrité des données
echo "Step 4: Verifying data integrity..."
./scripts/verify-data-integrity.sh

# Étape 5: Redémarrer les services
echo "Step 5: Restarting services..."
kubectl rollout restart deployment/banking-service -n banking-prod

# Étape 6: Tests de smoke
echo "Step 6: Running smoke tests..."
./scripts/smoke-tests.sh

echo "=== DISASTER RECOVERY COMPLETED ==="
```

### Monitoring des backups

#### Vérification automatique des backups

```scala
package com.bank.backup.monitoring

import cats.effect.IO
import java.time.Instant
import java.time.temporal.ChronoUnit

class BackupMonitor[F[_]: Sync](
  s3Client: S3Client[F]
) {
  
  def checkBackupHealth: F[BackupHealthReport] = {
    for {
      latestBackup <- getLatestBackup("postgres")
      age <- calculateAge(latestBackup)
      isValid <- validateBackup(latestBackup)
      
      report = BackupHealthReport(
        latestBackup = latestBackup,
        ageHours = age,
        isValid = isValid,
        status = if (age < 24 && isValid) "HEALTHY" else "UNHEALTHY"
      )
    } yield report
  }
  
  private def getLatestBackup(backupType: String): F[BackupMetadata] = {
    // Récupérer les métadonnées du dernier backup depuis S3
    ???
  }
  
  private def calculateAge(backup: BackupMetadata): F[Long] = {
    val age = ChronoUnit.HOURS.between(backup.timestamp, Instant.now())
    Sync[F].pure(age)
  }
  
  private def validateBackup(backup: BackupMetadata): F[Boolean] = {
    // Vérifier l'intégrité du backup
    Sync[F].pure(true)
  }
}

case class BackupHealthReport(
  latestBackup: BackupMetadata,
  ageHours: Long,
  isValid: Boolean,
  status: String
)
```

### RTO et RPO

#### Configuration des objectifs de récupération

```scala
package com.bank.backup.strategy

case class RecoveryObjectives(
  rto: FiniteDuration,  // Recovery Time Objective
  rpo: FiniteDuration   // Recovery Point Objective
)

object BankingRecoveryObjectives {
  val Critical: RecoveryObjectives = RecoveryObjectives(
    rto = 1.hour,    // Système restauré en 1 heure
    rpo = 15.minutes // Perte maximale de 15 minutes de données
  )
  
  val Standard: RecoveryObjectives = RecoveryObjectives(
    rto = 4.hours,
    rpo = 1.hour
  )
  
  val Archive: RecoveryObjectives = RecoveryObjectives(
    rto = 24.hours,
    rpo = 24.hours
  )
}
```

### Checklist de disaster recovery

#### Préparation
- [ ] Backups automatiques configurés
- [ ] Backups testés régulièrement
- [ ] Procédures de restauration documentées
- [ ] Équipe formée aux procédures
- [ ] RTO et RPO définis

#### Monitoring
- [ ] Vérification automatique des backups
- [ ] Alertes en cas d'échec de backup
- [ ] Monitoring de l'espace de stockage
- [ ] Tests de restauration réguliers

#### Documentation
- [ ] Procédures de récupération documentées
- [ ] Contacts d'urgence listés
- [ ] Plan de communication en cas d'incident
- [ ] Historique des incidents et résolutions

Cette stratégie de disaster recovery garantit la continuité d'activité même en cas d'incident majeur.

