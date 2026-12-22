use async_trait::async_trait;
use chrono::{DateTime, Duration, Utc};
use sqlx::Row;

use crate::codec::{format_datetime, parse_datetime};
use crate::error::DbError;
use crate::pool::DbPool;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LoginAttemptState {
    pub failures: u32,
    pub locked_until: Option<DateTime<Utc>>,
    pub updated_at: DateTime<Utc>,
}

/// Persistent failed-login attempt counters keyed by `(scope, attempt_key)`
/// (for example `("account", "alice")` and `("ip", "198.51.100.10")`).
#[async_trait]
pub trait LoginAttemptRepo: Send + Sync {
    async fn find(&self, scope: &str, key: &str) -> Result<Option<LoginAttemptState>, DbError>;

    /// Increments the failure counter (resetting stale expired counters older
    /// than `stale_after` back to 1) and stores `locked_until` computed from
    /// the new failure count.
    async fn record_failure(
        &self,
        scope: &str,
        key: &str,
        now: DateTime<Utc>,
        stale_after: Duration,
        locked_until: &(dyn Fn(u32) -> Option<DateTime<Utc>> + Sync),
    ) -> Result<LoginAttemptState, DbError>;

    async fn reset(&self, scope: &str, key: &str) -> Result<(), DbError>;
}

pub struct SqlxLoginAttemptRepo {
    pool: DbPool,
}

impl SqlxLoginAttemptRepo {
    pub fn new(pool: DbPool) -> Self {
        Self { pool }
    }
}

#[async_trait]
impl LoginAttemptRepo for SqlxLoginAttemptRepo {
    async fn find(&self, scope: &str, key: &str) -> Result<Option<LoginAttemptState>, DbError> {
        let sql = "SELECT failures, locked_until, updated_at FROM login_attempts \
                   WHERE scope = ? AND attempt_key = ?";
        let row = sqlx::query(sql)
            .bind(scope)
            .bind(key)
            .fetch_optional(&self.pool)
            .await?;
        row.map(|row| {
            let failures: i64 = row.try_get("failures")?;
            let locked: Option<String> = row.try_get("locked_until")?;
            let updated: String = row.try_get("updated_at")?;
            Ok(LoginAttemptState {
                failures: failures.max(0) as u32,
                locked_until: locked.as_deref().map(parse_datetime).transpose()?,
                updated_at: parse_datetime(&updated)?,
            })
        })
        .transpose()
    }

    async fn record_failure(
        &self,
        scope: &str,
        key: &str,
        now: DateTime<Utc>,
        stale_after: Duration,
        locked_until: &(dyn Fn(u32) -> Option<DateTime<Utc>> + Sync),
    ) -> Result<LoginAttemptState, DbError> {
        let existing = self.find(scope, key).await?;
        let reset_stale = existing.is_some_and(|state| {
            let lock_active = state.locked_until.is_some_and(|until| until > now);
            !lock_active && state.updated_at + stale_after <= now
        });

        let failures = if reset_stale {
            let sql = "INSERT INTO login_attempts (scope, attempt_key, failures, locked_until, updated_at) \
                       VALUES (?, ?, 1, NULL, ?) \
                       ON CONFLICT (scope, attempt_key) DO UPDATE SET \
                       failures = 1, locked_until = NULL, updated_at = excluded.updated_at";
            sqlx::query(sql)
                .bind(scope)
                .bind(key)
                .bind(format_datetime(now))
                .execute(&self.pool)
                .await?;
            1
        } else {
            let sql = "INSERT INTO login_attempts (scope, attempt_key, failures, updated_at) \
                       VALUES (?, ?, 1, ?) \
                       ON CONFLICT (scope, attempt_key) DO UPDATE SET \
                       failures = login_attempts.failures + 1, updated_at = excluded.updated_at";
            sqlx::query(sql)
                .bind(scope)
                .bind(key)
                .bind(format_datetime(now))
                .execute(&self.pool)
                .await?;
            self.find(scope, key)
                .await?
                .map(|s| s.failures)
                .unwrap_or(1)
        };

        let lock = locked_until(failures);
        if lock.is_some() {
            let sql = "UPDATE login_attempts SET locked_until = ? \
                       WHERE scope = ? AND attempt_key = ?";
            sqlx::query(sql)
                .bind(lock.map(format_datetime))
                .bind(scope)
                .bind(key)
                .execute(&self.pool)
                .await?;
        }

        Ok(LoginAttemptState {
            failures,
            locked_until: lock,
            updated_at: now,
        })
    }

    async fn reset(&self, scope: &str, key: &str) -> Result<(), DbError> {
        let sql = "DELETE FROM login_attempts WHERE scope = ? AND attempt_key = ?";
        sqlx::query(sql)
            .bind(scope)
            .bind(key)
            .execute(&self.pool)
            .await?;
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::pool::test_sqlite_pool;

    #[tokio::test]
    async fn login_attempts_persist_expire_stale_and_reset() {
        let repo = SqlxLoginAttemptRepo::new(test_sqlite_pool().await);

        let t0 = Utc::now();
        let stale = Duration::hours(1);
        let lock_after = |n: u32| (n >= 2).then(|| t0 + Duration::seconds(15));

        let s1 = repo
            .record_failure("account", "alice", t0, stale, &lock_after)
            .await
            .unwrap();
        assert_eq!(s1.failures, 1);
        assert!(s1.locked_until.is_none());

        let s2 = repo
            .record_failure("account", "alice", t0, stale, &lock_after)
            .await
            .unwrap();
        assert_eq!(s2.failures, 2);
        assert_eq!(s2.locked_until, Some(t0 + Duration::seconds(15)));

        // After the stale window elapses with no active lock, counter resets to 1.
        let t_later = t0 + Duration::hours(2);
        let s3 = repo
            .record_failure("account", "alice", t_later, stale, &|_| None)
            .await
            .unwrap();
        assert_eq!(s3.failures, 1);
        assert!(s3.locked_until.is_none());

        repo.reset("account", "alice").await.unwrap();
        assert!(repo.find("account", "alice").await.unwrap().is_none());
    }
}
