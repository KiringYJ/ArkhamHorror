-- Verify arkham-horror-backend:invitation_owners on pg

BEGIN;

SELECT created_by FROM registration_invitations WHERE false;
SELECT 'registration_invitations_creator_idx'::regclass;

ROLLBACK;
