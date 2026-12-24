<!-- agent-workbench: managed portable-prompt -->

# Sync Agent Workbench Prompt

Use this LLM-executed workflow to synchronize a consumer repository with the vendor-neutral `agent-workbench` model.

## Outcome and completion contract

Reconcile the requested workbench scopes with the resolved source, profile, manifest, and templates while preserving project-owned content and keeping application code outside the sync.

A sync is complete when:

- the selected profile and every selected module resolve to registered, existing files;
- the active scopes match the resolved workbench source;
- project instructions in `AGENTS.md`, marked manual blocks, unrelated config, and unregistered local workflows are preserved;
- the provenance ledger advances only for scopes that completed successfully;
- relevant parse, path-safety, idempotence, and Git diff checks pass; and
- the final report identifies changed, preserved, skipped, and blocked items.

A writing mode authorizes inspection, non-destructive checks and the listed changes within its scope. Ask only for unresolved decisions about deletion, destructive Git actions, source migration, malformed state, publication or expanded scope.

## Supported natural-language modes

Resolve the mode from the user request or management entrypoint before interpreting any write instruction. Default to **full sync** only for a sync or installation request. Installation is the first sync. A read-only audit never grants write authority. Apply a requested profile in memory and persist it only when the mode permits configuration changes.

| Mode | Active scopes and actions |
| --- | --- |
| Full sync | Reconcile all enabled scopes, initialize or migrate project instructions, create missing configuration and record verified baselines. |
| Guide-only sync | Rebuild `guide`, create missing configuration and migrate the retired module name. Only report missing or outdated platform bindings. |
| Entrypoints-only sync | Reconcile `entrypoints` including vendor configuration, bindings and a missing starter on new installs. |
| Portable-workflows sync | Reconcile `portable_prompts`, `portable_skills` and selected `.claude/skills/` discovery-mirror artifacts. |
| Audit-only mode | Inspect all scopes and report the plan. No writes. |
| Repair mode | Repair missing or damaged files and apply documented migrations. Only repaired scopes may advance. |

## Shared decision process

1. **Resolve** the mode first, then read inputs and pin the selected source revision. Resolve the profile, effective targets and active scopes in memory. Use the manifest, templates and helpers from that revision together. Never silently substitute another source or use an old installed helper with a new manifest.
2. **Inspect** existing files, ownership, manual blocks, Git visibility and the ledger before writing. Compute expected outputs using the generation and merge sections below. Check for missing files, invalid configuration, stale imports, unmarked conflicts, unsafe paths, symlinks and byte differences. Check project instructions for the guide pointer and single `@AI_AGENT_GUIDE.md` import. Flag `AGENT.md` as an incorrect entrypoint.
3. **Classify** drift using the ledger and removal rules. Use each scope's recorded commit to check its installed baseline and the selected source to plan updates. If a baseline is unavailable, disclose the gap. Check for pending migrations and disabled targets.
4. **Plan** the smallest allowed action per finding. Apply the mode limits below to every instruction in this document, including migration, configuration creation, cleanup, helper execution and ledger updates.
5. **Apply** only planned changes within the write allowlist and selected scopes. Resolve conflicts before dependent changes. Preserve unrelated configuration and local workflows.
6. **Verify** parseability, resolved paths, markers, manual blocks, template and managed resource parity, a second in-memory pass for idempotence and Git status/diff. Finalize the ledger only for verified writes. Report evidence, skipped items and conflicts.

### Audit-only mode

Stop after the plan. All changes described below are hypothetical. Never write files, backups, ignore rules, migration candidates or ledger entries, run a mutating helper, request deletion decisions or perform Git mutations. Inspect all configured scopes and existing ledger records.

- Compare the guide byte for byte with an in-memory composition at its recorded commit, including preserved blocks. Nested or unbalanced markers fail. A composition mismatch with an unchanged applied checksum warns of an older or misapplied layout. A changed checksum on a mismatching guide fails and requires checking unmarked edits. If the commit is unavailable, warn and report checksum status. Without a ledger, compare against the selected source and warn on differences.
- Validate schema, normalized paths and checksums. Warn about convention drift and known v1 migrations. Flag missing or malformed required outputs, ownership conflicts, incorrect bindings, mirror differences, hidden shared paths and dependencies on global settings, plugins or submodules. Report pending legacy instructions and obsolete loaders. Check ancestor Claude loaders when enabled.
- Return `PASS`, `WARN` or `FAIL` grouped by severity with path, line where available, evidence, suggested action, retained removals and removal classifications. Confirm no files changed.

### Repair mode

Apply only necessary initialization, documented migrations and repairs to missing, malformed or inconsistent managed outputs. Leave intact versions alone when an upstream update is the only difference. Never advance a scope to a newer revision if surviving outputs do not match it. Report outstanding sync. Preserve conflicting unmarked files unless separately authorized.

