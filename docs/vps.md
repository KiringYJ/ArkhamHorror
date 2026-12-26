# Direct VPS hosting

Run the game and PostgreSQL on a Linux x86-64 VPS. Players use your HTTPS
hostname in a browser. The desktop Host panel, Cloudflare, email delivery
and player IP lists are not required. The VPS has its own accounts and
campaigns. No desktop saves are transferred automatically.

## First deployment

1. Use a dedicated, non-root Linux account with access to the local Docker
   engine, Compose v2, Buildx, Bash, Git, curl, OpenSSL and GNU coreutils.
   Use a current Docker Engine (28 or newer). Check out the release you intend
   to run. Use this guide from the repository root. The desktop installer,
   root Compose file and `upgrade.sh` manage a different installation.
2. Point a dedicated DNS hostname at the VPS. Install Caddy 2.8+ on the
   host or use your existing reverse proxy. Allow HTTPS and the certificate
   challenge ports (normally 443 and 80). Keep ports 3000 and 5432 closed
   to external clients. Keep SSH access restricted to the operator.
3. Initialize a **new** installation once. Keep the same Linux user and
   data directory for every later command.

   ```sh
   bash scripts/vps.sh init
   bash scripts/vps.sh build
   bash scripts/vps.sh up
   bash scripts/vps.sh status
   ```

   `build` uses a Git archive of the checked-out commit. Commit source
   changes before deploying them. It can require substantial disk space
   and memory. If a matching private GHCR release exists, use
   `docker login ghcr.io` and `bash scripts/vps.sh pull` in place of
   `build`. This pulls both SHA tags for the checkout. The launcher checks
   both revision and schema labels before starting. Use a release with
   invitation support (contract revision 0.1.68 or later).

   The default data directory is `~/.local/share/arkham-vps`. To change it,
   export `ARKHAM_VPS_DATA` with an absolute private path before initialization.
   Keep it outside the checkout. The script generates a project ID, database
   password and JWT secret. Preserve all three and never publish the resolved
   Compose configuration. The project ID selects the database volume.

4. Confirm that the game answers on `http://127.0.0.1:3000/health`. If you
   set `ARKHAM_VPS_PORT`, use that port in every invocation and in the proxy.
   PostgreSQL has no published port. The migration container should exit
   successfully; the web and database services should stay running.
5. Add the site block from [the Caddy example](../infra/vps/Caddyfile)
   to the host's Caddyfile, replacing `game.example.com`. Validate the
   combined configuration before reloading it. Keep the existing sites.
   For a standard systemd installation:

   ```sh
   sudo caddy validate --config /etc/caddy/Caddyfile
   sudo systemctl reload caddy
   curl -fsS https://game.example.com/health
   curl -fsS https://game.example.com/api/v1/capabilities
   ```

   Terminate TLS at the proxy, preserve the Authorization header and support
   WebSocket upgrades. Keep debug and access logging of request URLs off.
   WebSocket query strings can contain game tokens. The site is reachable
   publicly; the invitation check controls creation of accounts. A lobby URL
   does not grant registration rights.

## Create the first administrator

Only the VPS operator can bootstrap an empty database.

1. On the VPS run `bash scripts/vps.sh bootstrap`. Append the printed
   private path to your HTTPS origin and open it yourself in a signed-out
   browser. It expires after 15 minutes. Repeating this command before
   registration invalidates the previous bootstrap path.
2. Register your own account. Confirm that it is the account you just
   created. Run `bash scripts/vps.sh promote` and enter its exact email at
   the prompt. The command requires a single, non-admin account. If someone
   else obtained the link first, stop the service and investigate.
3. Sign out and sign in again. Visit **Admin → Users** (`/#/admin/users`).
   The first visitor never receives administrator privileges automatically.

## Invite players

Create one registration link per new player in **Admin → Users**. Copy
it while it is displayed and send it privately through a channel you
already use. No email is sent. Anyone holding the link can use it once
within seven days. The server keeps the digest, so a lost link must be
revoked and replaced. Revoking an unused link has no effect on existing
accounts.

To let another player invite people, open **Admin → Users**, search by
username or email and select **Registration invitations** for that account.
The change saves immediately. The player can refresh the page and open
**Registration invitations** from their account menu. They can create
single-use links and revoke their own links. They cannot manage other
players' links or grant access to anyone else. Clear the checkbox to
withdraw access and invalidate that player's unused links. Accounts already
registered through those links remain active.

Players open their link in a signed-out browser and choose a username,
email and password. The email is their login identifier. It is not verified.
Use a unique password and keep it safe. The default deployment has no
password-reset mail service.

After registration, create a multiplayer game and send the separate
**lobby link** from the game to the players. They can reuse their accounts
for future games. Starter decks are at `/try-decks/`. Check that players
can take seats, make a move, refresh and reconnect after a period of
inactivity. The VPS stays up when the desktop computer shuts down.

## Backup and upgrade

Wait for players to finish their actions before maintenance.

```sh
bash scripts/vps.sh backup
bash scripts/vps.sh stop
git pull --ff-only
bash scripts/vps.sh build
bash scripts/vps.sh up
```

Use `pull` instead of `build` for a matching published release. The backup
command saves a PostgreSQL custom archive in the private data directory
and reads it back with `pg_restore` before publishing the file. Store encrypted off-site
copies of the archive, the private configuration and local artwork.
Reading the archive does not prove that a restore works. Rehearse recovery
on a separate instance before relying on a backup. Never remove the
database volume as part of an upgrade.

## Local verification

Run `bash scripts/test-vps.sh` on Linux with Python 3, Docker and the
build tools above. The check builds a disposable project, verifies
loopback binding, invitation enforcement, administrator setup, backup and
persistence across restart and recovery after an API exit. It then
removes its own resources. It does not
configure public DNS or obtain a public certificate.
