
-- =========================================================
-- NEXUS LLM GATEWAY
-- Database schema: PostgreSQL 16 + pgvector
-- =========================================================

CREATE EXTENSION IF NOT EXISTS vector;


-- =========================================================
-- 1. ORGANIZATIONS
-- Each organization is a tenant in Nexus.
-- =========================================================

CREATE TABLE organizations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name VARCHAR(150) NOT NULL,
    slug VARCHAR(100) NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- =========================================================
-- 2. USERS
-- =========================================================

CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    email VARCHAR(255) NOT NULL UNIQUE,
    full_name VARCHAR(150),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- =========================================================
-- 3. ORGANIZATION MEMBERSHIPS
-- Connects users to organizations.
-- =========================================================

CREATE TABLE organization_memberships (
    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    user_id UUID NOT NULL
        REFERENCES users(id) ON DELETE CASCADE,

    role VARCHAR(30) NOT NULL DEFAULT 'member'
        CHECK (role IN ('owner', 'admin', 'member', 'viewer')),

    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (organization_id, user_id)
);


-- =========================================================
-- 4. TEAMS
-- =========================================================

CREATE TABLE teams (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    name VARCHAR(120) NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, name),
    UNIQUE (organization_id, id)
);


-- =========================================================
-- 5. TEAM MEMBERSHIPS
-- A user must belong to the organization before joining a team.
-- =========================================================

CREATE TABLE team_memberships (
    organization_id UUID NOT NULL,
    team_id UUID NOT NULL,
    user_id UUID NOT NULL,

    role VARCHAR(30) NOT NULL DEFAULT 'member'
        CHECK (role IN ('owner', 'admin', 'member', 'viewer')),

    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    PRIMARY KEY (team_id, user_id),

    FOREIGN KEY (organization_id, team_id)
        REFERENCES teams(organization_id, id) ON DELETE CASCADE,

    FOREIGN KEY (organization_id, user_id)
        REFERENCES organization_memberships(organization_id, user_id)
        ON DELETE CASCADE
);

CREATE INDEX idx_team_memberships_user
    ON team_memberships(user_id);


-- =========================================================
-- 6. APPLICATIONS
-- Applications that use the Nexus gateway.
-- =========================================================

CREATE TABLE applications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    team_id UUID,

    name VARCHAR(150) NOT NULL,
    description TEXT,

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    FOREIGN KEY (organization_id, team_id)
        REFERENCES teams(organization_id, id),

    UNIQUE (organization_id, id)
);

CREATE INDEX idx_applications_organization
    ON applications(organization_id);


-- =========================================================
-- 7. API KEYS
-- Store only hashed API keys. Never store plaintext keys.
-- =========================================================

CREATE TABLE api_keys (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL,
    application_id UUID NOT NULL,

    name VARCHAR(100) NOT NULL,
    key_prefix VARCHAR(20) NOT NULL,
    key_hash VARCHAR(255) NOT NULL UNIQUE,

    scopes TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],

    expires_at TIMESTAMPTZ,
    last_used_at TIMESTAMPTZ,
    revoked_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    FOREIGN KEY (organization_id, application_id)
        REFERENCES applications(organization_id, id)
        ON DELETE CASCADE,

    UNIQUE (organization_id, application_id, id)
);

CREATE INDEX idx_api_keys_application
    ON api_keys(application_id);

CREATE INDEX idx_api_keys_prefix
    ON api_keys(key_prefix);


-- =========================================================
-- 8. PROVIDERS
-- Examples: OpenAI, Google, Anthropic.
-- =========================================================

CREATE TABLE providers (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    name VARCHAR(100) NOT NULL UNIQUE,
    display_name VARCHAR(150) NOT NULL,

    base_url TEXT,
    secret_reference TEXT,

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);


-- =========================================================
-- 9. MODELS
-- Each provider can offer multiple models.
-- =========================================================

CREATE TABLE models (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    provider_id UUID NOT NULL
        REFERENCES providers(id) ON DELETE RESTRICT,

    model_name VARCHAR(150) NOT NULL,

    context_window INTEGER NOT NULL
        CHECK (context_window > 0),

    input_cost_per_1m_tokens NUMERIC(20, 10) NOT NULL
        CHECK (input_cost_per_1m_tokens >= 0),

    output_cost_per_1m_tokens NUMERIC(20, 10) NOT NULL
        CHECK (output_cost_per_1m_tokens >= 0),

    currency CHAR(3) NOT NULL DEFAULT 'USD',

    capabilities TEXT[] NOT NULL DEFAULT ARRAY[]::TEXT[],

    supports_streaming BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (provider_id, model_name),
    UNIQUE (provider_id, id)
);

CREATE INDEX idx_models_provider
    ON models(provider_id);

CREATE INDEX idx_models_active
    ON models(is_active);


-- =========================================================
-- 10. ROUTING POLICIES
-- Defines how Nexus selects an LLM model.
-- =========================================================

