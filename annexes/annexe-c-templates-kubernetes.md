# Annexe C — Templates Kubernetes YAML

## Déploiements Kubernetes pour applications Scala bancaires

### Template de base pour microservice bancaire

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: banking-service
  namespace: banking-prod
  labels:
    app: banking-service
    version: v1.2.3
    environment: production
    team: banking-platform
spec:
  replicas: 3
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  selector:
    matchLabels:
      app: banking-service
  template:
    metadata:
      labels:
        app: banking-service
        version: v1.2.3
        environment: production
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/port: "9090"
        prometheus.io/path: "/metrics"
        checksum/config: "abc123def456"
    spec:
      serviceAccountName: banking-service-account
      securityContext:
        runAsNonRoot: true
        runAsUser: 1000
        fsGroup: 2000
      containers:
      - name: banking-service
        image: banking-registry/banking-service:1.2.3
        ports:
        - containerPort: 8080
          name: http
          protocol: TCP
        - containerPort: 9090
          name: metrics
          protocol: TCP
        env:
        - name: JAVA_OPTS
          value: "-Xmx2g -Xms512m -XX:+UseG1GC -XX:MaxGCPauseMillis=100"
        - name: CONFIG_PROFILE
          value: "production"
        - name: DB_HOST
          valueFrom:
            configMapKeyRef:
              name: banking-config
              key: database.host
        - name: DB_PASSWORD
          valueFrom:
            secretKeyRef:
              name: db-secret
              key: password
        - name: KAFKA_BOOTSTRAP_SERVERS
          valueFrom:
            configMapKeyRef:
              name: banking-config
              key: kafka.bootstrap.servers
        - name: REDIS_HOST
          valueFrom:
            configMapKeyRef:
              name: banking-config
              key: redis.host
        resources:
          requests:
            memory: "1Gi"
            cpu: "500m"
          limits:
            memory: "4Gi"
            cpu: "2000m"
        livenessProbe:
          httpGet:
            path: /health/live
            port: http
          initialDelaySeconds: 60
          periodSeconds: 30
          timeoutSeconds: 10
          failureThreshold: 3
        readinessProbe:
          httpGet:
            path: /health/ready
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
        - name: tmp-volume
          mountPath: /tmp
        securityContext:
          allowPrivilegeEscalation: false
          readOnlyRootFilesystem: true
          capabilities:
            drop:
            - ALL
      volumes:
      - name: config-volume
        configMap:
          name: banking-service-config
      - name: logs-volume
        emptyDir: {}
      - name: tmp-volume
        emptyDir: {}
      affinity:
        podAntiAffinity:
          preferredDuringSchedulingIgnoredDuringExecution:
          - weight: 100
            podAffinityTerm:
              labelSelector:
                matchExpressions:
                - key: app
                  operator: In
                  values:
                  - banking-service
              topologyKey: kubernetes.io/hostname
      tolerations:
      - key: "banking-critical"
        operator: "Equal"
        value: "true"
        effect: "NoSchedule"
```

### Service Kubernetes avec équilibrage avancé

```yaml
apiVersion: v1
kind: Service
metadata:
  name: banking-service
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
  annotations:
    service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
    service.beta.kubernetes.io/aws-load-balancer-cross-zone-load-balancing-enabled: "true"
    service.beta.kubernetes.io/aws-load-balancer-healthcheck-path: "/health"
    external-dns.alpha.kubernetes.io/hostname: "api.banking.com"
spec:
  type: LoadBalancer
  selector:
    app: banking-service
  ports:
  - name: http
    port: 80
    targetPort: 8080
    protocol: TCP
  - name: https
    port: 443
    targetPort: 8080
    protocol: TCP
  - name: metrics
    port: 9090
    targetPort: 9090
    protocol: TCP
  sessionAffinity: None
  externalTrafficPolicy: Local
