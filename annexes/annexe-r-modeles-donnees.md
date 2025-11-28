# Annexe R — Modèles de données et schémas

## Schémas de base de données pour systèmes bancaires

Cette annexe présente les modèles de données complets et les schémas SQL pour les systèmes bancaires.

> 💡 **Conseil** : Le design du schéma de base de données impacte directement les performances. Consultez le tableau de classification des types de données pour optimiser vos choix.

### Classification des types de données bancaires

| Type de Donnée | Volumétrie | Fréquence Accès | Criticité | Stratégie de Stockage |
|----------------|------------|-----------------|-----------|----------------------|
| **Transactions** | Très élevée (millions/jour) | Élevée (lecture) | Critique | Partitionnement temporel, index sur account_id |
| **Comptes** | Moyenne (millions) | Très élevée | Critique | Index sur customer_id et iban, cache |
| **Événements (Event Sourcing)** | Très élevée | Faible (replay) | Critique | Append-only, compression, archivage |
| **Consentements PSD2** | Faible (milliers) | Moyenne | Haute | Index sur customer_id et tpp_id |
| **Métriques de risque** | Élevée (millions) | Moyenne | Haute | Agrégation temporelle, index sur portfolio_id |
| **Logs d'audit** | Très élevée | Faible (requêtes) | Moyenne | Partitionnement, archivage après rétention |

> ⚠️ **Attention** : Les tables de transactions et d'événements peuvent croître très rapidement. Planifiez le partitionnement et l'archivage dès la conception.

### Schéma PostgreSQL complet

#### Tables principales