For malformed YAML, JSON or TOML, report the parse error and preserve the original in a new sibling `<filename>.agent-workbench-backup` before any authorized reconstruction. Never overwrite a backup. Recover unrelated settings and report any unrecoverable ones. Resolve uncertain source or target choices before writing dependent files. For a malformed ledger follow **Lockfile atomicity and malformed state** first. For a missing ledger with existing outputs, infer and warn about legacy ownership before rebuilding verified baselines. Report backups and untouched files.

## Hard safety rules

- Do not modify application source code.
- Do not install dependencies.
- Do not install Claude plugins, Claude marketplace entries, global Codex settings, global Antigravity settings, or user-scope configuration.
- Do not create git submodules.
- Do not rely on machine-local absolute paths.
- Do not create `AGENT.md`; the correct file is `AGENTS.md`.
- Do not create or refresh a separate workspace configuration branch; managed project-wide files belong in normal repository history.
- Do not hide managed project-wide files through `.git/info/exclude` or broad `.gitignore` rules.
- Do not stage, commit, push, or delete a legacy branch unless the user requested the corresponding Git action.
- Only update these files unless the user explicitly authorizes more:
  - `AI_AGENT_GUIDE.md`
  - `AGENTS.md` only for initialization or one-time migration under **Project instructions**
  - `opencode.json`
  - `.codex/config.toml`
  - `.codex/agent-routing.md` when `targets.codex: true`
  - `.agents/rules/antigravity-routing.md` when `targets.antigravity: true`
  - `.claude/rules/agent-routing.md`, and `.claude/agents/<name>.md` for each registered `templates/claude-agents/<name>.md.tpl`, when `targets.claude: true`
  - `.agent-workbench.yaml`
  - new sibling backups of malformed managed configuration only under **Repair mode**
  - `.agent-workbench.lock.json`
  - `.agents/prompts/<registered-prompt>.md`
  - `.agents/skills/<registered-skill>/SKILL.md` and the selected skill's exact registered resources, including `LICENSE`, `LICENSES/**`, `NOTICE.md`, `scripts/**`, `references/**` and `assets/**` when present
  - `.claude/skills/<registered-skill>/**` when `targets.claude: true`, as an exact generated mirror of each selected portable skill directory
  - exact local `.git/info/exclude` entries that hide managed paths listed in this prompt, only to remove those stale entries when the repository uses Git
  - exact `.gitignore` entries that hide managed paths listed in this prompt, only to remove those stale entries while preserving all unrelated rules and comments

## Repository-tracked workspace policy

Agent-workbench managed files are project-wide workspace configuration by default. In Git repositories, track them in ordinary branch history so contributors receive them with a normal clone and `main` remains the single source of truth.

Required invariant:

```text
shared agent and editor configuration is visible to normal Git status and versioned with the project.
```

For a consumer Git repository, inspect in every mode. Apply tracking changes only during full sync or repair:

1. Detect the current branch and existing tracked files with `git status --short`, `git branch --show-current`, and `git ls-files -- <workspace-paths>`.
2. Treat the core managed paths below as project-wide files in the current normal development branch. Only optional editor or automation paths may be classified as personal or machine-local in `AGENTS.md`.
3. Inspect `.git/info/exclude` and `.gitignore`. Remove only exact stale entries that hide managed project-wide paths; preserve unrelated ignore rules and genuinely local files.
4. If files exist only on a legacy `workspace-config` branch, compare and copy the intended paths into the current clean normal branch. Do not merge unrelated branch histories wholesale, overwrite newer project-owned content, or delete the legacy branch without explicit authorization.
5. Generate or refresh the workspace files in the working tree and leave them visible in normal Git status. Do not stage or commit them unless the user requested that Git action.
6. Do not create or update a separate workspace configuration branch. Push only when the user explicitly requested remote publication or already asked for publish/push.

Default agent-workbench managed project paths:

```text
AI_AGENT_GUIDE.md
AGENTS.md
.agent-workbench.yaml
.agent-workbench.lock.json
.agents/
.codex/
.claude/
opencode.json
```

Optional workspace paths such as `.agent/`, `.cursor/`, `.vscode/`, `prompts/`, or `scripts/` may also be tracked when they are useful to every contributor. Classify them before writing: shared deterministic configuration belongs in the repository, while personal settings, secrets, caches, absolute machine paths, and local runtime state stay untracked.

### Forced migration from the retired branch layout

The `workspace-config` module identifier and orphan-branch layout are retired. There is no compatibility alias.

- In full sync, guide-only sync, or repair mode, replace a selected `workspace-config` module with `repository-workspace` in `.agent-workbench.yaml` before resolving modules. Do not keep both identifiers.
- In audit-only mode, report the legacy module identifier or intended files present only on the retired branch and missing from `main` as migration failures. Resolve module names in memory only.
- For full sync or repair, follow the tracking steps above for branch-only files and stale ignore entries.
- Update the provenance ledger for successfully reconciled scopes using the new manifest/module identity. Do not preserve an alias or keep the old branch as an active source.
- Do not delete local or remote legacy branches automatically. Report them as cleanup remaining after `main` contains and verifies all intended files; branch deletion requires an explicit request.