```

### ConfigMap pour configuration applicative

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: banking-service-config
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
data:
  application.conf: |
    banking {
      environment = "production"
      service-name = "banking-service"

      database {
        driver = "org.postgresql.Driver"
        url = "jdbc:postgresql://postgres:5432/banking"
        user = "banking_user"
        max-pool-size = 20
        connection-timeout = 30s
        validation-query = "SELECT 1"
      }

      kafka {
        bootstrap.servers = "kafka-cluster:9092"
        security.protocol = "SSL"
        ssl.truststore.location = "/app/certs/kafka.truststore.jks"
        ssl.keystore.location = "/app/certs/kafka.keystore.jks"
        producer {
          acks = "all"
          retries = 10
          batch.size = 16384
          linger.ms = 5
          compression.type = "lz4"
        }
        consumer {
          group.id = "banking-service"
          auto.offset.reset = "earliest"
          enable.auto.commit = false
          max.poll.records = 100
        }
      }

      redis {
        host = "redis-cluster"
        port = 6379
        password = ${?REDIS_PASSWORD}
        database = 0
        max-connections = 10
        timeout = 2s
      }

      monitoring {
        jmx.enabled = true
        metrics.enabled = true
        tracing.enabled = true
      }

      security {
        jwt {
          issuer = "banking-platform"
          audience = "banking-services"
          secret = ${?JWT_SECRET}
          expiration = 1h
        }
        cors {
          allowed-origins = ["https://app.banking.com"]
          allowed-methods = ["GET", "POST", "PUT", "DELETE"]
          allowed-headers = ["Authorization", "Content-Type", "X-Requested-With"]
          allow-credentials = true
        }
      }
    }

    akka {
      loglevel = "INFO"
      actor {
        provider = "cluster"
        allow-java-serialization = off
      }
      cluster {
        seed-nodes = ${?AKKA_SEED_NODES}
        downing-provider-class = "akka.cluster.sbr.SplitBrainResolverProvider"
      }
      remote.artery {
        canonical.hostname = ${?POD_IP}
        canonical.port = 2551
        bind.hostname = "0.0.0.0"
        bind.port = 2551
      }
    }
```

### Secret pour données sensibles

```yaml
apiVersion: v1
kind: Secret
metadata:
  name: banking-service-secrets
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
type: Opaque
data:
  # Mots de passe encodés en base64
  db-password: <base64-encoded-password>
  redis-password: <base64-encoded-password>
  jwt-secret: <base64-encoded-jwt-secret>
  kafka-key-password: <base64-encoded-kafka-key-password>
  tls-key: <base64-encoded-tls-private-key>
stringData:
  # Certificats et clés au format PEM
  tls-cert: |
    -----BEGIN CERTIFICATE-----
    <certificate-content>
    -----END CERTIFICATE-----
  ca-cert: |
    -----BEGIN CERTIFICATE-----
    <ca-certificate-content>
    -----END CERTIFICATE-----
  kafka-truststore-password: "changeit"
  kafka-keystore-password: "changeit"
```

### Ingress avec TLS et sécurité

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: banking-service-ingress
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
  annotations:
    kubernetes.io/ingress.class: "nginx"
    nginx.ingress.kubernetes.io/ssl-redirect: "true"
    nginx.ingress.kubernetes.io/force-ssl-redirect: "true"
    nginx.ingress.kubernetes.io/proxy-body-size: "50m"
    nginx.ingress.kubernetes.io/proxy-read-timeout: "300"
    nginx.ingress.kubernetes.io/proxy-send-timeout: "300"
    nginx.ingress.kubernetes.io/rate-limit: "100"
    nginx.ingress.kubernetes.io/rate-limit-window: "1m"
    nginx.ingress.kubernetes.io/whitelist-source-range: "10.0.0.0/8,172.16.0.0/12,192.168.0.0/16"
    cert-manager.io/cluster-issuer: "letsencrypt-prod"
    external-dns.alpha.kubernetes.io/hostname: "api.banking.com"
