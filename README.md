<!-- markdownlint-disable MD033 MD041 MD013 -->
<div align="center">

# dev-standards-bootstrap

### One-command verifiable engineering governance & quality gates that don't rely on AI memory

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/geekma/dev-standards-bootstrap/actions/workflows/ci.yml)
[![Standards Version](https://img.shields.io/badge/Standards-v5.2.12-green.svg)](resources/DEVELOPMENT_STANDARDS.md)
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
  <br>
  <sub><b>Field note 1 — code is not the bottleneck.</b> Real token-counter capture: 93.9M tokens in a single day for $2.36, 192.6M across seven days. Output is now measured in hundreds of millions; what breaks is the process wrapped around it.</sub>
</p>

<p align="center">
  <img src="screenshots/standards-bloated-879-lines.png" alt="Agent starting a task by running wc -l docs/DEVELOPMENT_STANDARDS.md and listing docs/" width="760">
  <br>
  <sub><b>Field note 2 — the standard lives on disk, not in context.</b> The agent's first move on a task is <code>wc -l docs/DEVELOPMENT_STANDARDS.md</code> and <code>ls docs/</code>: it locates the standard as a file it must read, rather than a rule it happens to remember from a conversation that may already be compacted.</sub>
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

<p align="center">
  <img src="screenshots/agent-writing-change-artifacts.png" alt="Agent writing the CHG-044 artifact set plus BUG-016 and BUG-017 document groups" width="620">
  <br>
  <sub>Filing a change is the agent's job, not yours: the agent writes CHG-044's full artifact set (intent → governance → spec → impact analysis → plan → tasks → test scripts) plus the defect document groups for BUG-016/BUG-017 — every file before the first line of source code.</sub>
</p>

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
| **Runtime machinery** (`agent-gate`, `core.hooksPath` unset, OpenCode plugin, `.agent-state/`, `governance.manifest.json`, `.dev-standards-manifest`) | Deleted **outright, even if modified** (prevents tampered gates from lingering) |
| **Managed templates** (Git hooks `.githooks/*`, entry/project/bug templates, workflows, PR templates, managed bridges/slices) | Deleted when installer markers are intact; locally modified files are kept and reported |
| **Shared knowledge** (`AGENTS.md`, `CLAUDE.md`, `DEVELOPMENT_STANDARDS.md`, `methodologies/`, `audit-docs-consistency.sh`, `docs/` history, `bugfix-log.md`) | **Kept** by default; `--force` backup-moves them to `.uninstall-backup-<timestamp>/` |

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
| **Hook-capable agents** | Claude Code, Codex, OpenCode, Cursor, etc. | `AGENTS.md` + client hooks + Git/CI | Read `install-hook-adapter --print-contract`, configure the client hooks, then run `--verify-wiring` to check the configuration |
| **`AGENTS.md`-native agents** | Windsurf, Gemini CLI, Antigravity, Qoder, Trae | `AGENTS.md` + Git hooks + CI | No fabricated client config; enforced cleanly via `pre-commit`/`commit-msg`/CI |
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
| **v5 Core Layout & Telemetry** | 5-core change set `01-brief`~`05-delivery` is the **default layout** (L0/L1 three files, L2/L3 six files, both with `rtvm.json`; `--legacy-layout` falls back to the 14-file set); closed-CHG immutability lock + `reopen`; `static_checks` slot (echoes failing output, rejects `on_staged: false`); `metrics` 4 budget ratios (`doc_overhead_ratio` now byte-exact, the rest per-active-change **proxy**); `gate-policy.tsv` tiers now drive runtime through `gate_soft` |
| **Ecosystem Alignment & Exports** | Clear division: `BMAD / Spec Kit` (specs/tasks) → `Superpowers` (execution) → `dev-standards-bootstrap` (gates/evidence/RTVM/waivers); `install-ci-adapter --diagnose-github \| --fix-pr` (Actions/CODEOWNERS/Rulesets); `agent-gate export --format sarif\|json\|csv` with SBOM/SAST/Secret signals |
| **Telemetry & Extensions** | `scripts/friction-report.sh`, zero-dep read-only `extras/mcp-governance-server.sh` (`--extras`), `ui-probe`, `mutation-spot`, L3 `release_authorized_by`, `commit-msg attribution gate` |
| **Methodologies & Audits** | `METHODOLOGY.md` + `methodologies/` (`state-trigger-audit`, etc.); `audit-docs-consistency.sh` runs **G1–G16** invariant groups |

### Event-Driven Automation & Manual Boundaries

Gates run on these events when the corresponding hooks and CI are active. Verify client hook execution in a new session after checking the configuration:

| Event | What Happens Automatically |
|---|---|
| Before writing source code | Client pre-write hook validates active change & governance state |
| On commit | `pre-commit` / `commit-msg` verify staged artifacts, secrets (`GATE-E164`), attribution, and stamp environment provenance (`stamp-provenance.sh`) |
| Turn ends after code edits | Stop hook checks change records and test evidence. v5 uses `03-verify.md` for L0/L1 and also `05-delivery.md` for L2/L3; the legacy layout uses `04.5-coding-record.md` and `09-changelog.md` |
| Session start / idle | `session-gate.sh` runs incremental consistency audit and surfaces defect-handling options |
| On Pull Request | CI re-runs artifact checks **and the project's real verification command** (auto-detected, anti-tamper protected) |
| **The one manual step** | Mark `agent-governance` as a **required branch-protection check** on your Git host (files cannot mutate remote settings) |

<details>
<summary>Manual debugging commands & governance details (click to expand)</summary>

- **Daily CLI**: `scripts/agent-gate init --wizard|start|advance|next --json|fix --dry-run|status --json|doctor|metrics --summary|policy|rtvm|plan-check|export --format sarif|plan|resume|baseline|tc-index|review-models --draft` + `scripts/run-and-stamp.sh`
- **Same-day change batches (v3.18.0+)**: in the legacy layout, the **first L0/L1** change (or defect) of the day creates `BATCH-YYYYMMDD/`, later same-day L0/L1 join via section anchors; **L2/L3 must use their own directory**. Defect six-file sets batch daily by default.
- **Token discipline & self-evolution**: shipped `AGENTS.md` enforces a **15-rule** resource discipline; derived skills (`derived_from: dev-standards-bootstrap`) evolve independently and are skipped on upgrade (`bootstrap.sh --derived-report`).

</details>

<p align="center">
  <img src="screenshots/change-artifacts-required-set.png" alt="00-governance.json, 01-spec.md, 03-modification-plan.md and 04-test-scripts.md staged as new files" width="620">
  <br>
  <sub>The minimum artifact set of a new change staged as new files — <code>begin</code> refuses to activate the gate without them.</sub>
</p>

<p align="center">
  <img src="screenshots/agent-gate-blocked-in-trae.png" alt="agent-gate rejecting a source commit with no change artifacts inside the IDE" width="420">
  <img src="screenshots/agent-gate-blocks-defect-doc-set.png" alt="agent-gate rejecting a defect commit that is missing docs/changes/BUG-021/00-intent.md" width="420">
  <br>
  <sub>Gates in action with zero manual steps: <code>agent-gate</code> rejecting a non-compliant source commit inside the IDE (left) and blocking a defect commit missing <code>00-intent.md</code> before it reaches the branch (right).</sub>
</p>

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
  <img src="screenshots/change-artifacts-full-lifecycle.png" alt="One change's artifact chain: 01-spec.md through 09-changelog.md" width="520">
  <br>
  <sub>One change's full artifact chain, <code>01-spec.md</code> → <code>09-changelog.md</code>. Every stage ends by writing a version-controlled artifact; the next stage begins by reading it — keeping the full audit trail on disk.</sub>
</p>

<p align="center">
  <img src="screenshots/ai-client-todo-with-traceability.png" alt="AI client todo list ordered docs first, then failing test, then code, each tagged with REQ/DES/TC ids" width="720">
  <br>
  <sub>The same chain seen from inside the AI client: a todo list whose order is pinned by the standard — docs first, then the failing test (red), then code — and every item carries its REQ/DES/TASK/TC/CHG traceability id.</sub>
</p>

### Evidence & Traceability in Practice

<p align="center">
  <img src="screenshots/rtvm-matrix-full-chain.png" alt="RTVM matrix with REQ, DES, TASK, TC and verification columns" width="620">
  <br>
  <sub>Gate 4's RTVM matrix: every REQ row must resolve to DES / TASK / TC and to verification evidence — an unclosed row blocks the merge.</sub>
</p>

<p align="center">
  <img src="screenshots/dod-item-by-item-checklist.png" alt="DoD checklist ticked item by item with per-gate evidence citations" width="360">
  <br>
  <sub>Gate 3 / §2.16.3 in practice: the DoD is closed item by item with each gate's evidence cited inline. A single line saying "completed per the standard" is rejected — the checklist is the deliverable.</sub>
</p>

### Gate 5 in Practice: Independence Is Dispatched, Not Declared

<p align="center">
  <img src="screenshots/gate5-green-evidence-and-review-dispatch.png" alt="Green recheck PASS 24 / FAIL 0, EXIT=0, then two read-only subtasks dispatched" width="760">
  <br>
  <sub>Gate 5 starts from real evidence, not a claim: green recheck (PASS 24 / FAIL 0, EXIT=0) plus a frozen baseline hash, then two <b>read-only</b> sub-tasks are dispatched — one for test recheck, one for code review.</sub>
</p>

<p align="center">
  <img src="screenshots/independent-review-rejection.png" alt="Independent test recheck and code review dispatched as separate sub-tasks, review returned as a blocker" width="480">
  <br>
  <sub>Independence is dispatched, not declared: separate sub-tasks for independent test recheck and independent code review — and the review comes back <b>rejected</b> with a blocking finding, which is the system working.</sub>
</p>

<p align="center">
  <img src="screenshots/gate5-independent-recheck.png" alt="A new independent reviewer verifying the rework after the fix" width="760">
  <br>
  <sub>The rework is then verified by a <b>new</b> independent reviewer: the author cannot self-certify, so "fixed" requires evidence produced after the fix.</sub>
</p>

<p align="center">
  <img src="screenshots/defect-fix-loop-cross-vendor-review.png" alt="After the test subject caught a real defect and dispatched the fix back to the implementation subject, the 5-stage independent review batch went to Claude Code cross-vendor" width="760">
  <br>
  <sub>The full loop in practice: the test subject caught a real defect (DEF-063-1) and dispatched it back to the implementation subject for the fix (770 all green); after the green recheck, the reviewer's CLI is probed first, then the 5-stage independent review batch is dispatched to <b>Claude Code</b> (cross-vendor) — fixer and reviewer differ in both entity and model vendor.</sub>
</p>

---

## Repository Structure

Below is the deliverable directory layout (run `bash scripts/bootstrap.sh --manifest` for the exact installed file list):

```
dev-standards-bootstrap/
├── SKILL.md                                # Skill manifest (trigger, execution steps, red lines)
├── README.md                               # English documentation (this file)
├── README.zh-CN.md                         # Chinese documentation
├── LICENSE                                 # MIT License
├── LITE_START.md                           # 5-minute quickstart guide
├── QUICK-REFERENCE.md                      # 1-page top-15 GATE-E fixes & core env vars
├── .gitattributes                          # Enforces LF line endings for scripts, hooks, templates, config & markdown
├── SHA256SUMS                              # Core deliverable SHA-256 checksums (verified via install.sh --verify-sha256)
├── CAPABILITY-COMPARISON.md                # Three-way contribution analysis (model / harness / governance) behind the Why section
├── 能力对比分析.md                          # Chinese edition of the capability comparison
├── .claude-plugin/
│   ├── plugin.json                         # Claude Code plugin manifest — this repo IS the plugin (skill discovered at repo root)
│   └── marketplace.json                    # Marketplace entry: claude plugin marketplace add geekma/dev-standards-bootstrap
├── scripts/
│   ├── bootstrap.sh                        # Manifest-driven installer: copies resources/ into a target repo by layer, idempotent, conflict-safe
│   ├── install.sh                          # One-command installer: clone + install/upgrade in a single step
│   ├── friction-report.sh                  # Zero-dep friction ledger trend analyzer (5/2-col gate-friction.tsv + Top-3 blocker share -> report / --json)
│   ├── lib-suite-tree-fingerprint.sh       # Shared library: suite tree fingerprint used by receipt keying (shipped with --guard)
│   ├── lib-suite-lock.sh                   # Shared library: workspace suite lock — one full run at a time, dead-owner reclaim (source repository only)
│   ├── shard-sum.sh                        # Shared library: aggregates per-shard logs/receipts into unified PASS/FAIL counts (source repository only)
│   ├── evidence-round.sh                   # Parallel 6-shard evidence round runner with freeze guard and tree-fingerprint receipt (source repository only)
│   ├── eval-cases                          # Eval-case derivation runner (experimental; invokes extras/eval-cases.sh)
│   └── eval-rescore                        # Eval rescore runner (experimental; invokes extras/eval-rescore.sh)
├── packs/                                  # Optional extension packs (installed via --pack <name> or --profile enterprise-audit)
│   ├── enterprise-masters/                 # Extended 10 SDLC masters (P00, P01, P03–P09, P12) complementing the 3 core masters
│   └── standards-modules/                  # On-demand standards modules (ux-ui, ops-release, ai-review, lifecycle-ref)
├── extras/                                 # Optional experimental assets (installed only via --extras; excluded from default --all)
│   ├── behavior-extract.sh, eval-cases.sh, eval-rescore.sh, github-reviewer-rescore.yml, mcp-governance-server.sh
├── screenshots/                            # README screenshots (motivation, gate blocking, artifacts, gate-5 review)
├── tests/
│   ├── run-tests.sh                        # Golden-case regression suite dispatcher (source repository only)
│   ├── lib/test-harness.sh                 # Shared golden-suite repo/assertion harness (source repository only)
│   ├── suites/suite-01..08                 # 8 source-repository test suites (core, install, session, gates, adapter, runner, adapt, infra)
│   ├── fresh-clone-check.sh                # Environment-equivalence check for G-ENV (shipped with --guard)
│   └── audit-docs-consistency.sh           # Cross-doc consistency audit entrypoint (wrapper -> resources/templates/audit-docs-consistency.sh)
└── resources/
    ├── AGENTS.md                           # Entry point for AI agents (copied to target repo root)
    ├── CLAUSE_REGISTRY.md                  # Clause registry: machine index of standards clauses (Rxx id + filename::anchor + type vocab); DS stays the sole prose authority; feeds reading-pack generator (v3.46.0)
    ├── DEVELOPMENT_STANDARDS.md             # Full standards document v5.2.12 (copied to docs/)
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
        ├── entry                             # Change-entry skeletons (v3.67.0+): v5 5-core 01-brief~05-delivery (default) + legacy 14-file set (--legacy-layout) + spec-delta.md + shape templates (→ docs/templates/entry/)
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
        ├── governance-state.json           # Per-change governance metadata schema (instantiated as 00-governance.json per change)
        ├── agent-governance.yml            # Team-reviewable governance config record (copied to .agent-governance.yml)
        ├── pre-commit, pre-push, commit-msg  # Git hook templates (commit-msg: attribution gate)
        ├── install-hook-adapter.sh         # Detects clients and emits hook contracts; --verify-wiring checks configuration. Confirm execution in a new session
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
| **Standards self-audit** | Verifies version chain, keyword matrices, and consistency invariants (assertions: 843) |
| **Golden-case self-tests** | `tests/run-tests.sh` — regression-tests the gate and installer in throwaway repos (2787 golden-case assertions, bash + git only) |

```bash
bash tests/run-tests.sh -j 4         # run full golden-case suite in parallel
```

### Contributing

Pull requests are welcome! Follow the five gates, use the [PR template](resources/templates/PULL_REQUEST_TEMPLATE.md), and log version entries in [`resources/STANDARDS_CHANGELOG.md`](resources/STANDARDS_CHANGELOG.md).

### License

Licensed under the [MIT License](LICENSE).

---

<div align="center">

**Standards Version:** v5.2.12 | **Last Updated:** 2026-12-26 | **Maintainer:** [geekma](https://x.com/geekma) | **Email:** geekma@gmail.com

[Report Bug](../../issues) | [Request Feature](../../issues) | [Read the Standards](resources/DEVELOPMENT_STANDARDS.md) | [Changelog](resources/STANDARDS_CHANGELOG.md)

</div>