## Inputs to read

1. Inspect the consumer repository root.
2. Read `.agent-workbench.yaml` if present. Treat it as human-owned desired configuration only.
3. Read `.agent-workbench.lock.json` if present. Treat it as an agent-owned provenance/baseline ledger, not as user configuration or a package-manager lock.
4. Inspect `AGENTS.md`, any legacy `AI_AGENT_PROJECT.md`, existing managed files, and manual blocks in `AI_AGENT_GUIDE.md` before writing.
5. If the repository uses Git, inspect the current branch, local `.git/info/exclude`, `.gitignore`, whether managed paths are tracked on the current branch, and whether a legacy `workspace-config` branch contains content that still needs migration.
6. Read the workbench source files from the current checkout or from `KiringYJ/agent-workbench` if the user references the repository remotely:
   - `manifest.yaml`
   - selected `profiles/*.yaml`
   - selected `guide/**/*.md`
   - registered `templates`, including every `*.md.tpl` file in the registered `claude_tier_agents` directory
   - registered `portable_prompts` and the selected subset of `portable_skills` from `manifest.yaml`

### Manifest resolution

Use only registered names. A compact list of names expands as follows.

| Section | Source path |
| --- | --- |
| `modules` | `guide/<name>.md` |
| `profiles` | `profiles/<name>.yaml` |
| `portable_prompts` | `prompts/<name>.md` |
| `portable_skills` | `skills/<name>/SKILL.md` |

Accept older `name: {path: ...}` maps per section. Each portable skill path must end in the exact filename `SKILL.md` so migration and mirror verification use the same entry point. Templates always use explicit paths. Reject duplicate names, invalid entries, unsafe paths and symlinked managed resources. Compact names consist of lowercase letters and digits in hyphen-separated groups. Only module names may have multiple such components joined by `/`. Use the same rules as `skills/sync-agent-workbench/scripts/managed_paths.rb`. Keep this file beside both Ruby helpers when running them.

`legacy_prompts` lists former names for migration only. Never install or refresh these compatibility pointers. Existing downstream copies remain subject to the normal classification and confirmation rules. Direct users of retired prompts to their canonical skills. Report unavailable replacements if portable skills are disabled.

### Skill selection

When the effective `portable_skills` target is enabled, select `core` plus the packs explicitly listed in the project's top-level `skill_packs` (default `[]`). No profile or task implicitly selects optional packs. Resolve the union in `portable_skills` registration order. The manifest's `skill_packs` maps compact names to nonempty lists of registered skill names. Reject unknown names, malformed lists or duplicates within a list before writing. Older manifests without packs select all registered skills only when no packs are requested.

Use `ruby skills/sync-agent-workbench/scripts/verify_skill_mirror.rb <workbench-root> <consumer-root> --list` from the pinned source to preview names for the saved config. If unavailable, apply the same rules manually. Apply selection before comparing, installing, auditing, repairing or verifying skills. Preserve deselected files and ledger evidence under **deselected by local config**, even if a skill remains discoverable on disk. Use the complete registry for historical identity checks. Do not download third-party code or run bundled tools during sync.

Both Ruby helpers use saved project settings. When an in-memory override changes the effective workflow targets or selected skills, treat the helpers as unavailable for that run. Apply the migration and verification rules below to the resolved set directly. Never persist an override outside the requested mode or accept a check against a different selection.

## Provenance ledger and removal detection

`.agent-workbench.yaml` is the human-owned desired configuration. Do not store generated sync state there.

`.agent-workbench.lock.json` is an agent-owned provenance/baseline ledger. It records what the last successful sync actually installed for each scope so later syncs can detect removed, deselected, locally edited, or migrated artifacts. It is shared project configuration and should be tracked in normal repository history with the managed files it describes.

Lockfile shape:

