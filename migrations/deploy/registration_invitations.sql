-- Deploy arkham-horror-backend:registration_invitations to pg
-- requires: arkham_games

BEGIN;

CREATE TABLE IF NOT EXISTS registration_invitations (
  id uuid PRIMARY KEY DEFAULT uuid_generate_v4(),
  code_digest text NOT NULL UNIQUE,
  expires_at timestamptz NOT NULL
);

COMMIT;
