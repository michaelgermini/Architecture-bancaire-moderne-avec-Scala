# Annexe O — Exemples de pipelines CI/CD complets

## Pipelines de déploiement continu pour systèmes bancaires

Cette annexe présente des exemples complets de pipelines CI/CD pour déployer des applications bancaires Scala en production.

### Pipeline GitHub Actions

#### Pipeline complet multi-environnements

```yaml
# .github/workflows/ci-cd.yml
name: Banking Service CI/CD

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]

env:
  SCALA_VERSION: "2.13.8"
  SBT_VERSION: "1.8.2"
  DOCKER_REGISTRY: "banking-registry.azurecr.io"
  KUBERNETES_NAMESPACE: "banking-prod"

jobs:
  # Job 1: Tests unitaires et qualité du code
  test:
    name: Tests and Code Quality
    runs-on: ubuntu-latest
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
      with:
        fetch-depth: 0
    
    - name: Set up JDK 11
      uses: actions/setup-java@v3
      with:
        java-version: '11'
        distribution: 'temurin'
    
    - name: Cache SBT dependencies
      uses: actions/cache@v3
      with:
        path: |
          ~/.sbt
          ~/.ivy2/cache
        key: ${{ runner.os }}-sbt-${{ hashFiles('**/build.sbt') }}
    
    - name: Run Scalafmt check
      run: sbt scalafmtCheckAll
    
    - name: Run Scalastyle
      run: sbt scalastyle
    
    - name: Run unit tests
      run: sbt test
    
    - name: Run property-based tests
      run: sbt testOnly "*Properties"
    
    - name: Generate coverage report
      run: sbt coverage test coverageReport
    
    - name: Upload coverage to Codecov
      uses: codecov/codecov-action@v3
      with:
        file: ./target/scala-2.13/scoverage-report/scoverage.xml
        flags: unittests
    
    - name: Check coverage threshold
      run: |
        COVERAGE=$(sbt coverageReport | grep "Statement coverage" | awk '{print $3}' | sed 's/%//')
        if (( $(echo "$COVERAGE < 80" | bc -l) )); then
          echo "Coverage $COVERAGE% is below threshold of 80%"
          exit 1
        fi

  # Job 2: Tests d'intégration
  integration-test:
    name: Integration Tests
    runs-on: ubuntu-latest
    needs: test
    
    services:
      postgres:
        image: postgres:14-alpine
        env:
          POSTGRES_DB: banking_test
          POSTGRES_USER: banking
          POSTGRES_PASSWORD: banking
        options: >-
          --health-cmd pg_isready
          --health-interval 10s
          --health-timeout 5s
          --health-retries 5
        ports:
          - 5432:5432
      
      kafka:
        image: confluentinc/cp-kafka:7.2.0
        env:
          KAFKA_BROKER_ID: 1
          KAFKA_ZOOKEEPER_CONNECT: zookeeper:2181
          KAFKA_ADVERTISED_LISTENERS: PLAINTEXT://localhost:9092
        ports:
          - 9092:9092
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
    
    - name: Set up JDK 11
      uses: actions/setup-java@v3
      with:
        java-version: '11'
        distribution: 'temurin'
    
    - name: Run integration tests
      run: sbt it:test
      env:
        DB_URL: jdbc:postgresql://localhost:5432/banking_test
        KAFKA_BOOTSTRAP_SERVERS: localhost:9092

  # Job 3: Build et tests de charge
  performance-test:
    name: Performance Tests
    runs-on: ubuntu-latest
    needs: test
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
    
    - name: Set up JDK 11
      uses: actions/setup-java@v3
      with:
        java-version: '11'
        distribution: 'temurin'
    
    - name: Build application
      run: sbt assembly
    
    - name: Start application
      run: |
        java -jar target/scala-2.13/banking-service.jar &
        sleep 30
    
    - name: Run Gatling tests
      run: sbt gatling:test
    
    - name: Upload Gatling reports
      uses: actions/upload-artifact@v3
      with:
        name: gatling-reports
        path: target/gatling/

  # Job 4: Build Docker image
  build:
    name: Build Docker Image
    runs-on: ubuntu-latest
    needs: [test, integration-test]
    if: github.ref == 'refs/heads/main' || github.ref == 'refs/heads/develop'
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
    
    - name: Set up Docker Buildx
      uses: docker/setup-buildx-action@v2
    
    - name: Login to Azure Container Registry
      uses: docker/login-action@v2
      with:
        registry: ${{ env.DOCKER_REGISTRY }}
        username: ${{ secrets.ACR_USERNAME }}
        password: ${{ secrets.ACR_PASSWORD }}
    
    - name: Build and push Docker image
      uses: docker/build-push-action@v4
      with:
        context: .
        push: true
        tags: |
          ${{ env.DOCKER_REGISTRY }}/banking-service:${{ github.sha }}
          ${{ env.DOCKER_REGISTRY }}/banking-service:latest
        cache-from: type=registry,ref=${{ env.DOCKER_REGISTRY }}/banking-service:buildcache
        cache-to: type=registry,ref=${{ env.DOCKER_REGISTRY }}/banking-service:buildcache,mode=max

  # Job 5: Déploiement staging
  deploy-staging:
    name: Deploy to Staging
    runs-on: ubuntu-latest
    needs: build
    if: github.ref == 'refs/heads/develop'
    environment: staging
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
    
    - name: Set up kubectl
      uses: azure/setup-kubectl@v3
    
    - name: Configure kubectl
      run: |
        az login --service-principal \
          -u ${{ secrets.AZURE_CLIENT_ID }} \
          -p ${{ secrets.AZURE_CLIENT_SECRET }} \
          --tenant ${{ secrets.AZURE_TENANT_ID }}
        az aks get-credentials \
          --resource-group banking-rg \
          --name banking-aks-staging
    
    - name: Deploy to Kubernetes
      run: |
        kubectl set image deployment/banking-service \
          banking-service=${{ env.DOCKER_REGISTRY }}/banking-service:${{ github.sha }} \
          -n banking-staging
        kubectl rollout status deployment/banking-service -n banking-staging
    
    - name: Run smoke tests
      run: |
        kubectl port-forward svc/banking-service 8080:80 -n banking-staging &
        sleep 10
        curl -f http://localhost:8080/health || exit 1

  # Job 6: Déploiement production
  deploy-production:
    name: Deploy to Production
    runs-on: ubuntu-latest
    needs: [build, performance-test]
    if: github.ref == 'refs/heads/main'
    environment: production
    
    steps:
    - name: Checkout code
      uses: actions/checkout@v3
    
    - name: Set up kubectl
      uses: azure/setup-kubectl@v3
    
    - name: Configure kubectl
      run: |
        az login --service-principal \
          -u ${{ secrets.AZURE_CLIENT_ID }} \
          -p ${{ secrets.AZURE_CLIENT_SECRET }} \
          --tenant ${{ secrets.AZURE_TENANT_ID }}
        az aks get-credentials \
          --resource-group banking-rg \
          --name banking-aks-prod
    
    - name: Deploy to Kubernetes (Blue-Green)
      run: |
        # Déploiement blue-green
        kubectl apply -f k8s/production/blue-deployment.yaml
        kubectl set image deployment/banking-service-blue \
          banking-service=${{ env.DOCKER_REGISTRY }}/banking-service:${{ github.sha }} \
          -n banking-prod
        kubectl rollout status deployment/banking-service-blue -n banking-prod
        
        # Tests sur blue
        kubectl port-forward svc/banking-service-blue 8080:80 -n banking-prod &
        sleep 10
        ./scripts/smoke-tests.sh http://localhost:8080
        
        # Switch traffic to blue
        kubectl patch service banking-service -n banking-prod \
          -p '{"spec":{"selector":{"version":"blue"}}}'
        
        # Wait and verify
        sleep 30
        ./scripts/health-check.sh
        
        # Scale down green
        kubectl scale deployment/banking-service-green --replicas=0 -n banking-prod
    
    - name: Notify deployment
      if: success()
      run: |
        curl -X POST ${{ secrets.SLACK_WEBHOOK }} \
          -H 'Content-Type: application/json' \
          -d '{"text":"✅ Production deployment successful: ${{ github.sha }}"}'
    
    - name: Rollback on failure
      if: failure()
      run: |
        kubectl patch service banking-service -n banking-prod \
          -p '{"spec":{"selector":{"version":"green"}}}'
        curl -X POST ${{ secrets.SLACK_WEBHOOK }} \
          -H 'Content-Type: application/json' \
          -d '{"text":"❌ Production deployment failed, rolled back"}'
```

