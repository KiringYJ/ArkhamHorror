-- Revert arkham-horror-backend:registration_invitations from pg

BEGIN;

DROP TABLE registration_invitations;

COMMIT;
