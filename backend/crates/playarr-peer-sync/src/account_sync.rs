//! Syncs `users`/`policies` (via `GET /api/v1/peer/accounts`),
//! `user_invites`/`user_invite_requests` (via `GET /api/v1/peer/invites`),
//! and complete source-instance configurations plus `group_libraries`
//! (via `GET /api/v1/peer/libraries`) --
//! `docs/architecture/peer-groups.md` §3.5/§3.6.
//!
//! **Conflict model** (§3.5): `users`/`policies`/`group_libraries` resolve
//! by plain last-writer-wins on `updated_at`. `policies` additionally gate
//! its privilege-bearing fields (`is_admin`/`can_stream`/`can_download`/
//! `can_delete`/`can_share_public`/`can_request`/`library_allow`/`group_library_allow`/
//! `device_allow`/`access_schedule`) behind an `origin_peer_id` match -- see
//! [`resolve_policy`]'s doc comment.
//!
//! **Deletion authority (origin-only)**: only a row's origin peer (where the
//! authenticated sender matches both `incoming.origin_peer_id` and the local
//! `origin_peer_id`; `NULL` local origin is unresolved and requires explicit
//! admin origin assignment before any remote privileged write or delete can
//! apply) may set or clear `deleted_at` for a `user` or `policy` across the
//! group. Authenticated origin tombstones are final and apply regardless of a
//! later local `updated_at` (or future clock skew, which is clamped to `now`),
//! keeping `updated_at = max(local.updated_at, clamped_incoming_updated_at)`
//! and preserving local `policy_id` on user tombstones. Non-origin delete
//! attempts are skipped without merging fields or advancing `updated_at` and
//! logged for admin review. Relayed unknown live policies with an explicit
//! third-party `origin_peer_id` are stored as privilege-stripped stubs carrying
//! that `origin_peer_id` so dependent users satisfy the `users.policy_id` FK
//! and the real origin heals the policy when synced directly.
//!
//! **`user_invites`/`user_invite_requests` are not plain LWW** (§2.5,
//! Phase 4) -- `sync_invites` below applies `UserInviteRepo::upsert`/
//! `UserInviteRequestRepo::upsert`, neither of which compares `updated_at`
//! the way `resolve_user`/`resolve_policy`/`sync_libraries` do. `user_
//! invites` now has `updated_at` (creation *or* consumption bump it) and
//! `upsert` uses it for a narrower, one-way rule instead: a pre-existing
//! row only ever moves from unconsumed toward consumed, never back -- see
//! `UserInviteRepo::upsert`'s own doc comment for the full rationale and
//! its known gap (a genuine double-redemption -- two different accounts,
//! each already consumed independently on two different peers -- silently
//! keeps each peer's own record rather than reconciling). `user_invite_
//! requests` still has no `updated_at` at all, so its `upsert` always
//! applies the incoming row wholesale (see that trait's own doc comment).
//! Neither ever writes to `sync_conflict_log` (that table's own
//! `entity_type` enumeration doesn't include an invite variant -- see
//! `SyncConflictLog`'s own doc comment) -- full double-redemption
//! reconciliation (disabling the losing side's account, §3.5) is left for
//! future work.
//!
//! **Every resolved conflict is logged, never silently dropped** (§3.5): a
//! rejected write's full JSON value is written to `sync_conflict_log`
//! before this module moves on. A caveat worth stating plainly rather than
//! leaving implicit: because this crate re-fetches and re-applies every
//! page it hasn't already advanced its cursor past, an already-losing write
//! that a peer keeps re-reporting (it hasn't itself learned it lost) logs a
//! new conflict row on every sync pass until either side's state changes --
//! the design doc specifies "every LWW resolution writes a row," not a
//! deduplicated one, so this is a faithful implementation of what's
//! written, not an oversight.
//!
//! **A single bad row must never stall a peer's sync forever** -- `sync_
//! accounts` isolates a row that fails to *apply* (as opposed to one
//! `resolve_user`/`resolve_policy` already decided should lose an LWW
//! comparison, handled above) with a genuine database constraint violation.
//! The motivating case: two peers each independently create a `users` row
//! with the same `username`. Different `id`s, so `UserRepo::apply_synced`'s
//! `ON CONFLICT (id)` upsert can't catch it -- the failing constraint is
//! `users.username`'s own `UNIQUE` index, a different column entirely --
//! and without this handling the raw constraint-violation error would
//! propagate out of `sync_accounts`, and because the cursor only ever
//! advances on a page's full success (§3.6), the exact same colliding row
//! would be re-fetched and re-fail on every single retry, forever, taking
//! every *other* row on that page (and every later phase in `poller.rs`'s
//! membership -> accounts -> invites -> libraries -> availability ->
//! routing_rules sequence, since it short-circuits on the first `?`) down
//! with it. Instead
//! (`DbError::is_constraint_violation` draws the line): a constraint
//! violation on one row's apply is caught, logged to `sync_conflict_log`
//! (`requires_admin_review = true` -- this needs a human, since resolving
//! it is a deferred product decision, not something this pass invents a
//! policy for) with the incoming row's JSON *and* the error attached, and
//! that one row is skipped -- the rest of the page still applies, and the
//! cursor still advances past it, exactly like the "always log then
//! continue" precedent above rather than a new one. A genuinely transient
//! error (a network blip, pool exhaustion, ...) is not a constraint
//! violation and still propagates, aborting/retrying the whole pass as
//! before -- see `DbError::is_constraint_violation`'s own doc comment.

use std::sync::Arc;

use chrono::{DateTime, Utc};
use playarr_db::{
    GroupLibraryRepo, PolicyRepo, SourceInstanceRepo, SyncConflictLog, SyncConflictLogRepo,
    SyncMetadata, UserInviteRepo, UserInviteRequestRepo, UserRepo,
};
use playarr_model::{
    GroupLibrary, Policy, SourceInstanceSyncRow, User, UserInvite, UserInviteRequest,
};
use serde::{Deserialize, Serialize};
use uuid::Uuid;

use crate::peer_client::{PeerClient, PeerClientError};

#[derive(Debug, thiserror::Error)]
pub enum AccountSyncError {
    #[error(transparent)]
    PeerClient(#[from] PeerClientError),
    #[error(transparent)]
    Db(#[from] playarr_db::DbError),
    #[error(transparent)]
    Json(#[from] serde_json::Error),
    #[error("peer sent identity-only source instance {0}; retry after it upgrades")]
    IncompleteSourceInstance(Uuid),
}

// ---------------------------------------------------------------------
// Wire DTOs
// ---------------------------------------------------------------------

/// One `users` row on the wire: the domain `User` plus the three sync-only
/// columns `playarr_model::User` deliberately doesn't carry (see
/// `playarr_db::repo::user`'s own doc comment).
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UserSyncRow {
    #[serde(flatten)]
    pub user: User,
    pub updated_at: DateTime<Utc>,
    pub origin_peer_id: Option<Uuid>,
    pub deleted_at: Option<DateTime<Utc>>,
}

/// One `policies` row on the wire -- same shape as [`UserSyncRow`], for
/// `Policy`.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PolicySyncRow {
    #[serde(flatten)]
    pub policy: Policy,
    pub updated_at: DateTime<Utc>,
    pub origin_peer_id: Option<Uuid>,
    pub deleted_at: Option<DateTime<Utc>>,
}

/// Wire shape of `GET /api/v1/peer/accounts?since=`'s response body.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AccountsResponse {
    pub users: Vec<UserSyncRow>,
    pub policies: Vec<PolicySyncRow>,
    /// Opaque cursor for the next `since=` request -- persisted into
    /// `peer_sync_state.cursor` on success only (§3.6).
    pub server_time: String,
}

/// Wire shape of `GET /api/v1/peer/invites?since=`'s response body.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct InvitesResponse {
    pub invites: Vec<UserInvite>,
    pub invite_requests: Vec<UserInviteRequest>,
    pub server_time: String,
}

/// Wire shape of `GET /api/v1/peer/libraries?since=`'s response body.
/// Source rows carry the complete usable connection configuration. This DTO
/// is only exchanged over authenticated, signed peer endpoints.
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LibrariesResponse {
    #[serde(default)]
    pub source_instances: Vec<SourceInstanceSyncRow>,
    pub group_libraries: Vec<GroupLibrary>,
    pub server_time: String,
}

// ---------------------------------------------------------------------
// Pure conflict-resolution logic (unit-tested independent of any DB/HTTP)
// ---------------------------------------------------------------------

/// What to do with one incoming `User` row, decided purely from timestamps
/// -- `playarr_model::User` carries no privilege-bearing field this
/// design's origin-gating rule applies to (every field the design doc names
/// as privilege-bearing, §3.5, lives on `Policy`), so `User` sync is plain
/// LWW with no per-field gating.
/// Maximum allowed future clock skew for synced `updated_at` timestamps.
/// Rows claiming a timestamp further in the future than this are rejected for
/// admin review so a compromised peer cannot poison LWW state against future
/// local edits.
pub const MAX_SYNC_CLOCK_SKEW_SECS: i64 = 300;

fn is_future_skewed(incoming_updated_at: DateTime<Utc>, now: DateTime<Utc>) -> bool {
    incoming_updated_at > now + chrono::Duration::seconds(MAX_SYNC_CLOCK_SKEW_SECS)
}

/// What to do with one incoming `User` row. `username`, `password_hash`,
/// `disabled`, and `policy_id` are privilege-bearing and only auto-apply when
/// the row's `origin_peer_id` matches the authenticated sending peer
/// (`peer_node_id`) and the recorded local origin (with `NULL` local origin
/// treated as owned by this node).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum UserResolution {
    /// No local row exists yet and the authenticated sender is the origin --
    /// apply unconditionally, nothing to log.
    Insert,
    /// A local row exists, the incoming write is strictly newer (or an
    /// authenticated origin tombstone overriding a live row), and the
    /// authenticated sender is the origin -- apply the whole row.
    ApplyWhole,
    /// A local row exists and the incoming write is strictly newer, but the
    /// authenticated sender is not the row's origin -- apply non-privileged
    /// fields only, keep `username`/`password_hash`/`disabled`/`policy_id`
    /// and local `origin_peer_id`, and log for admin review.
    ApplyNonPrivilegedOnly,
    /// A local row exists and is at least as new -- the incoming write
    /// loses; log it (`requires_admin_review = false`), do not apply.
    Reject,
    /// Rejected due to future clock skew or unauthenticated relayed insert --
    /// do not apply; log with `requires_admin_review = true`.
    RejectForReview,
}

pub fn resolve_user(
    local: Option<SyncMetadata>,
    incoming_updated_at: DateTime<Utc>,
    incoming_origin_peer_id: Option<Uuid>,
    incoming_deleted_at: Option<DateTime<Utc>>,
    authenticated_peer_id: Uuid,
    now: DateTime<Utc>,
) -> UserResolution {
    // Direct-origin rows from a peer whose local DB still has `origin_peer_id = NULL`
    // (for example pre-group or directly seeded rows) default to the authenticated
    // sender; any explicit claim of a *different* peer is relayed or spoofed and
    // must not satisfy `authenticated_origin`.
    let authenticated_origin =
        incoming_origin_peer_id.unwrap_or(authenticated_peer_id) == authenticated_peer_id;
    let Some(local_meta) = local else {
        if is_future_skewed(incoming_updated_at, now) {
            return UserResolution::RejectForReview;
        }
        return if authenticated_origin && incoming_deleted_at.is_none() {
            UserResolution::Insert
        } else {
            UserResolution::RejectForReview
        };
    };
    // NULL local origin is unresolved (e.g. a v0.3.0 upgraded row whose true
    // origin has not yet been assigned by an admin): never let a remote peer
    // auto-claim or delete it.
    let origin_ok = authenticated_origin
        && match local_meta.origin_peer_id {
            None => false,
            Some(local_origin) => local_origin == authenticated_peer_id,
        };
    // Authenticated origin tombstones are final and apply even under clock skew
    // (the caller clamps future timestamps to `now`).
    if origin_ok && incoming_deleted_at.is_some() && local_meta.deleted_at.is_none() {
        return UserResolution::ApplyWhole;
    }
    if is_future_skewed(incoming_updated_at, now) {
        return UserResolution::RejectForReview;
    }
    if incoming_updated_at <= local_meta.updated_at {
        return UserResolution::Reject;
    }
    if origin_ok {
        UserResolution::ApplyWhole
    } else {
        UserResolution::ApplyNonPrivilegedOnly
    }
}

/// Builds the merged `User` for [`UserResolution::ApplyNonPrivilegedOnly`]:
/// security-critical fields (`username`, `password_hash`, `disabled`,
/// `policy_id`) stay `local`'s; non-privileged profile fields take
/// `incoming`'s values.
pub fn merge_non_privileged_user_fields(local: &User, incoming: &User) -> User {
    User {
        id: local.id,
        username: local.username.clone(),
        display_name: incoming.display_name.clone(),
        email: incoming.email.clone(),
        password_hash: local.password_hash.clone(),
        policy_id: local.policy_id,
        created_at: local.created_at,
        disabled: local.disabled,
        preferred_audio_language: incoming.preferred_audio_language.clone(),
    }
}

/// What to do with one incoming `Policy` row -- see this module's own doc
/// comment for the full origin-gating rationale (§3.5).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PolicyResolution {
    /// No local row exists yet and the authenticated sender is the origin --
    /// apply the whole incoming row.
    Insert,
    /// No local row exists yet and the row is a live policy relayed by a
    /// non-origin peer claiming a distinct third peer as origin -- insert a
    /// privilege-stripped stub with `origin_peer_id = Some(claimed_origin)` so
    /// dependent users satisfy `users.policy_id` FK constraints and the real
    /// origin heals the policy when synced directly.
    InsertRelayedStub,
    /// Incoming is newer (or an authenticated origin tombstone overriding a
    /// live row), and the authenticated sender is the row's origin -- apply
    /// the whole row.
    ApplyWhole,
    /// Incoming is newer, but the authenticated sender is not the row's
    /// origin -- apply only the non-privileged fields (see
    /// [`merge_non_privileged_policy_fields`]), keep every privileged field
    /// and the local `origin_peer_id` unchanged, and log the incoming row's
    /// privileged values for admin review (`requires_admin_review = true`).
    ApplyNonPrivilegedOnly,
    /// The local row is at least as new -- the incoming write loses
    /// entirely; log it (`requires_admin_review = false`, plain LWW), do
    /// not apply.
    Reject,
    /// Rejected due to future clock skew or unauthenticated relayed insert --
    /// do not apply; log with `requires_admin_review = true`.
    RejectForReview,
}