spec:
  tls:
  - hosts:
    - api.banking.com
    - admin.banking.com
    secretName: banking-tls-cert
  rules:
  - host: api.banking.com
    http:
      paths:
      - path: /api/v1
        pathType: Prefix
        backend:
          service:
            name: banking-service
            port:
              number: 80
      - path: /health
        pathType: Exact
        backend:
          service:
            name: banking-service
            port:
              number: 80
      - path: /metrics
        pathType: Exact
        backend:
          service:
            name: banking-service
            port:
              number: 80
  - host: admin.banking.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: admin-service
            port:
              number: 80
```

### HorizontalPodAutoscaler pour mise à l'échelle automatique

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: banking-service-hpa
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: banking-service
  minReplicas: 3
  maxReplicas: 20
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
  - type: Pods
    pods:
      metric:
        name: http_requests_per_second
      target:
        type: AverageValue
        averageValue: 1000m  # 1000 requêtes/seconde par pod
  - type: Object
    object:
      metric:
        name: requests_queue_size
      describedObject:
        apiVersion: apps/v1
        kind: Deployment
        name: banking-service
      target:
        type: Value
        value: 100  # Queue size threshold
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 300
      policies:
      - type: Percent
        value: 10
        periodSeconds: 60
      - type: Pods
        value: 1
        periodSeconds: 60
      selectPolicy: Min
    scaleUp:
      stabilizationWindowSeconds: 60
      policies:
      - type: Percent
        value: 50
        periodSeconds: 60
      - type: Pods
        value: 2
        periodSeconds: 60
      selectPolicy: Max
```

### PodDisruptionBudget pour haute disponibilité

```yaml
apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: banking-service-pdb
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
spec:
  minAvailable: 2  # Au minimum 2 pods doivent être disponibles
  selector:
    matchLabels:
      app: banking-service
```

### NetworkPolicy pour sécurité réseau

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: banking-service-network-policy
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
spec:
  podSelector:
    matchLabels:
      app: banking-service
  policyTypes:
  - Ingress
  - Egress
  ingress:
  # Autoriser le trafic depuis l'ingress controller
  - from:
    - namespaceSelector:
        matchLabels:
          name: ingress-nginx
    ports:
    - protocol: TCP
      port: 8080
  # Autoriser le trafic depuis les autres services bancaires
  - from:
    - podSelector:
        matchLabels:
          team: banking-platform
    ports:
    - protocol: TCP
      port: 8080
  # Autoriser le trafic depuis Prometheus
  - from:
    - namespaceSelector:
        matchLabels:
          name: monitoring
      podSelector:
        matchLabels:
          app: prometheus
    ports:
    - protocol: TCP
      port: 9090
  egress:
  # Autoriser les connexions sortantes vers la base de données
  - to:
    - podSelector:
        matchLabels:
          app: postgres
    ports:
    - protocol: TCP
      port: 5432
  # Autoriser les connexions sortantes vers Kafka
  - to:
    - podSelector:
        matchLabels:
          app: kafka
    ports:
    - protocol: TCP
      port: 9092
  # Autoriser les connexions sortantes vers Redis
  - to:
    - podSelector:
        matchLabels:
          app: redis
    ports:
    - protocol: TCP
      port: 6379
  # Autoriser le DNS
  - to: []
    ports:
    - protocol: UDP
      port: 53
  # Autoriser les webhooks sortants (pour les alertes)
  - to: []
    ports:
    - protocol: TCP
      port: 443
    - protocol: TCP
      port: 80
```

### CronJob pour tâches planifiées

```yaml
apiVersion: batch/v1
kind: CronJob
metadata:
  name: daily-risk-report-job
  namespace: banking-prod
  labels:
    app: risk-reporting
    environment: production
