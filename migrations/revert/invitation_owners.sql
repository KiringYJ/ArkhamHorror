-- Revert arkham-horror-backend:invitation_owners from pg

BEGIN;

-- Avoid leaving delegated links usable after ownership is removed.
DELETE FROM registration_invitations WHERE created_by IS NOT NULL;
ALTER TABLE registration_invitations DROP COLUMN created_by;

COMMIT;