CREATE TABLE routing_policies (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    name VARCHAR(120) NOT NULL,

    strategy VARCHAR(50) NOT NULL
        CHECK (
            strategy IN (
                'cost_optimized',
                'latency_optimized',
                'quality_first',
                'cost_quality_aware',
                'manual'
            )
        ),

    configuration JSONB NOT NULL DEFAULT '{}'::JSONB,

    is_default BOOLEAN NOT NULL DEFAULT FALSE,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (organization_id, name),
    UNIQUE (organization_id, id)
);

CREATE UNIQUE INDEX idx_one_default_routing_policy
    ON routing_policies(organization_id)
    WHERE is_default = TRUE AND is_active = TRUE;


-- =========================================================
-- 11. LLM REQUESTS
-- One record for each incoming request to Nexus.
-- =========================================================

CREATE TABLE llm_requests (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL,
    team_id UUID,
    application_id UUID NOT NULL,

    api_key_id UUID,
    routing_policy_id UUID,

    requested_model VARCHAR(150) NOT NULL,
    selected_model_id UUID
        REFERENCES models(id) ON DELETE SET NULL,

    task_type VARCHAR(50),

    status VARCHAR(30) NOT NULL DEFAULT 'pending'
        CHECK (
            status IN (
                'pending',
                'processing',
                'completed',
                'failed',
                'rejected'
            )
        ),

    idempotency_key VARCHAR(255),

    request_metadata JSONB NOT NULL DEFAULT '{}'::JSONB,

    error_code VARCHAR(100),

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,

    latency_ms INTEGER
        CHECK (latency_ms IS NULL OR latency_ms >= 0),

    FOREIGN KEY (organization_id, team_id)
        REFERENCES teams(organization_id, id),

    FOREIGN KEY (organization_id, application_id)
        REFERENCES applications(organization_id, id),

    FOREIGN KEY (organization_id, application_id, api_key_id)
        REFERENCES api_keys(organization_id, application_id, id)
        ON DELETE SET NULL (api_key_id),

    FOREIGN KEY (organization_id, routing_policy_id)
        REFERENCES routing_policies(organization_id, id)
        ON DELETE SET NULL (routing_policy_id),

    UNIQUE (application_id, idempotency_key)
);

CREATE INDEX idx_requests_organization
    ON llm_requests(organization_id, created_at DESC);

CREATE INDEX idx_requests_application
    ON llm_requests(application_id, created_at DESC);

CREATE INDEX idx_requests_status
    ON llm_requests(status);

CREATE INDEX idx_requests_created_at
    ON llm_requests(created_at DESC);


-- =========================================================
-- 12. PROVIDER ATTEMPTS
-- Each actual provider execution, including retries/fallbacks.
-- One request can have multiple attempts.
-- =========================================================

CREATE TABLE provider_attempts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    request_id UUID NOT NULL
        REFERENCES llm_requests(id) ON DELETE RESTRICT,

    model_id UUID NOT NULL
        REFERENCES models(id) ON DELETE RESTRICT,

    attempt_number INTEGER NOT NULL
        CHECK (attempt_number > 0),

    status VARCHAR(30) NOT NULL
        CHECK (
            status IN (
                'pending',
                'success',
                'failed',
                'timeout',
                'rate_limited',
                'cancelled'
            )
        ),

    is_fallback BOOLEAN NOT NULL DEFAULT FALSE,

    latency_ms INTEGER
        CHECK (latency_ms IS NULL OR latency_ms >= 0),

    provider_request_id VARCHAR(255),

    error_code VARCHAR(100),
    error_message TEXT,

    started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    completed_at TIMESTAMPTZ,

    UNIQUE (request_id, attempt_number)
);

CREATE INDEX idx_attempts_request
    ON provider_attempts(request_id);

CREATE INDEX idx_attempts_model
    ON provider_attempts(model_id);

CREATE INDEX idx_attempts_status
    ON provider_attempts(status);


-- =========================================================
-- 13. USAGE RECORDS
-- Token consumption and estimated cost per attempt.
-- =========================================================

