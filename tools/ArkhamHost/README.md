# Arkham Host 1.2.1 · Windows x64

The host installs Docker Desktop, switches to Linux containers and runs `Start.cmd` in this folder. Friends join in a browser. See the [user guide](USER_GUIDE.txt) for setup, backups and upgrades. [VERSION.txt](VERSION.txt) lists build versions and data sources.

## Releases and development

- This standalone Windows launcher uses the Traditional Chinese localization from 1.2. The original 1.2.1 distribution contained 32 files. Keep the database and keys on the host computer. Never commit settings, logs or backups.
- Make and test localization changes in this branch's [frontend](../../frontend/README.zh-TW.md). Keep build-generated translations and external card data out of version control.
- The launcher builds a [pinned revision](https://github.com/KiringYJ/ArkhamHorror/tree/0a42eb823c174c6189c035f82673fb1f80b369c3) with [app/native/zh-tw.patch](app/native/zh-tw.patch). Editing the frontend in your working tree does not automatically change the site the launcher builds. This branch already includes the patch. Do not apply it again here.
- After committing localization updates, run the following command from the repository root to rebuild the patch if the base revision is unchanged. Review the diff first to ensure it includes only the intended changes. The command uses the committed `HEAD`.

```sh
git diff --binary --full-index --output=tools/ArkhamHost/app/native/zh-tw.patch 0a42eb823c174c6189c035f82673fb1f80b369c3 HEAD -- frontend scripts/validate-locale-catalog.py
```

## Test results at handoff

The local three-player self-test, solo play and resuming a game after shutdown passed on Windows. The self-test uses a separate database. Run the offline tests from this folder.

```sh
python -I -B -m unittest discover -s tests
node --test tests/panel.test.cjs
```

### Open issue with remote registration

An invited player passed email verification and reached the registration page. In one attempt, submitting the form left the player on that page. Sign-in attempts also produced an incorrect email or password message and repeated connection errors. Two remote players still need to verify that they can take seats and continue playing together.

1. [SignUp.vue](../../frontend/src/views/SignUp.vue) sets `signUpError` on failure, but the template does not display it. [SignIn.vue](../../frontend/src/views/SignIn.vue) checks `/health` every five seconds and reports any authentication request exception as invalid credentials. No response codes were captured to identify the cause.
2. Compare `GET /health` and `GET /api/v1/capabilities` in the local and invited browsers at the same time. Check whether `POST /api/v1/register`, `POST /api/v1/authenticate` and `GET /api/v1/whoami` reach the service. Check the response status and any redirects.
3. Record only timestamps, endpoint paths and status codes. Keep request bodies, headers, credentials, full URLs, personal email addresses and unredacted browser network logs private.
