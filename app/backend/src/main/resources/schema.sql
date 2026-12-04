CREATE TABLE IF NOT EXISTS app_visits (
    id                BIGSERIAL PRIMARY KEY,
    instance_id       VARCHAR(64)  NOT NULL,
    availability_zone VARCHAR(32),
    visited_at        TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_app_visits_instance ON app_visits (instance_id);
