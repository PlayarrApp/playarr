-- Persistent per-account and per-IP login failure counters for bounded backoff
-- (`POST /api/v1/auth/login`). `scope` is `'account'` or `'ip'`, and
-- `attempt_key` is the normalized username / profile id or client IP address.
CREATE TABLE IF NOT EXISTS login_attempts (
    scope        TEXT NOT NULL,
    attempt_key  TEXT NOT NULL,
    failures     INTEGER NOT NULL DEFAULT 0,
    locked_until TEXT,
    updated_at   TEXT NOT NULL,
    PRIMARY KEY (scope, attempt_key)
);
