# Arkham Host release notes

## Unreleased

- Moved the host panel to Vue in `frontend/src/host` and the local manager
  to Haskell in `backend/arkham-host`. Start the manager from the repository
  root with `Start-Host.ps1` on Windows or `start-host.sh` on Linux. Docker
  is still required for the game, migrations and database.
- Replaced build-time OpenCC conversion with 333 tracked Traditional Chinese UI translations.
  The host checks coverage without shipping dictionaries.

- Expanded the Traditional Chinese help in the host panel with setup, deck
  import, invitation and recovery instructions.
- Split the Windows documentation into [topic guides](README.md#guides).
  The frontend localization guide now lives outside the build patch.

## 1.2.1 · 2026-12-23

Traditional Chinese preview for Windows x64

The launcher starts the existing card game service, manages remote access and
backs up the database. It includes the host panel, a localization patch, OpenCC
dictionaries, card codes for three starter decks, tests and documentation. It
fetches the game and database software on first launch. The original release
made no changes to remote Git repositories.

### Host panel fixes

- Fixed steps 4 and 6 of the three-player self-test. The starter deck's 01001
  and the game's c01001 identify the same investigator. Matching accepts a
  single c prefix and preserves leading zeros.
- After both import and restore, the test checks each starter deck's
  investigator, card codes and quantities. It also checks deck IDs after
  restore. The 1.2.1 release did not change app/native, Docker settings,
  game rules, the database or the Traditional Chinese source patch.
- The test follows the API example and backend format at the pinned revision.
  [Deck fixture](https://github.com/KiringYJ/ArkhamHorror/blob/0a42eb823c174c6189c035f82673fb1f80b369c3/contracts/fixtures/decks.json) and
  [card code implementation](https://github.com/KiringYJ/ArkhamHorror/blob/0a42eb823c174c6189c035f82673fb1f80b369c3/backend/arkham-api/library/Arkham/Card/CardCode.hs).
- A local mock service using that format reproduced the step 4 failure in
  1.2. Version 1.2.1 passed all six steps on the same service. All 18 Python
  and 5 JavaScript offline tests passed. At release time, a self-test on
  Windows was still pending. See the Windows handoff results below.

### Release test coverage

- Development checks used local HTTP requests, mock services and frontend
  unit tests. They covered admin permissions, connection safeguards, URL
  conversion, three-seat checks and handling of backup and restore failures.
- Tests applied the patch to copies of the original files and confirmed that
  rebuilding produced identical output. A simulated browser data loader ran
  the card list and text rendering functions for 1,754 first-priority and 749
  second-priority card codes. String and field checks did not compare each
  passage with printed cards and cannot guarantee rules accuracy.
- Upstream build records cover only the original images. Release checks in
  the development environment did not run the Windows batch file, Docker,
  a full frontend build, a live game or Quick Tunnel. They did not inspect
  the layout in a browser or confirm external image availability.

### Windows handoff results

The local three-player self-test, solo play and resuming a game after shutdown passed on Windows. The self-test uses a separate database. Remote two-player seating and sustained play remain unverified. See the [registration issue](docs/troubleshooting.md#open-issue-with-remote-registration) and [offline test commands](docs/development.md#offline-tests).