CREATE TABLE usage_records (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    request_id UUID NOT NULL
        REFERENCES llm_requests(id) ON DELETE RESTRICT,

    attempt_id UUID NOT NULL UNIQUE
        REFERENCES provider_attempts(id) ON DELETE RESTRICT,

    input_tokens BIGINT NOT NULL DEFAULT 0
        CHECK (input_tokens >= 0),

    output_tokens BIGINT NOT NULL DEFAULT 0
        CHECK (output_tokens >= 0),

    total_tokens BIGINT GENERATED ALWAYS AS
        (input_tokens + output_tokens) STORED,

    estimated_cost NUMERIC(20, 10) NOT NULL DEFAULT 0
        CHECK (estimated_cost >= 0),

    currency CHAR(3) NOT NULL DEFAULT 'USD',

    usage_source VARCHAR(30) NOT NULL DEFAULT 'provider'
        CHECK (usage_source IN ('provider', 'estimated')),

    recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_usage_request
    ON usage_records(request_id);

CREATE INDEX idx_usage_recorded_at
    ON usage_records(recorded_at DESC);


-- =========================================================
-- 14. BUDGETS
-- Supports organization, team and application budgets.
-- =========================================================

CREATE TABLE budgets (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    team_id UUID,
    application_id UUID,

    name VARCHAR(120) NOT NULL,

    budget_limit NUMERIC(20, 10) NOT NULL
        CHECK (budget_limit > 0),

    spent_amount NUMERIC(20, 10) NOT NULL DEFAULT 0
        CHECK (spent_amount >= 0),

    reserved_amount NUMERIC(20, 10) NOT NULL DEFAULT 0
        CHECK (reserved_amount >= 0),

    currency CHAR(3) NOT NULL DEFAULT 'USD',

    period_start TIMESTAMPTZ NOT NULL,
    period_end TIMESTAMPTZ NOT NULL,

    is_active BOOLEAN NOT NULL DEFAULT TRUE,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    CHECK (period_end > period_start),
    CHECK (team_id IS NULL OR application_id IS NULL),

    FOREIGN KEY (organization_id, team_id)
        REFERENCES teams(organization_id, id),

    FOREIGN KEY (organization_id, application_id)
        REFERENCES applications(organization_id, id)
);

CREATE UNIQUE INDEX idx_org_budget_period
    ON budgets(organization_id, period_start, period_end)
    WHERE team_id IS NULL AND application_id IS NULL;

CREATE UNIQUE INDEX idx_team_budget_period
    ON budgets(organization_id, team_id, period_start, period_end)
    WHERE team_id IS NOT NULL;

CREATE UNIQUE INDEX idx_app_budget_period
    ON budgets(organization_id, application_id, period_start, period_end)
    WHERE application_id IS NOT NULL;


-- =========================================================
-- 15. BUDGET RESERVATIONS
-- Temporarily reserves funds before an LLM request executes.
-- =========================================================

CREATE TABLE budget_reservations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    budget_id UUID NOT NULL
        REFERENCES budgets(id) ON DELETE RESTRICT,

    request_id UUID NOT NULL
        REFERENCES llm_requests(id) ON DELETE RESTRICT,

    reserved_amount NUMERIC(20, 10) NOT NULL
        CHECK (reserved_amount > 0),

    status VARCHAR(20) NOT NULL DEFAULT 'reserved'
        CHECK (
            status IN ('reserved', 'captured', 'released', 'expired')
        ),

    expires_at TIMESTAMPTZ,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    UNIQUE (budget_id, request_id)
);

CREATE INDEX idx_reservations_budget
    ON budget_reservations(budget_id);

CREATE INDEX idx_reservations_status
    ON budget_reservations(status);


-- =========================================================
-- 16. BUDGET LEDGER
-- Records every budget movement.
-- amount_delta is signed:
-- Positive = amount added to spending/reservations.
-- Negative = amount released or reversed.
-- =========================================================

CREATE TABLE budget_ledger (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    budget_id UUID NOT NULL
        REFERENCES budgets(id) ON DELETE RESTRICT,

    reservation_id UUID
        REFERENCES budget_reservations(id) ON DELETE RESTRICT,

    event_type VARCHAR(30) NOT NULL
        CHECK (
            event_type IN ('reserve', 'capture', 'release', 'adjustment')
        ),

    amount_delta NUMERIC(20, 10) NOT NULL
        CHECK (amount_delta <> 0),

    description TEXT,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_budget_ledger_budget
    ON budget_ledger(budget_id, created_at DESC);


-- =========================================================
-- 17. SEMANTIC CACHE ENTRIES
-- Stores exact and semantic cache data.
-- BGE-M3 dense embeddings use 1024 dimensions.
-- =========================================================

CREATE TABLE semantic_cache_entries (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL,
    application_id UUID NOT NULL,

    cache_key VARCHAR(255) NOT NULL,

    embedding VECTOR(1024),

    cached_response JSONB NOT NULL,

    model_id UUID
        REFERENCES models(id) ON DELETE SET NULL,

    expires_at TIMESTAMPTZ NOT NULL,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),

    FOREIGN KEY (organization_id, application_id)
        REFERENCES applications(organization_id, id)
        ON DELETE CASCADE,

    UNIQUE (application_id, cache_key)
);

CREATE INDEX idx_semantic_cache_application
    ON semantic_cache_entries(application_id);

CREATE INDEX idx_semantic_cache_expiry
    ON semantic_cache_entries(expires_at);

CREATE INDEX idx_semantic_cache_embedding
    ON semantic_cache_entries
    USING hnsw (embedding vector_cosine_ops);


-- =========================================================
-- 18. AUDIT LOGS
-- Tracks important administrative and security actions.
-- =========================================================

CREATE TABLE audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    organization_id UUID NOT NULL
        REFERENCES organizations(id) ON DELETE CASCADE,

    user_id UUID
        REFERENCES users(id) ON DELETE SET NULL,

    action VARCHAR(100) NOT NULL,
    resource_type VARCHAR(100) NOT NULL,
    resource_id UUID,

    details JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_organization
    ON audit_logs(organization_id, created_at DESC);

CREATE INDEX idx_audit_resource
    ON audit_logs(resource_type, resource_id);


-- =========================================================
-- END OF NEXUS DATABASE SCHEMA
-- =========================================================
