-- Restrict refresh-token reuse grace strictly to the immediately-preceding
-- rotated token with a fixed, non-extending deadline (mo-h9buni).
ALTER TABLE refresh_token_families ADD COLUMN previous_hash TEXT;
ALTER TABLE refresh_token_families ADD COLUMN previous_grace_until TEXT;
