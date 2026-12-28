-- Bump updated_at on pre-upgrade soft-deleted users and policies so peers
-- pick up those tombstones on their next incremental sync (mo-o61y4a).
-- Uses millisecond-precision RFC 3339 UTC matching playarr-db::codec::format_datetime.
UPDATE users
SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
WHERE deleted_at IS NOT NULL;

UPDATE policies
SET updated_at = strftime('%Y-%m-%dT%H:%M:%fZ', 'now')
WHERE deleted_at IS NOT NULL;
