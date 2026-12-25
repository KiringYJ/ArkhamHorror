-- Deploy arkham-horror-backend:invitation_owners to pg
-- requires: registration_invitations
-- requires: users

BEGIN;

-- Bootstrap and pre-existing links have no creator and remain admin-only.
ALTER TABLE registration_invitations
  ADD COLUMN IF NOT EXISTS created_by bigint REFERENCES users(id) ON DELETE CASCADE;

CREATE INDEX IF NOT EXISTS registration_invitations_creator_idx
  ON registration_invitations (created_by);

COMMIT;