pub fn resolve_policy(
    local: Option<SyncMetadata>,
    incoming_updated_at: DateTime<Utc>,
    incoming_origin_peer_id: Option<Uuid>,
    incoming_deleted_at: Option<DateTime<Utc>>,
    authenticated_peer_id: Uuid,
    self_peer_id: Uuid,
    now: DateTime<Utc>,
) -> PolicyResolution {
    // Direct-origin rows from a peer whose local DB still has `origin_peer_id = NULL`
    // (for example pre-group or directly seeded rows) default to the authenticated
    // sender; any explicit claim of a *different* peer is relayed or spoofed and
    // must not satisfy `authenticated_origin`.
    let authenticated_origin =
        incoming_origin_peer_id.unwrap_or(authenticated_peer_id) == authenticated_peer_id;
    let Some(local_meta) = local else {
        if is_future_skewed(incoming_updated_at, now) {
            return PolicyResolution::RejectForReview;
        }
        if incoming_deleted_at.is_some() {
            return PolicyResolution::RejectForReview;
        }
        if authenticated_origin {
            return PolicyResolution::Insert;
        }
        if let Some(claimed_origin) = incoming_origin_peer_id {
            if claimed_origin != authenticated_peer_id && claimed_origin != self_peer_id {
                return PolicyResolution::InsertRelayedStub;
            }
        }
        return PolicyResolution::RejectForReview;
    };
    // NULL local origin is unresolved (e.g. a v0.3.0 upgraded row whose true
    // origin has not yet been assigned by an admin): never let a remote peer
    // auto-claim or delete it.
    let origin_ok = authenticated_origin
        && match local_meta.origin_peer_id {
            None => false,
            Some(local_origin) => local_origin == authenticated_peer_id,
        };
    // Authenticated origin tombstones are final and apply even under clock skew
    // (the caller clamps future timestamps to `now`).
    if origin_ok && incoming_deleted_at.is_some() && local_meta.deleted_at.is_none() {
        return PolicyResolution::ApplyWhole;
    }
    if is_future_skewed(incoming_updated_at, now) {
        return PolicyResolution::RejectForReview;
    }
    if incoming_updated_at <= local_meta.updated_at {
        return PolicyResolution::Reject;
    }
    if origin_ok {
        PolicyResolution::ApplyWhole
    } else {
        PolicyResolution::ApplyNonPrivilegedOnly
    }
}

/// Strips every privilege-bearing field from an incoming `Policy` before
/// inserting a relayed row whose sender is not the row's origin.
pub fn strip_privileged_policy_fields(incoming: &Policy) -> Policy {
    Policy {
        id: incoming.id,
        name: incoming.name.clone(),
        library_allow: Vec::new(),
        group_library_allow: Vec::new(),
        blocked_folders: incoming.blocked_folders.clone(),
        max_rating: incoming.max_rating.clone(),
        blocked_tags: incoming.blocked_tags.clone(),
        allowed_tags: incoming.allowed_tags.clone(),
        can_transcode: incoming.can_transcode,
        can_download: false,
        can_delete: false,
        can_share_public: false,
        can_request: false,
        device_allow: Vec::new(),
        max_concurrent_sessions: incoming.max_concurrent_sessions,
        access_schedule: None,
        can_stream: false,
        is_admin: false,
        household: Default::default(),
    }
}

/// Builds the merged `Policy` for [`PolicyResolution::ApplyNonPrivilegedOnly`]:
/// every privilege-bearing field (§3.5's list) stays `local`'s; everything
/// else takes `incoming`'s value.
pub fn merge_non_privileged_policy_fields(local: &Policy, incoming: &Policy) -> Policy {
    Policy {
        id: local.id,
        name: incoming.name.clone(),
        library_allow: local.library_allow.clone(),
        // Portable sibling of `library_allow` (§5.1) -- gated the same way:
        // it grants library access just as directly, so a non-origin peer
        // must not be able to widen it any more than `library_allow` itself.
        group_library_allow: local.group_library_allow.clone(),
        blocked_folders: incoming.blocked_folders.clone(),
        max_rating: incoming.max_rating.clone(),
        blocked_tags: incoming.blocked_tags.clone(),
        allowed_tags: incoming.allowed_tags.clone(),
        can_transcode: incoming.can_transcode,
        can_download: local.can_download,
        can_delete: local.can_delete,
        can_share_public: local.can_share_public,
        can_request: local.can_request,
        device_allow: local.device_allow.clone(),
        max_concurrent_sessions: incoming.max_concurrent_sessions,
        access_schedule: local.access_schedule.clone(),
        can_stream: local.can_stream,
        is_admin: local.is_admin,
        // Guardians and approval rules decide who can unlock a child
        // profile, so they are privilege-bearing: a non-origin peer cannot
        // change them.
        household: local.household.clone(),
    }
}

/// Logs one incoming row's failed *apply* attempt to `sync_conflict_log`
/// and bumps `outcome.conflicts_logged` -- the "isolate one bad row"
/// counterpart to [`conflict_log`] (which handles a row `resolve_user`/
/// `resolve_policy` already decided should lose an LWW comparison; this
/// handles a row that was supposed to win but then hit a genuine database
/// constraint on write). See this module's own doc comment for the full
/// motivating scenario.
///
/// Unlike every other `conflict_log_repo.create` call in this module,
/// `losing_value_json` here is a small JSON envelope (`{"row": ..., "apply_
/// error": ...}`), not just the row -- there's no dedicated column for the
/// error, and an admin reviewing this row needs to know *why* it was
/// skipped, not only what it was.
#[allow(clippy::too_many_arguments)]
async fn log_apply_failure<T: Serialize>(
    conflict_log_repo: &Arc<dyn SyncConflictLogRepo>,
    outcome: &mut AccountsSyncOutcome,
    entity_type: &str,
    entity_id: Uuid,
    winning_peer_id: Uuid,
    losing_peer_id: Uuid,
    row: &T,
    err: &playarr_db::DbError,
) -> Result<(), AccountSyncError> {
    tracing::warn!(
        entity_type,
        entity_id = %entity_id,
        losing_peer_id = %losing_peer_id,
        error = %err,
        "skipping one synced row that failed a database constraint on apply (e.g. a username \
         collision with a different local row) and logging it to sync_conflict_log for admin \
         review instead of aborting the whole sync pass"
    );
    let losing_value_json = serde_json::to_string(&serde_json::json!({
        "row": row,
        "apply_error": err.to_string(),
    }))?;
    conflict_log_repo
        .create(&conflict_log(
            entity_type,
            entity_id,
            winning_peer_id,
            losing_peer_id,
            losing_value_json,
            true,
        ))
        .await?;
    outcome.conflicts_logged += 1;
    Ok(())
}

fn conflict_log(
    entity_type: &str,
    entity_id: Uuid,
    winning_peer_id: Uuid,
    losing_peer_id: Uuid,
    losing_value_json: String,
    requires_admin_review: bool,
) -> SyncConflictLog {
    SyncConflictLog {
        id: Uuid::new_v4(),
        entity_type: entity_type.to_string(),
        entity_id,
        winning_peer_id,
        losing_peer_id,
        losing_value_json: playarr_db::redact_conflict_json(&losing_value_json),
        detected_at: Utc::now(),
        requires_admin_review,
    }
}

// ---------------------------------------------------------------------
// Async sync entrypoints
// ---------------------------------------------------------------------

/// Outcome counters -- for the poller's own tracing, not surfaced further.
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct AccountsSyncOutcome {
    pub users_applied: usize,
    pub policies_applied: usize,
    pub conflicts_logged: usize,
}

/// Syncs `users`/`policies` from `base_url`'s `GET /api/v1/peer/accounts`,
/// resuming from this `peer_node_id`'s persisted cursor (`entity =
/// "accounts"`) and advancing it on success.
#[allow(clippy::too_many_arguments)]
pub async fn sync_accounts(
    peer_client: &PeerClient,
    base_url: &str,
    peer_node_id: Uuid,
    self_peer_id: Uuid,
    user_repo: &Arc<dyn UserRepo>,
    policy_repo: &Arc<dyn PolicyRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
    conflict_log_repo: &Arc<dyn SyncConflictLogRepo>,
) -> Result<AccountsSyncOutcome, AccountSyncError> {
    const ENTITY: &str = "accounts";
    let cursor = sync_state_repo
        .get(peer_node_id, ENTITY)
        .await?
        .and_then(|state| state.cursor);
    let path = match &cursor {
        Some(cursor) => format!("/api/v1/peer/accounts?since={cursor}"),
        None => "/api/v1/peer/accounts".to_string(),
    };
    let response: AccountsResponse = peer_client.signed_get(base_url, &path).await?;

    apply_accounts_response(
        response,
        peer_node_id,
        self_peer_id,
        user_repo,
        policy_repo,
        sync_state_repo,
        conflict_log_repo,
        true,
    )
    .await
}

