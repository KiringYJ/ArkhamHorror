-- Verify arkham-horror-backend:registration_invitations on pg

BEGIN;

SELECT id, code_digest, expires_at FROM registration_invitations WHERE false;

ROLLBACK;