```sql
-- Table des clients
CREATE TABLE customers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    first_name VARCHAR(100) NOT NULL,
    last_name VARCHAR(100) NOT NULL,
    email VARCHAR(255) UNIQUE NOT NULL,
    phone VARCHAR(20),
    date_of_birth DATE NOT NULL,
    address JSONB,
    kyc_status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    version BIGINT NOT NULL DEFAULT 0
);

CREATE INDEX idx_customers_email ON customers(email);
CREATE INDEX idx_customers_kyc_status ON customers(kyc_status);

-- Table des comptes
CREATE TABLE accounts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    customer_id UUID NOT NULL REFERENCES customers(id) ON DELETE RESTRICT,
    iban VARCHAR(34) UNIQUE NOT NULL,
    account_type VARCHAR(20) NOT NULL, -- CHECKING, SAVINGS, INVESTMENT
    currency VARCHAR(3) NOT NULL DEFAULT 'EUR',
    balance_amount DECIMAL(20,2) NOT NULL DEFAULT 0,
    balance_currency VARCHAR(3) NOT NULL DEFAULT 'EUR',
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE', -- ACTIVE, SUSPENDED, CLOSED
    opened_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    closed_at TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    version BIGINT NOT NULL DEFAULT 0,
    CONSTRAINT check_balance_non_negative CHECK (balance_amount >= 0)
);

CREATE INDEX idx_accounts_customer_id ON accounts(customer_id);
CREATE INDEX idx_accounts_iban ON accounts(iban);
CREATE INDEX idx_accounts_status ON accounts(status);
CREATE INDEX idx_accounts_currency ON accounts(currency);

-- Table des transactions
-- ⚠️ Table à fort volume : prévoir partitionnement temporel
-- Formule de croissance estimée : Volume/jour × Taille moyenne × Jours de rétention
-- Exemple : 1M transactions/jour × 500 bytes × 365 jours = ~183 GB/an
CREATE TABLE transactions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    account_id UUID NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    transaction_type VARCHAR(20) NOT NULL, -- DEPOSIT, WITHDRAWAL, TRANSFER, PAYMENT
    amount DECIMAL(20,2) NOT NULL,
    currency VARCHAR(3) NOT NULL,
    direction VARCHAR(10) NOT NULL, -- DEBIT, CREDIT
    status VARCHAR(20) NOT NULL DEFAULT 'PENDING', -- PENDING, COMPLETED, FAILED, CANCELLED
    description TEXT,
    reference VARCHAR(100),
    counterparty_account_id UUID REFERENCES accounts(id),
    executed_at TIMESTAMP,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    metadata JSONB,
    -- Contrainte de validation métier
    CONSTRAINT check_amount_positive CHECK (amount > 0),
    CONSTRAINT check_currency_valid CHECK (currency ~ '^[A-Z]{3}$')
);

CREATE INDEX idx_transactions_account_id ON transactions(account_id);
CREATE INDEX idx_transactions_type ON transactions(transaction_type);
CREATE INDEX idx_transactions_status ON transactions(status);
CREATE INDEX idx_transactions_executed_at ON transactions(executed_at);
CREATE INDEX idx_transactions_reference ON transactions(reference);

-- Table des transferts
CREATE TABLE transfers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    from_account_id UUID NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    to_account_id UUID NOT NULL REFERENCES accounts(id) ON DELETE RESTRICT,
    amount DECIMAL(20,2) NOT NULL,
    currency VARCHAR(3) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'INITIATED',
    initiated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMP,
    failed_at TIMESTAMP,
    failure_reason TEXT,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT check_different_accounts CHECK (from_account_id != to_account_id)
);

CREATE INDEX idx_transfers_from_account ON transfers(from_account_id);
CREATE INDEX idx_transfers_to_account ON transfers(to_account_id);
CREATE INDEX idx_transfers_status ON transfers(status);

-- Table des événements (Event Sourcing)
CREATE TABLE account_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    aggregate_id UUID NOT NULL,
    event_type VARCHAR(50) NOT NULL,
    event_version INTEGER NOT NULL,
    event_data JSONB NOT NULL,
    occurred_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    correlation_id UUID,
    causation_id UUID
);

CREATE INDEX idx_account_events_aggregate_id ON account_events(aggregate_id);
CREATE INDEX idx_account_events_event_type ON account_events(event_type);
CREATE INDEX idx_account_events_occurred_at ON account_events(occurred_at);

-- Table des snapshots (pour Event Sourcing)
CREATE TABLE account_snapshots (
    aggregate_id UUID PRIMARY KEY,
    snapshot_version INTEGER NOT NULL,
    snapshot_data JSONB NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

-- Table des consentements (PSD2)
CREATE TABLE consents (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    customer_id UUID NOT NULL REFERENCES customers(id) ON DELETE CASCADE,
    tpp_id VARCHAR(100) NOT NULL, -- Third Party Provider ID
    scopes TEXT[] NOT NULL, -- ['accounts', 'transactions', 'payments']
    account_ibans TEXT[] NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'ACTIVE', -- ACTIVE, REVOKED, EXPIRED
    valid_from TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    valid_until TIMESTAMP NOT NULL,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_consents_customer_id ON consents(customer_id);
CREATE INDEX idx_consents_tpp_id ON consents(tpp_id);
CREATE INDEX idx_consents_status ON consents(status);

-- Table des risques
CREATE TABLE risk_metrics (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    portfolio_id UUID NOT NULL,
    risk_type VARCHAR(20) NOT NULL, -- MARKET, CREDIT, LIQUIDITY, OPERATIONAL
    metric_name VARCHAR(50) NOT NULL, -- VaR, ExpectedShortfall, etc.
    metric_value DECIMAL(20,4) NOT NULL,
    threshold DECIMAL(20,4),
    breached BOOLEAN NOT NULL DEFAULT FALSE,
    calculated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    metadata JSONB
);

CREATE INDEX idx_risk_metrics_portfolio ON risk_metrics(portfolio_id);
CREATE INDEX idx_risk_metrics_type ON risk_metrics(risk_type);
CREATE INDEX idx_risk_metrics_breached ON risk_metrics(breached);
CREATE INDEX idx_risk_metrics_calculated_at ON risk_metrics(calculated_at);

-- Table d'audit
CREATE TABLE audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id VARCHAR(100),
    action VARCHAR(50) NOT NULL,
    resource_type VARCHAR(50) NOT NULL,
    resource_id UUID,
    result VARCHAR(20) NOT NULL, -- SUCCESS, FAILURE, DENIED
    ip_address INET,
    user_agent TEXT,
    details JSONB,
    created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_audit_logs_user_id ON audit_logs(user_id);
CREATE INDEX idx_audit_logs_action ON audit_logs(action);
CREATE INDEX idx_audit_logs_resource ON audit_logs(resource_type, resource_id);
CREATE INDEX idx_audit_logs_created_at ON audit_logs(created_at);

-- Partitionnement pour les tables volumineuses
-- ✓ Bonnes pratiques : Partitionner par période (mois ou trimestre) pour optimiser les requêtes et l'archivage
CREATE TABLE transactions_2024 PARTITION OF transactions
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

CREATE TABLE transactions_2025 PARTITION OF transactions
    FOR VALUES FROM ('2025-01-01') TO ('2026-01-01');

-- Partitionnement mensuel pour très gros volumes
CREATE TABLE transactions_2024_01 PARTITION OF transactions_2024
    FOR VALUES FROM ('2024-01-01') TO ('2024-02-01');
CREATE TABLE transactions_2024_02 PARTITION OF transactions_2024
    FOR VALUES FROM ('2024-02-01') TO ('2024-03-01');
-- ... etc
```