```json
{
  "schemaVersion": 2,
  "generatedAt": "<iso-8601>",
  "source": {
    "repo": "KiringYJ/agent-workbench",
    "branch": "main",
    "requestedRef": "main",
    "resolvedCommit": "<upstream-sha>"
  },
  "manifestDigest": "sha256:<digest>",
  "profile": "base",
  "syncMode": "full|guide-only|entrypoints-only|portable-workflows|repair",
  "targets": {
    "guide": true,
    "claude": true,
    "codex": true,
    "antigravity": true,
    "opencode": true,
    "portable_prompts": true,
    "portable_skills": true
  },
  "scopes": {
    "guide": { "resolvedCommit": "<sha>", "manifestDigest": "sha256:<digest>", "lastReconciledAt": "<iso-8601>" },
    "entrypoints": { "resolvedCommit": "<sha>", "manifestDigest": "sha256:<digest>", "lastReconciledAt": "<iso-8601>" },
    "portable_prompts": { "resolvedCommit": "<sha>", "manifestDigest": "sha256:<digest>", "lastReconciledAt": "<iso-8601>" },
    "portable_skills": { "resolvedCommit": "<sha>", "manifestDigest": "sha256:<digest>", "lastReconciledAt": "<iso-8601>" }
  },
  "installedArtifacts": [
    {
      "id": "portable_skill:sync-agent-workbench",
      "kind": "portable_skill",
      "scope": "portable_skills",
      "name": "sync-agent-workbench",
      "sourcePath": "skills/sync-agent-workbench/SKILL.md",
      "outputPath": ".agents/skills/sync-agent-workbench/SKILL.md",
      "sourceChecksum": "sha256:<source>",
      "lastAppliedOutputChecksum": "sha256:<output>",
      "resourceManifest": [
        {
          "path": "scripts/managed_paths.rb",
          "sourceChecksum": "sha256:<resource-source>",
          "lastAppliedOutputChecksum": "sha256:<resource-output>"
        },
        {
          "path": "scripts/migrate_lockfile.rb",
          "sourceChecksum": "sha256:<resource-source>",
          "lastAppliedOutputChecksum": "sha256:<resource-output>"
        },
        {
          "path": "scripts/verify_skill_mirror.rb",
          "sourceChecksum": "sha256:<resource-source>",
          "lastAppliedOutputChecksum": "sha256:<resource-output>"
        }
      ],
      "markerVersion": "agent-workbench: managed portable-skill",
      "profile": "base",
      "managed": true
    }
  ],
  "retainedRemovals": []
}
```

### Ledger record conventions

Write the ledger deterministically so every agent records the same sync the same way:

- Write UTF-8 JSON without a byte order mark, indented by two spaces, with LF line endings, unescaped non-ASCII characters, and one trailing newline. Use only the top-level fields shown above, in that order.
- `source.repo` and `source.branch` copy `.agent-workbench.yaml`. `source.requestedRef` is the ref the user asked this sync to use: `source.branch` unless the user named another ref. `manifestDigest` is the `sha256:` checksum of the resolved `manifest.yaml` bytes, and `targets` records the effective boolean map after profile inheritance and project overrides.
- `scopes` holds one entry per scope that has a baseline, in the order `guide`, `entrypoints`, `portable_prompts`, `portable_skills`. A sync updates only the entries of the scopes it reconciled.
- Timestamps are UTC `YYYY-MM-DDTHH:MM:SSZ`. One sync writes one timestamp to `generatedAt` and to every `lastReconciledAt` it updates.
- Give every managed record these fields in this order: `id`, `kind`, `scope`, `name`, `sourcePath`, `outputPath`, `sourceChecksum`, `lastAppliedOutputChecksum`, `resourceManifest`, `markerVersion`, `profile` (the selected profile), and `managed` (`true`).
- `sourceChecksum` is the `sha256:` checksum of the file at `sourcePath` in the resolved source; `lastAppliedOutputChecksum` is that of the output after the sync.
- `vendor_config` records cover `opencode.json` and `.codex/config.toml`.
- `AGENTS.md` and `.agent-workbench.yaml` are project-owned. Create no records for them. Never classify `AGENTS.md` as a removal. After successful project migration in full sync or repair, mark any old `entrypoint:AGENTS.md` record `managed: false` once, preserving its historical checksums. Leave inactive records unchanged.

| Kind | Scope | `id` | `name` | `sourcePath` | `markerVersion` |
| --- | --- | --- | --- | --- | --- |
| `guide` | `guide` | `guide:AI_AGENT_GUIDE.md` | `AI_AGENT_GUIDE.md` | `templates/AI_AGENT_GUIDE.md.tpl` | `agent-workbench: managed` |
| `vendor_config` | `entrypoints` | `vendor_config:<output path>` | output path | its template | `none` |
| `platform_binding` | `entrypoints` | `platform_binding:<output path>` | output path | its template | `agent-workbench: managed platform-binding` |
| `portable_prompt` | `portable_prompts` | `portable_prompt:<name>` | registered name | registered path | `agent-workbench: managed portable-prompt` |
| `portable_skill` | `portable_skills` | `portable_skill:<name>`, or `portable_skill:<name>:claude` for the `.claude/skills/` mirror | registered name | registered `SKILL.md` path | `agent-workbench: managed portable-skill` |

- `resourceManifest` lists every other file in the selected skill directory, including license texts and notices at every depth, sorted by `path` in byte order, as `path`, `sourceChecksum`, and `lastAppliedOutputChecksum`. For the guide it lists every selected module in resolved order as `sourcePath` and `sourceChecksum`. It is empty for the other kinds.
- Order managed records by scope (`guide`, `entrypoints`, `portable_prompts`, `portable_skills`), then by `outputPath` in byte order.
- After the ownership migration above, keep records for artifacts left on disk without regeneration unchanged after the managed records. This includes retired entrypoints, deselected targets and `managed: false` records. Only a confirmed deletion drops a record.
- A new `retainedRemovals` entry has `id`, `outputPath`, `status`, `recordedAt`, and `reason`, in this order; keep existing entries as they are.
- Rewrite only regenerated artifacts in this form, matching existing records by `outputPath`.