### Pipeline Jenkins

#### Jenkinsfile complet

```groovy
// Jenkinsfile
pipeline {
    agent any
    
    environment {
        SCALA_VERSION = '2.13.8'
        SBT_VERSION = '1.8.2'
        DOCKER_REGISTRY = 'banking-registry.azurecr.io'
        KUBERNETES_NAMESPACE = 'banking-prod'
    }
    
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        
        stage('Build') {
            steps {
                sh 'sbt clean compile'
            }
        }
        
        stage('Test') {
            parallel {
                stage('Unit Tests') {
                    steps {
                        sh 'sbt test'
                    }
                }
                stage('Integration Tests') {
                    steps {
                        sh 'sbt it:test'
                    }
                }
                stage('Code Quality') {
                    steps {
                        sh 'sbt scalafmtCheckAll scalastyle'
                    }
                }
            }
        }
        
        stage('Coverage') {
            steps {
                sh 'sbt coverage test coverageReport'
                publishHTML([
                    reportDir: 'target/scala-2.13/scoverage-report',
                    reportFiles: 'index.html',
                    reportName: 'Coverage Report'
                ])
            }
        }
        
        stage('Build Docker Image') {
            when {
                anyOf {
                    branch 'main'
                    branch 'develop'
                }
            }
            steps {
                script {
                    def imageTag = "${env.DOCKER_REGISTRY}/banking-service:${env.BUILD_NUMBER}"
                    def imageLatest = "${env.DOCKER_REGISTRY}/banking-service:latest"
                    
                    sh """
                        docker build -t ${imageTag} -t ${imageLatest} .
                        docker push ${imageTag}
                        docker push ${imageLatest}
                    """
                }
            }
        }
        
        stage('Deploy to Staging') {
            when {
                branch 'develop'
            }
            steps {
                script {
                    sh """
                        kubectl set image deployment/banking-service \
                          banking-service=${env.DOCKER_REGISTRY}/banking-service:${env.BUILD_NUMBER} \
                          -n banking-staging
                        kubectl rollout status deployment/banking-service -n banking-staging
                    """
                }
            }
        }
        
        stage('Deploy to Production') {
            when {
                branch 'main'
            }
            steps {
                script {
                    // Blue-Green deployment
                    sh """
                        kubectl set image deployment/banking-service-blue \
                          banking-service=${env.DOCKER_REGISTRY}/banking-service:${env.BUILD_NUMBER} \
                          -n banking-prod
                        kubectl rollout status deployment/banking-service-blue -n banking-prod
                    """
                    
                    // Smoke tests
                    sh './scripts/smoke-tests.sh'
                    
                    // Switch traffic
                    sh """
                        kubectl patch service banking-service -n banking-prod \
                          -p '{"spec":{"selector":{"version":"blue"}}}'
                    """
                }
            }
        }
    }
    
    post {
        success {
            emailext(
                subject: "Build Success: ${env.JOB_NAME} - ${env.BUILD_NUMBER}",
                body: "Build succeeded",
                to: "${env.CHANGE_AUTHOR_EMAIL}"
            )
        }
        failure {
            emailext(
                subject: "Build Failed: ${env.JOB_NAME} - ${env.BUILD_NUMBER}",
                body: "Build failed",
                to: "${env.CHANGE_AUTHOR_EMAIL}"
            )
        }
    }
}
```