### Tableau de stratégies d'indexation

| Type d'Index | Colonnes | Usage | Impact Performance |
|--------------|----------|-------|-------------------|
| **B-Tree (défaut)** | account_id, executed_at | Requêtes d'égalité et de plage | Élevé pour lectures |
| **Hash** | id (PK) | Recherche exacte uniquement | Très élevé pour égalité |
| **GIN (JSONB)** | metadata | Recherche dans JSON | Élevé pour requêtes JSON |
| **BRIN** | executed_at | Grandes tables triées | Faible overhead, bon pour plages |
| **Composite** | (account_id, executed_at) | Requêtes multi-colonnes | Optimal pour patterns spécifiques |

> 💡 **Conseil** : Utilisez BRIN pour les colonnes temporelles dans les grandes tables partitionnées. L'overhead est minimal comparé à B-Tree.

### Formules de dimensionnement

**Taille estimée d'une table :**
```
Taille Table = (Nombre de lignes) × (Taille moyenne ligne) × (Overhead)
Overhead ≈ 20-30% (indexes, fragmentation)
```

**Taille d'un index :**
```
Taille Index ≈ (Nombre de lignes) × (Taille clé) × 1.5
```

**Exemple de calcul pour la table transactions :**
- Nombre de transactions : 1,000,000/jour × 365 = 365,000,000/an
- Taille moyenne ligne : 500 bytes
- Calcul : 365,000,000 × 500 × 1.25 = ~228 GB/an (avec overhead)

> ⚠️ **Attention** : Les index améliorent les lectures mais ralentissent les écritures. Créez uniquement les index nécessaires et surveillez leur utilisation.

### Modèles Scala correspondants

#### Domain Models