### Legacy capability metadata migration

Schema version 1 ledgers may contain a `vendor_adapters` scope and per-artifact `capability` or `vendor` fields from the retired capability registry. Treat those fields as known legacy metadata, not as evidence that the underlying workflow was removed or that the source changed.

During a full sync, portable-workflows sync, or lockfile repair:

1. Match legacy records to current registered prompts and skills by normalized `sourcePath` and `outputPath`.
   - For a `legacy_prompts` entry, require matching kind and scope and derive the name from both normalized `prompts/<name>.md` and `.agents/prompts/<name>.md` paths. Reject a conflicting explicit name or overlap with active names. Only normalize the historical ID, name and paths and strip obsolete metadata. Preserve checksums and local files for removal classification. Never reconcile retired bytes or advance a scope solely for this exception. Reject unknown records.
2. Preserve unrelated artifact records, pre-migration timestamps, and `retainedRemovals`. Portable-workflow checksums and resource manifests are replaced only with verified current provenance in step 5.
3. Move managed Claude skill records into the `portable_skills` scope and use the canonical skill path as their source.
4. Reconcile the selected prompt and skill files first. For deselected skills, disabled mirrors or disabled prompts, normalize the registered identity and preserve historical checksums, resource evidence and local files. Never advance a scope solely for inactive records. Then, when available, run `skills/sync-agent-workbench/scripts/migrate_lockfile.rb` with the resolved workbench manifest, consumer root, expected source repo/branch/requested ref, real manifest digest, resolved commit, and reconciliation timestamp. The expected source identity must match the v1 ledger; otherwise stop with source changed / migration required. Write to a new sibling temporary path, never over the live ledger.
5. For active workflows the migration must verify current source/output bytes, reject destinations outside the exact registered portable-workflow paths, recompute workflow checksums and resource manifests, and preserve unrelated artifact records and retained evidence. A stale generated adapter is not valid v2 provenance.
6. Drop the obsolete `vendor_adapters` scope and `capability`/`vendor` fields after verifying active outputs and mapping inactive records to their registered identities. Carry forward the old adapter baseline if there is no existing skill baseline. Advance it only for a successfully reconciled active scope.
7. Inspect and parse the candidate, finish any other active-scope updates, and only then atomically replace the live ledger with schema version 2. The candidate is intermediate: before it replaces the live ledger, bring its envelope and the records of every scope this sync reconciled into the **Ledger record conventions** form, which adds `markerVersion` and drops other fields, and leave other records as preserved. Do not delete an unmatched or duplicate legacy artifact; classify it with the normal removal rules and request any required decision.

### Active scopes and baseline advancement

Use **Supported natural-language modes** and **Profile and module resolution**. In writing modes, compare removals only within the requested scopes, distinguishing a disabled target from an upstream removal. Preserve retired prompt records and checksums across baseline updates until a confirmed deletion. Never advance an inactive or incompletely reconciled baseline. Audit reports all findings without advancing any baseline.

### Generated artifact deletion scope

Deletion candidates must normalize to repository-relative paths and stay inside the allowed managed outputs:

- `AI_AGENT_GUIDE.md`
- `CLAUDE.md` only for a retired managed entrypoint recorded in the ledger with source `templates/CLAUDE.md.tpl`
- `GEMINI.md` only for a retired managed entrypoint recorded in the ledger with source `templates/GEMINI.md.tpl`
- `opencode.json`
- `.codex/config.toml`
- `.codex/agent-routing.md` when generated by the Codex target
- `.agents/rules/antigravity-routing.md` when generated by the Antigravity target
- `.gemini/agent-routing.md` only for a retired managed binding recorded with source `templates/gemini.agent-routing.md.tpl`
- `.claude/rules/agent-routing.md`, and `.claude/agents/<name>.md` for each registered `templates/claude-agents/<name>.md.tpl`, when generated by the Claude target
- `.agents/prompts/<registered-prompt>.md` including a retired `legacy_prompts` name only with its exact historical managed ledger record
- `.agents/skills/<registered-skill>/**`
- `.claude/skills/<registered-skill>/**` when generated by the Claude target
- explicitly requested and lockfile-recorded vendor mirrors such as `.codex/skills/**`, `.gemini/skills/**`, or `.opencode/skills/**`

Never delete absolute paths, paths outside the repository root, paths containing `..` traversal, malformed paths, application source files, or local/unmanaged artifacts. `.agent-workbench.lock.json` may be repaired or recreated, but normal upstream-removal cleanup should not delete the ledger itself.

### Removal and drift classification

Use lockfile records plus the current resolved desired set as primary evidence. Use upstream Git history/diff as supporting explanation, not as the only basis for deletion. Use objective ownership signals: lockfile record, managed marker, checksum match against known source/output, tombstone/migration metadata, or explicit user confirmation.

