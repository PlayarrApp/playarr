-- The newest relayed version applied to a row in part. `updated_at` keeps the origin's version, so without this an
-- older relayed copy could overwrite a newer one.
ALTER TABLE users ADD COLUMN relayed_updated_at TEXT;
ALTER TABLE policies ADD COLUMN relayed_updated_at TEXT;
-- Deletions did not move `updated_at`, so incremental peer pulls never reported them.
UPDATE users SET updated_at = deleted_at WHERE deleted_at IS NOT NULL AND (updated_at IS NULL OR updated_at < deleted_at);
UPDATE policies SET updated_at = deleted_at WHERE deleted_at IS NOT NULL AND (updated_at IS NULL OR updated_at < deleted_at);