/// Applies an accounts page delivered by either pull or push transport.
///
/// Only pull callers pass `advance_pull_cursor = true`; pushes pass `false` so
/// a routine push cannot advance or overwrite the `(peer_node_id, "accounts")`
/// pull cursor (for example, cancelling an in-flight `PUT /origin` full re-pull).
#[allow(clippy::too_many_arguments)]
pub async fn apply_accounts_response(
    response: AccountsResponse,
    peer_node_id: Uuid,
    self_peer_id: Uuid,
    user_repo: &Arc<dyn UserRepo>,
    policy_repo: &Arc<dyn PolicyRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
    conflict_log_repo: &Arc<dyn SyncConflictLogRepo>,
    advance_pull_cursor: bool,
) -> Result<AccountsSyncOutcome, AccountSyncError> {
    const ENTITY: &str = "accounts";
    let mut outcome = AccountsSyncOutcome::default();

    // Policies are applied *before* users, deliberately: `users.policy_id`
    // is a real `REFERENCES policies (id)` foreign key (see
    // `migrations/sqlite/0007_users_policies.sql`'s own
    // "policies is created first... because a user can't be inserted until
    // the policy it points at exists" comment), and a connection with
    // `PRAGMA foreign_keys = ON` enforces that immediately, not deferred. A single `since=` page commonly carries a
    // brand-new user *and* the brand-new policy it was just assigned (an
    // admin creating both together in one session, then one poll interval
    // later syncing both in the same response) -- applying users first
    // would FK-violate once enforcement is on, fail the whole page before the cursor
    // ever advances, and then fail identically forever on every later
    // retry of that same unadvanced page. SQLite masks this locally (this
    // codebase never sets `PRAGMA foreign_keys = ON`), which is exactly
    // why it went unnoticed until traced end to end against a real second
    // node.
    let now = Utc::now();
    for row in &response.policies {
        let local_meta = policy_repo.get_sync_metadata(row.policy.id).await?;
        match resolve_policy(
            local_meta,
            row.updated_at,
            row.origin_peer_id,
            row.deleted_at,
            peer_node_id,
            self_peer_id,
            now,
        ) {
            PolicyResolution::Insert | PolicyResolution::ApplyWhole => {
                let effective_updated_at = if is_future_skewed(row.updated_at, now) {
                    now
                } else {
                    row.updated_at
                };
                let stored_updated_at = match (local_meta, row.deleted_at) {
                    (Some(meta), Some(_)) => meta.updated_at.max(effective_updated_at),
                    _ => effective_updated_at,
                };
                let apply_result = policy_repo
                    .apply_synced(
                        &row.policy,
                        SyncMetadata {
                            updated_at: stored_updated_at,
                            origin_peer_id: Some(peer_node_id),
                            deleted_at: row.deleted_at,
                        },
                    )
                    .await;
                match apply_result {
                    Ok(()) => outcome.policies_applied += 1,
                    Err(err) if err.is_constraint_violation() => {
                        log_apply_failure(
                            conflict_log_repo,
                            &mut outcome,
                            "policy",
                            row.policy.id,
                            self_peer_id,
                            peer_node_id,
                            row,
                            &err,
                        )
                        .await?;
                    }
                    Err(err) => return Err(err.into()),
                }
            }
            PolicyResolution::InsertRelayedStub => {
                let claimed_origin = row
                    .origin_peer_id
                    .expect("InsertRelayedStub requires an explicit third-party origin_peer_id");
                let stripped = strip_privileged_policy_fields(&row.policy);
                // Store `UNIX_EPOCH` as `updated_at` so when the real origin peer
                // later delivers this policy (even with the same `updated_at` the
                // relay carried), the origin's write is strictly newer and heals
                // the stripped stub.
                let apply_result = policy_repo
                    .apply_synced(
                        &stripped,
                        SyncMetadata {
                            updated_at: DateTime::<Utc>::UNIX_EPOCH,
                            origin_peer_id: Some(claimed_origin),
                            deleted_at: None,
                        },
                    )
                    .await;
                match apply_result {
                    Ok(()) => {
                        outcome.policies_applied += 1;
                        conflict_log_repo
                            .create(&conflict_log(
                                "policy",
                                row.policy.id,
                                claimed_origin,
                                peer_node_id,
                                serde_json::to_string(row)?,
                                true,
                            ))
                            .await?;
                        outcome.conflicts_logged += 1;
                    }
                    Err(err) if err.is_constraint_violation() => {
                        log_apply_failure(
                            conflict_log_repo,
                            &mut outcome,
                            "policy",
                            row.policy.id,
                            claimed_origin,
                            peer_node_id,
                            row,
                            &err,
                        )
                        .await?;
                    }
                    Err(err) => return Err(err.into()),
                }
            }
            PolicyResolution::ApplyNonPrivilegedOnly => {
                let local_meta =
                    local_meta.expect("this arm only returned when a local row exists");
                if row.deleted_at.is_some() {
                    // Non-origin delete attempt: skip entirely without merging
                    // fields or advancing `updated_at`, and log for admin review.
                    conflict_log_repo
                        .create(&conflict_log(
                            "policy",
                            row.policy.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            serde_json::to_string(row)?,
                            true,
                        ))
                        .await?;
                    outcome.conflicts_logged += 1;
                    continue;
                }
                let Some(local_policy) = policy_repo.find_by_id(row.policy.id).await? else {
                    // Soft-deleted here: only the origin may bring it back.
                    conflict_log_repo
                        .create(&conflict_log(
                            "policy",
                            row.policy.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            serde_json::to_string(row)?,
                            true,
                        ))
                        .await?;
                    outcome.conflicts_logged += 1;
                    continue;
                };
                let merged = merge_non_privileged_policy_fields(&local_policy, &row.policy);
                // Keep `UNIX_EPOCH` on an unhealed relayed stub or repaired row so
                // repeated non-origin relay deliveries cannot advance `updated_at`
                // and block the real origin's authoritative row at the same timestamp.
                let stored_updated_at = if local_meta.updated_at == DateTime::<Utc>::UNIX_EPOCH {
                    DateTime::<Utc>::UNIX_EPOCH
                } else {
                    row.updated_at
                };
                let apply_result = policy_repo
                    .apply_synced(
                        &merged,
                        SyncMetadata {
                            updated_at: stored_updated_at,
                            // Privileged fields didn't move -- keep the local
                            // origin claim (including unresolved `None`) and
                            // deletion state unchanged.
                            origin_peer_id: local_meta.origin_peer_id,
                            deleted_at: local_meta.deleted_at,
                        },
                    )
                    .await;
                match apply_result {
                    Ok(()) => {
                        outcome.policies_applied += 1;
                        conflict_log_repo
                            .create(&conflict_log(
                                "policy",
                                row.policy.id,
                                local_meta.origin_peer_id.unwrap_or(self_peer_id),
                                peer_node_id,
                                serde_json::to_string(row)?,
                                true,
                            ))
                            .await?;
                        outcome.conflicts_logged += 1;
                    }
                    Err(err) if err.is_constraint_violation() => {
                        // The apply itself never happened, so logging the
                        // usual origin-mismatch conflict on top would claim
                        // something was applied that wasn't -- log only the
                        // apply failure.
                        log_apply_failure(
                            conflict_log_repo,
                            &mut outcome,
                            "policy",
                            row.policy.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            row,
                            &err,
                        )
                        .await?;
                    }
                    Err(err) => return Err(err.into()),
                }
            }
            PolicyResolution::Reject => {
                let local_meta = local_meta.expect("Reject only returned when a local row exists");
                conflict_log_repo
                    .create(&conflict_log(
                        "policy",
                        row.policy.id,
                        local_meta.origin_peer_id.unwrap_or(self_peer_id),
                        peer_node_id,
                        serde_json::to_string(row)?,
                        false,
                    ))
                    .await?;
                outcome.conflicts_logged += 1;
            }
            PolicyResolution::RejectForReview => {
                conflict_log_repo
                    .create(&conflict_log(
                        "policy",
                        row.policy.id,
                        local_meta
                            .and_then(|m| m.origin_peer_id)
                            .unwrap_or(self_peer_id),
                        peer_node_id,
                        serde_json::to_string(row)?,
                        true,
                    ))
                    .await?;
                outcome.conflicts_logged += 1;
            }
        }
    }

    for row in &response.users {
        let local_meta = user_repo.get_sync_metadata(row.user.id).await?;
        if row.deleted_at.is_none() && row.user.username.contains(playarr_db::repo::TOMBSTONE_MARK)
        {
            conflict_log_repo
                .create(&conflict_log(
                    "user",
                    row.user.id,
                    local_meta
                        .and_then(|m| m.origin_peer_id)
                        .unwrap_or(self_peer_id),
                    peer_node_id,
                    serde_json::to_string(row)?,
                    true,
                ))
                .await?;
            outcome.conflicts_logged += 1;
            continue;
        }
        match resolve_user(
            local_meta,
            row.updated_at,
            row.origin_peer_id,
            row.deleted_at,
            peer_node_id,
            now,
        ) {
            UserResolution::Insert | UserResolution::ApplyWhole => {
                let effective_updated_at = if is_future_skewed(row.updated_at, now) {
                    now
                } else {
                    row.updated_at
                };
                let stored_updated_at = match (local_meta, row.deleted_at) {
                    (Some(meta), Some(_)) => meta.updated_at.max(effective_updated_at),
                    _ => effective_updated_at,
                };
                let apply_result = match (local_meta, row.deleted_at) {
                    (Some(_), Some(deleted_at)) => {
                        user_repo
                            .apply_synced_tombstone(
                                row.user.id,
                                &row.user.username,
                                stored_updated_at,
                                deleted_at,
                            )
                            .await
                    }
                    _ => {
                        user_repo
                            .apply_synced(
                                &row.user,
                                SyncMetadata {
                                    updated_at: stored_updated_at,
                                    origin_peer_id: Some(peer_node_id),
                                    deleted_at: row.deleted_at,
                                },
                            )
                            .await
                    }
                };
                match apply_result {
                    Ok(()) => outcome.users_applied += 1,
                    Err(err) if err.is_constraint_violation() => {
                        // E.g. two peers each independently created a user
                        // with the same `username` -- a different `id`, so
                        // `ON CONFLICT (id)` never sees it; the real
                        // failure is `users.username`'s own `UNIQUE` index.
                        // Isolate this one row rather than letting it stall
                        // every other row (and every later phase) forever.
                        log_apply_failure(
                            conflict_log_repo,
                            &mut outcome,
                            "user",
                            row.user.id,
                            self_peer_id,
                            peer_node_id,
                            row,
                            &err,
                        )
                        .await?;
                    }
                    Err(err) => return Err(err.into()),
                }
            }
            UserResolution::ApplyNonPrivilegedOnly => {
                let local_meta =
                    local_meta.expect("this arm only returned when a local row exists");
                if row.deleted_at.is_some() {
                    // Non-origin delete attempt: skip entirely without merging
                    // fields (including `username`) or advancing `updated_at`,
                    // and log for admin review.
                    conflict_log_repo
                        .create(&conflict_log(
                            "user",
                            row.user.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            serde_json::to_string(row)?,
                            true,
                        ))
                        .await?;
                    outcome.conflicts_logged += 1;
                    continue;
                }
                let Some(local_user) = user_repo.find_by_id(row.user.id).await? else {
                    // Soft-deleted here: only the origin may bring it back.
                    conflict_log_repo
                        .create(&conflict_log(
                            "user",
                            row.user.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            serde_json::to_string(row)?,
                            true,
                        ))
                        .await?;
                    outcome.conflicts_logged += 1;
                    continue;
                };
                let merged = merge_non_privileged_user_fields(&local_user, &row.user);
                // Keep `UNIX_EPOCH` on a repaired row awaiting authoritative resync
                // from its assigned origin so non-origin deliveries cannot advance
                // `updated_at` and block the real origin's current state.
                let stored_updated_at = if local_meta.updated_at == DateTime::<Utc>::UNIX_EPOCH {
                    DateTime::<Utc>::UNIX_EPOCH
                } else {
                    row.updated_at
                };
                let apply_result = user_repo
                    .apply_synced(
                        &merged,
                        SyncMetadata {
                            updated_at: stored_updated_at,
                            // Privileged fields didn't move -- keep the local
                            // origin claim (including unresolved `None`) and
                            // deletion state unchanged.
                            origin_peer_id: local_meta.origin_peer_id,
                            deleted_at: local_meta.deleted_at,
                        },
                    )
                    .await;
                match apply_result {
                    Ok(()) => {
                        outcome.users_applied += 1;
                        conflict_log_repo
                            .create(&conflict_log(
                                "user",
                                row.user.id,
                                local_meta.origin_peer_id.unwrap_or(self_peer_id),
                                peer_node_id,
                                serde_json::to_string(row)?,
                                true,
                            ))
                            .await?;
                        outcome.conflicts_logged += 1;
                    }
                    Err(err) if err.is_constraint_violation() => {
                        log_apply_failure(
                            conflict_log_repo,
                            &mut outcome,
                            "user",
                            row.user.id,
                            local_meta.origin_peer_id.unwrap_or(self_peer_id),
                            peer_node_id,
                            row,
                            &err,
                        )
                        .await?;
                    }
                    Err(err) => return Err(err.into()),
                }
            }
            UserResolution::Reject => {
                let local_meta = local_meta.expect("Reject only returned when a local row exists");
                conflict_log_repo
                    .create(&conflict_log(
                        "user",
                        row.user.id,
                        local_meta.origin_peer_id.unwrap_or(self_peer_id),
                        peer_node_id,
                        serde_json::to_string(row)?,
                        false,
                    ))
                    .await?;
                outcome.conflicts_logged += 1;
            }
            UserResolution::RejectForReview => {
                conflict_log_repo
                    .create(&conflict_log(
                        "user",
                        row.user.id,
                        local_meta
                            .and_then(|m| m.origin_peer_id)
                            .unwrap_or(self_peer_id),
                        peer_node_id,
                        serde_json::to_string(row)?,
                        true,
                    ))
                    .await?;
                outcome.conflicts_logged += 1;
            }
        }
    }

    if advance_pull_cursor {
        sync_state_repo
            .upsert(&playarr_db::PeerSyncState {
                peer_node_id,
                entity: ENTITY.to_string(),
                cursor: Some(response.server_time),
                last_synced_at: Some(Utc::now()),
            })
            .await?;
    }

    Ok(outcome)
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct InvitesSyncOutcome {
    pub invites_applied: usize,
    pub invite_requests_applied: usize,
}

/// Syncs `user_invites`/`user_invite_requests` from `base_url`'s `GET
/// /api/v1/peer/invites`. Neither is plain last-writer-wins -- see this
/// module's own doc comment for `UserInviteRepo::upsert`'s narrower
/// consumption ratchet and `UserInviteRequestRepo::upsert`'s unconditional
/// apply.
pub async fn sync_invites(
    peer_client: &PeerClient,
    base_url: &str,
    peer_node_id: Uuid,
    invite_repo: &Arc<dyn UserInviteRepo>,
    invite_request_repo: &Arc<dyn UserInviteRequestRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
) -> Result<InvitesSyncOutcome, AccountSyncError> {
    const ENTITY: &str = "invites";
    let cursor = sync_state_repo
        .get(peer_node_id, ENTITY)
        .await?
        .and_then(|state| state.cursor);
    let path = match &cursor {
        Some(cursor) => format!("/api/v1/peer/invites?since={cursor}"),
        None => "/api/v1/peer/invites".to_string(),
    };
    let response: InvitesResponse = peer_client.signed_get(base_url, &path).await?;

    apply_invites_response(
        response,
        peer_node_id,
        invite_repo,
        invite_request_repo,
        sync_state_repo,
    )
    .await
}

/// Applies an invitation page delivered by either pull or push transport.
pub async fn apply_invites_response(
    response: InvitesResponse,
    peer_node_id: Uuid,
    invite_repo: &Arc<dyn UserInviteRepo>,
    invite_request_repo: &Arc<dyn UserInviteRequestRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
) -> Result<InvitesSyncOutcome, AccountSyncError> {
    const ENTITY: &str = "invites";
    let mut outcome = InvitesSyncOutcome::default();
    for invite in &response.invites {
        invite_repo.upsert(invite).await?;
        outcome.invites_applied += 1;
    }
    for request in &response.invite_requests {
        invite_request_repo.upsert(request).await?;
        outcome.invite_requests_applied += 1;
    }

    sync_state_repo
        .upsert(&playarr_db::PeerSyncState {
            peer_node_id,
            entity: ENTITY.to_string(),
            cursor: Some(response.server_time),
            last_synced_at: Some(Utc::now()),
        })
        .await?;

    Ok(outcome)
}

/// Syncs complete source instances and `group_libraries`
/// from `base_url`'s `GET /api/v1/peer/libraries`. Both use plain LWW by
/// `updated_at`; neither has a privilege-bearing field requiring origin
/// gating (§3.5).
#[allow(clippy::too_many_arguments)]
pub async fn sync_libraries(
    peer_client: &PeerClient,
    base_url: &str,
    peer_node_id: Uuid,
    self_peer_id: Uuid,
    group_library_repo: &Arc<dyn GroupLibraryRepo>,
    source_instance_repo: &Arc<dyn SourceInstanceRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
    conflict_log_repo: &Arc<dyn SyncConflictLogRepo>,
) -> Result<usize, AccountSyncError> {
    const ENTITY: &str = "libraries";
    let cursor = sync_state_repo
        .get(peer_node_id, ENTITY)
        .await?
        .and_then(|state| state.cursor);
    let path = match &cursor {
        Some(cursor) => format!("/api/v1/peer/libraries?since={cursor}"),
        None => "/api/v1/peer/libraries".to_string(),
    };
    let response: LibrariesResponse = peer_client.signed_get(base_url, &path).await?;

    apply_libraries_response(
        response,
        peer_node_id,
        self_peer_id,
        group_library_repo,
        source_instance_repo,
        sync_state_repo,
        conflict_log_repo,
    )
    .await
}

/// Applies a group-library page delivered by either pull or push transport.
pub async fn apply_libraries_response(
    response: LibrariesResponse,
    peer_node_id: Uuid,
    self_peer_id: Uuid,
    group_library_repo: &Arc<dyn GroupLibraryRepo>,
    source_instance_repo: &Arc<dyn SourceInstanceRepo>,
    sync_state_repo: &Arc<dyn playarr_db::PeerSyncStateRepo>,
    conflict_log_repo: &Arc<dyn SyncConflictLogRepo>,
) -> Result<usize, AccountSyncError> {
    const ENTITY: &str = "libraries";

    // Do not advance a pull or push cursor past an older node's identity-only
    // payload. Returning an error makes both transports retry the same page;
    // once that peer upgrades, the complete source rows can be installed.
    if let Some(row) = response
        .source_instances
        .iter()
        .find(|row| row.base_url.is_none() || row.api_key_encrypted.is_none())
    {
        return Err(AccountSyncError::IncompleteSourceInstance(row.id));
    }

    let mut applied = 0usize;
    for library in &response.group_libraries {
        let existing = group_library_repo.get(library.id).await?;
        match &existing {
            None => {
                group_library_repo.upsert(library).await?;
                applied += 1;
            }
            Some(existing_row) if library.updated_at > existing_row.updated_at => {
                group_library_repo.upsert(library).await?;
                applied += 1;
            }
            Some(_) => {
                conflict_log_repo
                    .create(&conflict_log(
                        "group_library",
                        library.id,
                        self_peer_id,
                        peer_node_id,
                        serde_json::to_string(library)?,
                        false,
                    ))
                    .await?;
            }
        }
    }

    for row in &response.source_instances {
        let instance = row
            .clone()
            .into_instance()
            .expect("complete source rows were validated before apply");
        let metadata = SyncMetadata {
            updated_at: row.updated_at,
            origin_peer_id: row.origin_peer_id.or(Some(peer_node_id)),
            deleted_at: row.deleted_at,
        };
        let existing = source_instance_repo.get_sync_metadata(instance.id).await?;
        if existing
            .as_ref()
            .is_none_or(|local| metadata.updated_at > local.updated_at)
        {
            source_instance_repo
                .apply_synced(&instance, metadata)
                .await?;
            applied += 1;
        } else {
            // Never place the connection URL or API key in the conflict log.
            let redacted = serde_json::json!({
                "id": row.id,
                "kind": row.kind,
                "name": row.name,
                "updated_at": row.updated_at,
                "origin_peer_id": row.origin_peer_id,
                "deleted_at": row.deleted_at,
            });
            conflict_log_repo
                .create(&conflict_log(
                    "source_instance",
                    instance.id,
                    self_peer_id,
                    peer_node_id,
                    redacted.to_string(),
                    false,
                ))
                .await?;
        }
    }

    sync_state_repo
        .upsert(&playarr_db::PeerSyncState {
            peer_node_id,
            entity: ENTITY.to_string(),
            cursor: Some(response.server_time),
            last_synced_at: Some(Utc::now()),
        })
        .await?;

    Ok(applied)
}

#[cfg(test)]
mod tests {
    use base64::Engine;
    use chrono::Duration;
    use playarr_model::{ClientPlatform, Sensitive, SourceKind};
    use serde_json::json;
    use wiremock::matchers::{method, path};
    use wiremock::{Mock, MockServer, ResponseTemplate};

    use super::*;
    use crate::signing::PeerIdentity;

    fn sample_user(id: Uuid, policy_id: Uuid) -> User {
        User {
            id,
            username: format!("user-{id}"),
            display_name: "Display Name".to_string(),
            email: None,
            password_hash: Sensitive::new("hash".to_string()),
            policy_id,
            created_at: Utc::now(),
            disabled: false,
            preferred_audio_language: "en".to_string(),
        }
    }

    /// `users.policy_id` is a real `REFERENCES policies (id)` foreign key --
    /// every test that writes a `User` row through a real repo (not just a
    /// pure in-memory `resolve_*` check) needs a persisted `Policy` row to
    /// point at first, same as `playarr-db::repo::user`'s own tests.
    async fn seed_policy(pool: &playarr_db::DbPool) -> Uuid {
        let policy = sample_policy(Uuid::new_v4());
        playarr_db::repo::SqlxPolicyRepo::new(pool.clone())
            .upsert(&policy)
            .await
            .unwrap();
        policy.id
    }

    fn sample_policy(id: Uuid) -> Policy {
        Policy {
            id,
            name: "Policy".to_string(),
            library_allow: vec![],
            group_library_allow: vec![],
            blocked_folders: vec![],
            max_rating: None,
            blocked_tags: vec![],
            allowed_tags: vec![],
            can_transcode: true,
            can_download: false,
            can_delete: false,
            can_share_public: false,
            can_request: false,
            device_allow: vec![ClientPlatform::Web],
            max_concurrent_sessions: None,
            access_schedule: None,
            can_stream: true,
            is_admin: false,
            household: Default::default(),
        }
    }

    // ---- resolve_user ----

    #[test]
    fn resolve_user_inserts_when_no_local_row_exists_and_sender_is_origin() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        assert_eq!(
            resolve_user(None, now, Some(peer), None, peer, now),
            UserResolution::Insert
        );
    }

    #[test]
    fn resolve_user_inserts_when_no_local_row_exists_and_origin_is_unset_direct_from_sender() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        assert_eq!(
            resolve_user(None, now, None, None, peer, now),
            UserResolution::Insert
        );
    }

    #[test]
    fn resolve_user_rejects_relayed_insert_for_admin_review() {
        let now = Utc::now();
        let peer_a = Uuid::new_v4();
        let peer_b = Uuid::new_v4();
        assert_eq!(
            resolve_user(None, now, Some(peer_a), None, peer_b, now),
            UserResolution::RejectForReview
        );
    }

    #[test]
    fn resolve_user_applies_whole_when_newer_and_sender_is_origin() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(5),
            origin_peer_id: Some(peer),
            deleted_at: None,
        };
        assert_eq!(
            resolve_user(Some(local), now, Some(peer), None, peer, now),
            UserResolution::ApplyWhole
        );
    }

    #[test]
    fn resolve_user_gates_null_local_origin_as_owned_by_self() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(5),
            origin_peer_id: None,
            deleted_at: None,
        };
        assert_eq!(
            resolve_user(Some(local), now, Some(peer), Some(now), peer, now),
            UserResolution::ApplyNonPrivilegedOnly
        );
    }

    #[test]
    fn resolve_user_gates_privileged_fields_when_sender_claims_other_origin() {
        let now = Utc::now();
        let peer_a = Uuid::new_v4();
        let peer_b = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(5),
            origin_peer_id: Some(peer_a),
            deleted_at: None,
        };
        // Peer B claims peer A's origin_peer_id: must NOT apply password_hash/disabled.
        assert_eq!(
            resolve_user(Some(local), now, Some(peer_a), None, peer_b, now),
            UserResolution::ApplyNonPrivilegedOnly
        );
        // Peer B omits origin_peer_id (`None`): still must NOT bypass peer A's origin binding.
        assert_eq!(
            resolve_user(Some(local), now, None, None, peer_b, now),
            UserResolution::ApplyNonPrivilegedOnly
        );
    }

    #[test]
    fn resolve_user_rejects_a_stale_or_equal_incoming_write() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now,
            origin_peer_id: Some(peer),
            deleted_at: None,
        };
        assert_eq!(
            resolve_user(Some(local), now, Some(peer), None, peer, now),
            UserResolution::Reject
        );
        assert_eq!(
            resolve_user(
                Some(local),
                now - Duration::seconds(1),
                Some(peer),
                None,
                peer,
                now
            ),
            UserResolution::Reject
        );
    }

    #[test]
    fn resolve_user_rejects_future_clock_skew_for_review() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let far_future = now + Duration::seconds(MAX_SYNC_CLOCK_SKEW_SECS + 60);
        assert_eq!(
            resolve_user(None, far_future, Some(peer), None, peer, now),
            UserResolution::RejectForReview
        );
    }

    // ---- resolve_policy ----

    #[test]
    fn resolve_policy_inserts_when_no_local_row_exists_and_sender_is_origin() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        assert_eq!(
            resolve_policy(None, now, Some(peer), None, peer, self_peer, now),
            PolicyResolution::Insert
        );
    }

    #[test]
    fn resolve_policy_inserts_when_no_local_row_exists_and_origin_is_unset_direct_from_sender() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        assert_eq!(
            resolve_policy(None, now, None, None, peer, self_peer, now),
            PolicyResolution::Insert
        );
    }

    #[test]
    fn resolve_policy_inserts_stripped_stub_for_relayed_live_third_party_policy() {
        let now = Utc::now();
        let peer_a = Uuid::new_v4();
        let peer_b = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        assert_eq!(
            resolve_policy(None, now, Some(peer_a), None, peer_b, self_peer, now),
            PolicyResolution::InsertRelayedStub
        );
        // Relayed tombstone or relayed claim of `self_peer` is still rejected for review.
        assert_eq!(
            resolve_policy(None, now, Some(peer_a), Some(now), peer_b, self_peer, now),
            PolicyResolution::RejectForReview
        );
        assert_eq!(
            resolve_policy(None, now, Some(self_peer), None, peer_b, self_peer, now),
            PolicyResolution::RejectForReview
        );
    }

    #[test]
    fn resolve_policy_rejects_a_stale_incoming_write_regardless_of_origin() {
        let now = Utc::now();
        let origin = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        assert_eq!(
            resolve_policy(
                Some(local),
                now - Duration::seconds(1),
                Some(origin),
                None,
                origin,
                self_peer,
                now
            ),
            PolicyResolution::Reject
        );
    }

    #[test]
    fn resolve_policy_applies_whole_row_when_origin_and_sender_match() {
        let now = Utc::now();
        let origin = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(1),
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        assert_eq!(
            resolve_policy(Some(local), now, Some(origin), None, origin, self_peer, now),
            PolicyResolution::ApplyWhole
        );
    }

    #[test]
    fn resolve_policy_gates_null_local_origin_as_unresolved() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(1),
            origin_peer_id: None,
            deleted_at: None,
        };
        assert_eq!(
            resolve_policy(
                Some(local),
                now,
                Some(peer),
                Some(now),
                peer,
                self_peer,
                now
            ),
            PolicyResolution::ApplyNonPrivilegedOnly
        );
    }

    #[test]
    fn resolve_policy_gates_privileged_fields_on_an_origin_mismatch() {
        let now = Utc::now();
        let peer_a = Uuid::new_v4();
        let peer_b = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        let local = SyncMetadata {
            updated_at: now - Duration::minutes(1),
            origin_peer_id: Some(peer_a),
            deleted_at: None,
        };
        // Peer B claims its own origin: mismatch with peer A.
        assert_eq!(
            resolve_policy(Some(local), now, Some(peer_b), None, peer_b, self_peer, now),
            PolicyResolution::ApplyNonPrivilegedOnly
        );
        // Peer B spoofs peer A's origin_peer_id: still rejected for privileged fields!
        assert_eq!(
            resolve_policy(Some(local), now, Some(peer_a), None, peer_b, self_peer, now),
            PolicyResolution::ApplyNonPrivilegedOnly
        );
        // Peer B omits origin_peer_id (`None`): still rejected for privileged fields!
        assert_eq!(
            resolve_policy(Some(local), now, None, None, peer_b, self_peer, now),
            PolicyResolution::ApplyNonPrivilegedOnly
        );
    }

    #[test]
    fn resolve_policy_rejects_future_clock_skew_for_review() {
        let now = Utc::now();
        let peer = Uuid::new_v4();
        let self_peer = Uuid::new_v4();
        let far_future = now + Duration::seconds(MAX_SYNC_CLOCK_SKEW_SECS + 60);
        assert_eq!(
            resolve_policy(None, far_future, Some(peer), None, peer, self_peer, now),
            PolicyResolution::RejectForReview
        );
    }

    // ---- merge_non_privileged_policy_fields ----

    #[test]
    fn merge_keeps_every_privileged_field_from_local() {
        let id = Uuid::new_v4();
        let mut local = sample_policy(id);
        local.is_admin = true;
        local.can_download = true;
        local.can_delete = true;
        local.can_share_public = true;
        local.can_stream = true;
        local.library_allow = vec![Uuid::new_v4()];
        local.group_library_allow = vec![Uuid::new_v4()];
        local.device_allow = vec![ClientPlatform::Web];

        let mut incoming = sample_policy(id);
        incoming.is_admin = false;
        incoming.can_download = false;
        incoming.can_delete = false;
        incoming.can_share_public = false;
        incoming.can_stream = false;
        incoming.library_allow = vec![Uuid::new_v4(), Uuid::new_v4()];
        incoming.group_library_allow = vec![Uuid::new_v4(), Uuid::new_v4()];
        incoming.device_allow = vec![];
        incoming.name = "Escalation Attempt".to_string();

        let merged = merge_non_privileged_policy_fields(&local, &incoming);

        assert!(
            merged.is_admin,
            "is_admin must not move from a non-origin peer"
        );
        assert!(merged.can_download);
        assert!(merged.can_delete);
        assert!(merged.can_share_public);
        assert!(merged.can_stream);
        assert_eq!(merged.library_allow, local.library_allow);
        assert_eq!(
            merged.group_library_allow, local.group_library_allow,
            "group_library_allow must not move from a non-origin peer either"
        );
        assert_eq!(merged.device_allow, local.device_allow);
        // Non-privileged fields do move.
        assert_eq!(merged.name, "Escalation Attempt");
    }

    #[test]
    fn merge_takes_non_privileged_fields_from_incoming() {
        let id = Uuid::new_v4();
        let local = sample_policy(id);
        let mut incoming = sample_policy(id);
        incoming.name = "Renamed".to_string();
        incoming.blocked_folders = vec!["/data/staging".to_string()];
        incoming.max_rating = Some("PG-13".to_string());
        incoming.can_transcode = !local.can_transcode;
        incoming.max_concurrent_sessions = Some(2);

        let merged = merge_non_privileged_policy_fields(&local, &incoming);

        assert_eq!(merged.name, "Renamed");
        assert_eq!(merged.blocked_folders, incoming.blocked_folders);
        assert_eq!(merged.max_rating, incoming.max_rating);
        assert_eq!(merged.can_transcode, incoming.can_transcode);
        assert_eq!(
            merged.max_concurrent_sessions,
            incoming.max_concurrent_sessions
        );
    }

    // ---- wire DTO round trip ----

    #[test]
    fn user_sync_row_serializes_flattened() {
        let row = UserSyncRow {
            user: sample_user(Uuid::new_v4(), Uuid::new_v4()),
            updated_at: Utc::now(),
            origin_peer_id: Some(Uuid::new_v4()),
            deleted_at: None,
        };
        let json = serde_json::to_value(&row).unwrap();
        // `#[serde(flatten)]` puts `User`'s own fields directly on the
        // object, alongside the sync-only ones, rather than nesting under a
        // `"user"` key -- assert the shape a real `peer.rs` handler would
        // need to produce/consume.
        assert_eq!(json["username"], serde_json::json!(row.user.username));
        assert!(json.get("user").is_none());
        assert!(json.get("updated_at").is_some());

        let round_tripped: UserSyncRow = serde_json::from_value(json).unwrap();
        assert_eq!(round_tripped.user.id, row.user.id);
        assert_eq!(round_tripped.origin_peer_id, row.origin_peer_id);
    }

    // ---- end-to-end: sync_accounts / sync_libraries / sync_invites against a real DB + mock peer ----

    struct Harness {
        pool: playarr_db::DbPool,
        user_repo: Arc<dyn UserRepo>,
        policy_repo: Arc<dyn PolicyRepo>,
        group_library_repo: Arc<dyn GroupLibraryRepo>,
        source_instance_repo: Arc<dyn SourceInstanceRepo>,
        invite_repo: Arc<dyn UserInviteRepo>,
        invite_request_repo: Arc<dyn UserInviteRequestRepo>,
        sync_state_repo: Arc<dyn playarr_db::PeerSyncStateRepo>,
        conflict_log_repo: Arc<dyn SyncConflictLogRepo>,
    }

    async fn harness() -> Harness {
        sqlx::any::install_default_drivers();
        let pool = sqlx::any::AnyPoolOptions::new()
            .max_connections(1)
            .connect("sqlite::memory:")
            .await
            .unwrap();
        playarr_db::run_migrations(&pool).await.unwrap();
        Harness {
            pool: pool.clone(),
            user_repo: Arc::new(playarr_db::repo::SqlxUserRepo::new(pool.clone())),
            policy_repo: Arc::new(playarr_db::repo::SqlxPolicyRepo::new(pool.clone())),
            group_library_repo: Arc::new(playarr_db::repo::SqlxGroupLibraryRepo::new(pool.clone())),
            source_instance_repo: Arc::new(playarr_db::repo::SqlxSourceInstanceRepo::new(
                pool.clone(),
            )),
            invite_repo: Arc::new(playarr_db::repo::SqlxUserInviteRepo::new(pool.clone())),
            invite_request_repo: Arc::new(playarr_db::repo::SqlxUserInviteRequestRepo::new(
                pool.clone(),
            )),
            sync_state_repo: Arc::new(playarr_db::repo::SqlxPeerSyncStateRepo::new(pool.clone())),
            conflict_log_repo: Arc::new(playarr_db::repo::SqlxSyncConflictLogRepo::new(pool)),
        }
    }

    /// Same as [`harness`], but with SQLite's foreign-key enforcement
    /// turned on for this connection. SQLite defaults it OFF (this
    /// codebase's real pool never issues `PRAGMA foreign_keys = ON`
    /// either, see `playarr_db::pool`), which is exactly why an
    /// application-order bug against `users.policy_id REFERENCES policies
    /// (id)` can hide in every other test in this file. Turning the pragma
    /// on here gives this crate's own test suite a fast way to catch that
    /// class of ordering bug.
    async fn harness_with_fk_enforcement() -> Harness {
        let harness = harness().await;
        sqlx::query("PRAGMA foreign_keys = ON")
            .execute(&harness.pool)
            .await
            .unwrap();
        harness
    }

    fn client() -> PeerClient {
        let seed_b64 = base64::engine::general_purpose::STANDARD.encode([9u8; 32]);
        let identity = PeerIdentity::from_seed_b64(Uuid::new_v4(), &seed_b64).unwrap();
        PeerClient::new(reqwest::Client::new(), identity)
    }

    #[tokio::test]
    async fn sync_accounts_inserts_a_new_user_then_applies_a_strictly_newer_update() {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();
        let policy_id = seed_policy(&harness.pool).await;
        let user = sample_user(Uuid::new_v4(), policy_id);
        let origin = peer_node_id;
        let first_updated_at = Utc::now() - Duration::minutes(20);

        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [{
                    "id": user.id, "username": user.username, "display_name": user.display_name,
                    "email": user.email, "password_hash": "hash", "policy_id": user.policy_id,
                    "created_at": user.created_at, "disabled": user.disabled,
                    "preferred_audio_language": user.preferred_audio_language,
                    "updated_at": first_updated_at, "origin_peer_id": origin, "deleted_at": null,
                }],
                "policies": [],
                "server_time": "cursor-1",
            })))
            .up_to_n_times(1)
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .expect("first sync succeeds");
        assert_eq!(outcome.users_applied, 1);
        assert_eq!(outcome.conflicts_logged, 0);
        assert!(harness
            .user_repo
            .find_by_id(user.id)
            .await
            .unwrap()
            .is_some());

        let cursor = harness
            .sync_state_repo
            .get(peer_node_id, "accounts")
            .await
            .unwrap()
            .unwrap();
        assert_eq!(cursor.cursor.as_deref(), Some("cursor-1"));

        // A second pass reporting the same row with a strictly newer
        // `updated_at` must apply (plain LWW `Apply`, not `Reject`).
        let later_updated_at = first_updated_at + Duration::minutes(10);
        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [{
                    "id": user.id, "username": "renamed", "display_name": user.display_name,
                    "email": user.email, "password_hash": "hash", "policy_id": user.policy_id,
                    "created_at": user.created_at, "disabled": user.disabled,
                    "preferred_audio_language": user.preferred_audio_language,
                    "updated_at": later_updated_at, "origin_peer_id": origin, "deleted_at": null,
                }],
                "policies": [],
                "server_time": "cursor-2",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .expect("second sync succeeds");
        assert_eq!(outcome.users_applied, 1);
        assert_eq!(outcome.conflicts_logged, 0);
        let fetched = harness
            .user_repo
            .find_by_id(user.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(fetched.username, "renamed");
    }

    #[tokio::test]
    async fn sync_accounts_rejects_a_stale_write_and_logs_it_for_review_free_visibility() {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();
        let policy_id = seed_policy(&harness.pool).await;
        let user = sample_user(Uuid::new_v4(), policy_id);
        let local_origin = Uuid::new_v4();

        // Seed a local row via `apply_synced` with a recent `updated_at`.
        let now = Utc::now();
        harness
            .user_repo
            .apply_synced(
                &user,
                SyncMetadata {
                    updated_at: now,
                    origin_peer_id: Some(local_origin),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        // A peer reports an older write for the same user.
        let stale_updated_at = now - Duration::hours(1);
        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [{
                    "id": user.id, "username": "stale-name", "display_name": user.display_name,
                    "email": user.email, "password_hash": "hash", "policy_id": user.policy_id,
                    "created_at": user.created_at, "disabled": user.disabled,
                    "preferred_audio_language": user.preferred_audio_language,
                    "updated_at": stale_updated_at, "origin_peer_id": Uuid::new_v4(), "deleted_at": null,
                }],
                "policies": [],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .unwrap();
        assert_eq!(outcome.users_applied, 0);
        assert_eq!(outcome.conflicts_logged, 1);

        // The local row must be untouched by the losing write.
        let fetched = harness
            .user_repo
            .find_by_id(user.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(fetched.username, user.username);

        let pending = harness
            .conflict_log_repo
            .list_requiring_review()
            .await
            .unwrap();
        // Plain LWW loss is informational, not review-required.
        assert!(pending.is_empty());
    }

    #[tokio::test]
    async fn sync_accounts_gates_privileged_policy_fields_on_origin_mismatch_and_flags_for_review()
    {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();
        let policy_id = Uuid::new_v4();
        let local_origin = Uuid::new_v4();
        let mut local_policy = sample_policy(policy_id);
        local_policy.is_admin = true;

        harness
            .policy_repo
            .apply_synced(
                &local_policy,
                SyncMetadata {
                    updated_at: Utc::now() - Duration::minutes(30),
                    origin_peer_id: Some(local_origin),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        // A *different*, non-origin peer reports a newer write that also
        // tries to flip `is_admin` off.
        let attacker_origin = Uuid::new_v4();
        let incoming_updated_at = Utc::now();
        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [],
                "policies": [{
                    "id": policy_id, "name": "Renamed By Attacker", "library_allow": [],
                    "group_library_allow": [],
                    "blocked_folders": [], "max_rating": null, "blocked_tags": [], "allowed_tags": [],
                    "can_transcode": true, "can_download": false, "can_delete": false,
                    "can_share_public": false, "device_allow": [], "max_concurrent_sessions": null,
                    "access_schedule": null, "can_stream": true, "is_admin": false,
                    "updated_at": incoming_updated_at, "origin_peer_id": attacker_origin, "deleted_at": null,
                }],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .unwrap();
        assert_eq!(outcome.policies_applied, 1);
        assert_eq!(outcome.conflicts_logged, 1);

        let fetched = harness
            .policy_repo
            .find_by_id(policy_id)
            .await
            .unwrap()
            .unwrap();
        assert!(
            fetched.is_admin,
            "is_admin must survive an origin-mismatched write"
        );
        assert_eq!(
            fetched.name, "Renamed By Attacker",
            "non-privileged fields still apply from the newer write"
        );

        let pending = harness
            .conflict_log_repo
            .list_requiring_review()
            .await
            .unwrap();
        assert_eq!(
            pending.len(),
            1,
            "a privilege-gated conflict requires admin review"
        );
        assert_eq!(pending[0].entity_type, "policy");
    }

    /// Regression test for the exact bug a real second-node sync pass
    /// surfaces that no other test in this file does: every other test
    /// here pre-seeds the `Policy` a synced `User` points at, so none of
    /// them exercise a page where *both* rows are new at once -- the
    /// ordinary shape of an admin creating a `Policy` and immediately
    /// assigning a new `User` to it, then one poll interval later
    /// syncing both together in the same `since=` response.
    /// `users.policy_id REFERENCES policies (id)` means applying the user
    /// before its policy exists 404s the whole page when foreign keys are
    /// enforced; `sync_accounts` must apply `policies`
    /// before `users` for exactly this reason.
    #[tokio::test]
    async fn sync_accounts_applies_a_brand_new_policy_and_its_brand_new_user_in_the_same_page() {
        let mock = MockServer::start().await;
        let harness = harness_with_fk_enforcement().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();

        let policy = sample_policy(Uuid::new_v4());
        let user = sample_user(Uuid::new_v4(), policy.id);
        let now = Utc::now();
        let origin = peer_node_id;

        let user_row = UserSyncRow {
            user: user.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        let policy_row = PolicySyncRow {
            policy: policy.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };

        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [user_row],
                "policies": [policy_row],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .expect(
            "a brand-new user and its brand-new policy arriving in the same page must both \
             apply -- this fails with a foreign key violation if users are ever applied \
             before policies",
        );
        assert_eq!(outcome.users_applied, 1);
        assert_eq!(outcome.policies_applied, 1);
        assert!(harness
            .policy_repo
            .find_by_id(policy.id)
            .await
            .unwrap()
            .is_some());
        assert!(harness
            .user_repo
            .find_by_id(user.id)
            .await
            .unwrap()
            .is_some());

        let cursor = harness
            .sync_state_repo
            .get(peer_node_id, "accounts")
            .await
            .unwrap()
            .unwrap();
        assert_eq!(
            cursor.cursor.as_deref(),
            Some("cursor-1"),
            "the cursor must advance -- a page that fails part-way never persists one, which \
             would otherwise re-fetch and re-fail this exact page forever"
        );
    }

    /// Regression test for the exact bug `peer_group_e2e_test.rs`'s own
    /// two-node E2E test found *by accident* (see that module's own doc
    /// comment): two peers each create a genuinely different `User` that
    /// happens to share a `username`. Different `id`s, so `apply_synced`'s
    /// `ON CONFLICT (id)` upsert never sees the collision -- the real
    /// failure is `users.username`'s own `UNIQUE` index, on a different
    /// column entirely -- and before this fix the raw constraint-violation
    /// error propagated straight out of `sync_accounts`, aborting the page
    /// before the cursor ever advanced. Because the cursor only advances on
    /// full success, every later retry re-fetched and re-failed on the
    /// exact same colliding row, forever, taking every other row on the
    /// page (and, in `poller.rs`, every later phase) down with it.
    ///
    /// Unlike the FK-ordering regression test above, this one doesn't need
    /// `harness_with_fk_enforcement()`: `users.username`'s `UNIQUE` index is
    /// enforced by SQLite unconditionally, independent of the `PRAGMA
    /// foreign_keys` toggle that only guards *foreign key* checks.
    #[tokio::test]
    async fn sync_accounts_isolates_a_username_collision_and_still_applies_the_rest_of_the_page() {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();

        // This node already has its own local "admin" user (created before
        // ever joining a group, or synced in from a third peer earlier) --
        // exactly the shape that makes two peers' usernames collide without
        // either side having done anything wrong.
        let local_policy_id = seed_policy(&harness.pool).await;
        let mut local_admin = sample_user(Uuid::new_v4(), local_policy_id);
        local_admin.username = "admin".to_string();
        harness
            .user_repo
            .apply_synced(
                &local_admin,
                SyncMetadata {
                    updated_at: Utc::now() - Duration::hours(1),
                    origin_peer_id: None,
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        // The peer reports two brand-new users in the same page: one whose
        // username genuinely collides with the local "admin" (a different
        // `id` -- two independently-created accounts, not the same account
        // synced twice) and one that doesn't.
        let colliding_policy = sample_policy(Uuid::new_v4());
        let good_policy = sample_policy(Uuid::new_v4());
        let mut colliding_user = sample_user(Uuid::new_v4(), colliding_policy.id);
        colliding_user.username = "admin".to_string();
        let mut good_user = sample_user(Uuid::new_v4(), good_policy.id);
        good_user.username = "someone-else".to_string();
        let now = Utc::now();
        let origin = peer_node_id;

        let colliding_user_row = UserSyncRow {
            user: colliding_user.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        let good_user_row = UserSyncRow {
            user: good_user.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        let colliding_policy_row = PolicySyncRow {
            policy: colliding_policy.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };
        let good_policy_row = PolicySyncRow {
            policy: good_policy.clone(),
            updated_at: now,
            origin_peer_id: Some(origin),
            deleted_at: None,
        };

        Mock::given(method("GET"))
            .and(path("/api/v1/peer/accounts"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "users": [colliding_user_row, good_user_row],
                "policies": [colliding_policy_row, good_policy_row],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_accounts(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .expect(
            "a username collision on one row must not abort the whole sync pass -- it should be \
             isolated and logged, not propagated as an error",
        );

        // Both policies applied fine -- `policies` carries no `UNIQUE`
        // constraint besides `id`, so neither collides.
        assert_eq!(outcome.policies_applied, 2);
        // Only the non-colliding user applied.
        assert_eq!(outcome.users_applied, 1);
        // Exactly the colliding row was logged.
        assert_eq!(outcome.conflicts_logged, 1);

        assert!(
            harness
                .user_repo
                .find_by_id(colliding_user.id)
                .await
                .unwrap()
                .is_none(),
            "the colliding row must never have been inserted"
        );
        assert!(
            harness
                .user_repo
                .find_by_id(good_user.id)
                .await
                .unwrap()
                .is_some(),
            "the other row on the same page must still apply despite the earlier row's failure"
        );
        let existing_admin = harness
            .user_repo
            .find_by_id(local_admin.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(
            existing_admin.username, "admin",
            "the pre-existing local row that owns the contested username must be untouched"
        );

        let pending = harness
            .conflict_log_repo
            .list_requiring_review()
            .await
            .unwrap();
        assert_eq!(
            pending.len(),
            1,
            "the collision needs a human decision, not a silent drop"
        );
        assert_eq!(pending[0].entity_type, "user");
        assert_eq!(pending[0].entity_id, colliding_user.id);
        assert!(pending[0].requires_admin_review);
        assert!(
            pending[0].losing_value_json.contains("apply_error"),
            "the logged row must capture *why* it was skipped, not just its contents"
        );
        assert!(pending[0].losing_value_json.contains("admin"));

        // The cursor must still have advanced -- the whole point of this
        // fix: a skipped-and-logged row must not be retried forever on
        // every subsequent cycle.
        let cursor = harness
            .sync_state_repo
            .get(peer_node_id, "accounts")
            .await
            .unwrap()
            .unwrap();
        assert_eq!(cursor.cursor.as_deref(), Some("cursor-1"));
    }

    #[tokio::test]
    async fn identity_only_source_page_is_retried_without_advancing_cursor() {
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let source_id = Uuid::new_v4();

        let result = apply_libraries_response(
            LibrariesResponse {
                source_instances: vec![SourceInstanceSyncRow {
                    id: source_id,
                    kind: SourceKind::Radarr,
                    name: "Legacy identity".to_string(),
                    base_url: None,
                    api_key_encrypted: None,
                    priority: 0,
                    default_root_folder_id: None,
                    folder_mappings: Default::default(),
                    default_quality_profile_id: None,
                    best_effort: false,
                    group_library_id: None,
                    updated_at: Utc::now(),
                    origin_peer_id: None,
                    deleted_at: None,
                }],
                group_libraries: vec![],
                server_time: "must-not-advance".to_string(),
            },
            peer_node_id,
            Uuid::new_v4(),
            &harness.group_library_repo,
            &harness.source_instance_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await;

        assert!(matches!(
            result,
            Err(AccountSyncError::IncompleteSourceInstance(id)) if id == source_id
        ));
        assert!(harness
            .sync_state_repo
            .get(peer_node_id, "libraries")
            .await
            .unwrap()
            .is_none());
        assert!(harness
            .source_instance_repo
            .list_all()
            .await
            .unwrap()
            .is_empty());
    }

    #[tokio::test]
    async fn sync_libraries_applies_a_newer_row_and_rejects_a_stale_one() {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();
        let group_id = Uuid::new_v4();
        // `group_libraries.group_id` is a real `REFERENCES peer_groups (id)`
        // foreign key -- seeded with a raw insert the same way `playarr-db`'s
        // own `group_library.rs`/`peer_node.rs` tests do for the identical
        // constraint (this crate can't call their `pub(crate)`
        // `codec::format_datetime`, but the FK only cares that the row
        // exists, not the exact textual shape of `created_at`).
        sqlx::query("INSERT INTO peer_groups (id, name, created_at) VALUES (?, ?, ?)")
            .bind(group_id.to_string())
            .bind("test group")
            .bind(Utc::now().to_rfc3339())
            .execute(&harness.pool)
            .await
            .unwrap();

        let new_library_id = Uuid::new_v4();
        let stale_library_id = Uuid::new_v4();
        let source_instance_id = Uuid::new_v4();
        let mapping_peer_id = Uuid::new_v4();
        let now = Utc::now();

        // Seed a local row that a peer's stale report will lose against.
        harness
            .group_library_repo
            .upsert(&GroupLibrary {
                id: stale_library_id,
                group_id,
                name: "Local Name".to_string(),
                created_at: now,
                updated_at: now,
            })
            .await
            .unwrap();

        Mock::given(method("GET"))
            .and(path("/api/v1/peer/libraries"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "source_instances": [{
                    "id": source_instance_id,
                    "kind": "radarr",
                    "name": "Remote Radarr",
                    "base_url": "https://radarr.example.test",
                    "api_key_encrypted": "test-api-key",
                    "priority": 2,
                    "default_root_folder_id": "/source/movies",
                    "folder_mappings": { (mapping_peer_id.to_string()): "/mnt/media/movies" },
                    "best_effort": false,
                    "group_library_id": new_library_id,
                    "updated_at": now,
                    "deleted_at": null,
                }],
                "group_libraries": [
                    {
                        "id": new_library_id, "group_id": group_id, "name": "Movies",
                        "created_at": now, "updated_at": now,
                    },
                    {
                        "id": stale_library_id, "group_id": group_id, "name": "Stale Rename",
                        "created_at": now, "updated_at": now - Duration::hours(1),
                    },
                ],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let applied = sync_libraries(
            &client(),
            &mock.uri(),
            peer_node_id,
            self_peer_id,
            &harness.group_library_repo,
            &harness.source_instance_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
        )
        .await
        .unwrap();
        assert_eq!(applied, 2);

        assert!(harness
            .group_library_repo
            .get(new_library_id)
            .await
            .unwrap()
            .is_some());
        let remote_sources = harness.source_instance_repo.list_all().await.unwrap();
        assert_eq!(remote_sources.len(), 1);
        assert_eq!(remote_sources[0].id, source_instance_id);
        assert_eq!(remote_sources[0].kind, SourceKind::Radarr);
        assert_eq!(remote_sources[0].name, "Remote Radarr");
        assert_eq!(remote_sources[0].base_url, "https://radarr.example.test");
        assert_eq!(
            remote_sources[0].api_key_encrypted.expose_secret(),
            "test-api-key"
        );
        assert_eq!(remote_sources[0].group_library_id, Some(new_library_id));
        assert_eq!(
            remote_sources[0].folder_mappings[&mapping_peer_id],
            "/mnt/media/movies"
        );
        let stale = harness
            .group_library_repo
            .get(stale_library_id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(
            stale.name, "Local Name",
            "the stale incoming rename must not apply"
        );

        let pending = harness
            .conflict_log_repo
            .list_requiring_review()
            .await
            .unwrap();
        assert!(
            pending.is_empty(),
            "group_library conflicts are plain LWW, not review-required"
        );
    }

    #[tokio::test]
    async fn sync_invites_gossips_new_invites_and_requests_forward() {
        let mock = MockServer::start().await;
        let harness = harness().await;
        let peer_node_id = Uuid::new_v4();

        let policy = sample_policy(Uuid::new_v4());
        playarr_db::repo::SqlxPolicyRepo::new(harness.pool.clone())
            .upsert(&policy)
            .await
            .unwrap();
        let admin = sample_user(Uuid::new_v4(), policy.id);
        harness.user_repo.upsert(&admin).await.unwrap();

        let invite = UserInvite {
            token_hash: "gossiped-hash".to_string(),
            created_by: admin.id,
            created_at: Utc::now(),
            expires_at: Utc::now() + Duration::hours(24),
            can_stream: true,
            library_allow: vec![],
            group_library_allow: vec![],
            consumed_at: None,
            consumed_by_user_id: None,
            consumed_by_peer_id: None,
        };
        let request = UserInviteRequest {
            id: Uuid::new_v4(),
            user_id: admin.id,
            message: None,
            status: playarr_model::UserInviteRequestStatus::Pending,
            requested_at: Utc::now(),
            reviewed_by: None,
            reviewed_at: None,
            generated_at: None,
            can_stream: false,
            library_allow: vec![],
            group_library_allow: vec![],
        };

        Mock::given(method("GET"))
            .and(path("/api/v1/peer/invites"))
            .respond_with(ResponseTemplate::new(200).set_body_json(json!({
                "invites": [invite],
                "invite_requests": [request],
                "server_time": "cursor-1",
            })))
            .mount(&mock)
            .await;

        let outcome = sync_invites(
            &client(),
            &mock.uri(),
            peer_node_id,
            &harness.invite_repo,
            &harness.invite_request_repo,
            &harness.sync_state_repo,
        )
        .await
        .unwrap();
        assert_eq!(outcome.invites_applied, 1);
        assert_eq!(outcome.invite_requests_applied, 1);

        let fetched_request = harness
            .invite_request_repo
            .find_by_id(request.id)
            .await
            .unwrap();
        assert!(fetched_request.is_some());
    }

    /// A relayed copy that arrives after a deletion, older or newer than it,
    /// must neither bring the account back nor crash the sync pass.
    #[tokio::test]
    async fn a_relayed_row_does_not_undo_a_deletion() {
        let harness = harness().await;
        let peer_a = Uuid::new_v4();
        let start = Utc::now() - Duration::minutes(10);
        let policy_id = seed_policy(&harness.pool).await;
        let user = sample_user(Uuid::new_v4(), policy_id);
        harness
            .user_repo
            .apply_synced(
                &user,
                SyncMetadata {
                    updated_at: start,
                    origin_peer_id: Some(peer_a),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let deleted_at = start + Duration::minutes(4);
        // Deletion originates from the row's origin peer (`peer_a`).
        apply_accounts_response(
            AccountsResponse {
                policies: vec![],
                users: vec![UserSyncRow {
                    user: user.clone(),
                    updated_at: deleted_at,
                    origin_peer_id: Some(peer_a),
                    deleted_at: Some(deleted_at),
                }],
                server_time: "cursor".to_string(),
            },
            peer_a,
            Uuid::new_v4(),
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
            true,
        )
        .await
        .unwrap();
        assert!(harness
            .user_repo
            .get_sync_metadata(user.id)
            .await
            .unwrap()
            .unwrap()
            .deleted_at
            .is_some());

        // A relayed copy from a non-origin peer, older or newer, must not undo it.
        for (updated_at, deleted_at) in [
            (start + Duration::minutes(2), None),
            (start + Duration::minutes(6), None),
        ] {
            apply_accounts_response(
                AccountsResponse {
                    policies: vec![],
                    users: vec![UserSyncRow {
                        user: user.clone(),
                        updated_at,
                        origin_peer_id: Some(peer_a),
                        deleted_at,
                    }],
                    server_time: "cursor".to_string(),
                },
                Uuid::new_v4(),
                Uuid::new_v4(),
                &harness.user_repo,
                &harness.policy_repo,
                &harness.sync_state_repo,
                &harness.conflict_log_repo,
                true,
            )
            .await
            .unwrap();
            let meta = harness
                .user_repo
                .get_sync_metadata(user.id)
                .await
                .unwrap()
                .unwrap();
            assert!(meta.deleted_at.is_some());
        }
    }

    #[tokio::test]
    async fn spoofed_origin_peer_cannot_escalate_admin_or_overwrite_password() {
        let harness = harness().await;
        let peer_a = Uuid::new_v4();
        let peer_b = Uuid::new_v4();
        let self_peer_id = peer_a;
        let now = Utc::now();

        // Seed a local non-admin policy and active user owned by peer A.
        let mut local_policy = sample_policy(Uuid::new_v4());
        local_policy.is_admin = false;
        local_policy.can_stream = true;
        harness
            .policy_repo
            .apply_synced(
                &local_policy,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(peer_a),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let mut local_user = sample_user(Uuid::new_v4(), local_policy.id);
        local_user.password_hash = playarr_model::Sensitive::new("original-hash".to_string());
        local_user.disabled = false;
        harness
            .user_repo
            .apply_synced(
                &local_user,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(peer_a),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        // Peer B returns:
        // 1. Existing policy with spoofed `origin_peer_id = Some(peer_a)` and `is_admin = true`.
        // 2. Brand-new unknown policy with spoofed `origin_peer_id = Some(peer_a)` and `is_admin = true`.
        // 3. Existing user with spoofed `origin_peer_id = Some(peer_a)`, new password_hash, and `disabled = true`.
        // 4. Far-future policy update (clock skew poisoning).
        let mut escalated_policy = local_policy.clone();
        escalated_policy.name = "Renamed".to_string();
        escalated_policy.is_admin = true;

        let mut relayed_admin_policy = sample_policy(Uuid::new_v4());
        relayed_admin_policy.is_admin = true;
        relayed_admin_policy.can_stream = true;

        let mut hijacked_user = local_user.clone();
        hijacked_user.display_name = "Updated Display".to_string();
        hijacked_user.password_hash = playarr_model::Sensitive::new("attacker-hash".to_string());
        hijacked_user.disabled = true;

        let mut skewed_policy = sample_policy(Uuid::new_v4());
        skewed_policy.is_admin = true;

        let response = AccountsResponse {
            policies: vec![
                PolicySyncRow {
                    policy: escalated_policy,
                    updated_at: now - Duration::minutes(1),
                    origin_peer_id: Some(peer_a),
                    deleted_at: None,
                },
                PolicySyncRow {
                    policy: relayed_admin_policy.clone(),
                    updated_at: now - Duration::minutes(1),
                    origin_peer_id: Some(peer_a),
                    deleted_at: None,
                },
                PolicySyncRow {
                    policy: skewed_policy.clone(),
                    updated_at: now + Duration::hours(2),
                    origin_peer_id: Some(peer_b),
                    deleted_at: None,
                },
            ],
            users: vec![UserSyncRow {
                user: hijacked_user,
                updated_at: now - Duration::minutes(1),
                origin_peer_id: Some(peer_a),
                deleted_at: None,
            }],
            server_time: "cursor-attack".to_string(),
        };

        let outcome = apply_accounts_response(
            response,
            peer_b,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
            true,
        )
        .await
        .expect("apply succeeds while gating privileges");

        // 1. Existing policy: non-privileged name updated, is_admin stayed false.
        let stored_policy = harness
            .policy_repo
            .find_by_id(local_policy.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(stored_policy.name, "Renamed");
        assert!(!stored_policy.is_admin);

        // 2. Unknown relayed policy claiming `self_peer_id` as origin: rejected
        //    for admin review, not inserted.
        assert!(harness
            .policy_repo
            .find_by_id(relayed_admin_policy.id)
            .await
            .unwrap()
            .is_none());

        // 3. Far-future policy: completely rejected, not inserted.
        assert!(harness
            .policy_repo
            .find_by_id(skewed_policy.id)
            .await
            .unwrap()
            .is_none());

        // 4. Existing user: display_name updated, password_hash & disabled unchanged.
        let stored_user = harness
            .user_repo
            .find_by_id(local_user.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(stored_user.display_name, "Updated Display");
        assert_eq!(stored_user.password_hash.expose_secret(), "original-hash");
        assert!(!stored_user.disabled);

        // All 4 rows logged conflicts requiring admin review.
        assert_eq!(outcome.conflicts_logged, 4);
    }

    #[tokio::test]
    async fn non_origin_peer_cannot_delete_user_or_policy_or_pre_tombstone_relayed_policy() {
        let harness = harness().await;
        let origin_peer = Uuid::new_v4();
        let other_peer = Uuid::new_v4();
        let self_peer_id = origin_peer;
        let now = Utc::now();

        let local_policy = sample_policy(Uuid::new_v4());
        harness
            .policy_repo
            .apply_synced(
                &local_policy,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(origin_peer),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let local_user = sample_user(Uuid::new_v4(), local_policy.id);
        harness
            .user_repo
            .apply_synced(
                &local_user,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(origin_peer),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let relayed_policy = sample_policy(Uuid::new_v4());
        let delete_time = now - Duration::minutes(1);

        let mut policy_delete_attempt = local_policy.clone();
        policy_delete_attempt.name = "Updated Policy Name".to_string();
        let mut user_delete_attempt = local_user.clone();
        user_delete_attempt.display_name = "Updated User Display".to_string();

        let outcome = apply_accounts_response(
            AccountsResponse {
                policies: vec![
                    PolicySyncRow {
                        policy: policy_delete_attempt,
                        updated_at: delete_time,
                        origin_peer_id: Some(origin_peer),
                        deleted_at: Some(delete_time),
                    },
                    PolicySyncRow {
                        policy: relayed_policy.clone(),
                        updated_at: delete_time,
                        origin_peer_id: Some(origin_peer),
                        deleted_at: Some(delete_time),
                    },
                ],
                users: vec![UserSyncRow {
                    user: user_delete_attempt,
                    updated_at: delete_time,
                    origin_peer_id: Some(origin_peer),
                    deleted_at: Some(delete_time),
                }],
                server_time: "cursor-non-origin-delete".to_string(),
            },
            other_peer,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
            true,
        )
        .await
        .expect("non-origin delete attempts should not abort sync");

        // Existing policy and user remain active and unchanged (non-origin delete attempts are skipped).
        assert_eq!(
            harness
                .policy_repo
                .find_by_id(local_policy.id)
                .await
                .unwrap()
                .expect("policy must remain active after non-origin delete")
                .name,
            local_policy.name
        );
        assert!(harness
            .policy_repo
            .get_sync_metadata(local_policy.id)
            .await
            .unwrap()
            .unwrap()
            .deleted_at
            .is_none());

        assert_eq!(
            harness
                .user_repo
                .find_by_id(local_user.id)
                .await
                .unwrap()
                .expect("user must remain active after non-origin delete")
                .display_name,
            local_user.display_name
        );
        assert!(harness
            .user_repo
            .get_sync_metadata(local_user.id)
            .await
            .unwrap()
            .unwrap()
            .deleted_at
            .is_none());

        // Unknown relayed policy is rejected for admin review, not inserted.
        assert!(harness
            .policy_repo
            .find_by_id(relayed_policy.id)
            .await
            .unwrap()
            .is_none());
        assert!(harness
            .policy_repo
            .get_sync_metadata(relayed_policy.id)
            .await
            .unwrap()
            .is_none());

        assert_eq!(outcome.conflicts_logged, 3);
    }

    #[tokio::test]
    async fn origin_peer_can_propagate_user_and_policy_deletions() {
        let harness = harness().await;
        let origin_peer = Uuid::new_v4();
        let self_peer_id = Uuid::new_v4();
        let now = Utc::now();

        let local_policy = sample_policy(Uuid::new_v4());
        harness
            .policy_repo
            .apply_synced(
                &local_policy,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(origin_peer),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let local_user = sample_user(Uuid::new_v4(), local_policy.id);
        harness
            .user_repo
            .apply_synced(
                &local_user,
                SyncMetadata {
                    updated_at: now - Duration::minutes(10),
                    origin_peer_id: Some(origin_peer),
                    deleted_at: None,
                },
            )
            .await
            .unwrap();

        let delete_time = now - Duration::minutes(1);
        let outcome = apply_accounts_response(
            AccountsResponse {
                policies: vec![PolicySyncRow {
                    policy: local_policy.clone(),
                    updated_at: delete_time,
                    origin_peer_id: Some(origin_peer),
                    deleted_at: Some(delete_time),
                }],
                users: vec![UserSyncRow {
                    user: local_user.clone(),
                    updated_at: delete_time,
                    origin_peer_id: Some(origin_peer),
                    deleted_at: Some(delete_time),
                }],
                server_time: "cursor-origin-delete".to_string(),
            },
            origin_peer,
            self_peer_id,
            &harness.user_repo,
            &harness.policy_repo,
            &harness.sync_state_repo,
            &harness.conflict_log_repo,
            true,
        )
        .await
        .expect("origin delete propagation succeeds");

        assert_eq!(outcome.policies_applied, 1);
        assert_eq!(outcome.users_applied, 1);
        assert_eq!(outcome.conflicts_logged, 0);

        assert!(harness
            .policy_repo
            .find_by_id(local_policy.id)
            .await
            .unwrap()
            .is_none());
        assert!(harness
            .policy_repo
            .get_sync_metadata(local_policy.id)
            .await
            .unwrap()
            .unwrap()
            .deleted_at
            .is_some());

        assert!(harness
            .user_repo
            .find_by_id(local_user.id)
            .await
            .unwrap()
            .is_none());
        assert!(harness
            .user_repo
            .get_sync_metadata(local_user.id)
            .await
            .unwrap()
            .unwrap()
            .deleted_at
            .is_some());
    }

    // ---- secreview probes ----
    async fn probe_pair(h: &Harness, origin: Option<Uuid>, at: DateTime<Utc>) -> (User, Policy) {
        let p = sample_policy(Uuid::new_v4());
        let mut u = sample_user(Uuid::new_v4(), p.id);
        u.username = "alice".into();
        let m = SyncMetadata {
            updated_at: at,
            origin_peer_id: origin,
            deleted_at: None,
        };
        h.policy_repo.apply_synced(&p, m).await.unwrap();
        h.user_repo.apply_synced(&u, m).await.unwrap();
        (u, p)
    }

    async fn probe_page(from: &Harness, from_id: Uuid, since: DateTime<Utc>) -> AccountsResponse {
        AccountsResponse {
            users: from
                .user_repo
                .list_updated_since(Some(since))
                .await
                .unwrap()
                .into_iter()
                .map(|(user, m)| UserSyncRow {
                    user,
                    updated_at: m.updated_at,
                    origin_peer_id: m.origin_peer_id.or(Some(from_id)),
                    deleted_at: m.deleted_at,
                })
                .collect(),
            policies: from
                .policy_repo
                .list_updated_since(Some(since))
                .await
                .unwrap()
                .into_iter()
                .map(|(policy, m)| PolicySyncRow {
                    policy,
                    updated_at: m.updated_at,
                    origin_peer_id: m.origin_peer_id.or(Some(from_id)),
                    deleted_at: m.deleted_at,
                })
                .collect(),
            server_time: Utc::now().timestamp_millis().to_string(),
        }
    }

    async fn probe_apply(
        page: AccountsResponse,
        sender: Uuid,
        me: Uuid,
        h: &Harness,
    ) -> AccountsSyncOutcome {
        apply_accounts_response(
            page,
            sender,
            me,
            &h.user_repo,
            &h.policy_repo,
            &h.sync_state_repo,
            &h.conflict_log_repo,
            true,
        )
        .await
        .unwrap()
    }

    /// Honest non-origin node B deletes a synced user with the real repo delete.
    #[tokio::test]
    async fn probe1_non_origin_delete_must_not_rename_live_origin_user() {
        let (a, b) = (harness().await, harness().await);
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (u, p) = probe_pair(&a, Some(a_id), t0).await;
        let m = SyncMetadata {
            updated_at: t0,
            origin_peer_id: Some(a_id),
            deleted_at: None,
        };
        b.policy_repo.apply_synced(&p, m).await.unwrap();
        b.user_repo.apply_synced(&u, m).await.unwrap();
        b.user_repo.delete(u.id).await.unwrap();
        let page = probe_page(&b, b_id, t0).await;
        probe_apply(page, b_id, a_id, &a).await;
        let live = a.user_repo.find_by_id(u.id).await.unwrap().unwrap();
        assert!(
            a.user_repo
                .find_by_username("alice")
                .await
                .unwrap()
                .is_some(),
            "origin user can no longer log in as alice; username={}",
            live.username
        );
    }

    /// Origin A deletes; the user edits a preference on B before the tombstone lands.
    #[tokio::test]
    async fn probe2_origin_tombstone_must_beat_later_local_edit_on_peer() {
        let (a, b) = (harness().await, harness().await);
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (u, p) = probe_pair(&a, Some(a_id), t0).await;
        let m = SyncMetadata {
            updated_at: t0,
            origin_peer_id: Some(a_id),
            deleted_at: None,
        };
        b.policy_repo.apply_synced(&p, m).await.unwrap();
        b.user_repo.apply_synced(&u, m).await.unwrap();
        a.user_repo.delete(u.id).await.unwrap();
        tokio::time::sleep(std::time::Duration::from_millis(20)).await;
        // Same call update_player_preferences_handler makes.
        let mut mine = b.user_repo.find_by_id(u.id).await.unwrap().unwrap();
        mine.preferred_audio_language = "es".into();
        b.user_repo.upsert(&mine).await.unwrap();
        probe_apply(probe_page(&a, a_id, t0).await, a_id, b_id, &b).await;
        let cur = b
            .sync_state_repo
            .get(a_id, "accounts")
            .await
            .unwrap()
            .unwrap()
            .cursor
            .unwrap();
        let since = DateTime::<Utc>::from_timestamp_millis(cur.parse().unwrap()).unwrap();
        let next = probe_page(&a, a_id, since).await;
        probe_apply(next, a_id, b_id, &b).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "deleted user still active on peer"
        );
    }

    /// Non-origin peer C bumps updated_at (+290s) on B; A's later delete must still apply.
    #[tokio::test]
    async fn probe3_non_origin_clock_bump_must_not_block_origin_delete() {
        let (a, b) = (harness().await, harness().await);
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (u, p) = probe_pair(&a, Some(a_id), t0).await;
        let m = SyncMetadata {
            updated_at: t0,
            origin_peer_id: Some(a_id),
            deleted_at: None,
        };
        b.policy_repo.apply_synced(&p, m).await.unwrap();
        b.user_repo.apply_synced(&u, m).await.unwrap();
        probe_apply(
            AccountsResponse {
                policies: vec![],
                users: vec![UserSyncRow {
                    user: u.clone(),
                    updated_at: Utc::now() + Duration::seconds(290),
                    origin_peer_id: Some(a_id),
                    deleted_at: None,
                }],
                server_time: "0".into(),
            },
            c_id,
            b_id,
            &b,
        )
        .await;
        a.user_repo.delete(u.id).await.unwrap();
        probe_apply(probe_page(&a, a_id, t0).await, a_id, b_id, &b).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "deleted user still active on peer"
        );
    }

    /// Local row with NULL origin (created before a group / backfill).
    #[tokio::test]
    async fn probe4_peer_must_not_delete_null_origin_local_row() {
        let a = harness().await;
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let (u, p) = probe_pair(&a, None, Utc::now() - Duration::minutes(10)).await;
        let t = Utc::now();
        probe_apply(
            AccountsResponse {
                policies: vec![PolicySyncRow {
                    policy: p.clone(),
                    updated_at: t,
                    origin_peer_id: Some(b_id),
                    deleted_at: Some(t),
                }],
                users: vec![UserSyncRow {
                    user: u.clone(),
                    updated_at: t,
                    origin_peer_id: Some(b_id),
                    deleted_at: Some(t),
                }],
                server_time: "0".into(),
            },
            b_id,
            a_id,
            &a,
        )
        .await;
        assert!(
            a.user_repo.find_by_id(u.id).await.unwrap().is_some(),
            "NULL-origin local user deleted by peer"
        );
    }

    /// Relayed unknown policy must be rejected for review so the relay cannot later claim and tombstone it.
    #[tokio::test]
    async fn probe5_relay_must_not_claim_then_tombstone_policy() {
        let c = harness().await;
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let p = sample_policy(Uuid::new_v4());
        let t = Utc::now() - Duration::minutes(2);
        let row = |at, origin, del| AccountsResponse {
            users: vec![],
            policies: vec![PolicySyncRow {
                policy: p.clone(),
                updated_at: at,
                origin_peer_id: Some(origin),
                deleted_at: del,
            }],
            server_time: "0".into(),
        };
        probe_apply(row(t, a_id, None), b_id, c_id, &c).await;
        let t2 = t + Duration::seconds(1);
        probe_apply(row(t2, b_id, Some(t2)), b_id, c_id, &c).await;
        // the real origin now sends the live policy
        probe_apply(row(t + Duration::seconds(30), a_id, None), a_id, c_id, &c).await;
        assert!(
            c.policy_repo.find_by_id(p.id).await.unwrap().is_some(),
            "relay tombstoned origin's policy"
        );
    }

    /// Control: the plain origin delete works through the same helpers.
    #[tokio::test]
    async fn probe0_control_origin_delete_propagates() {
        let (a, b) = (harness().await, harness().await);
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (u, p) = probe_pair(&a, Some(a_id), t0).await;
        let m = SyncMetadata {
            updated_at: t0,
            origin_peer_id: Some(a_id),
            deleted_at: None,
        };
        b.policy_repo.apply_synced(&p, m).await.unwrap();
        b.user_repo.apply_synced(&u, m).await.unwrap();
        a.user_repo.delete(u.id).await.unwrap();
        probe_apply(probe_page(&a, a_id, t0).await, a_id, b_id, &b).await;
        assert!(b.user_repo.find_by_id(u.id).await.unwrap().is_none());
    }

    // ---- N1-N5 regression tests ----

    fn rk_meta(at: DateTime<Utc>, origin: Option<Uuid>) -> SyncMetadata {
        SyncMetadata {
            updated_at: at,
            origin_peer_id: origin,
            deleted_at: None,
        }
    }

    fn rk_u(
        user: &User,
        at: DateTime<Utc>,
        origin: Uuid,
        del: Option<DateTime<Utc>>,
    ) -> UserSyncRow {
        UserSyncRow {
            user: user.clone(),
            updated_at: at,
            origin_peer_id: Some(origin),
            deleted_at: del,
        }
    }

    fn rk_p(
        policy: &Policy,
        at: DateTime<Utc>,
        origin: Uuid,
        del: Option<DateTime<Utc>>,
    ) -> PolicySyncRow {
        PolicySyncRow {
            policy: policy.clone(),
            updated_at: at,
            origin_peer_id: Some(origin),
            deleted_at: del,
        }
    }

    async fn rk_apply(
        h: &Harness,
        sender: Uuid,
        me: Uuid,
        policies: Vec<PolicySyncRow>,
        users: Vec<UserSyncRow>,
    ) -> AccountsSyncOutcome {
        apply_accounts_response(
            AccountsResponse {
                users,
                policies,
                server_time: "0".into(),
            },
            sender,
            me,
            &h.user_repo,
            &h.policy_repo,
            &h.sync_state_repo,
            &h.conflict_log_repo,
            true,
        )
        .await
        .unwrap()
    }

    /// N1: A NULL-origin row must stay unresolved (`origin_peer_id == None`, never
    /// hijacked by `self_peer_id`) when a remote peer attempts disable or delete,
    /// logging `requires_admin_review = true`. Once an admin assigns `a_id`, A's
    /// disable and delete apply immediately.
    #[tokio::test]
    async fn n1_null_origin_stays_unresolved_until_admin_assigns_origin() {
        let b = harness().await;
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let p = sample_policy(Uuid::new_v4());
        let mut u = sample_user(Uuid::new_v4(), p.id);
        b.policy_repo
            .apply_synced(&p, rk_meta(t0, None))
            .await
            .unwrap();
        b.user_repo
            .apply_synced(&u, rk_meta(t0, None))
            .await
            .unwrap();

        // (a) Remote peer attempts disable and delete on NULL-origin row.
        u.disabled = true;
        let t1 = t0 + Duration::minutes(1);
        rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t1, a_id, None)]).await;
        let stored_u = b.user_repo.find_by_id(u.id).await.unwrap().unwrap();
        assert!(
            !stored_u.disabled,
            "NULL-origin row must not be disabled by peer"
        );
        let meta = b.user_repo.get_sync_metadata(u.id).await.unwrap().unwrap();
        assert_eq!(
            meta.origin_peer_id, None,
            "NULL-origin row must remain unresolved (None), not claimed by self_peer_id"
        );

        let t2 = t0 + Duration::minutes(2);
        rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t2, a_id, Some(t2))]).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_some(),
            "NULL-origin row must not be deleted by peer"
        );
        let conflicts = b.conflict_log_repo.list_requiring_review().await.unwrap();
        assert!(
            conflicts.len() >= 2 && conflicts.iter().all(|c| c.requires_admin_review),
            "privileged/delete attempts against NULL-origin row must be logged for admin review"
        );

        // (b) Admin explicitly assigns true origin `a_id`; A's disable and delete now apply.
        b.user_repo
            .set_origin_peer_id_if_unset(u.id, a_id)
            .await
            .unwrap();
        let t3 = t0 + Duration::minutes(3);
        rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t3, a_id, None)]).await;
        assert!(
            b.user_repo
                .find_by_id(u.id)
                .await
                .unwrap()
                .unwrap()
                .disabled,
            "origin disable must apply once admin assigns origin_peer_id"
        );

        let t4 = t0 + Duration::minutes(4);
        rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t4, a_id, Some(t4))]).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "origin delete must apply once admin assigns origin_peer_id"
        );
    }

    /// N2: A assigns its own user a policy that came from C; B has not seen C's policy.
    #[tokio::test]
    async fn rk3_origin_delete_applies_when_tombstone_policy_is_unknown() {
        let b = harness_with_fk_enforcement().await;
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (p1, p2) = (sample_policy(Uuid::new_v4()), sample_policy(Uuid::new_v4()));
        let mut u = sample_user(Uuid::new_v4(), p1.id);
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p1, t0, a_id, None)],
            vec![rk_u(&u, t0, a_id, None)],
        )
        .await;
        assert!(b.user_repo.find_by_id(u.id).await.unwrap().is_some());

        // Even if `p2` was never synced to B at all, A's tombstone carrying `u.policy_id = p2.id`
        // must still soft-delete `u` without triggering an FK violation on `users.policy_id`.
        u.policy_id = p2.id;
        let t1 = t0 + Duration::minutes(1);
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p2, t1, c_id, None)],
            vec![rk_u(&u, t1, a_id, None)],
        )
        .await;

        // Also test a completely unknown policy `p3` that B has never seen at all.
        u.policy_id = Uuid::new_v4();
        let t2 = t0 + Duration::minutes(2);
        let o = rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t2, a_id, Some(t2))]).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "origin tombstone lost: {o:?}"
        );
    }

    /// N3: Fresh peer pulls A before C, then C, then A incrementally (nothing new).
    #[tokio::test]
    async fn rk4_fresh_peer_gets_user_whose_policy_origin_is_a_third_peer() {
        let b = harness_with_fk_enforcement().await;
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let p = sample_policy(Uuid::new_v4());
        let u = sample_user(Uuid::new_v4(), p.id);
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p, t0, c_id, None)],
            vec![rk_u(&u, t0, a_id, None)],
        )
        .await;
        // Stub must be stripped until C sends the authoritative policy.
        let stub = b.policy_repo.find_by_id(p.id).await.unwrap().unwrap();
        assert!(
            !stub.can_stream,
            "relayed policy stub must have privileges stripped"
        );
        assert_eq!(
            b.policy_repo
                .get_sync_metadata(p.id)
                .await
                .unwrap()
                .unwrap()
                .origin_peer_id,
            Some(c_id)
        );
        // Pulling C heals the stripped stub even with the same `updated_at = t0`.
        rk_apply(&b, c_id, b_id, vec![rk_p(&p, t0, c_id, None)], vec![]).await;
        rk_apply(&b, a_id, b_id, vec![], vec![]).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_some(),
            "user permanently missing on fresh peer"
        );
        assert!(
            b.policy_repo
                .find_by_id(p.id)
                .await
                .unwrap()
                .unwrap()
                .can_stream,
            "policy stub must heal once true origin C is synced"
        );
    }

    /// N4: C squats on the predictable tombstone username.
    #[tokio::test]
    async fn rk5_username_squat_must_not_block_origin_delete() {
        let b = harness().await;
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let (p, pc) = (sample_policy(Uuid::new_v4()), sample_policy(Uuid::new_v4()));
        let u = sample_user(Uuid::new_v4(), p.id);
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p, t0, a_id, None)],
            vec![rk_u(&u, t0, a_id, None)],
        )
        .await;
        let mut squat = sample_user(Uuid::new_v4(), pc.id);
        squat.username = format!("{}~deleted~{}", u.username, u.id);
        rk_apply(
            &b,
            c_id,
            b_id,
            vec![rk_p(&pc, t0, c_id, None)],
            vec![rk_u(&squat, t0, c_id, None)],
        )
        .await;
        assert!(
            b.user_repo.find_by_id(squat.id).await.unwrap().is_none(),
            "live user squatting on ~deleted~ username must be rejected"
        );
        let t = Utc::now();
        let o = rk_apply(&b, a_id, b_id, vec![], vec![rk_u(&u, t, a_id, Some(t))]).await;
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "origin tombstone lost: {o:?}"
        );
    }

    /// N5: Clock skew (> now + 300s) must NOT drop an authenticated origin tombstone.
    #[tokio::test]
    async fn n5_clock_skewed_origin_tombstone_clamps_and_applies() {
        let b = harness().await;
        let (a_id, b_id) = (Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let p = sample_policy(Uuid::new_v4());
        let u = sample_user(Uuid::new_v4(), p.id);
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p, t0, a_id, None)],
            vec![rk_u(&u, t0, a_id, None)],
        )
        .await;

        let far_future = Utc::now() + Duration::seconds(MAX_SYNC_CLOCK_SKEW_SECS + 600);
        let before_apply = Utc::now();
        let o = rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p, far_future, a_id, Some(far_future))],
            vec![rk_u(&u, far_future, a_id, Some(far_future))],
        )
        .await;
        let after_apply = Utc::now();

        assert_eq!(o.users_applied, 1);
        assert_eq!(o.policies_applied, 1);
        assert!(
            b.user_repo.find_by_id(u.id).await.unwrap().is_none(),
            "clock-skewed origin user tombstone must still apply"
        );
        assert!(
            b.policy_repo.find_by_id(p.id).await.unwrap().is_none(),
            "clock-skewed origin policy tombstone must still apply"
        );
        let user_meta = b.user_repo.get_sync_metadata(u.id).await.unwrap().unwrap();
        assert!(
            user_meta.updated_at <= after_apply + Duration::seconds(1)
                && user_meta.updated_at >= before_apply - Duration::seconds(1),
            "clamped updated_at should be near now, got {:?}",
            user_meta.updated_at
        );
    }

    /// F1: Hostile peer tombstones its own user with another user's predictable
    /// tombstone username (`alice~deleted~<alice-id>`). Receiver must always
    /// canonicalise tombstone usernames with the row's own ID so neither Alice's
    /// origin delete nor a local delete hits a `UNIQUE constraint failed` error.
    #[tokio::test]
    async fn f1_hostile_tombstone_username_squat_must_not_block_origin_or_local_delete() {
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let t1 = t0 + Duration::minutes(1);
        let t2 = t0 + Duration::minutes(2);
        let (p_a, p_c) = (sample_policy(Uuid::new_v4()), sample_policy(Uuid::new_v4()));
        let mut alice = sample_user(Uuid::new_v4(), p_a.id);
        alice.username = "alice".to_string();
        let mut c_user = sample_user(Uuid::new_v4(), p_c.id);
        c_user.username = "mallory".to_string();

        // Case 1: origin delete of Alice after C tombstones its own user as `alice~deleted~<alice.id>`.
        let b1 = harness().await;
        rk_apply(
            &b1,
            a_id,
            b_id,
            vec![rk_p(&p_a, t0, a_id, None)],
            vec![rk_u(&alice, t0, a_id, None)],
        )
        .await;
        rk_apply(
            &b1,
            c_id,
            b_id,
            vec![rk_p(&p_c, t0, c_id, None)],
            vec![rk_u(&c_user, t0, c_id, None)],
        )
        .await;

        let mut hostile_tombstone = c_user.clone();
        hostile_tombstone.username = format!("{}~deleted~{}", alice.username, alice.id);
        rk_apply(
            &b1,
            c_id,
            b_id,
            vec![],
            vec![rk_u(&hostile_tombstone, t1, c_id, Some(t1))],
        )
        .await;

        // C's tombstone must be canonicalised under `c_user.id`, not `alice.id`.
        let rows = b1.user_repo.list_updated_since(None).await.unwrap();
        let stored_c = rows.iter().find(|(u, _)| u.id == c_user.id).unwrap();
        assert_eq!(
            stored_c.0.username,
            format!("alice~deleted~{}", c_user.id),
            "tombstone username must always use the row's own id suffix"
        );

        // Alice's origin delete must succeed cleanly.
        let mut alice_tombstone = alice.clone();
        alice_tombstone.username = format!("{}~deleted~{}", alice.username, alice.id);
        let o = rk_apply(
            &b1,
            a_id,
            b_id,
            vec![],
            vec![rk_u(&alice_tombstone, t2, a_id, Some(t2))],
        )
        .await;
        assert_eq!(o.users_applied, 1);
        assert_eq!(o.conflicts_logged, 0);
        assert!(b1.user_repo.find_by_id(alice.id).await.unwrap().is_none());

        // Case 2: local delete of Alice on a node that received C's hostile tombstone.
        let b2 = harness().await;
        b2.policy_repo.upsert(&p_a).await.unwrap();
        b2.user_repo.upsert(&alice).await.unwrap();
        rk_apply(
            &b2,
            c_id,
            b_id,
            vec![rk_p(&p_c, t0, c_id, None)],
            vec![rk_u(&c_user, t0, c_id, None)],
        )
        .await;
        rk_apply(
            &b2,
            c_id,
            b_id,
            vec![],
            vec![rk_u(&hostile_tombstone, t1, c_id, Some(t1))],
        )
        .await;
        b2.user_repo
            .delete(alice.id)
            .await
            .expect("local delete of Alice must not fail with UNIQUE constraint");
        assert!(b2.user_repo.find_by_id(alice.id).await.unwrap().is_none());
    }

    /// F2: Duplicate relay delivery of a third-party policy must not advance the
    /// stub's `updated_at` off `UNIX_EPOCH`, so the real origin's row at the same
    /// millisecond-precision timestamp still heals the stub completely.
    #[tokio::test]
    async fn f2_duplicate_relay_delivery_does_not_prevent_policy_stub_healing() {
        use chrono::SubsecRound;

        let b = harness_with_fk_enforcement().await;
        let (a_id, b_id, c_id, d_id) = (
            Uuid::new_v4(),
            Uuid::new_v4(),
            Uuid::new_v4(),
            Uuid::new_v4(),
        );
        let t0 = (Utc::now() - Duration::minutes(10)).trunc_subsecs(3);
        let mut p = sample_policy(Uuid::new_v4());
        p.can_stream = true;
        p.is_admin = true;

        // First relay delivery from A -> creates stripped stub at UNIX_EPOCH.
        rk_apply(&b, a_id, b_id, vec![rk_p(&p, t0, c_id, None)], vec![]).await;
        let meta1 = b
            .policy_repo
            .get_sync_metadata(p.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(meta1.updated_at, DateTime::<Utc>::UNIX_EPOCH);
        assert!(
            !b.policy_repo
                .find_by_id(p.id)
                .await
                .unwrap()
                .unwrap()
                .can_stream
        );

        // Second relay delivery from A (e.g. push + pull) and third from relay D ->
        // must keep updated_at at UNIX_EPOCH and keep privileges stripped.
        rk_apply(&b, a_id, b_id, vec![rk_p(&p, t0, c_id, None)], vec![]).await;
        rk_apply(&b, d_id, b_id, vec![rk_p(&p, t0, c_id, None)], vec![]).await;
        let meta2 = b
            .policy_repo
            .get_sync_metadata(p.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(
            meta2.updated_at,
            DateTime::<Utc>::UNIX_EPOCH,
            "duplicate relay delivery must not advance unhealed stub updated_at"
        );
        assert!(
            !b.policy_repo
                .find_by_id(p.id)
                .await
                .unwrap()
                .unwrap()
                .is_admin
        );

        // Real origin C delivers the same policy at the exact same millisecond timestamp t0 -> heals!
        rk_apply(&b, c_id, b_id, vec![rk_p(&p, t0, c_id, None)], vec![]).await;
        let healed = b.policy_repo.find_by_id(p.id).await.unwrap().unwrap();
        assert!(healed.can_stream, "stub must heal can_stream from origin C");
        assert!(healed.is_admin, "stub must heal is_admin from origin C");
        let meta3 = b
            .policy_repo
            .get_sync_metadata(p.id)
            .await
            .unwrap()
            .unwrap();
        assert_eq!(meta3.updated_at, t0);
    }

    /// F4 (write-side): Conflict log entries written by `apply_accounts_response`
    /// must redact `password_hash` and `email`, including inside nested `row`
    /// envelopes for apply-failure conflicts.
    #[tokio::test]
    async fn f4_conflict_log_write_redacts_password_hash_and_email() {
        let b = harness().await;
        let (a_id, b_id, c_id) = (Uuid::new_v4(), Uuid::new_v4(), Uuid::new_v4());
        let t0 = Utc::now() - Duration::minutes(10);
        let p = sample_policy(Uuid::new_v4());
        let mut alice = sample_user(Uuid::new_v4(), p.id);
        alice.username = "alice".to_string();
        alice.email = Some("alice@example.com".to_string());
        alice.password_hash =
            Sensitive::new("$argon2id$v=19$m=19456$super-secret-hash".to_string());
        rk_apply(
            &b,
            a_id,
            b_id,
            vec![rk_p(&p, t0, a_id, None)],
            vec![rk_u(&alice, t0, a_id, None)],
        )
        .await;

        // Non-origin peer C attempts a privileged update -> logged directly.
        let mut spoofed = alice.clone();
        spoofed.disabled = true;
        rk_apply(
            &b,
            c_id,
            b_id,
            vec![],
            vec![rk_u(&spoofed, t0 + Duration::minutes(1), c_id, None)],
        )
        .await;

        // Also trigger an apply-failure conflict (duplicate username with different user id).
        let mut colliding = sample_user(Uuid::new_v4(), p.id);
        colliding.username = "alice".to_string();
        colliding.email = Some("colliding@example.com".to_string());
        colliding.password_hash =
            Sensitive::new("$argon2id$v=19$m=19456$another-secret-hash".to_string());
        rk_apply(
            &b,
            c_id,
            b_id,
            vec![],
            vec![rk_u(&colliding, t0 + Duration::minutes(2), c_id, None)],
        )
        .await;

        let conflicts = b.conflict_log_repo.list_requiring_review().await.unwrap();
        assert_eq!(conflicts.len(), 2);
        for c in &conflicts {
            assert!(
                !c.losing_value_json.contains("password_hash"),
                "conflict log must not contain password_hash key: {}",
                c.losing_value_json
            );
            assert!(
                !c.losing_value_json.contains("super-secret-hash")
                    && !c.losing_value_json.contains("another-secret-hash"),
                "conflict log must not contain password hash value: {}",
                c.losing_value_json
            );
            assert!(
                !c.losing_value_json.contains("alice@example.com")
                    && !c.losing_value_json.contains("colliding@example.com"),
                "conflict log must not contain raw email: {}",
                c.losing_value_json
            );
        }
    }
}