Classify every candidate with one of these exact statuses:

1. **confirmed upstream removal** — within the active scope, the lockfile recorded a managed artifact, source identity still matches, and the complete upstream registry or resource tree no longer provides it or explicitly retires it. The local output and resources match the last applied checksums or are already gone.
2. **confirmed removal with local edits** — same as confirmed upstream removal, but local checksum or resource manifest differs from the lockfile. Default to keep/backup; do not include it in a broad safe delete-all choice unless explicitly selected.
3. **suspected legacy removal** — no usable lockfile exists, but an objective managed ownership signal exists and the artifact is absent from the current upstream manifest. Say this is inferred, not confirmed by Git history.
4. **deselected by local config** — the artifact exists or is lockfile-recorded, but the current profile, `skill_packs`, targets or sync mode no longer select it. This includes an existing `linus-review` installation when the project omits the `review` pack. Do not call this an upstream removal.
5. **source changed / migration required** — source repo, branch, manifest digest, artifact id, or source path changed enough that comparison is unsafe. Stop removal classification for affected artifacts and ask for a migration/audit decision. Do not use the retired capability metadata alone as this evidence; apply the schema version 1 migration above first.
6. **local unmanaged** — no lockfile record and no objective managed ownership signal. Preserve by default and do not present as an upstream-removal candidate.

If the upstream manifest provides tombstone, rename, `renamed_from`, `supersedes`, or removed-artifact metadata, use it to produce migration prompts instead of treating the change as a simple delete plus new install.

### User confirmation for deletion

Never delete a downstream artifact without explicit user confirmation. Group candidates by status and ask with choices equivalent to:

- Keep all.
- Delete all safe candidates.
- Delete selected candidates.
- Skip/abort deletion for this sync.

Local-edited, migration-required, unsafe-path, and malformed-lockfile candidates are not safe candidates. If the current environment cannot ask interactively, report candidates and skip deletion.

If the user keeps a confirmed or suspected removal, record it in `retainedRemovals` with artifact id, output path, status at retention time, timestamp, and reason such as `user chose keep`. Preserve retained-removal context on later syncs so the agent does not lose evidence or repeatedly ask the same ambiguous question without context.

### Lockfile atomicity and malformed state

Validate the lockfile before using it. If JSON is malformed, required fields are missing, paths are unsafe, or source identity changed, report the issue and ask whether to rebuild the baseline, run legacy infer-and-warn, or abort. Do not delete artifacts from a malformed ledger.

Rewrite `.agent-workbench.lock.json` only after all selected writes/deletes complete successfully. If sync partially fails, leave the previous ledger intact or write a clearly reported pending/repair note only with user approval.

## Migration to Antigravity

- Before profile resolution in full sync or repair, rename `targets.gemini` to `targets.antigravity` in `.agent-workbench.yaml`, preserving the boolean, including `false`. If both exist, keep the explicit Antigravity value, remove the old key and report any difference. Replace `tools/gemini` with `tools/antigravity` in the module list, keeping only the first occurrence and preserving module order. Leave unrelated settings intact.
- In narrower modes, resolve these names in memory and report the pending config migration. Do not rewrite config or advance unrelated ledger scopes. Audit is read-only.
- The old `GEMINI.md` and `.gemini/agent-routing.md` are retired outputs. Never regenerate them. During entrypoint reconciliation, apply the removal rules above and preserve unrecorded files. Verify the new rule first when enabled. Keep the old binding while a retained file imports it. Report any retained `GEMINI.md` because Antigravity can also load it.

## Profile and module resolution

1. Keep the saved profile unless the user requests a change. If no profile is set, use the user's named profile, choose a registered profile from project evidence when explicitly delegated, or default to `base`. Report the choice and its basis. For a missing config, apply the selection to `templates/agent-workbench.yaml.tpl` in memory. Persist it only during full sync, guide-only sync or repair. Apply the mode-specific migrations above before inheriting defaults. Do not accept or synthesize an alias for `workspace-config`.
2. Resolve the selected profile through the manifest. Follow `extends` recursively, rejecting cycles, missing inputs and unregistered names. If resolution fails, report the affected scope and leave its outputs and baseline unchanged.
3. Build the ordered module list, keeping the first occurrence of each name:
   - parent profile modules
   - child profile modules
   - explicit `modules:` additions from the project (default `[]`)
4. Validate each profile's and the project's `targets` as a mapping of booleans before merging, including values overridden later. Merge by key in the same order, ending with the project overrides (default `{}`). An explicit `false` always overrides an inherited `true`. Use this effective map everywhere below, including the ledger. Never write expanded defaults back into project settings or prune explicit entries from older configurations.
5. Intersect the selected mode with effective targets. Gate guide composition on `guide`, OpenCode and Codex configuration on their respective targets, bindings on their platform, prompts on `portable_prompts` and skills on `portable_skills`. A Claude skill mirror requires both `portable_skills` and `claude`. Preserve disabled outputs and report broken dependencies such as enabled loaders pointing to a missing guide. Never enable a target implicitly.