### Pipeline GitLab CI

#### .gitlab-ci.yml complet

```yaml
# .gitlab-ci.yml
stages:
  - test
  - build
  - deploy-staging
  - deploy-production

variables:
  SCALA_VERSION: "2.13.8"
  SBT_VERSION: "1.8.2"
  DOCKER_REGISTRY: "banking-registry.azurecr.io"

# Cache SBT dependencies
.sbt_cache: &sbt_cache
  cache:
    key: sbt-$CI_COMMIT_REF_SLUG
    paths:
      - .sbt
      - target

# Test stage
unit-tests:
  stage: test
  image: hseeberger/scala-sbt:11.0.14.1_1.6.2_2.13.8
  <<: *sbt_cache
  script:
    - sbt test
  coverage: '/Statement coverage: \d+\.\d+%/' 
  artifacts:
    reports:
      coverage_report:
        coverage_format: cobertura
        path: target/scala-2.13/scoverage-report/cobertura.xml

integration-tests:
  stage: test
  image: hseeberger/scala-sbt:11.0.14.1_1.6.2_2.13.8
  services:
    - postgres:14-alpine
    - confluentinc/cp-kafka:7.2.0
  variables:
    DB_URL: "jdbc:postgresql://postgres:5432/banking_test"
    KAFKA_BOOTSTRAP_SERVERS: "kafka:9092"
  <<: *sbt_cache
  script:
    - sbt it:test

code-quality:
  stage: test
  image: hseeberger/scala-sbt:11.0.14.1_1.6.2_2.13.8
  <<: *sbt_cache
  script:
    - sbt scalafmtCheckAll
    - sbt scalastyle

# Build stage
build-docker:
  stage: build
  image: docker:20.10
  services:
    - docker:20.10-dind
  before_script:
    - docker login -u $ACR_USERNAME -p $ACR_PASSWORD $DOCKER_REGISTRY
  script:
    - docker build -t $DOCKER_REGISTRY/banking-service:$CI_COMMIT_SHA .
    - docker build -t $DOCKER_REGISTRY/banking-service:latest .
    - docker push $DOCKER_REGISTRY/banking-service:$CI_COMMIT_SHA
    - docker push $DOCKER_REGISTRY/banking-service:latest
  only:
    - main
    - develop

# Deploy staging
deploy-staging:
  stage: deploy-staging
  image: bitnami/kubectl:latest
  script:
    - kubectl config use-context staging
    - kubectl set image deployment/banking-service 
        banking-service=$DOCKER_REGISTRY/banking-service:$CI_COMMIT_SHA 
        -n banking-staging
    - kubectl rollout status deployment/banking-service -n banking-staging
  environment:
    name: staging
    url: https://staging.banking.com
  only:
    - develop

# Deploy production
deploy-production:
  stage: deploy-production
  image: bitnami/kubectl:latest
  script:
    - kubectl config use-context production
    - kubectl set image deployment/banking-service-blue 
        banking-service=$DOCKER_REGISTRY/banking-service:$CI_COMMIT_SHA 
        -n banking-prod
    - kubectl rollout status deployment/banking-service-blue -n banking-prod
    - ./scripts/smoke-tests.sh
    - kubectl patch service banking-service -n banking-prod 
        -p '{"spec":{"selector":{"version":"blue"}}}'
  environment:
    name: production
    url: https://api.banking.com
  only:
    - main
  when: manual
```

