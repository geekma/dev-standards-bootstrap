<!-- markdownlint-disable MD033 MD041 MD013 -->
<div align="center">

# dev-standards-bootstrap

### One-command verifiable engineering governance & quality gates that don't rely on AI memory

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml)
[![Standards Version](https://img.shields.io/badge/Standards-v4.21.0-green.svg)](resources/DEVELOPMENT_STANDARDS.md)
[![AGENTS.md](https://img.shields.io/badge/Entry_Point-AGENTS.md-orange.svg)](resources/AGENTS.md)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](../../pulls)

[English](README.md) | [中文](README.zh-CN.md) | [5-Min Lite Start](LITE_START.md) | [Quick Reference](QUICK-REFERENCE.md) | [Changelog](resources/STANDARDS_CHANGELOG.md)

</div>

`dev-standards-bootstrap` is an **AI agent skill** (and a zero-dependency Git repository compatible with any coding agent) that injects a single `AGENTS.md` entry point, five mandatory quality gates, RTVM traceability, and Git/CI enforcement into any codebase — **putting constraints on disk and deterministic gates rather than trusting model memory**.

---

## Why

Production measurements ([arXiv:2608.22752](https://arxiv.org/abs/2608.22752)) show `/compact` retains only **53% of safety rules after one round, 10% after five**; [AgentRx](https://arxiv.org/abs/2602.02475) shows root-cause attribution only stays reliable with mutually-exclusive categories and cited evidence. Across 11 real working sessions (up to 93.9M tokens/day; [full analysis](CAPABILITY-COMPARISON.md)), adding this governance layer delivers measurable gains:

| Failure Mode | Ungoverned (Prompts & Memory) | With `dev-standards-bootstrap` |
|---|---|---|
| **Intent & design drift** | Compaction wipes rules mid-session | Doc-first gate (`begin`) blocks source edits without written intent/spec |
| **Unverified "done" claims** | Agents claim tests passed or weaken checks | Red→green evidence loop + `GATE-E160` blocks assertion deletion/skipping |
| **Cross-session amnesia** | Every new session restarts from scratch | State lives on disk in `docs/changes/` & the **13-volume master set** (3 core + 10 via `--pack enterprise-masters`, 44% avg SDLC contribution) |
| **Repeat regressions** | Same bug fixed six times in a row | `bugfix-log.md` + **same-family** scan raises delivery attainment **~59% → 100%** |

> **Evidence & data boundary**: figures above come from analyst-coded cross-checks over 11 sessions (not a controlled trial); all telemetry stays local in `.agent-state/` or derives from git history — **zero external uploads**.

<p align="center">
  <img src="screenshots/token-counter-93m-per-day.png" alt="Token counter: 93.9M tokens in one day, 192.6M over seven days" width="360">
  <img src="screenshots/standards-bloated-879-lines.png" alt="Agent starting a task by running wc -l docs/DEVELOPMENT_STANDARDS.md and listing docs/" width="480">
  <br>
  <sub>Field notes: at ~100M tokens/day, code generation is no longer the bottleneck — process integrity is; standards must live on disk, not in context.</sub>
</p>

---

## Quick Start

Covers the full **Install → Upgrade → Uninstall** lifecycle across macOS, Linux, and Windows Git Bash, and **adapts dynamically to whichever AI client is running (never hardcoded to a single agent)**.

### Install

Pick **any one of 3 independent, self-contained options** — all three automatically handle **fresh projects**, **existing codebases**, and **legacy upgrades**:

#### Option 1: Drop the Repo Link to Any AI (Recommended, Zero-CLI Smart Setup)

Open your repository in any AI coding tool and send:

> "Initialize or upgrade `https://github.com/geekma/dev-standards-bootstrap` in this repo — analyze complexity first, recommend a profile, preview `--dry-run`, and wire hooks dynamically for your active runtime."

Your AI inspects the repo and presents a 1-screen proposal; **confirm once** to install/upgrade and wire hooks for the active client.

#### Option 2: Register via `npx` Universal Skill Store (Install Once, Reuse Everywhere)

```bash
npx skills add geekma/dev-standards-bootstrap -g
```

Then open any repo and tell your AI: *"Use dev-standards-bootstrap to initialize/upgrade this repo."*

#### Option 3: Verifiable Local Script (No Skill Registration, CI & Offline Friendly)

```bash
git clone https://github.com/geekma/dev-standards-bootstrap.git ~/.dev-standards-bootstrap/dev-standards-bootstrap

# 1) Read-only scenario analysis & zero-write preview
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --recommend --dry-run .

# 2) Verify SHA256SUMS and install or auto-upgrade (auto-detects & applies best profile by default)
bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --from ~/.dev-standards-bootstrap/dev-standards-bootstrap --verify-sha256 .
```

**3 Preset Profile Tiers (Auto-Detected by Default)** — no manual flag needed; override via `--profile` or `governance_profile:` in `.agent-governance.yml` only if desired:

| Tier | Enforcement Mode | Auto-Recommendation & Best For |
|---|---|---|
| `solo-fast` | `advisory` | **Fresh repos / solo trials** (≤15 code files, ≤5 commits): non-safety gates warn to friction TSV; `GATE-E164` secrets still block |
| `startup` | `ratchet` | **Existing codebases**: writes `ratchet_since` UTC date — legacy changes stay advisory, new changes strict |
| `enterprise-audit` | `strict` | **Large / regulated repos** (≥150 files, `CODEOWNERS`, or ≥3 CI workflows): full 5 gates, independent review, L3 human sign-off |

> See [`LITE_START.md`](LITE_START.md) (5-minute Day-1 guide) and [`QUICK-REFERENCE.md`](QUICK-REFERENCE.md) (top-15 gate fixes & core env vars).

### Upgrade

| Target | Command | Behavior |
|---|---|---|
| **Governed repository** | `bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/install.sh --verify-sha256 .` | Auto-detects `--upgrade`; refuses dirty trees safely; **preserves** `bugfix-log.md`, `.agent-governance.yml`, `docs/changes/**`, and local edits; supports `--rollback` |
| **Local skill copy** | `npx skills update geekma/dev-standards-bootstrap -g` or `bash ~/.dev-standards-bootstrap/dev-standards-bootstrap/scripts/bootstrap.sh --self-update` | Updates only the local skill checkout; touches zero target repositories |

### Uninstalling

Run the one-step uninstaller shipped with `--guard` **inside the target git repo** (preview with `--dry-run` first; the uninstaller removes itself on a real run):

```bash
scripts/uninstall-standards --dry-run   # preview removals
scripts/uninstall-standards             # uninstall
```

| Tier | Behavior |
|---|---|
| **Runtime machinery** (`agent-gate`, hooks, `.agent-state/`, `governance.manifest.json`, `.dev-standards-manifest`) | Deleted **outright, even if modified** (prevents tampered gates from lingering) |
| **Managed templates** (standards, templates, workflows, tests) | Deleted when installer markers are intact; locally modified files are kept and reported |
| **Shared knowledge** (`AGENTS.md`, `docs/` history, `bugfix-log.md`) | **Kept** by default; `--force` backup-moves them to `.uninstall-backup-<timestamp>/` |

<details>
<summary>Advanced flags, custom directory roots, `--as-skill` & supply-chain details (click to expand)</summary>

- **Custom directory roots**: defaults are `docs/`, `scripts/`, `tests/`, `.githooks/` (`.github/` is platform-fixed); override via `--docs-dir`, `--scripts-dir`, `--tests-dir`, `--githooks-dir`. Root keys are parsed **only inside `paths:`** (flat keys like `profile.tests` are metadata). Contract filenames (`AGENTS.md`, gate path, change/bug artifacts) stay fixed for cross-repo portability.
- **Layers, sources & overrides**: `--layer core|claude|ci|guard|pipeline` (omitted = `--all`), `--pack <name|all>` (e.g. `enterprise-masters`, `standards-modules`), `--extras`, `--adapt-agent`, `--rules-dir <path>`, `--skill-dir <path>`, `--from <local>`, `--repo <url>`, `--ref <branch-or-tag>`, `--profile solo-fast|startup|enterprise-audit|auto`, `--model-tier high|mid|low`, `--wizard [--answers t,c,m]`, `--entry-file <path>` (dynamic thin entry bridge to `AGENTS.md`); `--check` compares versions read-only (exit 1 on drift); locally modified files are skipped unless `--force` or 3-way merged via `--upgrade --merge` (note `--upgrade` docs: files you have modified locally, which are kept untouched and reported); `--rollback [<id>]` restores snapshots.
- **Manual client skill linking (`--as-skill`)**: besides `npx skills`, run `install.sh --as-skill <all|/path/to/skills/dev-standards-bootstrap>` passing the full link path including the skill name (symlinks checkout; Windows uses `.dev-standards-skill-copy` copy fallback), or install via marketplace (`claude plugin marketplace add geekma/dev-standards-bootstrap` / `claude plugin install dev-standards-bootstrap@geekma-dev-standards`). Check versions via `bootstrap.sh --check <target>`.
- **Supply chain**: avoid unverified `curl | bash` on `main`; pin a release tag with verification: `curl -fsSL https://raw.githubusercontent.com/geekma/dev-standards-bootstrap/vX.Y.Z/scripts/install.sh | bash -s -- . --ref vX.Y.Z --verify-sha256`. Root [`SHA256SUMS`](SHA256SUMS) is maintained by `scripts/release.sh checksums [--check]`.

</details>

---

## Compatibility & Support Matrix

### Supported AI Coding Tools

`AGENTS.md` provides a universal context layer across clients, while runtime hooks are discovered and generated dynamically via `install-hook-adapter --detect` — **never hardcoded to one agent**:

| Client Category | Representative Tools | Integration Layer | Runtime Dynamic Wiring |
|---|---|---|---|
| **Hook-capable agents** | Claude Code, OpenCode, Cursor, etc. | `AGENTS.md` + client hooks + Git/CI | `install-hook-adapter --print-contract` generates thin wiring + `--verify-wiring` self-checks |
| **`AGENTS.md`-native agents** | Codex, Windsurf, Gemini CLI, Antigravity, Qoder, Trae | `AGENTS.md` + Git hooks + CI | No fabricated client config; enforced cleanly via `pre-commit`/`commit-msg`/CI |
| **Agents with dedicated entry files (not reading `AGENTS.md` natively)** | `CLAUDE.md`, `GEMINI.md`, `.cursor/rules/*.mdc`, `.windsurfrules`, `.github/copilot-instructions.md`, or custom | Dynamic thin bridge → `AGENTS.md` | Install/upgrade dynamically creates & syncs an `@AGENTS.md` pointer via runtime detection or `--entry-file <path>`; user files never overwritten, removed on uninstall |
| **Headless / CI-only** | GitHub Actions, GitLab, Gitea, Jenkins, etc. | Git hooks + CI adapter | `install-ci-adapter --detect` emits dynamic CI & branch-protection contracts |

### Windows Support Matrix

| Environment | Status | Notes |
|---|---|---|
| macOS / Linux (Bash 3.2+) | Full support | Primary reference runtime (`/bin/bash 3.2.57` + POSIX tools) |
| Windows WSL2 | Full support | Native Linux Bash inside WSL2 |
| Windows Git Bash / MSYS2 | Supported (`windows-latest` CI smoke) | `.gitattributes` enforces LF; `MSYS_NO_PATHCONV=1` auto-exported; `--as-skill` falls back to safe copy mode; `has_real_python3` ignores Store `python3.exe` stub (note: MSYS2 `fork()` is slower than POSIX) |
| Windows CMD / PowerShell | Not directly supported | Run commands inside Git Bash or WSL2 |

---

## How It Works & Core Capabilities

### Core Capabilities

| Capability | Mechanism |
|---|---|
| **Delivery & Quality Gates** | `E153` fresh-clone receipt, `E150` red→green lines, `E151` verifier ≠ implementer, `E152` scope budget, `E154` unverified REQs, `GATE-E163` causal Git DAG order, `GATE-E164` secret scan (never downgraded) |
| **RTVM + One Change, One Document Set (一次变更一组文档)** | Full `REQ→DES→TASK→TC` matrix; every change opens `docs/changes/<CHG>/` meeting the **eight-category** minimum (including `04.5-coding-record.md`) with unique `change_uid` |
| **Bug Log & Same-Family Scan** | `bugfix-log.md` + `docs/bugs/BATCH-YYYYMMDD/`; mandatory **same-family** scan & mutually-exclusive root cause — fixes without family scan are rejected |
| **Gradual Rollout & Model Tiers** | `enforcement.mode` (`strict\|ratchet\|advisory`), `init --wizard` (3 questions + 7-day advisory window), `model_tier` (`high\|mid\|low` — `low` switches to `AGENTS.lite.md` & ≤2 KB single-step `next --json`), `agent-gate fix` (6 rules), `doctor [--live] [--json]`, `metrics [--summary] [--json]` |
| **Ecosystem Alignment & Exports** | Clear division: `BMAD / Spec Kit` (specs/tasks) → `Superpowers` (execution) → `dev-standards-bootstrap` (gates/evidence/RTVM/waivers); `install-ci-adapter --diagnose-github \| --fix-pr` (Actions/CODEOWNERS/Rulesets); `agent-gate export --format sarif\|json\|csv` with SBOM/SAST/Secret signals |
| **Telemetry & Extensions** | `scripts/friction-report.sh`, zero-dep read-only `extras/mcp-governance-server.sh` (`--extras`), `ui-probe`, `mutation-spot`, L3 `release_authorized_by`, `commit-msg attribution gate` |
| **Methodologies & Audits** | `METHODOLOGY.md` + `methodologies/` (`state-trigger-audit`, etc.); `audit-docs-consistency.sh` runs **G1–G16** invariant groups |

### Event-Driven Automation & Manual Boundaries

Once installed, gates run automatically on events — **you never invoke them manually in daily work**:

| Event | What Happens Automatically |
|---|---|
| Before writing source code | Client pre-write hook validates active change & governance state |
| On commit | `pre-commit` / `commit-msg` verify staged artifacts, secrets (`GATE-E164`), attribution, and stamp environment provenance (`stamp-provenance.sh`) |
| Turn ends after code edits | Stop hook enforces `04.5-coding-record.md` stamps, real test output, and ReAct Observations in `09-changelog.md` |
| Session start / idle | `session-gate.sh` runs incremental consistency audit and surfaces defect-handling options |
| On Pull Request | CI re-runs artifact checks **and the project's real verification command** (auto-detected, anti-tamper protected) |
| **The one manual step** | Mark `agent-governance` as a **required branch-protection check** on your Git host (files cannot mutate remote settings) |

<details>
<summary>Manual debugging commands & governance details (click to expand)</summary>

- **Daily CLI**: `scripts/agent-gate init --wizard|start|advance|next --json|fix --dry-run|status --json|doctor|metrics --summary|policy|rtvm|plan-check|export --format sarif|plan|resume|baseline|tc-index|review-models --draft` + `scripts/run-and-stamp.sh`
- **Same-day change batches (v3.18.0+)**: the **first L0/L1** change (or defect) of the day creates `BATCH-YYYYMMDD/`, later same-day L0/L1 join via section anchors; **L2/L3 must use their own directory**. Defect six-file sets batch daily by default.
- **Token discipline & self-evolution**: shipped `AGENTS.md` enforces a **15-rule** resource discipline; derived skills (`derived_from: dev-standards-bootstrap`) evolve independently and are skipped on upgrade (`bootstrap.sh --derived-report`).

</details>

### Five Quality Gates & Risk Matrix

```
[ Gate 1: Doc-First ] ─▶ [ Gate 2: Test-First ] ─▶ [ Gate 3: Evidence ] ─▶ [ Gate 4: Traceability ] ─▶ [ Gate 5: Independent ]
```

| Level | Criteria | Independence | Cross-Vendor | Human Approval |
|---|---|---|---|---|
| **L0** Very Low | Docs, comments, formatting (no logic) | Roles may merge | Not required | No |
| **L1** Low | Non-core modules, no external APIs | Separate sub-tasks | Not required | No |
| **L2** Medium (default) | Core business logic, P0/P1 priority | Separate execution entities | Recommended | No |
| **L3** High | PII, auth, prod DB, AI/Prompt, breaking APIs, hotfix | Mandatory cross-platform/model | **Mandatory** (≥2 vendors) | **Mandatory** |

<p align="center">
  <img src="screenshots/change-artifacts-required-set.png" alt="Minimum change artifact set staged as new files" width="460">
  <img src="screenshots/defect-fix-loop-cross-vendor-review.png" alt="Cross-vendor independent review loop after defect fix" width="460">
  <br>
  <sub>Gates in action: edits blocked without entry artifacts (left); post-fix rework verified by a different entity and model vendor (right).</sub>
</p>

---

## Repository Structure

**Three surfaces, kept distinct (CHG-113)**: **A. Public capability** (`SKILL.md`, `resources/**`, installers, `--guard` tests — canonical install list via `bash scripts/bootstrap.sh --manifest`) ships to target repos; **B. Source-public** (this README pair, `MAINTAINER.md`, `scripts/dev/**`, `SHA256SUMS`) serves maintainers & CI only; **C. Repository-private** (`docs/**` gitignored per CHG-017, `.agent-state/**`) is never committed.

```
dev-standards-bootstrap/
├── SKILL.md                                # Skill manifest (trigger, execution steps, red lines)
├── README.md                               # English documentation (this file)
├── README.zh-CN.md                         # Chinese documentation
├── LICENSE                                 # MIT License
├── AGENTS.md                               # Source-repo anti-bloat & governance pointer (NOT shipped)
├── LITE_START.md                           # 5-minute quickstart guide
├── QUICK-REFERENCE.md                      # 1-page top-15 GATE-E fixes & core env vars
├── .complexity-budget                      # Non-increasing complexity budget ratchet (6 metrics)
├── .gitattributes                          # Enforces LF line endings for scripts, hooks, templates, config & markdown
├── SHA256SUMS                              # Core deliverable SHA-256 checksums (generated/verified by scripts/release.sh checksums [--check])
├── MAINTAINER.md                           # Maintainer notes (NOT shipped with the skill): file roles / change-coupling table / the two self-tests and their order / version carriers / per-version upgrade actions
├── CAPABILITY-COMPARISON.md                # Three-way contribution analysis (model / harness / governance) behind the Why section
├── 能力对比分析.md                          # Chinese edition of the capability comparison
├── .github/
│   ├── workflows/ci.yml                    # This repo's own CI (not shipped as a template): runs both self-test suites once each on every PR and push to main, and hard-gates the committed suite baseline against the run's receipt
│   └── workflows/complexity-budget.yml     # CI complexity budget ratchet workflow
├── .claude-plugin/
│   ├── plugin.json                         # Claude Code plugin manifest — this repo IS the plugin (skill discovered at repo root)
│   └── marketplace.json                    # Marketplace entry: claude plugin marketplace add geekma/dev-standards-bootstrap
├── scripts/
│   ├── bootstrap.sh                        # Manifest-driven installer (not shipped): copies resources/ into a target repo by layer, idempotent, conflict-safe
│   ├── install.sh                          # One-command installer (not shipped): clone + install/upgrade in a single step
│   ├── dev/                                # Source-layer only (NOT shipped): maintainer / CI tools (CHG-160) — never copied by bootstrap
│   │   ├── update-assertion-count.sh       # Source-layer only (NOT shipped): regenerates README assertion-count claims + audit executed-count baseline
│   │   ├── selfcheck.sh                    # Source-layer only (NOT shipped): single dogfood entry — delegates to verify-all (carriers, ledger, audit, suite) + eval cases
│   │   ├── facts.sh                        # Source-layer only (NOT shipped): one read-only JSON snapshot (HEAD, version, baselines, suite receipt freshness) — <1s, never runs the suite
│   │   ├── verify-all.sh                   # Source-layer only (NOT shipped): one serial verification entry (release → ledger → audit → suite → gate), collects all failures, reuses a fresh same-tree suite receipt
│   │   ├── pre-review-check.sh             # Source-layer only (NOT shipped): mechanical "ready for review" gate over the 16 change artifacts (FILL residue, confirmation, evidence, owners, stamps, counts)
│   │   ├── pre-round-check.sh              # Source-layer only (NOT shipped): pre-flight check before launching a verification round
│   │   ├── shard-plan.sh                   # Source-layer only (NOT shipped): LPT 6-shard cost balancer reading tests/.shard-plan-costs.tsv -> tests/run-tests.sh
│   │   ├── mutation-check.sh               # Source-layer only (NOT shipped): checker self-test — four fixed mutations must turn the fast checkers red, inside throwaway copies only
│   │   ├── ci-summary.sh                   # Source-layer only (NOT shipped): renders the CI run summary and hard-gates tests/.suite-baseline against the receipt's passed count
│   │   ├── complexity-budget.sh            # Source-layer only (NOT shipped): enforces the 6-metric non-increasing .complexity-budget ratchet
│   │   ├── batch-metrics.sh                # Source-layer only (NOT shipped): per-batch cost ledger (turns / edits / polls / full-suite runs / wall time) in .agent-state
│   │   ├── replay-plan.sh                  # Source-layer only (NOT shipped): read-only replay of historical change diffs through today's `-T auto` resolver vs the sections 05 records — reports FULL-fallback rate and false negatives
│   │   ├── lib-source-facts.sh             # Source-layer only (NOT shipped): shared read-only fact helpers used by the scripts/dev tools above
│   │   ├── sync-local-wrappers.sh          # Source-layer only (NOT shipped): enforces 7 single-source 3-line exec wrappers -> resources/templates/*
│   │   └── setup-branch-protection.sh      # Source-layer only (NOT shipped): prints the gh api payload for the required check (dry run); `--apply` mutates the remote
│   ├── release.sh                          # Source-layer only (NOT shipped): release carrier check / mechanical version bump / local annotated tag; never generates the CHANGELOG prose
│   ├── friction-report.sh                  # Zero-dep friction ledger trend analyzer (5/2-col gate-friction.tsv + Top-3 blocker share -> report / --json)
│   ├── lib-suite-tree-fingerprint.sh       # Shared library: suite tree fingerprint used by receipt keying (installed with tests/run-tests.sh by --guard)
│   ├── lib-suite-lock.sh                   # Shared library: workspace suite lock — one full run at a time, dead-owner reclaim (installed by --guard)
│   ├── shard-sum.sh                        # Shared library: aggregates per-shard logs/receipts into unified PASS/FAIL counts (installed by --guard)
│   ├── evidence-round.sh                   # Parallel 6-shard evidence round runner with freeze guard and tree-fingerprint receipt (installed by --guard)
│   ├── eval-cases                          # Eval-case derivation runner (experimental; source-layer wrapper of extras/eval-cases.sh)
│   └── eval-rescore                        # Eval rescore runner (experimental; source-layer wrapper of extras/eval-rescore.sh)
├── packs/                                  # Optional extension packs (installed via --pack <name> or --profile enterprise-audit)
│   ├── enterprise-masters/                 # Extended 10 SDLC masters (P00, P01, P03–P09, P12) complementing the 3 core masters
│   └── standards-modules/                  # On-demand standards modules (ux-ui, ops-release, ai-review, lifecycle-ref)
├── extras/                                 # Optional experimental assets (installed only via --extras; excluded from default --all)
│   ├── behavior-extract.sh, eval-cases.sh, eval-rescore.sh, github-reviewer-rescore.yml, mcp-governance-server.sh
├── archive/                                # Source-only (NOT shipped): historical standards changelog archive v1.0.0–v4.14.2 (ITEM-40; moved out of resources/ by CHG-160)
│   └── STANDARDS_CHANGELOG_ARCHIVE.md
├── screenshots/                            # README screenshots (motivation, gate blocking, artifacts, gate-5 review)
├── tests/
│   ├── run-tests.sh                        # Golden-case regression suite dispatcher (copied to target tests/ — target-repo adaptive: unshipped/skipped cases auto-skip)
│   ├── lib/test-harness.sh                 # Shared golden-suite repo/assertion harness (copied to target tests/lib/ by --guard)
│   ├── suites/suite-01..08                 # 8 domain test suites (core, install, session, gates, adapter, runner, adapt, infra; copied by --guard)
│   ├── fresh-clone-check.sh                # Environment-equivalence check for G-ENV: tracked-only snapshot → audit + affected sections → .agent-state/fresh-clone-receipt.json (copied to target tests/ by --guard; falls back to audit-docs-consistency.sh there)
│   ├── audit-docs-consistency.sh           # Single-source 3-line exec wrapper -> resources/templates/audit-docs-consistency.sh; run against this repo's private ledger by CI
│   ├── audit-standards-src.sh              # Source-layer only (NOT shipped): audits the standards text itself - version chain / keyword matrix / checklist uniqueness / numbering / tautology-proof greps
│   ├── .suite-baseline                     # Source-layer only (NOT shipped): committed count of the last real green golden-case run — what A3, both READMEs and the CI gate compare against
│   └── .audit-baseline                     # Source-layer only (NOT shipped): committed baseline of the audit's executed-assertion count (assertion A10 fails on drift)
└── resources/
    ├── AGENTS.md                           # Entry point for AI agents (copied to target repo root)
    ├── CLAUSE_REGISTRY.md                  # Clause registry: machine index of standards clauses (Rxx id + filename::anchor + type vocab); DS stays the sole prose authority; feeds reading-pack generator (v3.46.0)
    ├── DEVELOPMENT_STANDARDS.md             # Full standards document v4.21.0 (copied to docs/)
    ├── STANDARDS_CHANGELOG.md              # Standards upgrade history (sole home of §2.14 upgrade log, v3.8.0; copied to docs/)
    ├── METHODOLOGY.md                       # Methodology selection guide: M0-M3 levels + stage x methodology x applicable / not-applicable table (copied to docs/)
    ├── STAGE_PLAYBOOK.md                    # Stage playbook: operational detail carried over from DS §2.5 / §2.16.6 (clause authority stays in DS; copied to docs/)
    ├── methodologies/
    │   ├── development.md                   # Code standards: SOLID/DRY/KISS/YAGNI applicability & exemptions + 7 engineering dimensions
    │   ├── data-structures.md               # Data structure standards: 6 model types + weak-typing ban + LLM input/output specifics
    │   ├── state-trigger-audit.md           # State/trigger-link audit: 6 lessons + 6-step checklist + 3 anti-patterns (v3.4.0)
    │   ├── expert-capabilities.md           # Expert capability profiles: 9 core + product-usability expert + 3 conditional experts (theory / breadth / experience / adaptation; v3.67.0 adds the UX/UAT card)
    │   ├── project-masters.md               # Project master set detail layer: 13 masters, sections, backfill/annotation semantics (v3.35.0; v3.67.0 adds P12 product-context master)
    │   └── review-intelligence.md           # AI review contract: project context, domain capability, runtime detection, model-cost consent, independence
    └── templates/
        ├── docs-readme.md                  # One-page docs map (v3.37.0): five layers, roles, update timing (→ <docs>/README.md)
        ├── communication.md                 # Communication-first gate artifact (v3.52.0): round-1 communication draft + user overall confirmation record (→ docs/changes/<id>/00.5-communication.md)
        ├── project                           # Core 3 living masters (P02, P10, P11) + review-record template (v3.67.0+; full 13 masters via --pack enterprise-masters, → docs/templates/project/)
        ├── entry                             # Change-entry skeletons (v3.67.0+): eight core entry templates + L1 spec-delta.md + conditional 03.6-ui-spec.md + shape templates 01.5/05/07/09 (→ docs/templates/entry/)
        ├── new-change.sh                   # Change-entry scaffolder (supports --spec-delta for L1 3-artifact mode, → scripts/new-change)
        ├── CLAUDE.md                       # One-line import for Claude Code
        ├── AGENTS.lite.md                  # Minimal (<3KB) client-agnostic entry template for Lite / small-window models
        ├── PULL_REQUEST_TEMPLATE.md        # GitHub PR template with gate self-check
        ├── PULL_REQUEST_SUMMARY_LITE.md    # One-screen executive PR summary template for human reviewers
        ├── check-standards-compliance.sh   # CI compliance check script
        ├── agent-gate.sh                   # Shared pre-write / commit-msg / Git / CI validator (+ metrics, + plan-check, + change-batch resolution)
        ├── lib-json.sh                     # Shared zero-dependency JSON and scalar YAML helper library (ITEM-44, sourced by gate/bootstrap/ci-adapter)
        ├── lib-fastpath.py                 # Optional stdlib-only Python3 fastpath for metrics/friction/plan-check/json with byte-exact Bash fallback (P3-3a)
        ├── lib-gov-paths.sh                # Shared single-source .agent-governance.yml paths.* resolver (P1-1, sourced by gate/bootstrap/adapters/audits)
        ├── lib-gate-staged.sh              # Lazy-loaded warm staged/stop/begin/preflight dispatcher for agent-gate (CHG-158/CHG-173)
        ├── lib-gate-docs.sh                # Staged domain sub-lib: stage/artifact/dimensional/bug/master doc checks (P3-3b)
        ├── lib-gate-evidence.sh            # Staged domain sub-lib: verify-channel/plan/delivery/stop evidence checks (P3-3b)
        ├── lib-gate-review.sh              # Staged domain sub-lib: review round/finding disposition/consent checks (P3-3b)
        ├── lib-gate-ui.sh                  # Staged domain sub-lib: ui_change detection and UX lane checks (P3-3b)
        ├── lib-gate-cold.sh                # Lazy-loaded cold subcommand handlers for agent-gate (ITEM-45)
        ├── gate-policy.tsv                 # Single declarative policy table for 162 GATE-E rules across 12 families (P2-1)
        ├── governance-smoke.sh             # Lightweight target-repo governance smoke self-check (ITEM-41, -> tests/)
        ├── ui-probe.sh                     # Optional Node+Playwright DOM geometry probe (Batch F, exits 3 when unavailable, CHG-166)
        ├── uninstall-standards.sh          # One-step uninstall: tiered removal + marker-verified delete + backup-move for shared assets (v3.43.0)
        ├── stamp-provenance.sh             # Provenance stamper: reads author/host/time from the environment (v3.17.0; batch-aware v3.18.0; --all v3.22.0)
        ├── run-and-stamp.sh                # Runtime evidence signer: executes tests, redacts secrets, binds exit code/UTC/tree/CI SHA (P2-4)
        ├── bugfix-log.md                   # Repo-level bug-fix index template (copied to docs/bugfix-log.md)
        ├── bug-diagnosis.md, bug-impact.md, bug-test-plan.md, bug-matrix.md, bug-config.md, bug-tasks.md  # Six-file defect document set (→ docs/bugs/_templates/)
        ├── 06.5-deployment-config.md       # Deployment/config/DB record template (→ docs/; must declare "未命中，不适用" when not hit)
        ├── 06-delivery-summary.md          # Delivery summary + FU ledger template (→ docs/; four mandatory sections per §2.5 stage 9.5)
        ├── review-models.json              # Review-model catalog example (→ .agent-review-models.example.json; rename to .agent-review-models.json to activate tiers/consent)
        ├── audit-docs-consistency.sh       # Cross-doc consistency audit (--incremental / --recent N): version chain / numbering / checklists / bugs / RTVM / batches (copied to tests/)
        ├── governance-state.json           # Template for each change's 00-governance.json (NOT shipped — the agent writes it per change)
        ├── agent-governance.yml            # Team-reviewable governance config record (copied to .agent-governance.yml)
        ├── pre-commit, pre-push, commit-msg  # Git hook templates (commit-msg: attribution gate)
        ├── install-hook-adapter.sh         # Detects local AI clients (env > repo > PATH), emits dynamic/global hook contracts (--offline / --reprobe + cache), and self-verifies wiring (--verify-wiring)
        ├── install-ci-adapter.sh           # Dynamic CI & branch-protection adapter (--detect / --print-contract / --print-branch-protection-contract / --verify-wiring / --diagnose-github / --fix-pr)
        ├── session-gate.sh                  # Session-time enforcement: start [--full] = incremental-by-default audit + defect-signal interactive options, idle = gate stop equivalent + SHIFT-GUARD
        ├── bug-autointent.sh               # Defect discovery entry: signal -> full six-piece skeleton + fingerprint rate-limit (v3.43.0)
        ├── generate-reading-pack.sh        # Reading-pack generator: clause registry -> type-filtered slice, anchors fail-closed (v3.46.0)
        ├── github-agent-governance.yml     # Required-check workflow template (dynamic default branch + base-branch verify fallback)
        ├── github-artifact-pipeline.yml    # Artifact pipeline: spec merged -> single-source templates/entry/ PR; changelog merged -> release checklist issue
        ├── github-incident-to-intent.yml   # Incident loop: alert dispatch -> BUG-<ts> intent skeleton PR
        └── github-regression-to-bug.yml    # Regression loop: main-branch test failure -> six-piece defect skeleton PR (rate-limited, v3.43.0)
```

---

## FAQ

- **Does it modify my source code?** No. It only writes governance templates, hooks, and config; the gate only blocks non-compliant commits and never edits business code.
- **Does it work outside GitHub?** Yes. Enforcement relies on standard Git hooks and zero-dep shell scripts, with `install-ci-adapter` supporting GitLab, Gitea, Jenkins, etc.
- **How do legacy repos adopt it smoothly?** Install with `--profile startup` (or `--profile auto`) so existing work stays advisory while new changes follow strict gates.
- **Is anything sent to a server?** No. 100% local execution; `install.sh` only clones this public repository.

---

## CI, Contributing & License

### CI & Self-Tests

This repo's CI (`.github/workflows/ci.yml`) runs source audit and the golden suite in parallel on every PR and push to `main` (**there is no soft mode and no double run in CI**, bounded by `timeout-minutes: 15`; aggregate `agent-governance` check by 5 minutes):

| Job | Command & Role |
|---|---|
| **Source-layer audit** | `tests/audit-standards-src.sh` — verifies version chain, keyword matrices, and tautology-proof checks (assertions: 841) |
| **Golden-case self-tests** | `tests/run-tests.sh` — regression-tests the gate and installer in throwaway repos (2627 golden-case assertions, bash + git only) |
| **Complexity budget** | `scripts/dev/complexity-budget.sh` — non-increasing ratchet on core complexity |

```bash
bash scripts/dev/verify-all.sh       # single serial local check across carriers, audit & suite
bash tests/run-tests.sh -j 4         # run full golden-case suite in parallel
bash scripts/dev/setup-branch-protection.sh --repo <owner>/<repo>  # preview branch protection (--apply to set)
```

### Contributing

Pull requests are welcome! Read [MAINTAINER.md](MAINTAINER.md) first, follow the five gates, use the [PR template](resources/templates/PULL_REQUEST_TEMPLATE.md), and log version entries in [`resources/STANDARDS_CHANGELOG.md`](resources/STANDARDS_CHANGELOG.md).

### License

Licensed under the [MIT License](LICENSE).

---

<div align="center">

**Standards Version:** v4.21.0 | **Last Updated:** 2026-12-07 | **Maintainer:** [geekma](https://x.com/geekma) | **Email:** geekma@gmail.com

[Report Bug](../../issues) | [Request Feature](../../issues) | [Read the Standards](resources/DEVELOPMENT_STANDARDS.md) | [Changelog](resources/STANDARDS_CHANGELOG.md)

</div>