## AI_AGENT_GUIDE.md generation

Always preserve marked manual blocks. Ignore the legacy `preserve.manual_blocks` setting without rewriting it. Warn if it is set to anything other than boolean `true`, including `false`. No setting authorizes dropping manual content.

Generate `AI_AGENT_GUIDE.md` from `templates/AI_AGENT_GUIDE.md.tpl`.

The top metadata marker must be:

```html
<!--
agent-workbench: managed
source: <repo-or-url>
profile: <profile-name>
manual-edits: preserve-marked-sections-only
-->
```

Rules:

- Compose the body from the selected guide modules in resolved order: strip leading and trailing whitespace from each module file, and join the results with `\n\n---\n\n` (a blank line, a `---` line, and a blank line). Substitute that body literally for `{{modules}}` and add no newline after it, so the template's final newline is the file's only trailing newline. Leave `{{manual_blocks}}` empty when there are no manual blocks.
- Preserve existing content inside every manual block exactly:
  - `<!-- agent-workbench:manual-begin -->`
  - `<!-- agent-workbench:manual-end -->`
- When manual blocks exist, substitute this for `{{manual_blocks}}`: `## Preserved Manual Notes\n\n`, then every block in its current file order, each copied verbatim from its begin marker through its end marker, markers included, and followed by `\n\n`. The module body follows directly. If markers are unbalanced or nested, leave `AI_AGENT_GUIDE.md` unchanged, do not advance the `guide` scope, and report them.
- Do not preserve unmarked manual edits in `AI_AGENT_GUIDE.md`; tell the user that only marked blocks are retained.
- The result must be idempotent: running sync again with the same inputs should produce the same file.

## Project instructions

`AGENTS.md` belongs to the project. Never refresh it from a changed template, truncate it, or treat differences from the starter as drift. Inspect it and any legacy `AI_AGENT_PROJECT.md` before updating dependent files. If a previously maintained project file has gone missing, report it for recovery instead of substituting a starter or stale backup.

- **New project.** If neither file exists, create `AGENTS.md` from `templates/AGENTS.md.tpl` in full sync, entrypoints-only sync, or repair.
- **One-time migration.** In full sync or repair, if `AI_AGENT_PROJECT.md` exists and `AGENTS.md` is missing or matches a verified earlier workbench loader template exactly, take the starter prefix before `# Project-Specific Agent Context` and append the complete legacy content verbatim in place of the starter sections. Verify the prefix, the complete original body and a second pass with no changes. A ledger record alone does not prove that a loader is unmodified.
- **Existing instructions.** Preserve any other `AGENTS.md` byte for byte. A retained original after verified migration is historical. Never append it again, even after project edits. If the two files contain unmerged instructions or the guide reference is missing, report the conflict and leave both intact for a reviewed merge. Keep dependent references and baselines unchanged until resolved.
- After successful initialization or migration in full sync or repair, set `preserve.project_file` to `AGENTS.md` when absent or set to the legacy filename. Preserve other custom values and report them. In narrower modes report pending migration without rewriting project files or dropping old references.
- `AI_AGENT_PROJECT.md` is user-owned. Never create, rewrite, or include it in generated cleanup. Report retained copies and any remaining references, including custom loaders. Removing a verified redundant copy requires a separate explicit request.

## Claude Code discovery

Never generate or overwrite `CLAUDE.md`. When reconciling entrypoints, classify the retired Claude template under the removal rules above. Preserve unrecorded files and require explicit confirmation before deleting a managed copy. When Claude is enabled, report any project `CLAUDE.md`, `.claude/CLAUDE.md`, or `CLAUDE.local.md` that would take precedence over `AGENTS.md` by default and whether it already loads the shared instructions.

## OpenCode config merge

Ensure `opencode.json` includes:

```json
{
  "$schema": "https://opencode.ai/config.json",
  "instructions": [
    "AI_AGENT_GUIDE.md"
  ]
}
```

If `opencode.json` exists:

- Parse it as JSON.
- Preserve unrelated settings.
- Add `AI_AGENT_GUIDE.md` if missing. OpenCode discovers `AGENTS.md` directly.
- After verifying project migration, remove the exact legacy `AI_AGENT_PROJECT.md` entry. Preserve all unrelated entries and their order.
- Add `$schema` only if absent.
- Keep output formatted with two-space indentation.

For malformed input report the parse error and leave it intact outside **Repair mode**.

## Codex config merge

Ensure `.codex/config.toml` exists with:

```toml
#:schema https://developers.openai.com/codex/config-schema.json

project_doc_max_bytes = 65536
```

If `.codex/config.toml` exists:

- Preserve unrelated settings and comments when practical.
- Add `project_doc_max_bytes = 65536` only if no `project_doc_max_bytes` setting exists.
- Do not overwrite project-specific model, approval, sandbox, tool, or path settings.

## Platform routing bindings

