# Developing Arkham Host

- This standalone Windows launcher uses the Traditional Chinese localization from 1.2. The original 1.2.1 distribution contained 32 files. Keep the database and keys on the host computer. Never commit settings, logs or backups.
- Make and test localization changes in the frontend. Follow the [Traditional Chinese localization guide](../../../docs/localization/zh-tw.md). Keep build-generated translations and external card data out of version control.
- The launcher builds a [pinned revision](https://github.com/KiringYJ/ArkhamHorror/tree/0a42eb823c174c6189c035f82673fb1f80b369c3) with [app/native/zh-tw.patch](../app/native/zh-tw.patch). Editing the frontend in your working tree does not automatically change the site the launcher builds. This branch already includes the patch. Do not apply it again here.
- After committing localization updates, run the following command from the repository root to rebuild the patch if the base revision is unchanged. Review the diff first to ensure it includes only the intended changes. The command uses the committed `HEAD`.

```sh
git diff --binary --full-index --output=tools/ArkhamHost/app/native/zh-tw.patch 0a42eb823c174c6189c035f82673fb1f80b369c3 HEAD -- frontend scripts/validate-locale-catalog.py
```

## Offline tests

Use Python 3.11 or later and Node.js 22 or later. Run the offline tests from `tools/ArkhamHost/`.

```sh
python -I -B -m unittest discover -s tests
node --test tests/panel.test.cjs
```

Use the three-player self-test in the panel to check the real local services against a separate database. See the [release notes](../CHANGELOG.md) for previous results and [troubleshooting](troubleshooting.md#open-issue-with-remote-registration) for the remote registration investigation.