### Scripts de déploiement

#### Script de smoke tests

```bash
#!/bin/bash
# scripts/smoke-tests.sh

set -e

API_URL=${1:-http://localhost:8080}

echo "Running smoke tests against $API_URL"

# Test health endpoint
echo "Testing health endpoint..."
curl -f "$API_URL/health" || exit 1

# Test readiness endpoint
echo "Testing readiness endpoint..."
curl -f "$API_URL/health/ready" || exit 1

# Test metrics endpoint
echo "Testing metrics endpoint..."
curl -f "$API_URL/metrics" || exit 1

# Test API endpoint
echo "Testing API endpoint..."
ACCOUNT_ID=$(curl -X POST "$API_URL/api/v1/accounts" \
  -H "Content-Type: application/json" \
  -d '{
    "customerId": "123e4567-e89b-12d3-a456-426614174000",
    "iban": "FR1420041010050500013M02606",
    "initialBalance": 1000.00,
    "currency": "EUR"
  }' | jq -r '.id')

if [ -z "$ACCOUNT_ID" ]; then
  echo "Failed to create account"
  exit 1
fi

echo "Smoke tests passed!"
```

#### Script de rollback

```bash
#!/bin/bash
# scripts/rollback.sh

set -e

NAMESPACE=${1:-banking-prod}
VERSION=${2:-green}

echo "Rolling back to $VERSION version in $NAMESPACE"

kubectl patch service banking-service -n $NAMESPACE \
  -p "{\"spec\":{\"selector\":{\"version\":\"$VERSION\"}}}"

kubectl rollout status deployment/banking-service-$VERSION -n $NAMESPACE

echo "Rollback completed"
```

Ces pipelines CI/CD complets permettent un déploiement fiable et automatisé des applications bancaires Scala en production.