spec:
  schedule: "0 6 * * 1-5"  # Lundi à vendredi à 6h00
  jobTemplate:
    spec:
      template:
        metadata:
          labels:
            app: risk-reporting
            job-type: daily-report
        spec:
          serviceAccountName: risk-reporting-service-account
          restartPolicy: OnFailure
          containers:
          - name: risk-report-generator
            image: banking-registry/risk-reporting:2.1.0
            command: ["/app/generate-daily-report.sh"]
            env:
            - name: REPORT_DATE
              value: "$(date +%Y-%m-%d)"
            - name: DB_HOST
              valueFrom:
                configMapKeyRef:
                  name: banking-config
                  key: database.host
            resources:
              requests:
                memory: "2Gi"
                cpu: "1000m"
              limits:
                memory: "8Gi"
                cpu: "4000m"
            volumeMounts:
            - name: reports-volume
              mountPath: /app/reports
            - name: config-volume
              mountPath: /app/config
              readOnly: true
          volumes:
          - name: reports-volume
            persistentVolumeClaim:
              claimName: reports-pvc
          - name: config-volume
            configMap:
              name: risk-reporting-config
          restartPolicy: OnFailure
          backoffLimit: 3
          ttlSecondsAfterFinished: 86400  # Supprimer le job après 24h
```

### PersistentVolumeClaim pour stockage persistant

```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: banking-storage-pvc
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production
spec:
  accessModes:
    - ReadWriteOnce
  resources:
    requests:
      storage: 100Gi
  storageClassName: fast-ssd  # Storage class pour performance
```

### ServiceAccount avec RBAC

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: banking-service-account
  namespace: banking-prod
  labels:
    app: banking-service
    environment: production

---
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: banking-service-role
  namespace: banking-prod
spec:
  rules:
  - apiGroups: [""]
    resources: ["configmaps", "secrets"]
    verbs: ["get", "list", "watch"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["get", "list"]
  - apiGroups: ["apps"]
    resources: ["deployments", "replicasets"]
    verbs: ["get", "list", "watch"]

---
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: banking-service-role-binding
  namespace: banking-prod
spec:
  roleRef:
    apiGroup: rbac.authorization.k8s.io
    kind: Role
    name: banking-service-role
  subjects:
  - kind: ServiceAccount
    name: banking-service-account
    namespace: banking-prod
```

### ConfigMap pour configuration Prometheus

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: prometheus-config
  namespace: monitoring
  labels:
    app: prometheus
data:
  prometheus.yml: |
    global:
      scrape_interval: 15s
      evaluation_interval: 15s

    rule_files:
      - /etc/prometheus/rules/*.rules

    alerting:
      alertmanagers:
      - static_configs:
        - targets:
          - alertmanager:9093

    scrape_configs:
    - job_name: 'banking-services'
      kubernetes_sd_configs:
      - role: pod
        namespaces:
          names:
          - banking-prod
      relabel_configs:
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_scrape]
        action: keep
        regex: true
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_path]
        action: replace
        target_label: __metrics_path__
        regex: (.+)
      - source_labels: [__meta_kubernetes_pod_annotation_prometheus_io_port]
        action: replace
        target_label: __address__
        regex: ([^:]+)(?::\d+)?
        replacement: $1:$2
      - source_labels: [__meta_kubernetes_namespace]
        action: replace
        target_label: namespace
      - source_labels: [__meta_kubernetes_pod_label_app]
        action: replace
        target_label: app
      - source_labels: [__meta_kubernetes_pod_name]
        action: replace
        target_label: pod

    - job_name: 'kubernetes-nodes'
      kubernetes_sd_configs:
      - role: node
      relabel_configs:
      - action: labelmap
        regex: __meta_kubernetes_node_label_(.+)

    - job_name: 'kubernetes-services'
      kubernetes_sd_configs:
      - role: service
      relabel_configs:
      - action: labelmap
        regex: __meta_kubernetes_service_label_(.+)
```

Ces templates Kubernetes fournissent une base solide pour déployer des applications Scala bancaires en production, avec sécurité, observabilité et haute disponibilité intégrées.