```scala
package com.bank.persistence.models

import java.time.{Instant, LocalDate}
import java.util.UUID
import io.circe.generic.auto._

case class Customer(
  id: UUID,
  firstName: String,
  lastName: String,
  email: String,
  phone: Option[String],
  dateOfBirth: LocalDate,
  address: Address,
  kycStatus: KYCStatus,
  createdAt: Instant,
  updatedAt: Instant,
  version: Long
)

case class Address(
  street: String,
  city: String,
  postalCode: String,
  country: String
)

sealed trait KYCStatus
object KYCStatus {
  case object Pending extends KYCStatus
  case object Verified extends KYCStatus
  case object Rejected extends KYCStatus
}

case class Account(
  id: UUID,
  customerId: UUID,
  iban: String,
  accountType: AccountType,
  currency: String,
  balanceAmount: BigDecimal,
  balanceCurrency: String,
  status: AccountStatus,
  openedAt: Instant,
  closedAt: Option[Instant],
  createdAt: Instant,
  updatedAt: Instant,
  version: Long
)

sealed trait AccountType
object AccountType {
  case object Checking extends AccountType
  case object Savings extends AccountType
  case object Investment extends AccountType
}

sealed trait AccountStatus
object AccountStatus {
  case object Active extends AccountStatus
  case object Suspended extends AccountStatus
  case object Closed extends AccountStatus
}

case class Transaction(
  id: UUID,
  accountId: UUID,
  transactionType: TransactionType,
  amount: BigDecimal,
  currency: String,
  direction: TransactionDirection,
  status: TransactionStatus,
  description: Option[String],
  reference: Option[String],
  counterpartyAccountId: Option[UUID],
  executedAt: Option[Instant],
  createdAt: Instant,
  updatedAt: Instant,
  metadata: Map[String, String]
)

sealed trait TransactionType
object TransactionType {
  case object Deposit extends TransactionType
  case object Withdrawal extends TransactionType
  case object Transfer extends TransactionType
  case object Payment extends TransactionType
}

sealed trait TransactionDirection
object TransactionDirection {
  case object Debit extends TransactionDirection
  case object Credit extends TransactionDirection
}

sealed trait TransactionStatus
object TransactionStatus {
  case object Pending extends TransactionStatus
  case object Completed extends TransactionStatus
  case object Failed extends TransactionStatus
  case object Cancelled extends TransactionStatus
}
```

### Vues et fonctions SQL

#### Vues pour reporting

```sql
-- Vue des soldes de comptes par client
CREATE VIEW customer_account_balances AS
SELECT 
    c.id AS customer_id,
    c.first_name || ' ' || c.last_name AS customer_name,
    a.id AS account_id,
    a.iban,
    a.account_type,
    a.balance_amount,
    a.balance_currency,
    a.status
FROM customers c
JOIN accounts a ON c.id = a.customer_id
WHERE a.status = 'ACTIVE';

-- Vue des transactions récentes
CREATE VIEW recent_transactions AS
SELECT 
    t.id,
    t.account_id,
    a.iban,
    t.transaction_type,
    t.amount,
    t.currency,
    t.direction,
    t.status,
    t.executed_at,
    t.description
FROM transactions t
JOIN accounts a ON t.account_id = a.id
WHERE t.executed_at >= CURRENT_DATE - INTERVAL '30 days'
ORDER BY t.executed_at DESC;

-- Fonction pour calculer le solde total d'un client
CREATE OR REPLACE FUNCTION get_customer_total_balance(customer_uuid UUID)
RETURNS TABLE (
    currency VARCHAR(3),
    total_balance DECIMAL(20,2)
) AS $$
BEGIN
    RETURN QUERY
    SELECT 
        a.balance_currency,
        SUM(a.balance_amount) AS total_balance
    FROM accounts a
    WHERE a.customer_id = customer_uuid
      AND a.status = 'ACTIVE'
    GROUP BY a.balance_currency;
END;
$$ LANGUAGE plpgsql;
```

### Migrations avec Flyway

#### Structure de migration

```sql
-- V1__Initial_schema.sql
-- (Contenu du schéma principal ci-dessus)

-- V2__Add_indexes.sql
CREATE INDEX CONCURRENTLY idx_transactions_account_date 
    ON transactions(account_id, executed_at DESC);

-- V3__Add_partitioning.sql
CREATE TABLE transactions_2024 PARTITION OF transactions
    FOR VALUES FROM ('2024-01-01') TO ('2025-01-01');

-- V4__Add_audit_triggers.sql
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = CURRENT_TIMESTAMP;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_accounts_updated_at
    BEFORE UPDATE ON accounts
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();
```

Ces modèles de données fournissent une base solide pour les systèmes bancaires avec support de l'Event Sourcing, de l'audit et de la conformité réglementaire.