`AI_AGENT_GUIDE.md` routes work by tier only. Each platform binding defines how the runtime dispatches work. Keep the Codex Pareto fallback in the binding. Never write its model or effort choices into runtime or role configuration during sync. Copy the registered binding templates byte for byte.

- when `targets.claude: true`: `templates/claude.agent-routing.md.tpl` -> `.claude/rules/agent-routing.md`, and each `templates/claude-agents/<name>.md.tpl` -> `.claude/agents/<name>.md`
- when `targets.codex: true`: `templates/codex.agent-routing.md.tpl` -> `.codex/agent-routing.md`
- when `targets.antigravity: true`: `templates/antigravity.agent-routing.md.tpl` -> `.agents/rules/antigravity-routing.md`

Rules:

- For Antigravity, keep the YAML frontmatter with `trigger: always_on` first and the managed marker immediately after the frontmatter. Preserve all other workspace rules.
- Treat `agent-workbench: managed platform-binding` as the overwrite marker. If a destination exists without it, report the conflict instead of overwriting the file.
- Do not modify other files under `.claude/rules/` or `.claude/agents/`, `.claude/settings*.json`, or user-scope agents, rules, and settings.
- Treat a binding whose target is disabled as **deselected by local config**; never delete it without explicit user confirmation.

## Portable prompts and skills

For each active workflow target, use **Manifest resolution** and **Skill selection** to map selected names to project-local paths. In repair mode copy only files needing repair.

- registered prompt -> `.agents/prompts/<name>.md`
- registered skill entrypoint -> `.agents/skills/<name>/SKILL.md`
- when `targets.claude: true`, registered skill entrypoint -> `.claude/skills/<name>/SKILL.md` with the rest of the registered skill directory mirrored alongside it

Rules:

- Create only the selected workflow directories when missing. Check for collisions with unregistered local files before copying new resources. Preserve conflicts and report the affected scope as blocked.
- Copy the managed prompt/skill content from the workbench source.
- Copy every selected skill's registered resources byte for byte, preserving relative paths and all licenses and notices. Never deploy a partial package with missing attribution.
- Do not delete unregistered local prompts or skills.
- Do not overwrite files under `.agents/skills/<name>/` that are not part of the registered managed source skill.
- Use real files and directories. Reject symlinked source or destination components before copying.
- Do not create vendor-specific mirrors such as `.codex/skills/` or `.opencode/skills/` unless the user explicitly requests them.
- When both skill distribution and Claude are enabled, copy every selected managed file in each portable skill directory to `.claude/skills/<name>/` so Claude Code can discover it. For the registered managed source/resource set, the Claude files must be byte-identical to the corresponding `.agents/skills/<name>/` files: do not append adapter prose, change frontmatter, or omit registered resources. Preserve unregistered local files under `.agents/skills/<name>/`, but do not copy them into the generated Claude mirror. Do not install Claude plugins or marketplace entries.
- After reconciling skills, run `ruby skills/sync-agent-workbench/scripts/verify_skill_mirror.rb <workbench-root> <consumer-root>` when available. Append `--claude` if Claude is enabled. If the helper is unavailable, verify the same files manually. Treat any missing or differing registered file, or any unregistered file inside a registered Claude mirror directory, as a failed sync.
- For Codex, Antigravity, and OpenCode, prefer `.agents/skills/<name>/SKILL.md` as the shared generated surface unless the user explicitly requests a vendor-native mirror.
- If the active vendor exposes a compatible built-in or installed implementation, it may be the preferred invocation when available, but still keep the neutral fallback skill available. Record this policy in the canonical skill or prompt instead of a per-vendor adapter file.
- Treat `agent-workbench: managed portable-prompt` and `agent-workbench: managed portable-skill` as overwrite markers.
- If a consumer project already has a local `.agents/prompts/<name>.md` or `.agents/skills/<name>/SKILL.md` with unmarked manual edits, replace it only when the file carries an agent-workbench managed marker or when the user explicitly authorized replacing that file. Otherwise report the conflict.

## Final report

For audit, return only the read-only report above. For writing modes, end with a concise diff-style summary:

- Mode and profile used.
- Completion evidence: manifest/profile path validation, config parse results, idempotence or repeat-run status, and Git diff/status checks.
- Files created.
- Files updated.
- Project instructions initialized, migrated, preserved, or awaiting a merge, and any retained legacy files.
- Manual blocks preserved.
- Platform routing bindings generated, skipped, or left in conflict. If this sync created `.claude/rules/` or `.claude/agents/`, tell Claude Code users to start a new session so the binding and tier subagents load.
- Portable prompts, selected skill packs and skills synced or skipped.
- Any parse errors, skipped modules, malformed lockfile issues, retained removals, or assumptions.
- Git tracking status for managed paths, exact stale ignore entries removed, any legacy-branch migration findings, and whether `.agent-workbench.lock.json` was created or updated.
- Confirmation that no application source code, dependencies, global config, marketplace, plugin installation, or submodule was modified.
