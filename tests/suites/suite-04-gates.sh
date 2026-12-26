#!/usr/bin/env bash
# suite-04-gates.sh — domain suite module (v4.13.0, CHG-158)
section_T38() {
# ------------------------------------------------ T38 断言预算制静态 pin（v3.45.0，REQ-965/967）
report "T38 audit soft bucket defined" 1 "$(grep -c 'report_soft()' "$ROOT/tests/audit-standards-src.sh")"
report "T38 audit soft env switch" 1 "$(grep -c 'SOFT="${AGENT_GUARD_AUDIT_SOFT:-}"' "$ROOT/tests/audit-standards-src.sh")"
report "T38 CI does not set soft mode" 0 "$(grep -cE '^[[:space:]]*AGENT_GUARD_AUDIT_SOFT:' "$ROOT/.github/workflows/ci.yml")"
report "T38 CI runs the source audit hard" 1 "$(grep -cF 'bash tests/audit-standards-src.sh' "$ROOT/.github/workflows/ci.yml")"
report "T38 assertion lifecycle section" 1 "$(grep -c '^### 5.3 断言生命周期' "$ROOT/MAINTAINER.md")"
report "T38 graded ambiguity rule" 1 "$(grep -c '歧义分级裁定' "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
}
section_T39() {
# ------------------------------------------------ T39 条款注册表形态（v3.46.0，REQ-968）
REG_T39="$ROOT/resources/CLAUSE_REGISTRY.md"
if [[ -s "$REG_T39" ]]; then
  report "T39 registry schema header" 1 "$(grep -c '权威关系声明' "$REG_T39")"
  # v3.78.0 (CHG-102): 64 rows — R64（冻结树并行派发）joins the registry.
  # v3.98.0 (CHG-137): 73 rows — R72/R73（subagent 硬预算/评审修复批验证）join.
  # v3.99.1 (CHG-141): R82-R84（E104 词表/E107 自产标记/三查+判定卡）join — 84 rows.
  report "T39 registry row count" 84 "$(grep -cE '^\| R[0-9]+[[:space:]]*\|' "$REG_T39")"
  report "T39 Rxx numbering continuous" 0 "$(awk -F'|' '/^\| R[0-9]+/{gsub(/[[:space:]]/,"",$2); n=substr($2,2)+0; if(n!=prev+1)bad++; prev=n} END{print bad+0}' "$REG_T39")"
  report "T39 labels in closed vocab" 0 "$(grep -E '^\| R[0-9]+' "$REG_T39" | awk -F'|' '{gsub(/[[:space:]]/,"",$5); if($5!="L0-bugfix"&&$5!="L1-standards"&&$5!="L2-architecture"&&$5!="L3-critical"&&$5!="universal")bad++} END{print bad+0}')"
  for t39_t in "L0-bugfix:12" "L1-standards:9" "L2-architecture:6" "L3-critical:3" "universal:12"; do
    t39_lab="${t39_t%%:*}"; t39_min="${t39_t##*:}"
    t39_n=$(grep -E '^\| R[0-9]+' "$REG_T39" | awk -F'|' -v l="$t39_lab" '{gsub(/[[:space:]]/,"",$5); if($5==l)n++} END{print n+0}')
    report "T39 type minimum $t39_lab >= $t39_min" 1 "$([[ "$t39_n" -ge "$t39_min" ]] && echo 1 || echo 0)"
  done
  t39_bad=0
  while IFS= read -r loc; do
    p="${loc%%::*}"; a="${loc#*::}"
    t39_file=""
    for t39_d in "$ROOT" "$ROOT/resources" "$ROOT/docs"; do
      [[ -f "$t39_d/$p" ]] && { t39_file="$t39_d/$p"; break; }
    done
    [[ -z "$t39_file" && "$p" == templates/project/* && -f "$ROOT/packs/enterprise-masters/${p#templates/project/}" ]] && t39_file="$ROOT/packs/enterprise-masters/${p#templates/project/}"
    c=$(grep -cF -- "$a" "$t39_file" 2>/dev/null || echo 0)
    [[ "$c" == "1" ]] || t39_bad=$((t39_bad+1))
  done < <(grep -E '^\| R[0-9]+' "$REG_T39" | awk -F'|' '{gsub(/^[[:space:]]+|[[:space:]]+$/,"",$4); print $4}')
  report "T39 all anchors resolve uniquely" 0 "$t39_bad"
  report "T39 generator present" 1 "$(test -x "$ROOT/resources/templates/generate-reading-pack.sh" && echo 1 || echo 0)"
else
  echo "SKIP T39: CLAUSE_REGISTRY.md absent — 跳过注册表 golden cases"
fi
}
section_T40() {
# ------------------------------------------------ T40 阅读包生成器多态（v3.46.0，REQ-969/970/971）
GEN_T40="$ROOT/resources/templates/generate-reading-pack.sh"
if [[ -x "$GEN_T40" ]]; then
  new_repo
  mkdir -p resources
  cp "$GEN_T40" resources/generate-reading-pack.sh && chmod +x resources/generate-reading-pack.sh
  printf '### 阶段 6\nfake clause body\n## 2.15 文档\nfake body 2\n## 2.7 发布\nrelease body\n### 0.5.1 风险\nrisk body\n### 1.1 编号\nnumbering body\n' > resources/fake-standards.md
  printf '路由行 content here\n' > resources/agents.md
  cat > resources/CLAUSE_REGISTRY.md <<'REG40'
| Rxx | 条款标题 | 权威落点 | 类型标签 | 强制级别 | 生命周期 |
| --- | --- | --- | --- | --- | --- |
| R01 | 缺陷主线 | resources/fake-standards.md::### 阶段 6 | L0-bugfix | 硬 | 结构 |
| R02 | 防覆盖 | resources/fake-standards.md::## 2.15 文档 | universal | 软 | 行为 |
| R03 | 前置 | resources/agents.md::路由行 | L1-standards | 硬 | 结构 |
| R04 | 发布 | resources/fake-standards.md::## 2.7 发布 | L2-architecture | 硬 | 结构 |
| R05 | 风险 | resources/fake-standards.md::### 0.5.1 风险 | L3-critical | 硬 | 结构 |
| R06 | 编号 | resources/fake-standards.md::### 1.1 编号 | L1-standards | 硬 | 结构 |
REG40
  out40="$(bash resources/generate-reading-pack.sh L0-bugfix 2>/dev/null)"; rc40=$?
  report "T40 normal generation exits 0" 0 "$rc40"
  report "T40 normal pack includes universal rows" 1 "$(printf '%s' "$out40" | grep -c '条款数：2')"
  report "T40 pack resolves line numbers" 1 "$(printf '%s' "$out40" | grep -c 'fake-standards.md:1')"
  out41="$(bash resources/generate-reading-pack.sh L1-standards 2>/dev/null)"; rc41=$?
  report "T40 L1 generation exits 0" 0 "$rc41"
  report "T40 L1 pack includes type rows" 1 "$(printf '%s' "$out41" | grep -c '条款数：3')"
  out42="$(bash resources/generate-reading-pack.sh L2-architecture 2>/dev/null)"; rc42=$?
  report "T40 L2 generation exits 0" 0 "$rc42"
  report "T40 L2 pack includes type rows" 1 "$(printf '%s' "$out42" | grep -c 'R04')"
  out43="$(bash resources/generate-reading-pack.sh L3-critical 2>/dev/null)"; rc43=$?
  report "T40 L3 generation exits 0" 0 "$rc43"
  report "T40 L3 pack includes type rows" 1 "$(printf '%s' "$out43" | grep -c 'R05')"
  bash resources/generate-reading-pack.sh L9-nope >/dev/null 2>&1
  report "T40 unknown type refused" 2 $?
  printf '| R01 | 坏锚 | resources/fake-standards.md::不存在的锚 | L0-bugfix | 硬 | 结构 |\n' > resources/reg-bad-miss.md
  CLAUSE_REGISTRY_FILE="$PWD/resources/reg-bad-miss.md" bash resources/generate-reading-pack.sh L0-bugfix >/dev/null 2>&1
  report "T40 anchor miss fail-closed" 3 $?
  printf '### 阶段 6\nfake clause body\n### 阶段 6\nduplicate anchor body\n' > resources/dup-standards.md
  printf '| R01 | 重锚 | resources/dup-standards.md::### 阶段 6 | L0-bugfix | 硬 | 结构 |\n' > resources/reg-bad-dup.md
  CLAUSE_REGISTRY_FILE="$PWD/resources/reg-bad-dup.md" bash resources/generate-reading-pack.sh L0-bugfix >/dev/null 2>&1
  report "T40 anchor not-unique fail-closed" 3 $?
  printf '| R01 | 缺文件 | resources/nofile.md::锚 | L0-bugfix | 硬 | 结构 |\n' > resources/reg-bad-file.md
  CLAUSE_REGISTRY_FILE="$PWD/resources/reg-bad-file.md" bash resources/generate-reading-pack.sh L0-bugfix >/dev/null 2>&1
  report "T40 anchor file missing fail-closed" 3 $?
  printf '| R01 | 无关 | resources/fake-standards.md::### 阶段 6 | L2-architecture | 硬 | 结构 |\n' > resources/reg-empty.md
  CLAUSE_REGISTRY_FILE="$PWD/resources/reg-empty.md" bash resources/generate-reading-pack.sh L0-bugfix >/dev/null 2>&1
  report "T40 empty type set refused" 4 $?
  v40="$(bash resources/generate-reading-pack.sh L0-bugfix --verify 2>/dev/null)"; rc40=$?
  report "T40 verify green silent exit 0" "0:0" "$rc40:${#v40}"
  # profile 维度（CHG-147，FU-1012）：fixture 注册表带第 9 列「栈」。
  cat > resources/CLAUSE_REGISTRY.md <<'REG47'
| Rxx | 条款标题 | 权威落点 | 类型标签 | 强制级别 | 生命周期 | 机制 | 栈 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| R01 | 缺陷主线 | resources/fake-standards.md::### 阶段 6 | L0-bugfix | 硬 | 结构 | 元 | |
| R02 | 防覆盖 | resources/fake-standards.md::## 2.15 文档 | universal | 软 | 行为 | 收口 | |
| R03 | 前端范式 | resources/fake-standards.md::### 0.5.1 风险 | L1-standards | 硬 | 结构 | 参照 | frontend |
| R04 | DB 规范 | resources/fake-standards.md::### 1.1 编号 | L1-standards | 硬 | 结构 | 收口 | backend |
REG47
  out47f="$(bash resources/generate-reading-pack.sh L1-standards --profile frontend 2>/dev/null)"; rc47f=$?
  report "T40 profile filter keeps generic+matching" "1:0" "$(printf '%s' "$out47f" | grep -c '条款数：'):$rc47f"
  report "T40 profile frontend count" 1 "$(printf '%s' "$out47f" | grep -c '条款数：2')"
  report "T40 profile excludes other-stack row" 0 "$(printf '%s' "$out47f" | grep -c 'R04')"
  report "T40 profile includes frontend row" 1 "$(printf '%s' "$out47f" | grep -c 'R03')"
  report "T40 profile header line" 1 "$(printf '%s' "$out47f" | grep -c '技术栈：frontend')"
  out47n="$(bash resources/generate-reading-pack.sh L1-standards 2>/dev/null)"; rc47n=$?
  report "T40 gen-cmd line omits --verify in normal mode" 0 "$(printf '%s' "$out47n" | grep -c '生成命令.*--verify')"
  report "T40 gen-cmd line carries profile in profile mode" 1 "$(printf '%s' "$out47f" | grep -c '生成命令.*--profile frontend')"
  report "T40 no-profile includes tagged rows (backward compat)" "1:0" "$(printf '%s' "$out47n" | grep -c '条款数：3'):$rc47n"
  bash resources/generate-reading-pack.sh L1-standards --profile nosql 2>/dev/null
  report "T40 unknown profile refused" 2 $?
  bash resources/generate-reading-pack.sh L1-standards --profile frontend --verify >/dev/null 2>&1
  report "T40 profile verify silent rc0" 0 $?
  bash resources/generate-reading-pack.sh L1-standards --verify --profile frontend >/dev/null 2>&1
  report "T40 flags any order rc0" 0 $?
  # 真实注册表 profile 校验（源仓根；临时仓内 ROOT 解析会指向夹具仓）
  ( cd "$ROOT" && bash resources/templates/generate-reading-pack.sh L2-architecture --profile frontend --verify >/dev/null 2>&1 )
  report "T40 real registry profile verify rc0" 0 $?
  _t40_fail=0
  for _t40_type in L0-bugfix L1-standards L2-architecture L3-critical universal; do
    ( cd "$ROOT" && bash resources/templates/generate-reading-pack.sh "$_t40_type" --verify >/dev/null 2>&1 ) || _t40_fail=$((_t40_fail + 1))
  done
  report "T40 TC-10020 all 5 pack types pass real registry verify" 0 "$_t40_fail"
  # 接线静态 pin（源仓）
  # CHG-102：generator 计数 1→2（usage 护栏入口清单 + install 落点）。
  report "T40 bootstrap ships generator" 2 "$(grep -c 'generate-reading-pack' "$ROOT/scripts/bootstrap.sh")"
  report "T40 bootstrap ships registry" 1 "$(grep -c 'resources/CLAUSE_REGISTRY.md' "$ROOT/scripts/bootstrap.sh")"
  report "T40 uninstall lists generator" 1 "$(grep -c 'generate-reading-pack' "$ROOT/resources/templates/uninstall-standards.sh")"
  report "T40 gate exempt generator" 1 "$(grep -c 'generate-reading-pack' "$ROOT/resources/templates/lib-gov-paths.sh")"
  report "T40 AGENTS pack route row" 1 "$(grep -c 'generate-reading-pack' "$ROOT/resources/AGENTS.md")"
  report "T40 DS registry clause" 1 "$(grep -c '2.17.2c' "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
  report "T40 changelog v3.46.0 row" 1 "$(cat "$ROOT/resources/STANDARDS_CHANGELOG.md" "$ROOT/archive/STANDARDS_CHANGELOG_ARCHIVE.md" | grep -c '^| v3.46.0 ')"
  report "T40 generator profile vocab declared" 1 "$(grep -c 'PROFILE_VOCAB=' "$ROOT/resources/templates/generate-reading-pack.sh")"
else
  echo "SKIP T40: generator absent — 跳过阅读包生成器 golden cases"
fi
}
section_T41() {
# ------------------------------------------------ T41 gate 码唯一性（v3.48.1，CHG-060；E15/E16 重号复发防线）
GATE_T41="$ROOT/resources/templates/agent-gate.sh"
STAGED_T41="$ROOT/resources/templates/lib-gate-staged.sh"
COLD_T41="$ROOT/resources/templates/lib-gate-cold.sh"
if [[ ! -s "$GATE_T41" ]]; then
  GATE_T41="$ROOT/scripts/agent-gate"
  STAGED_T41="$ROOT/scripts/lib-gate-staged.sh"
  COLD_T41="$ROOT/scripts/lib-gate-cold.sh"
fi
if [[ -s "$GATE_T41" ]]; then
  _t41_files=("$GATE_T41")
  for _t41_sf in "$(dirname "$GATE_T41")"/lib-gate-*.sh; do [[ -s "$_t41_sf" ]] && _t41_files+=("$_t41_sf"); done
  report "T41 gate die E-codes unique" 0 "$(grep -hoE 'die "GATE-E[0-9]+: ' "${_t41_files[@]}" | sort | uniq -d | wc -l | tr -d ' ')"
else
  echo "SKIP T41: agent-gate absent — 跳过码唯一性 golden case"
fi
}
section_T42() {
# ------------------------------------------------ T42 沟通先行门（v3.52.0，REQ-988/990/991）
new_repo
GATE42_SRC="$ROOT/resources/templates/agent-gate.sh"
NC42_SRC="$ROOT/resources/templates/new-change.sh"
if [[ -s "$GATE42_SRC" && -s "$NC42_SRC" ]]; then
  copy_gate_to scripts agent-gate
  cp "$NC42_SRC" scripts/new-change
  chmod +x scripts/new-change
  seed_project_masters
  seed_artifacts CHG-950 L1 claude/s-42
  rm docs/changes/CHG-950/00.5-communication.md
  out=$(scripts/agent-gate begin CHG-950 2>&1 || true)
  check_output "T42 begin refuses missing 00.5 (E03 names the artifact)" "missing required artifact: docs/changes/CHG-950/00.5-communication.md" "$out"
  printf '# 00.5\n## 用户整体确认记录\n' > docs/changes/CHG-950/00.5-communication.md
  out=$(scripts/agent-gate begin CHG-950 2>&1 || true)
  check_output "T42 begin refuses empty confirmation record" "GATE-E83" "$out"
  printf '# 00.5\n## 影响范围\ns\n## 风险\nr\n## 候选方案与取舍\no\n## 测试思路\nt\n## 用户整体确认记录\n- 确认状态：已整体确认\n' > docs/changes/CHG-950/00.5-communication.md
  scripts/agent-gate begin CHG-950 >/dev/null 2>&1
  report "T42 begin passes with confirmation marker" 0 $?
  seed_artifacts CHG-953 L1 claude/s-42
  rm docs/changes/CHG-953/00.5-communication.md
  AGENT_GUARD_ALLOW_UNCONFIRMED=1 scripts/agent-gate begin CHG-953 >/dev/null 2>&1
  report "T42 ALLOW_UNCONFIRMED is the explicit bypass" 0 $?
  seed_artifacts CHG-954 L0 claude/s-42
  printf -- '- **沟通确认**：未命中，不适用（文案级变更，无行为面）\n' > docs/changes/CHG-954/00.5-communication.md
  scripts/agent-gate begin CHG-954 >/dev/null 2>&1
  report "T42 L0 single-line declaration satisfies the gate" 0 $?
  seed_artifacts CHG-958 L1 claude/s-42
  printf -- '- **沟通确认**：未命中，不适用（文案级变更）\n' > docs/changes/CHG-958/00.5-communication.md
  out=$(scripts/agent-gate begin CHG-958 2>&1 || true)
  check_output "T42 L0-only declaration refused for L1 (F2)" "L0-exclusive" "$out"
  mkdir -p docs/changes/BATCH-99092501
  { printf '# intent\n'; printf '\n## CHG-951\n\n## 目录落位\n- **目录落位**：BATCH-YYYYMMDD（batch member）\n\n## 预期结果\n## 开放问题\n'; printf '\n## CHG-952\n\n## 目录落位\n- **目录落位**：BATCH-YYYYMMDD（batch member）\n\n## 预期结果\n## 开放问题\n'; } > docs/changes/BATCH-99092501/00-intent.md
  printf '{"change_id":"CHG-951","risk_level":"L1","spec_author":"a/x","implementation_owner":"i/x","test_owner":"t/x","review_owner":"r/x"}\n{"change_id":"CHG-952","risk_level":"L1","spec_author":"a/x","implementation_owner":"i/x","test_owner":"t/x","review_owner":"r/x"}\n' > docs/changes/BATCH-99092501/00-governance.json
  { printf '# spec\n\n## CHG-951\n\n- REQ-901: x\n'; printf '\n## CHG-952\n\n- REQ-902: x\n'; } > docs/changes/BATCH-99092501/01-spec.md
  { printf '# impact\n\n## CHG-951\n\n## 业务影响\n## 技术影响\n## 风险\n## 回滚策略\n延伸发现：未发现\n历史相似检索：未命中（x）\n'; printf '\n## CHG-952\n\n## 业务影响\n## 技术影响\n## 风险\n## 回滚策略\n延伸发现：未发现\n'; } > docs/changes/BATCH-99092501/02-code-impact-analysis.md
  { printf '# plan\n\n## CHG-951\n\n- DES-901: x\n## 技术选型\n备选: A vs B\n- **既有范式关系**：未命中（纯新增无同族实现）\n'; printf '\n## CHG-952\n\n- DES-902: x\n## 技术选型\n备选: A vs B\n'; } > docs/changes/BATCH-99092501/03-modification-plan.md
  { printf '# tasks\n\n## CHG-951\n\n- T-901: x（依赖: 无；里程碑: M1）\n- 评审输入: x\n'; printf '\n## CHG-952\n\n- T-902: x（依赖: 无；里程碑: M1）\n- 评审输入: x\n'; } > docs/changes/BATCH-99092501/03.5-tasks.md
  { printf '# tests\n\n## CHG-951\n\n- TC-901: x\n覆盖维度: 正常流\n- SC-901: x\n'; printf '\n## CHG-952\n\n- TC-902: x\n覆盖维度: 正常流\n- SC-902: x\n'; } > docs/changes/BATCH-99092501/04-test-scripts.md
  { printf '# comm\n\n## CHG-952\n\n## 影响范围\ns\n## 风险\nr\n## 候选方案与取舍\no\n## 测试思路\nt\n## 用户整体确认记录\n- 确认状态：已整体确认\n'; } > docs/changes/BATCH-99092501/00.5-communication.md
  out=$(scripts/agent-gate begin CHG-951 2>&1 || true)
  check_output "T42 batch member without own 00.5 anchor refused" "GATE-E83" "$out"
  scripts/agent-gate begin CHG-952 >/dev/null 2>&1
  report "T42 batch member with own anchor passes" 0 $?
  seed_entry_templates intent '' comm '<!-- 标记待追加 -->' '' '' ''
  scripts/new-change CHG-955 --legacy-layout --risk L1 >/dev/null 2>&1
  report "T42 wave1-only three files" 3 "$(ls docs/changes/CHG-955/*.md docs/changes/CHG-955/*.json 2>/dev/null | wc -l | tr -d ' ')"
  out=$(scripts/new-change CHG-955 --legacy-layout --risk L1 2>&1 || true)
  check_output "T42 re-entry refuses before confirmation (NC-E09)" "NC-E09" "$out"
  printf -- '- 确认状态：已整体确认\n' >> docs/changes/CHG-955/00.5-communication.md
  scripts/new-change CHG-955 --legacy-layout --risk L1 >/dev/null 2>&1
  report "T42 wave2 scaffolded after confirmation" 0 $?
  report "T42 full eight entry files" 8 "$(ls docs/changes/CHG-955/*.md docs/changes/CHG-955/*.json 2>/dev/null | wc -l | tr -d ' ')"
  scripts/new-change CHG-956 --legacy-layout --risk L1 --allow-unconfirmed >/dev/null 2>&1
  report "T42 allow-unconfirmed scaffolds all eight" 8 "$(ls docs/changes/CHG-956/*.md docs/changes/CHG-956/*.json 2>/dev/null | wc -l | tr -d ' ')"
  scripts/new-change CHG-957 --legacy-layout --risk L0 >/dev/null 2>&1
  printf -- '- **沟通确认**：未命中，不适用（文案级变更）\n' >> docs/changes/CHG-957/00.5-communication.md
  scripts/new-change CHG-957 --legacy-layout --risk L0 >/dev/null 2>&1
  report "T42 L0 declaration unblocks wave2" 8 "$(ls docs/changes/CHG-957/*.md docs/changes/CHG-957/*.json 2>/dev/null | wc -l | tr -d ' ')"
  scripts/new-change CHG-959 --legacy-layout --risk L1 >/dev/null 2>&1
  printf -- '- **沟通确认**：未命中，不适用（文案级变更）\n' >> docs/changes/CHG-959/00.5-communication.md
  out=$(scripts/new-change CHG-959 --legacy-layout --risk L1 2>&1 || true)
  check_output "T42 L1 declaration does not unblock wave2 (NC-E09)" "NC-E09" "$out"
  bash "$ROOT/resources/templates/stamp-provenance.sh" --all CHG-955 >/dev/null 2>&1
  grep -q '^<!-- provenance$' docs/changes/CHG-955/00.5-communication.md
  report "T42 stamp --all covers 00.5" 0 $?
  grep -q "用户整体确认记录" "$ROOT/resources/templates/entry/00.5-communication.md"
  report "T42 entry 00.5 template ships with confirmation anchor" 0 $?
  grep -q "00.5-communication.md" "$ROOT/scripts/bootstrap.sh"
  report "T42 bootstrap entry list carries 00.5" 0 $?
else
  echo "SKIP T42: agent-gate/new-change absent (bootstrap --guard 未安装) — 跳过沟通先行门 golden cases"
fi
}
section_T43() {
# ------------------------------------------------ T43 分阶段评审留痕（v3.53.0，REQ-993/994）
STD_T43="$ROOT/resources/DEVELOPMENT_STANDARDS.md"
AG_T43="$ROOT/resources/AGENTS.md"
if [[ -s "$STD_T43" ]]; then
  grep -q "分阶段评审留痕（v3.53.0，REQ-993）" "$STD_T43"
  report "T43 DS staged-review clause anchor" 0 $?
  grep -q "分阶段评审留痕核对" "$STD_T43"
  report "T43 DS stage-8 backfill-check row" 0 $?
  grep -q "缺陷轨机校点=绑定 CHG 的 begin" "$STD_T43"
  report "T43 bug-track machine checkpoint sentence (FU-902)" 0 $?
  grep -q '禁止"只做阶段 8 终审"的收敛执行' "$AG_T43"
  report "T43 AGENTS staged-review hard directive" 0 $?
  grep -q '分阶段评审\*\*：未命中，不适用' "$STD_T43"
  report "T43 L0/L1 merged-review declaration form" 0 $?
else
  echo "SKIP T43: DEVELOPMENT_STANDARDS.md absent — 跳过分阶段评审留痕 golden cases"
fi
}
section_T44() {
# ------------------------------------------------ T44 历史相似检索机校（v3.54.0，REQ-998）+ 补测（REQ-999）
GATE44_SRC="$ROOT/resources/templates/agent-gate.sh"
NC44_SRC="$ROOT/resources/templates/new-change.sh"
if [[ -s "$GATE44_SRC" ]]; then
  new_repo
  copy_gate_to scripts agent-gate
  cp "$NC44_SRC" scripts/new-change
  chmod +x scripts/new-change
  seed_entry_templates intent '' comm '' '' '' ''
  seed_project_masters
  # TC-1052: CHG 轨——02 无历史相似检索节且无未命中声明 → E84；有声明 → 过
  seed_artifacts CHG-970 L1 claude/s-44
  sed -i '' '/历史相似检索/d' docs/changes/CHG-970/02-code-impact-analysis.md 2>/dev/null || sed -i '/历史相似检索/d' docs/changes/CHG-970/02-code-impact-analysis.md
  out=$(AGENT_GUARD_STAGE_GATES=0 scripts/agent-gate begin CHG-970 2>&1 || true)
  check_output "T44 CHG track downgrades 02 missing 历史相似检索 (E84)" "$T3WARN E84:" "$out"
  printf '历史相似检索：未命中（根因关键词检索）\n' >> docs/changes/CHG-970/02-code-impact-analysis.md
  AGENT_GUARD_STAGE_GATES=0 scripts/agent-gate begin CHG-970 >/dev/null 2>&1
  report "T44 CHG track passes with declaration line" 0 $?
  # TC-1053: BUG 轨——01-diagnosis 缺历史相似检索 → E81
  mkdir -p docs/bugs/BUG-970
  for d6 in 01-diagnosis 02-impact 03-test-plan 04-matrix 05-config 06-tasks; do printf '# %s\n' "$d6" > "docs/bugs/BUG-970/$d6.md"; done
  printf '延伸发现：未发现\n' >> docs/bugs/BUG-970/01-diagnosis.md
  seed_artifacts CHG-971 L0 claude/s-44
  printf '{"change_id":"CHG-971","risk_level":"L0","spec_author":"a/x","implementation_owner":"i/x","test_owner":"t/x","review_owner":"r/x","bug_ref":"BUG-970"}\n' > docs/changes/CHG-971/00-governance.json
  out=$(scripts/agent-gate begin CHG-971 2>&1 || true)
  check_output "T44 BUG track refuses 01-diagnosis missing 历史相似检索 (E81)" "GATE-E81.*延伸发现" "$out"
  printf '历史相似检索：未命中（根因关键词检索）\n' >> docs/bugs/BUG-970/01-diagnosis.md
  scripts/agent-gate begin CHG-971 >/dev/null 2>&1
  report "T44 BUG track passes with declaration line" 0 $?
  # TC-1050: staged 豁免态——ALLOW_UNCONFIRMED 下 00.5 缺省不阻 complete 判定
  seed_artifacts CHG-972 L1 claude/s-44
  rm -rf docs/changes/CHG-970 docs/changes/CHG-971 docs/bugs   # staged 判 complete-any：清掉其他完整目录隔离本例
  rm docs/changes/CHG-972/00.5-communication.md   # 工作树缺（complete 检查扫工作树）
  printf '#!/usr/bin/env bash\n' > scripts/probe-972.sh   # staged 的 complete 检查只对 code 文件触发（code without docs）
  git add scripts/probe-972.sh >/dev/null 2>&1   # 只 staged code——seed 的 md 不入 index（否则 docs_changed=true 绕过 complete 分支）
  scripts/agent-gate --stage staged >/dev/null 2>&1
  report "T44 staged code-only with worktree-missing 00.5 is refused (no bypass)" 2 $?
  out=$(AGENT_GUARD_ALLOW_UNCONFIRMED=1 scripts/agent-gate --stage staged 2>&1 || true)
  report "T44 staged passes under ALLOW_UNCONFIRMED" 0 $?
  # TC-1051: 批次成员自锚点在、节内确认记录空 → E83
  rm -rf docs/changes/CHG-973 docs/changes/CHG-974   # seed 专用目录会抢 change_dir 解析（独立目录永远优先）——只留批次形态
  mkdir -p docs/changes/BATCH-990944
  for f in 00-intent.md 00-governance.json 00.5-communication.md 01-spec.md 02-code-impact-analysis.md 03-modification-plan.md 03.5-tasks.md 04-test-scripts.md; do : > "docs/changes/BATCH-990944/$f"; done
  for id in CHG-973 CHG-974; do seed_batch_member docs/changes/BATCH-990944 "$id"; done
  out=$(scripts/agent-gate begin CHG-973 2>&1 || true)
  check_output "T44 own anchor with empty confirmation refused (E83)" "GATE-E83" "$out"
  # TC-1055: confirm_ok 兄弟名单外溢负例（v3.54 收口）——兄弟有确认、本成员无 → wave2 仍拒
  scripts/new-change CHG-975 --legacy-layout --risk L1 >/dev/null 2>&1
  printf -- '- 确认状态：已整体确认\n' >> docs/changes/CHG-975/00.5-communication.md
  scripts/new-change CHG-975 --legacy-layout --risk L1 >/dev/null 2>&1
  report "T44 sibling-confirmed member scaffolds wave2" 8 "$(ls docs/changes/CHG-975/*.md docs/changes/CHG-975/*.json 2>/dev/null | wc -l | tr -d ' ')"
  scripts/new-change CHG-976 --legacy-layout --risk L1 >/dev/null 2>&1
  out=$(scripts/new-change CHG-976 --legacy-layout --risk L1 2>&1 || true)
  check_output "T44 no cross-member confirmation bleed (NC-E09)" "NC-E09" "$out"
  # TC-1056/1057: check-confirm 子命令 exit 协议（0/1/2）
  scripts/agent-gate check-confirm CHG-975 >/dev/null 2>&1
  report "T44 check-confirm exits 0 when confirmed" 0 $?
  scripts/agent-gate check-confirm CHG-976 >/dev/null 2>&1
  report "T44 check-confirm exits 1 when unconfirmed" 1 $?
  scripts/agent-gate check-confirm 2>/dev/null
  report "T44 check-confirm missing id exits 2 (non-die shape)" 2 $?
  # CHG-180 REQ-1813：confirmation_gate_reason 双名化（v5 / legacy / v5 锚点退化 fail-closed）
  # seed_entry_templates 只铺 legacy 九件，v5 脚手架要 01-brief/03-verify 等模板才不落 NC-E12。
  cp "$ROOT"/resources/templates/entry/* docs/templates/entry/ 2>/dev/null
  scripts/new-change CHG-916 --risk L1 >/dev/null 2>&1
  printf '## 影响范围\ns\n## 风险\nr\n## 候选方案与取舍\no\n## 测试思路\nt\n## 用户整体确认记录\n- 确认状态：已整体确认\n' >> docs/changes/CHG-916/01-brief.md
  out=$(scripts/agent-gate check-confirm CHG-916 2>&1); rc=$?
  report "T44 TC-1848 v5 check-confirm confirms without stderr noise" "0:0" "$rc:$(grep -ci 'No such file or directory' <<< "$out")"
  report "T44 TC-1848 no bare 00-intent.md read remains in confirmation_gate_reason" 0 \
    "$(sed -n '/^confirmation_gate_reason()/,/^}/p' "$ROOT/resources/templates/lib-gate-docs.sh" | grep -c '"\$d/00-intent\.md"')"
  scripts/new-change CHG-917 --legacy-layout --risk L1 >/dev/null 2>&1
  printf -- '- 确认状态：已整体确认\n' >> docs/changes/CHG-917/00.5-communication.md
  scripts/agent-gate check-confirm CHG-917 >/dev/null 2>&1; report "T44 TC-1849 legacy check-confirm still confirms" 0 $?
  report "T44 TC-1849 legacy dp resolves 00-intent.md" "docs/changes/CHG-917/00-intent.md" \
    "$(bash -c '. scripts/lib-gate-docs.sh; dp docs/changes/CHG-917 00-intent.md')"
  scripts/new-change CHG-919 --risk L1 >/dev/null 2>&1
  printf '## 影响范围\ns\n## 风险\nr\n## 候选方案与取舍\no\n## 测试思路\nt\n## 用户整体确认记录\n- 确认状态：已整体确认\n## CHG-919\n## 影响范围\ns\n## 风险\nr\n## 候选方案与取舍\no\n## 测试思路\nt\n' >> docs/changes/CHG-919/01-brief.md
  out=$(scripts/agent-gate check-confirm CHG-919 2>&1); rc=$?
  report "T44 TC-1850 v5 anchor narrowing refuses and the message names the resolved piece only" "1:0:0" \
    "$rc:$(grep -c '00-intent' <<< "$out"):$(grep -cE '(^|[^0-9.-])00\.5([^0-9.]|$)' <<< "$out")"
else
  echo "SKIP T44: agent-gate absent — 跳过历史相似检索机校 golden cases"
fi
}
section_T46() {
# ------------------------------------------------ T46 07 署名/溯源机校（v3.56.0，REQ-1005）
GATE46_SRC="$ROOT/resources/templates/agent-gate.sh"
if [[ -s "$GATE46_SRC" ]]; then
  new_repo
  copy_gate_to scripts agent-gate
  seed_project_masters
  # TC-1061: 07 含签名行+task- id → stop 过（顺序：先 begin——09 落盘即闭合 E72）
  seed_begin CHG-980 L1 claude/s-46
  report "T46 fixture begins clean" 0 $?
  printf '## CHG-980 评审\n\n- 评审主体：agent-platform / llm-model / task-ses_0000000000fixture00000000\n- 结论：APPROVE\n- **发现处置**：未命中，不适用（T46 署名夹具，无发现）\n' > docs/changes/CHG-980/07-review-report.md
  printf '# coding\n实现记录\n' > docs/changes/CHG-980/04.5-coding-record.md
  printf '# results\nTests run: 1, Failures: 0\n' > docs/changes/CHG-980/05-test-results.md
  printf '# deploy\n未命中，不适用\n' > docs/changes/CHG-980/06.5-deployment-config.md
  printf '# delivery\n\n### 遗留\n- FU-980：T46 夹具（无实际遗留项，占位满足 E46 形态）\n' > docs/changes/CHG-980/06-delivery-summary.md
  printf '# changelog\n\n## CHG-980\n#### 项目总册回填清单\n- [x] P00 未命中（T46 夹具）\n- [x] P01 未命中（T46 夹具）\n- [x] P02 未命中（T46 夹具）\n- [x] P03 未命中（T46 夹具）\n- [x] P04 未命中（T46 夹具）\n- [x] P05 未命中（T46 夹具）\n- [x] P06 未命中（T46 夹具）\n- [x] P07 未命中（T46 夹具）\n- [x] P08 未命中（T46 夹具）\n- [x] P09 未命中（T46 夹具）\n- [x] P10 已回填（T46 夹具行）\n- [x] P11 已回填（T46 夹具行）\n- [x] P12 已回填（T46 夹具行）\n#### 执行记录（ReAct）\nObservation\n' > docs/changes/CHG-980/09-changelog.md
  printf '#!/usr/bin/env bash\n' > scripts/probe-980.sh   # stop 的 working_code_changed 前提
  bash "$ROOT/resources/templates/stamp-provenance.sh" --all CHG-980 >/dev/null 2>&1   # E19 溯源章
  scripts/agent-gate --stage stop >/dev/null 2>&1
  report "T46 stop passes with signature+task id" 0 $?
  # TC-1062: 签名缺 task- id → E85 拒
  sed -i '' 's|task-ses_0000000000fixture00000000|self-reviewed|' docs/changes/CHG-980/07-review-report.md 2>/dev/null || sed -i 's|task-ses_0000000000fixture00000000|self-reviewed|' docs/changes/CHG-980/07-review-report.md
  out=$(scripts/agent-gate --stage stop 2>&1 || true)
  check_output "T46 stop refuses 07 without traceable task id (E85)" "GATE-E85" "$out"
else
  echo "SKIP T46: agent-gate absent — 跳过 07 署名机校 golden cases"
fi
}
section_T47() {
# ------------------------------------------------ T47 目录落位声明+E83 五要素（v3.60.0，REQ-1009）
GATE47_SRC="$ROOT/resources/templates/agent-gate.sh"
if [[ -s "$GATE47_SRC" ]]; then
  new_repo
  copy_gate_to scripts agent-gate
  seed_project_masters
  unset AGENT_GUARD_ALLOW_INDEPENDENT
  seed_artifacts CHG-990 L1 claude/s-47
  sed -i '' '/目录落位/d' docs/changes/CHG-990/00-intent.md 2>/dev/null || sed -i '/目录落位/d' docs/changes/CHG-990/00-intent.md
  out=$(scripts/agent-gate begin CHG-990 2>&1 || true)
  check_output "T47 begin refuses missing placement declaration (E86)" "GATE-E86" "$out"
  # TC-1064: begin 拒——L2 声明 BATCH（风险级一致性）
  seed_begin CHG-991 L2 claude/s-47 tester reviewer
  sed -i '' 's/独立目录（single low-risk fixture）/BATCH-YYYYMMDD（wrong for L2）/' docs/changes/CHG-991/00-intent.md 2>/dev/null || sed -i 's/独立目录（single low-risk fixture）/BATCH-YYYYMMDD（wrong for L2）/' docs/changes/CHG-991/00-intent.md
  out=$(scripts/agent-gate begin CHG-991 2>&1 || true)
  check_output "T47 begin refuses L2 declaring BATCH placement (E86)" "GATE-E86" "$out"
  # TC-1065: begin 拒——非 L0 00.5 缺「风险」锚点（E83 五要素扩展）
  # v3.62.2: E86 先于 E83 落 die（声明级反向分支），为保 E83 为决定性失败，
  # 该用例临时前缀豁免（主题=E83，非落位）。
  seed_artifacts CHG-992 L1 claude/s-47
  sed -i '' '/^## 风险$/,/^risk: r$/d' docs/changes/CHG-992/00.5-communication.md 2>/dev/null || sed -i '/^## 风险$/,/^risk: r$/d' docs/changes/CHG-992/00.5-communication.md
  out=$(AGENT_GUARD_ALLOW_INDEPENDENT=1 scripts/agent-gate begin CHG-992 2>&1 || true)
  check_output "T47 begin refuses 00.5 missing risk anchor (E83 five-element)" "GATE-E83.*风险" "$out"
  # TC-1066: 正例回归——L2 声明独立 + 五锚点齐 → begin 绿
  seed_begin CHG-993 L2 claude/s-47 tester reviewer
  scripts/agent-gate begin CHG-993 >/dev/null 2>&1
  report "T47 L2 declaring independent placement with full anchors begins" 0 $?
  # TC-1067 (v3.61.0 FU-912): begin 拒——批成员缺自锚段回落整文件=兄弟声明可替过（fail-open），
  # 现收紧 fail-closed；00.5 锚段在位使 E83 放行，E86 成唯一决定性失败
  seed_batch_artifacts BATCH-20260101 CHG-994:L0 CHG-995:L0
  sed -i '' '/^## CHG-995$/d' docs/changes/BATCH-20260101/00-intent.md 2>/dev/null || sed -i '/^## CHG-995$/d' docs/changes/BATCH-20260101/00-intent.md
  out=$(scripts/agent-gate begin CHG-995 2>&1 || true)
  check_output "T47 begin refuses batch member without own anchor section (E86 fail-closed)" "GATE-E86.*missing anchor section" "$out"
  report "T47 batch member with own anchor still begins (no spillover to sibling)" 0 $?
  scripts/agent-gate begin CHG-994 >/dev/null 2>&1
  # TC-1068 (v3.61.0): 正例回归——独立目录单成员无自锚段 → 整文件回落保留（防过收紧）
  # v3.62.2 (CHG-082): L0/L1 独立目录已非法（首个即建），回落语义的载体改用
  # L2 独立目录——E86 不涉 L2，回落正例语义原样保留。
  seed_begin CHG-996 L2 claude/s-47 tester reviewer
  scripts/agent-gate begin CHG-996 >/dev/null 2>&1
  report "T47 independent single-member change without anchor section falls back (v3.61.0 keeps fallback)" 0 $?
  # TC-1084 (v3.62.2, CHG-082 REQ-1028): E86 反向——无批 + 当日首个 L0/L1 声明独立 → begin 拒
  seed_artifacts CHG-997 L1 claude/s-47
  out=$(scripts/agent-gate begin CHG-997 2>&1 || true)
  check_output "T47 begin refuses first-of-day L0/L1 declaring independent placement (E86 reverse)" "GATE-E86.*first L0/L1 change of the day creates the day batch" "$out"
  # TC-1086 (v3.62.2): escape 两向通用——反向显式豁免后 begin 绿
  AGENT_GUARD_ALLOW_INDEPENDENT=1 scripts/agent-gate begin CHG-997 >/dev/null 2>&1
  report "T47 escape admits a first-of-day L0/L1 independent change (explicit bypass)" 0 $?
  # TC-1085 (v3.62.2): E86 正向声明级——同日批目录已存在 + L1 声明独立 → begin 拒
  # （E86 措辞而非 E73：声明级校验在 validate_governance_state，先于 E73 的目录实况拦截）
  mkdir -p "docs/changes/BATCH-$(date -u +%Y%m%d)"
  seed_artifacts CHG-998 L1 claude/s-47
  out=$(scripts/agent-gate begin CHG-998 2>&1 || true)
  check_output "T47 begin refuses L0/L1 declaring independent while same-day batch exists (E86 forward)" "GATE-E86.*same-day L0/L1 changes must join the batch" "$out"
else
  echo "SKIP T47: agent-gate absent — 跳过落位声明 golden cases"
fi
}
section_T48() {
report "T48 TC-1073 SKILL version line bumped" 1 "$(grep -cF "version: $CURRENT_VERSION" "$ROOT/SKILL.md")"
report "T48 TC-1073 SKILL carries current version in 3 carriers (P1-3 slimmed)" 3 "$(grep -cF "v$CURRENT_VERSION" "$ROOT/SKILL.md")"
report "T48 TC-1073 DS footer carries the current version" 1 "$(grep -cF "规范版本：v$CURRENT_VERSION" "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
report "T48 TC-1073 AGENTS footer carries the current version" 1 "$(grep -cF "当前对应规范版本：v$CURRENT_VERSION" "$ROOT/resources/AGENTS.md")"
report "T48 TC-1073 CHANGELOG v3.70.0 row exists (superseded by current top)" 1 "$(cat "$ROOT/resources/STANDARDS_CHANGELOG.md" "$ROOT/archive/STANDARDS_CHANGELOG_ARCHIVE.md" | grep -c '^| v3.70.0 ')"
report "T48 TC-1073 DS §1.1 first-of-day creates batch" 2 "$(grep -cF '当天 L0/L1 变更/缺陷首个即建' "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
report "T48 TC-1073 DS wording spots updated" 3 "$(grep -cF '首个即建' "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
report "T48 TC-1073 AGENTS gate section wording updated" 1 "$(grep -cF '当天 L0/L1 变更/缺陷首个即建' "$ROOT/resources/AGENTS.md")"
report "T48 TC-1073 README (en) wording updated" 1 "$(grep -cF 'first L0/L1** change (or defect) of the day creates' "$ROOT/README.md")"
report "T48 TC-1073 README (zh) wording updated" 1 "$(grep -cF '当天**首个 L0/L1** 变更/缺陷**即建**' "$ROOT/README.zh-CN.md")"
report "T48 TC-1073 entry template wording updated" 1 "$(grep -cF '当天首个 L0/L1 即入批' "$ROOT/resources/templates/entry/00-intent.md")"
report "T48 TC-1073 old same-day-many trigger gone from DS" 0 "$(grep -c '同一天\*\*多个\*\*.*默认共用' "$ROOT/resources/DEVELOPMENT_STANDARDS.md")"
report "T48 TC-1073 old same-day-many trigger gone from AGENTS" 0 "$(grep -c '同一天多个 L0/L1 默认共落' "$ROOT/resources/AGENTS.md")"
report "T48 TC-1073 README version strings bumped" 8 "$(grep -c 'v3.67.0' "$ROOT/README.md" "$ROOT/README.zh-CN.md" | awk -F: '{s+=$NF}END{print s}')"
new_repo
seed_artifacts CHG-1701 L2 author/a-1
printf '# 06.5\n<!-- provenance\nchange: CHG-1701\n-->\n' > docs/changes/CHG-1701/06.5-deployment-config.md
printf '# 03.5\n- **变更上下文**：x\n' > docs/changes/CHG-1701/03.5-tasks.md
printf '# 09\n' > docs/changes/CHG-1701/09-changelog.md
out=$(scripts/agent-gate fix CHG-1701 --dry-run --json 2>&1); rc=$?
report "T48 CHG-170 fix --dry-run --json exits 0" 0 "$rc"
check_output "T48 CHG-170 fix --dry-run reports dry_run:true and applied:0" '"dry_run":true,"applied":0' "$out"
check_output "T48 CHG-170 fix --dry-run plans deploy_miss and dispatch_labels" 'deploy_miss.*dispatch_labels' "$out"
report "T48 CHG-170 fix --dry-run leaves 06.5 untouched" 0 "$(grep -c '未命中' docs/changes/CHG-1701/06.5-deployment-config.md || true)"
out=$(scripts/agent-gate fix CHG-1701 --json 2>&1); rc=$?
report "T48 CHG-170 fix applies updates cleanly" 0 "$rc"
report "T48 CHG-170 fix populates 06.5 and 03.5" 2 "$(( $(grep -c '未命中' docs/changes/CHG-1701/06.5-deployment-config.md || true) + $(grep -c '^- 项目背景：' docs/changes/CHG-1701/03.5-tasks.md || true) ))"
out=$(scripts/agent-gate fix CHG-1701 --only deploy_miss --json 2>&1)
check_output "T48 CHG-170 fix --only deploy_miss is idempotent" '"applied":0' "$out"
out=$(scripts/agent-gate fix CHG-1701 --only invalid_rule 2>&1); rc=$?
report "T48 CHG-170 fix --only invalid exits 2" 2 "$rc"
printf 'CFG-001: real production port = 8443\n' > docs/changes/CHG-1701/06.5-deployment-config.md
out=$(scripts/agent-gate fix CHG-1701 --only deploy_miss --json 2>&1)
report "T48 CHG-170 fix skips non-empty 06.5" 0 "$(grep -c '未命中' docs/changes/CHG-1701/06.5-deployment-config.md || true)"
hint_e17=$(bash -c '. scripts/lib-gate-staged.sh; gate_hint GATE-E17')
check_output "T48 CHG-170 gate_hint E17 suggests agent-gate fix" 'agent-gate fix' "$hint_e17"
hint_e150=$(bash -c '. scripts/lib-gate-staged.sh; gate_hint GATE-E150')
check_output "T48 CHG-170 gate_hint E150 carries expected" 'expected:' "$hint_e150"
check_output "T48 CHG-170 gate_hint E150 carries fix" 'fix:' "$hint_e150"
printf 'governance_profile: solo-fast\nprofile:\n  schema_version: 1\n  language: python\n' > .agent-governance.yml
out=$(scripts/agent-gate status --json 2>&1)
check_output "T48 CHG-170 solo-fast resolves advisory mode" '"enforcement_mode":"advisory","profile":"solo-fast"' "$out"
mkdir -p src
_t48_sec="AKIAIOSFODNN7""EXAMPLEKEY"
printf 'AWS_SECRET_KEY = "%s"\n' "$_t48_sec" > src/leak.py
git add src/leak.py
rc=0
out=$(scripts/agent-gate --stage pre-commit 2>&1) || rc=$?
report "T48 CHG-170 GATE-E164 still blocks under solo-fast" 2 "$rc"
git reset -q HEAD src/leak.py && rm -f src/leak.py
printf 'governance_profile: solo-fast\nenforcement:\n  mode: strict\n' > .agent-governance.yml
out=$(scripts/agent-gate status --json 2>&1)
check_output "T48 CHG-170 explicit enforcement.mode overrides profile" '"enforcement_mode":"strict","profile":"solo-fast"' "$out"
printf 'governance_profile: bogus_mode\n' > .agent-governance.yml
out=$(scripts/agent-gate status 2>&1)
check_output "T48 CHG-170 invalid profile warns" 'WARN invalid profile' "$out"
check_output "T48 CHG-170 invalid profile falls back to strict" 'enforcement_mode=strict' "$out"
mkdir -p docs/changes/CHG-1710 .agent-state
printf '# CHG-1710\n## 变更定位卡\n- 价值与目标判据：<待填>\n' > docs/changes/CHG-1710/00-intent.md
printf 'TC-1\n' > docs/changes/CHG-1710/04-test-scripts.md
out=$(bash -c 'friction_append() { printf "%s\t%s\t%s\n" "$1" "$2" "$3" >> .agent-state/gate-friction.tsv; }; . scripts/lib-gate-docs.sh; . scripts/lib-gate-cold.sh; repo_root="$PWD"; _cold_hol_g1 docs/changes/CHG-1710 CHG-1710 L2 0' 2>&1); rc=$?
report "T48 P1-4 value-gate missing/placeholder is advisory rc0" 0 "$rc"
check_output "T48 P1-4 value-gate emits ADVISORY" 'ADVISORY \[value-gate\]' "$out"
report "T48 P1-4 logs VALUE-GATE to gate-friction.tsv" 1 "$(grep -c '^VALUE-GATE' .agent-state/gate-friction.tsv || true)"
printf '%s\n' '# CHG-1710' '## 变更定位卡' '- 价值与目标判据：reduce latency 50%' '- 为什么现在做：blocking P1' '- 替代或不做（No-op）评估：kept manual' > docs/changes/CHG-1710/00-intent.md
out=$(bash -c 'friction_append() { :; }; . scripts/lib-gate-docs.sh; . scripts/lib-gate-cold.sh; repo_root="$PWD"; _cold_hol_g1 docs/changes/CHG-1710 CHG-1710 L2 0' 2>&1)
report "T48 P1-4 filled value-gate emits no ADVISORY" 0 "$(grep -c 'ADVISORY \[value-gate\]' <<< "$out" || true)"
printf '%s\n' '| 任务 | 类型 | 依赖 | 里程碑 | 状态 | 预估(h) | 实耗(h) |' '|---|---|---|---|---|---|---|' '| T-1 | BE | 无 | M1 | 已完成 | 2 | 3 |' '| T-2 | BE | T-1 | M1 | 待办 | 4 | 6 |' > docs/changes/CHG-1710/03.5-tasks.md
out=$(scripts/agent-gate plan-check CHG-1710 --json 2>&1); rc=$?
report "T48 P1-5 plan-check valid DAG exits 0" 0 "$rc"
check_output "T48 P1-5 plan-check computes critical_path bottleneck and avg_est_ratio" '"critical_path":\["T-1","T-2"\],"bottleneck":"T-2","avg_est_ratio":1\.50' "$out"
printf '%s\n' '| 任务 | 依赖 |' '|---|---|' '| T-1 | 无 |' '| T-2 | T-1 |' > docs/changes/CHG-1710/t_noest.md
out=$(scripts/agent-gate plan-check docs/changes/CHG-1710/t_noest.md --json 2>&1)
check_output "T48 P1-5 plan-check sets avg_est_ratio null without actual_h" '"avg_est_ratio":null' "$out"
printf '%s\n' '| 任务 | 依赖 |' '|---|---|' '| T-1 | T-2 |' '| T-2 | T-1 |' > docs/changes/CHG-1710/t_cyc.md
scripts/agent-gate plan-check docs/changes/CHG-1710/t_cyc.md >/dev/null 2>&1; report "T48 P1-5 plan-check rejects cycle (rc1)" 1 $?
printf '%s\n' '| 任务 | 依赖 |' '|---|---|' '| T-1 | T-99 |' > docs/changes/CHG-1710/t_unk.md
scripts/agent-gate plan-check docs/changes/CHG-1710/t_unk.md >/dev/null 2>&1; _r1=$?; scripts/agent-gate plan-check CHG-NONEXISTENT >/dev/null 2>&1; _r2=$?
report "T48 P1-5 plan-check rejects unknown dep (rc1) & missing arg (rc2)" 1 "$([[ "$_r1" -eq 1 && "$_r2" -eq 2 ]] && echo 1 || echo 0)"
out=$(scripts/agent-gate policy --check 2>&1); report "T48 P2-1 policy --check exits 0" 0 $?
out=$(scripts/agent-gate policy --json 2>&1)
check_output "T48 P2-1 policy --json counts 12 families and 10 core env" '"families":12,"total_codes":162,"core_env_vars":10' "$out"
out=$(scripts/agent-gate policy --code GATE-E17 2>&1)
check_output "T48 P2-1 policy --code E17 shows family and fix" 'family: spec-design' "$out"
check_output "T48 P2-1 policy --code E17 mentions agent-gate fix" 'agent-gate fix' "$out"
scripts/agent-gate policy --family invalid_fam >/dev/null 2>&1; report "T48 P2-1 policy --family invalid exits 2" 2 $?
printf 'code\tfamily\tseverity\tmin_risk\tevidence\texemption\texpected\tallowed\tfix\tref\nGATE-E17\tspec-design\tgate\tall\tev\tnone\ta\tb\tc\td\nGATE-E17\tspec-design\tgate\tall\tev\tnone\ta\tb\tc\td\n' > docs/changes/CHG-1710/bad_pol.tsv
scripts/agent-gate policy --check --file docs/changes/CHG-1710/bad_pol.tsv >/dev/null 2>&1
report "T48 P2-1 policy --check rejects duplicate code (rc1)" 1 $?
printf 'overrides:\n  review_round_limit: 5\n' > .agent-governance.yml
report "T48 P2-1 overrides.review_round_limit resolves from yaml" 5 "$(bash -c '. scripts/lib-gov-paths.sh; . scripts/lib-gate-staged.sh; review_round_limit')"
report "T48 P2-1 env overrides yaml review_round_limit" 7 "$(AGENT_GUARD_REVIEW_ROUND_LIMIT=7 bash -c '. scripts/lib-gov-paths.sh; . scripts/lib-gate-staged.sh; review_round_limit')"
mkdir -p docs/changes/CHG-1722
printf '%s\n' '---' 'change_id: CHG-1722' 'risk_level: L2' 'ui_change: true' 'chain_change: true' 'status: active' '---' '# 01-spec' > docs/changes/CHG-1722/01-spec.md
report "T48 P2-2 frontmatter ui_change true" 0 "$(bash -c '. scripts/lib-json.sh; . scripts/lib-gate-staged.sh; ui_change_true docs/changes/CHG-1722/01-spec.md' && echo 0 || echo 1)"
report "T48 P2-2 frontmatter spec_decl chain_change" "true" "$(bash -c '. scripts/lib-json.sh; . scripts/lib-gate-staged.sh; spec_decl docs/changes/CHG-1722/01-spec.md chain_change')"
printf '%s\n' '---' 'ui_change: false' '---' '- **ui_change**: true' > docs/changes/CHG-1722/01-spec.md
report "T48 P2-2 frontmatter ui_change false overrides bullet" 1 "$(bash -c '. scripts/lib-json.sh; . scripts/lib-gate-staged.sh; ui_change_true docs/changes/CHG-1722/01-spec.md' && echo 0 || echo 1)"
printf '%s\n' '| REQ | DES | TASK | TC | 验证状态 | 行为类 |' '|---|---|---|---|---|---|' '| `REQ-1722` | `DES-1722` | `T2` | `TC-1722` | ✅ 已验证 | false |' > docs/changes/CHG-1722/01.5-rtvm-matrix.md
scripts/agent-gate rtvm import CHG-1722 >/dev/null 2>&1; report "T48 P2-2 rtvm import exits 0" 0 $?
scripts/agent-gate rtvm check CHG-1722 >/dev/null 2>&1; report "T48 P2-2 rtvm check exits 0" 0 $?
check_output "T48 P2-2 rtvm stats reports 1.00 rate" '"unparsed":0,"tc_parse_rate":1\.00' "$(scripts/agent-gate rtvm stats CHG-1722 --json 2>&1)"
check_output "T48 P2-2 rtvm render outputs md table" '\| `REQ-1722` \| `DES-1722` \| `T2` \| `TC-1722` \| ✅ 已验证 \|' "$(scripts/agent-gate rtvm render CHG-1722 2>&1)"
rm -f docs/changes/CHG-1722/01.5-rtvm-matrix.md
report "T48 P2-2 rtvm_has reads rtvm.json" 0 "$(bash -c '. scripts/lib-json.sh; . scripts/lib-gate-staged.sh; rtvm_has docs/changes/CHG-1722/01.5-rtvm-matrix.md TC' && echo 0 || echo 1)"
printf '{"schema_version":1,"change_id":"CHG-1722","rows":[\n  {"req":"BAD","des":"D1","task":"T1","tc":"TC-1","status":"verified"}\n]}\n' > docs/changes/CHG-1722/rtvm.json
out=$(scripts/agent-gate rtvm check CHG-1722 2>&1); rc=$?
report "T48 P2-2 rtvm check rejects malformed row (rc1)" 1 "$rc"
check_output "T48 P2-2 rtvm check names bad line" 'ERR[[:space:]]+2' "$out"
scripts/agent-gate rtvm bogus CHG-1722 >/dev/null 2>&1; report "T48 P2-2 rtvm unknown subcommand exits 2" 2 $?
# ---- CHG-178 (v5.0.1): v5 gate parity / telemetry / scaffolder / static_checks regressions ----
new_repo
mkdir -p docs/templates/entry; cp "$ROOT"/resources/templates/entry/* docs/templates/entry/ 2>/dev/null
_g178() { bash -c "change_root=docs/changes; is_code_path() { return 0; }; die() { printf '%s\\n' \"\$*\" >&2; exit 1; }; active_change_quiet() { tr -d '[:space:]' < \"\$(git rev-parse --git-path agent-governance/active-change)\" 2>/dev/null; }; repo_root=\"\$(git rev-parse --show-toplevel)\"; . scripts/lib-json.sh; . scripts/lib-gov-paths.sh; . scripts/lib-gate-staged.sh; $1" 2>&1; }
mkdir -p docs/changes/CHG-1781
printf '# brief\n' > docs/changes/CHG-1781/01-brief.md; printf '{"change_id":"CHG-1781","risk_level":"L2","standards_version_at_begin":"5.0.0"}\n' > docs/changes/CHG-1781/00-governance.json
printf '# verify\n' > docs/changes/CHG-1781/03-verify.md; printf '# delivery\n' > docs/changes/CHG-1781/05-delivery.md
check_output "T48 TC-1781 v5 L2 without a review artifact is blocked (E49)" 'GATE-E49' "$(_g178 'validate_delivery_shape_front CHG-1781')"
printf '# review\n' > docs/changes/CHG-1781/04-review.md
check_output "T48 TC-1782 v5 L2 with an unsigned review artifact is blocked (E85)" 'GATE-E85' "$(_g178 'validate_delivery_shape_front CHG-1781')"
printf '# review\nopencode / minimax-m4 / ses-1782abc\n' > docs/changes/CHG-1781/04-review.md
_g178 'validate_delivery_shape_front CHG-1781' >/dev/null 2>&1; report "T48 TC-1782 v5 L2 with a signed review artifact passes the front face" 0 $?
printf '{"change_id":"CHG-1781","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > docs/changes/CHG-1781/00-governance.json
printf '## 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=0\n\x60\x60\x60\n' >> docs/changes/CHG-1781/03-verify.md
_g178 'validate_delivery_shape_front CHG-1781' >/dev/null 2>&1; report "T48 TC-1782 v5 L1 passes front face (no review required)" 0 $?
out=$(bash "$ROOT/resources/templates/new-change.sh" CHG-1783 --risk L2 --v5 --legacy-layout 2>&1); rc=$?
report "T48 TC-1783 --v5 with --legacy-layout exits 2 (mutually exclusive)" 2 "$rc"
check_output "T48 TC-1783 the refusal names NC-E03" 'NC-E03' "$out"
report "T48 TC-1783 the refused combination leaves no change dir" 0 "$(ls -d docs/changes/CHG-1783 2>/dev/null | wc -l | tr -d ' ')"
mkdir -p docs/changes/CHG-1784
printf '{"change_id":"CHG-1784","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > docs/changes/CHG-1784/00-governance.json
mkdir -p "$(git rev-parse --git-path agent-governance)"
printf 'CHG-1784\n' > "$(git rev-parse --git-path agent-governance/active-change)"
printf 'x\n' > src/f178.py; git add src/f178.py
out=$(bash -x "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1)
report "T48 TC-1784 staged runs each of the 3 guards exactly once" 3 "$(( $(grep -c '^+ run_static_checks' <<< "$out") + $(grep -c '^+ check_closed_chg_lock' <<< "$out") + $(grep -c '^+ check_staged_diff_guard' <<< "$out") ))"
printf 'x\n' > src/del178.py; git add src/del178.py; git -c user.email=t@t -c user.name=t commit -qm del178 >/dev/null 2>&1; git rm -q src/del178.py
printf 'static_checks:\n  timeout_sec: 5\n  commands:\n    - name: t\n      cmd: "touch ran178.txt; exit 7"\n' > .agent-governance.yml
check_output "T48 TC-1785 pure-deletion staged commit still runs static_checks" 'GATE-E64' "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1)"
report "T48 TC-1785 static_checks really executed on the deletion-only commit" 1 "$(ls ran178.txt 2>/dev/null | wc -l | tr -d ' ')"; mkdir -p docs/changes/CHG-1785d && printf 'x\n' > docs/changes/CHG-1785d/00-intent.md && git add docs/changes/CHG-1785d && git -c user.email=t@t -c user.name=t commit -qm c1785d >/dev/null 2>&1 && git rm -q -r docs/changes/CHG-1785d && report "T48 TC-1785 staged deletion of a committed change dir is not blocked (F-35)" 0 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged >/dev/null 2>&1; echo $?)"
printf 'static_checks:\n  timeout_sec: 5\n  commands:\n    - name: t\n      cmd: "echo BOOM_\x27\x27MARKER; exit 3"\n' > .agent-governance.yml
check_output "T48 TC-1785 static_checks failure echoes command output" 'BOOM_MARKER' "$(_g178 'run_static_checks')"
printf 'static_checks:\n  on_staged: false\n  commands:\n    - name: t\n      cmd: "true"\n' > .agent-governance.yml
check_output "T48 TC-1786 on_staged:false rejected (fail-closed)" 'on_staged=.false. is not supported' "$(_g178 'run_static_checks')"
printf 'static_checks:\n  commands:\n    - name: t\n      cmd: "echo a#b > out178.txt"\n' > .agent-governance.yml
_g178 'run_static_checks' >/dev/null 2>&1
report "T48 TC-1786 quoted # inside cmd not truncated" 1 "$(grep -c 'a#b' out178.txt 2>/dev/null || echo 0)"
printf 'static_checks:\n  on_staged: "false"\n  commands:\n    - name: t\n      cmd: "true"\n' > .agent-governance.yml
check_output "T48 TC-1786 quoted on_staged:\"false\" also rejected" 'on_staged=.false. is not supported' "$(_g178 'run_static_checks')"
printf 'static_checks:\n  on_staged:\n  commands:\n    - name: t\n      cmd: "true"\n' > .agent-governance.yml
check_output "T48 TC-1786 empty on_staged value rejected (fail-closed)" 'on_staged=.__EMPTY__. is not supported' "$(_g178 'run_static_checks')"
printf 'static_checks:\n  commands:\n    - name: t\n      cmd: "echo on_staged: false"\n' > .agent-governance.yml
_g178 'run_static_checks' >/dev/null 2>&1; report "T48 TC-1786 on_staged literal inside a cmd value is not a key" 0 $?
printf 'static_checks:\n  commands:\n    - name: t\n      on_staged: false\n      cmd: "true"\n' > .agent-governance.yml
_g178 'run_static_checks' >/dev/null 2>&1; report "T48 TC-1786 per-command on_staged:false is not a block key" 0 $?
printf 'static_checks:\n  commands:\n    - name: t\n      cmd: "true"\n  on_staged: false\n' > .agent-governance.yml
check_output "T48 TC-1786 block-level on_staged after a list item still rejected" 'on_staged=.false. is not supported' "$(_g178 'run_static_checks')"
printf 'static_checks:\n  commands:\n    - name: t\n      cmd: echo "a # b" > out178b.txt\n' > .agent-governance.yml
_g178 'run_static_checks' >/dev/null 2>&1
report "T48 TC-1786 unquoted cmd keeps a quoted # argument" 1 "$(grep -c 'a # b' out178b.txt 2>/dev/null || echo 0)"
out=$(AGENT_GUARD_FORCE_BASH=1 scripts/agent-gate metrics --summary --json 2>&1)
report "T48 TC-1787 metrics bash path free of awk newline error" 0 "$(grep -c 'newline in string' <<< "$out")"
check_output "T48 TC-1787 metrics json carries 4 numeric-or-null ratios" '"doc_overhead_ratio":(null|[0-9.]+),"engineering_finding_ratio":(null|[0-9.]+),"behavior_tc_ratio":(null|[0-9.]+),"escaped_defect_to_rule_rate":(null|[0-9.]+)' "$out"
report "T48 TC-1788 md report names all 4 budget ratios" 4 "$(grep -oE 'doc_overhead_ratio|engineering_finding_ratio|behavior_tc_ratio|escaped_defect_to_rule_rate' <<< "$(scripts/agent-gate metrics --summary --report md 2>&1)" | sort -u | wc -l | tr -d ' ')"
report "T48 TC-1788 html report names all 4 budget ratios" 4 "$(grep -oE 'doc_overhead_ratio|engineering_finding_ratio|behavior_tc_ratio|escaped_defect_to_rule_rate' <<< "$(scripts/agent-gate metrics --summary --report html 2>&1)" | sort -u | wc -l | tr -d ' ')"
mkdir -p .agent-state; printf '{"change":"CHG-OTHER","sharded_review":true}\n' > .agent-state/review-plan.json
out=$(_g178 'check_staged_diff_guard "$(for i in $(seq 16); do echo f$i.py; done)"')
check_output "T48 TC-1789 foreign review-plan does not satisfy E142" 'GATE-E142' "$out"
check_output "T48 TC-1789 E142 message names CHG binding + python3 need" 'bound to THIS change.*python3' "$out"
check_output "T48 TC-1789 no-python plan declares sharded_review:false" '"sharded_review":false' "$(_g178 'has_real_python3() { return 1; }; review_plan_json CHG-1789')"
_loc=$(git diff --cached --numstat 2>/dev/null | awk '$1~/^[0-9]+$/{s+=$1+($2~/^[0-9]+$/?$2:0)} END{print s+0}')
printf '{"change": "CHG-1784", "sharded_review": true, "staged_loc": %s}\n' "$_loc" > .agent-state/review-plan.json
_g178 'check_staged_diff_guard "$(for i in $(seq 16); do echo f$i.py; done)"' >/dev/null 2>&1; report "T48 TC-1789 fresh bound plan (spaced JSON) satisfies E142" 0 $?
printf '{"change":"CHG-1784","sharded_review":true,"staged_loc":999999}\n' > .agent-state/review-plan.json
check_output "T48 TC-1789 stale staged_loc plan rejected (freshness)" 'GATE-E142' "$(_g178 'check_staged_diff_guard "$(for i in $(seq 16); do echo f$i.py; done)"')"
check_output "T48 TC-1790 die_e150 single impl emits GATE-E150" 'GATE-E150: probe' "$(_g178 'die_e150 probe')"
bash "$ROOT/resources/templates/new-change.sh" CHG-1791 --risk L2 >/dev/null 2>&1
_v178=$(sed -nE 's/.*规范版本：v([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' docs/DEVELOPMENT_STANDARDS.md 2>/dev/null | head -1); [[ -n "$_v178" ]] || _v178="0.0.0"   # bare fixture repo: repo-root chain finds no DS/SKILL -> unknown sentinel
check_output "T48 TC-1791 scaffolder derives repo standards version" "\"standards_version_at_begin\": \"$_v178\"" "$(cat docs/changes/CHG-1791/00-governance.json 2>&1)"
mkdir -p iso1791/scripts iso1791/docs
cp "$ROOT/resources/templates/new-change.sh" iso1791/scripts/
(cd iso1791 && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$ROOT/resources/templates/entry" bash scripts/new-change.sh CHG-1791x --risk L1 >/dev/null 2>&1)
check_output "T48 TC-1791 unknown anchor yields the 0.0.0 sentinel (runtime)" '"standards_version_at_begin": "0.0.0"' "$(cat iso1791/docs/changes/CHG-1791x/00-governance.json 2>&1)"
(cd iso1791 && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$ROOT/resources/templates/entry" AGENT_GUARD_STANDARDS_VERSION=9.9.9 bash scripts/new-change.sh CHG-1791y --risk L1 >/dev/null 2>&1)
check_output "T48 TC-1791 env override wins (runtime)" '"standards_version_at_begin": "9.9.9"' "$(cat iso1791/docs/changes/CHG-1791y/00-governance.json 2>&1)"
printf '{"change_id":"CHG-1791","risk_level":"L2","standards_version_at_begin":"0.0.0"}\n' > docs/changes/CHG-1791/00-governance.json
check_output "T48 TC-1791 sv=0.0.0 arms holistic (runtime)" '^ARMED' "$(_g178 'load_gate_cold() { :; }; _cold_holistic_verify() { echo ARMED; }; holistic_gate_check CHG-1791')"
check_output "T48 TC-1791 sv=0.0.0 arms UI baseline (runtime)" '^ARMED' "$(_g178 'active_change_quiet() { echo CHG-1791; }; load_gate_cold() { :; }; _cold_ui_baseline_verify() { echo ARMED; }; ui_baseline_gate_check docs/changes/CHG-1791 docs/changes/CHG-1791/01-spec.md docs/changes/CHG-1791/05-test-results.md docs/changes/CHG-1791/07-review-report.md')"
(cd iso1791 && AGENT_GUARD_DOCS_DIR=docs AGENT_GUARD_TEMPLATES_DIR="$ROOT/resources/templates/entry" AGENT_GUARD_STANDARDS_VERSION=abc bash scripts/new-change.sh CHG-1791z --risk L1 >/dev/null 2>&1)
check_output "T48 TC-1791 non-semver env override falls back to the 0.0.0 sentinel" '"standards_version_at_begin": "0.0.0"' "$(cat iso1791/docs/changes/CHG-1791z/00-governance.json 2>&1)"
printf '{"change":"CHG -1784","sharded_review":true,"staged_loc":%s}\n' "$(git diff --cached --numstat 2>/dev/null | awk '$1~/^[0-9]+$/{s+=$1+($2~/^[0-9]+$/?$2:0)} END{print s+0}')" > .agent-state/review-plan.json
check_output "T48 TC-1789 whitespace-folded change id does not satisfy E142" 'GATE-E142' "$(_g178 'check_staged_diff_guard "$(for i in $(seq 16); do echo f$i.py; done)"')"
mkdir -p tests; printf 'x\n' > tests/test_a.py; printf 'y\n' > tests/test_b.py; git add tests >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm t178 >/dev/null 2>&1; printf 'x\n# owner: alice 2026-01-01\n' > tests/test_a.py; git rm -q tests/test_b.py; git add -A >/dev/null 2>&1; report "T48 TC-1786 E160 all-file deletion is not exempted by an unrelated owner note" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E160')"
mkdir -p docs/changes/CHG-1785e; printf 'x\n' > docs/changes/CHG-1785e/00-intent.md; printf '# 09\n' > docs/changes/CHG-1785e/09-changelog.md; git add docs/changes/CHG-1785e >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm c1785e >/dev/null 2>&1; git rm -q -r docs/changes/CHG-1785e; report "T48 TC-1785 deleting a CLOSED change dir trips the immutability lock" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E71')"
git rm -q -r docs/changes/CHG-1784; report "T48 TC-1785 deleting the ACTIVE change dir is blocked" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E24')"
check_output "T48 TC-1792 policy --code prints tier" '^tier: Tier' "$(bash scripts/agent-gate policy --code GATE-E04 2>&1)"
check_output "T48 TC-1792 help lists reopen" 'agent-gate reopen' "$(bash scripts/agent-gate help 2>&1)"
check_output "T48 TC-1792 help lists policy --tier" 'policy .*--tier' "$(bash scripts/agent-gate help 2>&1)"
report "T48 TC-1792 payload carries no __pycache__ dir" 0 "$(find "$ROOT/resources/templates" -name '__pycache__' -type d 2>/dev/null | wc -l | tr -d ' ')"
mkdir -p docsx/project docsx/changes; printf '| CHG-000 | x |\n' > docsx/project/P10-change-ledger.md; cp "$ROOT/resources/DEVELOPMENT_STANDARDS.md" docs/DEVELOPMENT_STANDARDS.md
printf 'paths:\n  change_root: docsx/changes\n' > .agent-governance.yml; printf 'CHG-1784\n' > "$(git rev-parse --git-path agent-governance/active-change)"
out=$(bash "$ROOT/resources/templates/audit-docs-consistency.sh" --fix "$PWD" 2>&1); check_output "T48 TC-1792 audit --fix reports the append" 'audit --fix: appended CHG-1784' "$out"
report "T48 TC-1792 audit --fix wrote into the configurable ledger" 1 "$(grep -c 'CHG-1784' docsx/project/P10-change-ledger.md)"
report "T48 TC-1793 CHANGELOG carries v5.0.1 row" 1 "$(grep -c '^| v5\.0\.1 ' "$ROOT/resources/STANDARDS_CHANGELOG.md")"
report "T48 TC-1793 v5.0.0 row keeps backfill note" 1 "$(grep -c '^| v5\.0\.0 |.*已接入项目' "$ROOT/resources/STANDARDS_CHANGELOG.md")"
report "T48 TC-1794 complexity budget within all caps" 0 "$(bash "$ROOT/scripts/dev/complexity-budget.sh" 2>&1 | grep -c 'FAIL\|exceed')"
printf 'layout: v5\n' > .agent-governance.yml; report "T48 TC-1783 yml layout:v5 scaffolds L3 (no NC-E13 refusal)" 0 "$(bash "$ROOT/resources/templates/new-change.sh" CHG-1783c --risk L3 >/dev/null 2>&1; echo $?)"; rm -rf docs/changes/CHG-1783c
mkdir -p docs/changes/CHG-1784 docs/changes/BATCH-20261213; printf 'x\n' > docs/changes/CHG-1784/00-intent.md; printf '{"change_id":"CHG-1784","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > docs/changes/CHG-1784/00-governance.json; printf 'x\n## CHG-1784\n' > docs/changes/BATCH-20261213/00-intent.md; printf '{"change_id":"CHG-1784"}\n' > docs/changes/BATCH-20261213/00-governance.json; git add docs/changes/CHG-1784 docs/changes/BATCH-20261213 >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b184 >/dev/null 2>&1; git rm -q -r docs/changes/CHG-1784; report "T48 TC-1785 deleting the ACTIVE change dir is not masked by an anchoring batch dir" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E24')"; mkdir -p docs/project; printf '| CHG-000 | x |\n' > docs/project/P10-change-ledger.md; printf 'paths:\n  change_root: docs/changes//\n' > .agent-governance.yml; printf 'CHG-1784\n' > "$(git rev-parse --git-path agent-governance/active-change)"; report "T48 TC-1792 audit --fix appends with a double-slash change_root" 1 "$(bash "$ROOT/resources/templates/audit-docs-consistency.sh" --fix "$PWD" >/dev/null 2>&1; grep -c 'CHG-1784' docs/project/P10-change-ledger.md)"
mkdir -p docs/changes/CHG-1785i; printf 'x\n' > docs/changes/CHG-1785i/00-intent.md; printf '# 09\n' > docs/changes/CHG-1785i/09-changelog.md; git add docs/changes/CHG-1785i >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b182 >/dev/null 2>&1; git rm -q -r docs/changes/CHG-1785i; report "T48 TC-1785 a DOUBLE trailing slash on docs_dir keeps the lane alive" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 AGENT_GUARD_DOCS_DIR=docs// bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E71')"; printf '' > "$(git rev-parse --git-path agent-governance/active-change)"; mkdir -p docs/changes/BATCH-20261212; printf 'x\n' > docs/changes/BATCH-20261212/00-intent.md; printf '{"change_id":"CHG-1785j","bug_ref":""}\n' > docs/changes/BATCH-20261212/00-governance.json; git add docs/changes/BATCH-20261212 >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b183 >/dev/null 2>&1; git rm -q -r docs/changes/BATCH-20261212; report "T48 TC-1785 no active change: deleting an unclosed BATCH dir is not blocked" 0 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged >/dev/null 2>&1; echo $?)"; printf 'CHG-1784\n' > "$(git rev-parse --git-path agent-governance/active-change)"
mkdir -p docs/changes/BATCH-20261209; printf 'x\n' > docs/changes/BATCH-20261209/00-intent.md; printf '# 09\n## CHG-1785f\n' > docs/changes/BATCH-20261209/09-changelog.md; git add docs/changes/BATCH-20261209 >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b178 >/dev/null 2>&1; git rm -q -r docs/changes/BATCH-20261209; report "T48 TC-1785 deleting a BATCH dir with a closed member trips E71" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E71')"; mkdir -p docs/changes/BATCH-20261210; printf 'x\n' > docs/changes/BATCH-20261210/00-intent.md; printf '# 05\n## CHG-1785g\n' > docs/changes/BATCH-20261210/05-delivery.md; git add docs/changes/BATCH-20261210 >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b179 >/dev/null 2>&1; git rm -q -r docs/changes/BATCH-20261210; report "T48 TC-1785 deleting a BATCH dir closed via 05-delivery.md trips E71" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E71')"
mkdir -p docs/changes/BATCH-20261211; printf 'x\n' > docs/changes/BATCH-20261211/00-intent.md; printf '{"change_id":"CHG-1784"}\n' > docs/changes/BATCH-20261211/00-governance.json; git add docs/changes/BATCH-20261211 >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b180 >/dev/null 2>&1; git rm -q -r docs/changes/BATCH-20261211; report "T48 TC-1785 deleting the BATCH dir that holds the ACTIVE change is blocked" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E24')"; mkdir -p docs/changes/CHG-1785h; printf 'x\n' > docs/changes/CHG-1785h/00-intent.md; printf '# 09\n' > docs/changes/CHG-1785h/09-changelog.md; git add docs/changes/CHG-1785h >/dev/null 2>&1; git -c user.email=t@t -c user.name=t commit -qm b181 >/dev/null 2>&1; git rm -q -r docs/changes/CHG-1785h; report "T48 TC-1785 a trailing slash on docs_dir keeps the change-dir lane alive" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 AGENT_GUARD_DOCS_DIR=docs/ bash "$ROOT/resources/templates/agent-gate.sh" --stage staged 2>&1 | grep -c 'GATE-E71')"
# ---- CHG-179 (v5.1.0): real-defect regression assertions — defect-replay DoD-3 ----
# Every assertion below names the defect it pins; scripts/dev/mutation-check.sh
# carries the matching counter-example (break the production fix -> red, restore -> green).
new_repo
mkdir -p docs/templates/entry; cp "$ROOT"/resources/templates/entry/* docs/templates/entry/ 2>/dev/null
_g179() { bash -c "change_root=docs/changes; is_code_path() { return 0; }; die() { printf '%s\\n' \"\$*\" >&2; exit 1; }; active_change_quiet() { tr -d '[:space:]' < \"\$(git rev-parse --git-path agent-governance/active-change)\" 2>/dev/null; }; repo_root=\"\$(git rev-parse --show-toplevel)\"; . scripts/lib-json.sh; . scripts/lib-gov-paths.sh; . scripts/lib-gate-staged.sh; $1" 2>&1; }
# BUG-003 — an already-existing change id must be refused (NC-E08)
bash "$ROOT/resources/templates/new-change.sh" CHG-903 --risk L1 >/dev/null 2>&1
_o=$(bash "$ROOT/resources/templates/new-change.sh" CHG-903 --risk L1 2>&1); _r=$?
report "T48 TC-1795 BUG-003 new-change on an existing id exits 2" 2 "$_r"
check_output "T48 TC-1795 BUG-003 refusal names NC-E08" 'NC-E08' "$_o"
# BUG-005 — a day-batched defect group missing pieces must be flagged (both group layouts)
mkdir -p docs/bugs/BATCH-20260101/BUG-900; printf '# diag\n' > docs/bugs/BATCH-20260101/BUG-900/01-diagnosis.md
printf 'x\n' > src/f905.py; git add src/f905.py >/dev/null 2>&1
_o=$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1)
check_output "T48 TC-1795 BUG-005 day-batched defect group missing pieces is flagged" 'defect group BUG-900 is missing:' "$_o"
# BUG-102 / F-02 — the metrics fastpath arg-count contract (non-vacuity proven by the
# counter-example in scripts/dev/mutation-check.sh: dropping one arg flips both lines)
_fp_n=$(sed -nE 's/.*python3 "\$_fp" metrics-summary (.*) <<< "\$_raw".*/\1/p' scripts/lib-gate-cold.sh | awk '{print NF}')
_o=$(python3 scripts/lib-fastpath.py metrics-summary $(seq 1 "$_fp_n" | sed 's/^/0/' | tr '\n' ' ') </dev/null 2>&1)
report "T48 TC-1795 F-02 emit_metrics hands lib-fastpath an accepted arg arity" 1 "$([[ "$_fp_n" == 11 || "$_fp_n" == 15 || "$_fp_n" == 17 ]] && echo 1 || echo 0)"
report "T48 TC-1795 F-02 lib-fastpath accepts that arity without the refusal" 0 "$(grep -cE 'expects [0-9]+' <<< "$_o")"
# BUG-107 / F-03 — on_staged outside the static_checks block is not a block key
printf 'metrics:\n  on_staged: false\nstatic_checks:\n  commands:\n    - name: t\n      cmd: "touch ran179.txt"\n' > .agent-governance.yml
_o=$(_g179 'run_static_checks')
report "T48 TC-1795 F-03 on_staged outside static_checks is not a block key" 0 "$(grep -c 'on_staged' <<< "$_o")"
report "T48 TC-1795 F-03 the static_checks block still executed" 1 "$(ls ran179.txt 2>/dev/null | wc -l | tr -d ' ')"
# BUG-110 / F-07 — a v5 dir must not pass on a self-declared low risk alone
mkdir -p docs/changes/CHG-907; printf '# brief\n' > docs/changes/CHG-907/01-brief.md
printf '{"change_id":"CHG-907","risk_level":"L1","standards_version_at_begin":"5.0.0"}\n' > docs/changes/CHG-907/00-governance.json
_o=$(_g179 'validate_delivery_shape_front CHG-907')
check_output "T48 TC-1795 F-07 v5 dir with a self-declared L1 risk is not a silent pass" 'GATE-E48' "$_o"
# BUG-111 / F-08 — a single trailing slash on change_root still appends the P10 row
mkdir -p docs/project; printf '| CHG-000 | x |\n' > docs/project/P10-change-ledger.md
printf 'paths:\n  change_root: docs/changes/\n' > .agent-governance.yml
mkdir -p "$(git rev-parse --git-path agent-governance)"; printf 'CHG-908\n' > "$(git rev-parse --git-path agent-governance/active-change)"
bash "$ROOT/resources/templates/audit-docs-consistency.sh" --fix "$PWD" >/dev/null 2>&1
report "T48 TC-1795 F-08 a single trailing slash on change_root still appends the P10 row" 1 "$(grep -c 'CHG-908' docs/project/P10-change-ledger.md)"
# BUG-113 / F-20 — guard staged_loc and review-plan staged_loc share one source
for _i in $(seq 1 16); do printf 'a\nb\n' > "src/f$_i.py"; done
git add -A >/dev/null 2>&1; git commit -qm f20base >/dev/null 2>&1
for _i in $(seq 1 16); do printf 'a\nCHANGED\nc\n' > "src/f$_i.py"; done
git add -A >/dev/null 2>&1
_gl=$(_g179 'check_staged_diff_guard "$(for i in $(seq 16); do echo src/f$i.py; done)"' | sed -nE 's/.*staged_loc=([0-9]+).*/\1/p' | head -1)
_pl=$(_g179 'has_real_python3() { return 1; }; review_plan_json CHG-920' | sed -nE 's/.*"staged_loc":([0-9]+).*/\1/p' | head -1)
report "T48 TC-1795 F-20 guard and review-plan staged_loc share one source" 1 "$([[ -n "$_gl" && -n "$_pl" && "$_gl" == "$_pl" ]] && echo 1 || echo 0)"
report "T48 TC-1795 F-20 the shared staged_loc is a positive churn count" 1 "$([[ -n "$_gl" && "$_gl" -gt 0 ]] && echo 1 || echo 0)"
# BUG-114 / F-28 — review-plan --write must satisfy E142 on the same staged diff
printf 'CHG-928\n' > "$(git rev-parse --git-path agent-governance/active-change)"
_g179 'review_plan_write CHG-928' >/dev/null 2>&1
_g179 'check_staged_diff_guard "$(for i in $(seq 16); do echo src/f$i.py; done)"' >/dev/null 2>&1
report "T48 TC-1795 F-28 review-plan write clears E142 on the same staged diff" 0 $?
# F-36 — the CI lane must still block a deletion-only commit
printf '' > "$(git rev-parse --git-path agent-governance/active-change)"
printf 'x\n' > src/del36.py; git add -A >/dev/null 2>&1; git commit -qm f36a >/dev/null 2>&1
git rm -q src/del36.py >/dev/null 2>&1; git commit -qm f36del >/dev/null 2>&1
_o=$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage ci --base HEAD~1 2>&1)
check_output "T48 TC-1795 F-36 the CI lane still blocks a deletion-only commit" 'GATE-E66' "$_o"
new_repo
mkdir -p docs/templates/entry; cp "$ROOT"/resources/templates/entry/* docs/templates/entry/ 2>/dev/null
_v5gov() { printf '{"change_id":"%s","change_uid":"%s-1","risk_level":"%s","standards_version_at_begin":"5.1.0","spec_author":"a","implementation_owner":"b","test_owner":"c","review_owner":"d","bug_ref":"","release_authorized_by":"","release_authorized_at":"","release_authorization_evidence":"","dispatch_contract":"v2"}\n' "$1" "$1" "$2" > "docs/changes/$1/00-governance.json"; }
_v5mk() { bash "$ROOT/resources/templates/new-change.sh" "$1" --risk "$2" >/dev/null 2>&1; _v5gov "$1" "$2"; }
_v5ok() { sedi 's/确认状态：待确认.*/确认状态：已整体确认/' "docs/changes/$1/01-brief.md"; }
_v5act() { mkdir -p "$(git rev-parse --git-path agent-governance)"; printf '%s\n' "$1" > "$(git rev-parse --git-path agent-governance/active-change)"; }
# F-P01 — a v5 L2 skeleton (05-delivery present, NO closure anchor) must be able to begin
_v5mk CHG-9301 L2; _v5ok CHG-9301
report "T48 TC-1796 F-P01 a v5 L2 skeleton with an anchor-less 05-delivery begins" 0 "$(bash scripts/agent-gate begin CHG-9301 >/dev/null 2>&1; echo $?)"
# F-P02 — the same committed skeleton must not be frozen by the closed-CHG immutability lock
git add -A >/dev/null 2>&1; git commit -qm c9301 >/dev/null 2>&1
printf 'x\n' > src/f9301.py; git add src/f9301.py >/dev/null 2>&1
report "T48 TC-1796 F-P02 a committed v5 skeleton does not trip the E71 lock" 0 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 | grep -c 'GATE-E71')"
git reset -q HEAD src/f9301.py >/dev/null 2>&1; rm -f src/f9301.py
# F-P02 (enforcement) — a v5 dir whose 05-delivery carries the closure anchor stays frozen
_v5mk CHG-9302 L2; _v5ok CHG-9302; printf '\n## CHG-9302\n' >> docs/changes/CHG-9302/05-delivery.md
git add -A >/dev/null 2>&1; git commit -qm c9302 >/dev/null 2>&1
_v5act CHG-9302
printf 'y\n' > src/f9302.py; git add src/f9302.py >/dev/null 2>&1
report "T48 TC-1796 F-P02 a v5 dir closed by a 05-delivery anchor stays E71-frozen" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 | grep -c 'GATE-E71')"
report "T48 TC-1796 F-P02 the same closed v5 dir cannot be begun again (E72)" 1 "$(bash scripts/agent-gate begin CHG-9302 2>&1 | grep -c 'GATE-E72')"
git reset -q HEAD src/f9302.py >/dev/null 2>&1; rm -f src/f9302.py
# F-P03 — the communication-first gate must reach the v5 default layout
_v5mk CHG-9303 L1
report "T48 TC-1796 F-P03 a v5 L1 brief left at 待确认 is blocked by E83" 1 "$(bash scripts/agent-gate begin CHG-9303 2>&1 | grep -c 'GATE-E83')"
_v5ok CHG-9303
report "T48 TC-1796 F-P03 the same v5 L1 begins once the confirmation is recorded" 0 "$(bash scripts/agent-gate begin CHG-9303 >/dev/null 2>&1; echo $?)"
# F-P04 — REQ-1791 open-debt block must not go vacuous on the v5 default layout
_v5mk CHG-9304 L2; _v5ok CHG-9304
rm -f docs/changes/CHG-9304/03-verify.md docs/changes/CHG-9304/04-review.md
printf 'z\n' > src/debt9304.py; git add -A >/dev/null 2>&1; git commit -qm "CHG-9304 debt" >/dev/null 2>&1
_v5act CHG-9301
printf 'w\n' > src/unrel9304.py; git add src/unrel9304.py >/dev/null 2>&1
report "T48 TC-1796 F-P04 an unclosed v5 L2 debt blocks an unrelated business commit" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 | grep -c 'open high-risk debt')"
git reset -q HEAD src/unrel9304.py >/dev/null 2>&1; rm -f src/unrel9304.py
# (g) legacy parity — the same lanes on the legacy layout must be byte-for-byte unchanged
mkdir -p docs/changes/CHG-9310; printf 'x\n' > docs/changes/CHG-9310/00-intent.md; printf '# 09\n' > docs/changes/CHG-9310/09-changelog.md; _v5gov CHG-9310 L2
printf '# 00.5\n## 用户整体确认记录\n- 确认状态：已整体确认\n## 影响范围\n- **影响范围**：x\n## 风险\n- **风险**：x\n## 候选方案与取舍\n- 方案 A\n## 测试思路\n- **测试思路**：x\n' > docs/changes/CHG-9310/00.5-communication.md
git add -A >/dev/null 2>&1; git commit -qm c9310 >/dev/null 2>&1
_v5act CHG-9310
printf 'q\n' > src/f9310.py; git add src/f9310.py >/dev/null 2>&1
report "T48 TC-1796 legacy: a committed legacy 09-changelog dir stays E71-frozen" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 | grep -c 'GATE-E71')"
report "T48 TC-1796 legacy: the same legacy dir cannot be begun again (E72)" 1 "$(bash scripts/agent-gate begin CHG-9310 2>&1 | grep -c 'GATE-E72')"
git reset -q HEAD src/f9310.py >/dev/null 2>&1; rm -f src/f9310.py
mkdir -p docs/changes/CHG-9311; _v5gov CHG-9311 L1
printf '# 00-intent\n## 预期结果\n- x\n## 开放问题\n- x\n' > docs/changes/CHG-9311/00-intent.md
printf '# 00.5\n## 用户整体确认记录\n- 确认状态：待确认\n' > docs/changes/CHG-9311/00.5-communication.md
report "T48 TC-1796 legacy: an unconfirmed 00.5 is still blocked by E83" 1 "$(bash scripts/agent-gate begin CHG-9311 2>&1 | grep -c 'GATE-E83')"
mkdir -p docs/changes/CHG-9312; _v5gov CHG-9312 L2; printf 'x\n' > docs/changes/CHG-9312/00-intent.md
printf 'v\n' > src/debt9312.py; git add -A >/dev/null 2>&1; git commit -qm "CHG-9312 debt" >/dev/null 2>&1
_v5act CHG-9301
printf 'u\n' > src/unrel9312.py; git add src/unrel9312.py >/dev/null 2>&1
report "T48 TC-1796 legacy: an unclosed legacy L2 debt still blocks an unrelated commit" 1 "$(AGENT_GUARD_ALLOW_UNACCOUNTED=1 bash scripts/agent-gate --stage staged 2>&1 | grep -c 'open high-risk debt')"
# ---- CHG-180 (v5.2.0): REQ-1811/1812/1815..1820/1822 gate-lib 行为回归 ----
cd "$ROOT"
report "T48 TC-1841 explicit behavior is authoritative over the semantic channel" "A0:B1" \
  "$(g180_libs 'rows=$(printf "%s\n" "{\"req\":\"REQ-A\",\"behavior\":\"true\"}" "{\"req\":\"REQ-B\",\"behavior\":\"false\"}" | _rtvm_behavior_rows); meta=$(printf "### REQ-A\n纯文档措辞\n### REQ-B\n行为 状态变更 权限\n"); _is_behavior_req "$meta" REQ-A "$rows" && a=0 || a=1; _is_behavior_req "$meta" REQ-B "$rows" && b=0 || b=1; printf "A%s:B%s" "$a" "$b"')"
report "T48 TC-1842 a minified single-line rtvm.json yields the same per-row behavior as its multi-line twin" "REQ-9001:false REQ-9002:true" \
  "$(g180_libs 'a=$(printf "%s" "{\"rows\":[{\"req\":\"REQ-9001\",\"behavior\":\"false\"},{\"req\":\"REQ-9002\",\"behavior\":\"true\"}]}" | _rtvm_behavior_rows); b=$(printf "%s\n" "{\"req\":\"REQ-9001\",\"behavior\":\"false\"}" "{\"req\":\"REQ-9002\",\"behavior\":\"true\"}" | _rtvm_behavior_rows); [[ "$a" == "$b" ]] && printf "%s" "$a" | tr "\t" ":" | tr "\n" " " | sed "s/ $//" || printf DRIFT')"
report "T48 TC-1843 a runtime keyword in the criteria section refuses a behavior:false declaration" "REQ-9131(判据段含运行态关键词却声明 behavior:false)" \
  "$(g180_libs 'd=$(mktemp -d); printf "### REQ-9131\n判据：退出码与拦截\n- **落点**：x\n### REQ-9132\n判据：文档措辞\n- **验收**：状态 执行\n" > "$d/01-spec.md"; rows=$(printf "%s\n" "{\"req\":\"REQ-9131\",\"behavior\":\"false\"}" "{\"req\":\"REQ-9132\",\"behavior\":\"false\"}" | _rtvm_behavior_rows); _behavior_gate_errors "$d" "$rows" | sed "s/^ //"')"
report "T48 TC-1844 the render/import round-trip keeps behavior and a missing field stays MISSING" "1:1:MISSING" \
  "$(g180_libs 'f=$(mktemp); printf "%s" "{\"schema_version\":1,\"change_id\":\"CHG-X\",\"rows\":[{\"req\":\"REQ-1\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-1\",\"status\":\"pending\",\"behavior\":\"true\"}]}" > "$f"; rtvm_json_render_md "$f" > "$f.md" 2>/dev/null; a=$(rtvm_md_to_json "$f.md" CHG-X 2>/dev/null | grep -c "\"behavior\":\"true\""); b=$(grep -c "行为类" "$f.md"); c=$(printf "%s" "{\"schema_version\":1,\"change_id\":\"CHG-X\",\"rows\":[{\"req\":\"REQ-1\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-1\",\"status\":\"pending\"}]}" | _rtvm_behavior_rows | cut -f2); printf "%s:%s:%s" "$a" "$b" "$c"')"
report "T48 TC-1845 a valid mapping backfills status to verified without inventing a verified key" "0:1:0" \
  "$(g180_libs 'd=$(mktemp -d); printf "%s\n" "## TC 落点清单" "- TC-9151: 由既有断言 tests/suites/suite-01-core.sh:10 承担（断言名：begin rejects missing 00-intent.md）" > "$d/04-test-scripts.md"; printf "%s" "{\"schema_version\":1,\"change_id\":\"CHG-915\",\"rows\":[{\"req\":\"REQ-9151\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-9151\",\"status\":\"pending\",\"behavior\":\"true\"}]}" > "$d/rtvm.json"; rtvm_tc_map_backfill "$d" >/dev/null 2>&1; printf "%s:%s:%s" "$?" "$(grep -c "\"status\":\"verified\"" "$d/rtvm.json")" "$(grep -c "\"verified\":" "$d/rtvm.json")"')"
report "T48 TC-1846 weak mappings (absent file / out-of-range line / wrong name / file-only) are all refused and status stays pending" "4:1" \
  "$(g180_libs 'd=$(mktemp -d); n=0; for m in "tests/suites/suite-99-nonexistent.sh:1 承担（断言名：X）" "tests/suites/suite-01-core.sh:999999 承担（断言名：X）" "tests/suites/suite-01-core.sh:10 承担（断言名：WRONG NAME）" "tests/suites/suite-01-core.sh（类型：自动化）"; do printf "%s\n" "## TC 落点清单" "- TC-9151: 由既有断言 $m" > "$d/04-test-scripts.md"; e=$(_tc_map_check "$d/04-test-scripts.md"); [[ -n "${e// /}" ]] && n=$((n+1)); done; printf "%s" "{\"schema_version\":1,\"change_id\":\"CHG-915\",\"rows\":[{\"req\":\"REQ-9151\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-9151\",\"status\":\"pending\",\"behavior\":\"true\"}]}" > "$d/rtvm.json"; rtvm_tc_map_backfill "$d" >/dev/null 2>&1; printf "%s:%s" "$n" "$(grep -c "\"status\":\"pending\"" "$d/rtvm.json")"')"
report "T48 TC-1847 a backfilled twin empties the unverified list while the pending twin still lists its REQ" "0:1" \
  "$(g180_libs 'a=$(mktemp); printf "%s" "{\"schema_version\":1,\"change_id\":\"X\",\"rows\":[{\"req\":\"REQ-1\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-1\",\"status\":\"pending\",\"behavior\":\"true\"}]}" > "$a"; b=$(mktemp); sed "s/\"status\":\"pending\"/\"status\":\"verified\"/" "$a" > "$b"; printf "%s:%s" "$(rtvm_json_unverified "$b" | wc -c | tr -d " ")" "$(rtvm_json_unverified "$a" | wc -w | tr -d " ")"')"
report "T48 TC-1854 dp resolves v5/legacy/mixed by layout and only one dual-name map remains" "v5=01-brief.md lg=00-intent.md mx=00-intent.md map=1" \
  "$(g180_libs 'd=$(mktemp -d); for k in v5 lg mx; do mkdir -p "$d/$k"; done; printf "x\n" > "$d/v5/01-brief.md"; printf "x\n" > "$d/lg/00-intent.md"; printf "x\n" > "$d/mx/01-brief.md"; printf "x\n" > "$d/mx/00-intent.md"; for k in v5 lg mx; do printf "%s=%s " "$k" "$(dp "$d/$k" 00-intent.md | sed "s|.*/||")"; done; printf "map=%s" "$(cat "$R"/resources/templates/lib-gate-*.sh | grep -c "v=01-brief\.md")"')"
bash -c '. resources/templates/lib-gate-cold.sh; _cdp docs/changes/X 01-spec.md' >/dev/null 2>&1
report "T48 TC-1854 a bare lib-gate-cold load without dp fails closed" 2 $?
report "T48 TC-1855 RTVM md columns resolve by header name and a header without 行为类 fails closed" "0:1:1" \
  "$(g180_libs 'a=$(mktemp); printf "%s\n" "| REQ | 需求简述 | DES | 核心设计方案 | TASK | CHG/位置 | TC | 测试方法 | 验证状态 | 行为类 |" "|---|---|---|---|---|---|---|---|---|---|" "| \`REQ-1\` | r | \`DES-1\` | d | T-1 | C / f:1 | \`TC-1\` | cmd | ✅ 已验证 | true |" > "$a"; rtvm_md_to_json "$a" CHG-X >/dev/null 2>&1; r1=$?; k=$(rtvm_md_to_json "$a" CHG-X 2>/dev/null | grep -c "\"behavior\":\"true\""); b=$(mktemp); printf "%s\n" "| REQ | DES | TASK | TC | 验证状态 |" "|---|---|---|---|---|" "| \`REQ-1\` | \`DES-1\` | \`T-1\` | \`TC-1\` | ✅ 已验证 |" > "$b"; rtvm_md_to_json "$b" CHG-X >/dev/null 2>&1; printf "%s:%s:%s" "$r1" "$k" "$?"')"
report "T48 TC-1856 no hard x Tier3-Retire row remains and every env-cli code is Tier0-Usage" "0:13:162" \
  "$(awk -F'\t' 'NR>1 && $3=="hard" && $11=="Tier3-Retire"{a++} NR>1 && $2=="env-cli" && $11=="Tier0-Usage"{b++} NR>1 && $1~/^GATE-E/{c++} END{printf "%d:%d:%d", a+0, b+0, c+0}' "$ROOT/resources/templates/gate-policy.tsv")"
_180_ng=$(mktemp -d); out=$(cd "$_180_ng" && bash "$ROOT/resources/templates/agent-gate.sh" --help 2>&1); rc=$?
report "T48 TC-1856 E01 still hard-blocks outside a git repo" 2 "$rc"
check_output "T48 TC-1856 the E01 refusal message is unchanged" 'GATE-E01: run inside a Git repository' "$out"
rm -rf "$_180_ng"
new_repo; copy_gate_to scripts agent-gate; mkdir -p docs/changes/CHG-923
scripts/agent-gate fix CHG-923 >/dev/null 2>&1; report "T48 TC-1857 fix on an empty dir fails explicitly" 2 $?
report "T48 TC-1857 the refused fix created no legacy skeleton" 0 "$(ls docs/changes/CHG-923/*.md 2>/dev/null | wc -l | tr -d ' ')"
report "T48 TC-1859 the pairing stays a same-line cartesian product in all four shapes" "4:2:2:1" \
  "$(g180_libs 'printf "%s\n" "{\"rows\":[{\"req\":\"REQ-1\",\"tc\":\"TC-1\"},{\"req\":\"REQ-2\",\"tc\":\"TC-2\"}]}" | _tc_req_map | wc -l | tr -d " \n"; printf ":"; printf "%s\n" "{\"req\":\"REQ-1\",\"tc\":\"TC-1\"}" "{\"req\":\"REQ-2\",\"tc\":\"TC-2\"}" | _tc_req_map | wc -l | tr -d " \n"; printf ":"; printf "%s\n" "{\"req\":\"REQ-1\",\"tc\":\"TC-1, TC-2\"}" | _tc_req_map | wc -l | tr -d " \n"; printf ":"; printf "%s\n" "TC-9 验收 REQ-9" | _tc_req_map | wc -l | tr -d " \n" ')"
report "T48 TC-1861 the unverified list is deduplicated into one space-separated line" "1:0:0:0" \
  "$(g180_libs 'f=$(mktemp); printf "%s\n" "{\"schema_version\":1,\"change_id\":\"X\",\"rows\":[" "  {\"req\":\"REQ-1\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-1\",\"status\":\"pending\",\"behavior\":\"true\"}," "  {\"req\":\"REQ-1\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-2\",\"status\":\"pending\",\"behavior\":\"true\"}," "  {\"req\":\"REQ-2\",\"des\":\"D\",\"task\":\"T\",\"tc\":\"TC-3\",\"status\":\"verified\",\"behavior\":\"true\"}" "]}" > "$f"; g=$(mktemp); sed "s/\"status\":\"pending\"/\"status\":\"verified\"/g" "$f" > "$g"; o=$(rtvm_json_unverified "$f"); printf "%s:%s:%s:%s" "$(printf "%s" "$o" | wc -w | tr -d " ")" "$(printf "%s" "$o" | tr " " "\n" | sort | uniq -d | wc -l | tr -d " ")" "$(rtvm_json_unverified "$f" | wc -l | tr -d " ")" "$(rtvm_json_unverified "$g" | wc -c | tr -d " ")"')"
# v5.2.1..v5.2.2 regression (CHG-181/182): v5 preflight zero noise + target-repo auto/smoke + hooks.json + AGENTS.md merge migration
new_repo; copy_gate_to scripts agent-gate; mkdir -p docs/changes/CHG-924 docs/changes/CHG-925
printf '{"change_id":"CHG-924","risk_level":"L2","dispatch_contract":"v2","standards_version_at_begin":"5.2.1"}\n' > docs/changes/CHG-924/00-governance.json
printf '# 01-brief\n- REQ-1 目标\n## 影响范围\nx\n## 风险\nx\n## 候选方案与取舍\nx\n## 测试思路\nx\n## 用户整体确认记录\n- 确认结论：已确认\n- 确认状态：已整体确认\n' > docs/changes/CHG-924/01-brief.md
printf '# 02-design\n- DES-1\n' > docs/changes/CHG-924/02-design.md; printf '# 03-verify\n- TC-1\n' > docs/changes/CHG-924/03-verify.md; printf '# 04-review\n- 评审主体：x\n' > docs/changes/CHG-924/04-review.md; printf '# 05-delivery\n## 未验证 REQ 清单\n无\n' > docs/changes/CHG-924/05-delivery.md
_pf_v5=$(scripts/agent-gate preflight CHG-924 2>&1 || true)
printf '{"change_id":"CHG-925","risk_level":"L1","standards_version_at_begin":"5.2.1"}\n' > docs/changes/CHG-925/00-governance.json; printf '# 01-brief\nempty body\n' > docs/changes/CHG-925/01-brief.md; printf '# 03-verify\n- TC-1\n' > docs/changes/CHG-925/03-verify.md
_pf_bad=$(scripts/agent-gate preflight CHG-925 2>&1 || true)
report "T48 TC-1862 v5 preflight emits zero Tier3-Retire E09/E10/E11/E17 and zero E157 legacy-00.5 noise while keeping E83 guard" "0:0:0:1" "$(printf '%s\n' "$_pf_v5" | grep -cE 'Tier3-Retire.*E(09|10|11|17):' || true):$(printf '%s\n' "$_pf_v5" | grep -c 'GATE-E157 legacy 00.5 shape' || true):$(printf '%s\n' "$_pf_v5" | grep -cE 'GATE-E0[134]:|GATE-E83:|command not found' || true):$(printf '%s\n' "$_pf_bad" | grep -c 'GATE-E83:' || true)"
# E160 标注（owner: geekma 期限: 2027-06-30）：AGENT_GUARD_SUITE_AUTO_RESOLVE_ONLY=1 为 -T auto 只读决策测试缝，非门禁绕过
_tgt_rt=$(mktemp -d); ( cd "$_tgt_rt" && git init -q && git config user.email t@t && git config user.name t && echo hi > README.md && git add -A && git commit -qm init )
bash "$ROOT/scripts/bootstrap.sh" --all "$_tgt_rt" >/dev/null 2>&1
_tgt_nosrc=$([[ ! -e "$_tgt_rt/tests/run-tests.sh" && ! -e "$_tgt_rt/tests/lib/test-harness.sh" && ! -d "$_tgt_rt/tests/suites" && -x "$_tgt_rt/tests/governance-smoke.sh" ]] && echo 1 || echo 0)
mkdir -p "$_tgt_rt/tests/suites"; echo '# old' > "$_tgt_rt/tests/suites/suite-01-core.sh"; echo '# user' > "$_tgt_rt/tests/run-tests.sh"; printf '%s tests/suites/suite-01-core.sh\n' "$(cksum "$_tgt_rt/tests/suites/suite-01-core.sh" | awk '{print $1}')" >> "$_tgt_rt/.dev-standards-manifest"
( cd "$_tgt_rt" && git add -A && git commit -qm bs ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_tgt_rt" >/dev/null 2>&1
_tgt_pruned=$([[ ! -e "$_tgt_rt/tests/suites/suite-01-core.sh" && -f "$_tgt_rt/tests/run-tests.sh" ]] && echo 1 || echo 0)
report "T48 TC-1863 bootstrap skips source-only suites on target repo and --upgrade prunes managed retired suites while keeping unmanaged files" "1:1" "$_tgt_nosrc:$_tgt_pruned"
rm -f "$_tgt_rt/tests/run-tests.sh"; ( cd "$_tgt_rt" && git add -A && git -c core.hooksPath=/dev/null commit -qm clean ); _tgt_fc=$(bash "$_tgt_rt/tests/fresh-clone-check.sh" --root "$_tgt_rt" 2>&1); _tgt_fcrc=$?
_tgt_fcok=$(python3 -c 'import json; d=json.load(open("'"$_tgt_rt"'/.agent-state/fresh-clone-receipt.json")); print(1 if d.get("sections")=="SMOKE" and d.get("suite_rc")==0 and d.get("passed",0)>0 else 0)' 2>/dev/null || echo 0)
report "T48 TC-1864 target-repo fresh-clone-check without run-tests.sh auto-delegates to governance-smoke (sections=SMOKE)" "0:1" "$_tgt_fcrc:$_tgt_fcok"
rm -rf "$_tgt_rt"
_hk_tmp=$(mktemp -d); mkdir -p "$_hk_tmp/.agents" "$_hk_tmp/scripts"; printf '#!/usr/bin/env bash\nexit 0\n' > "$_hk_tmp/scripts/session-gate.sh"; cp "$_hk_tmp/scripts/session-gate.sh" "$_hk_tmp/scripts/agent-gate"
printf '{"hooks":{"SessionStart":[{"hooks":[{"type":"command","command":"bash scripts/session-gate.sh start"}]}],"PreToolUse":[{"matcher":"write_file|edit_file","hooks":[{"type":"command","command":"bash scripts/agent-gate --stage pre-write"}]},{"matcher":"Bash","hooks":[{"type":"command","command":"bash scripts/agent-gate --stage pre-cmd"}]}],"Stop":[{"hooks":[{"type":"command","command":"bash scripts/agent-gate --stage stop"}]}]}}\n' > "$_hk_tmp/.agents/hooks.json"
( cd "$_hk_tmp" && bash "$ROOT/resources/templates/install-hook-adapter.sh" --verify-wiring .agents/hooks.json >/dev/null 2>&1 ); _hk_vw=$?
( cd "$_hk_tmp" && python3 -c 'import json; p=".agents/hooks.json"; d=json.load(open(p)); d["hooks"]["PreToolUse"].pop(); json.dump(d,open(p,"w"))' && bash "$ROOT/resources/templates/install-hook-adapter.sh" --verify-wiring .agents/hooks.json >/dev/null 2>&1 ); _hk_bad=$?
report "T48 TC-1865 structural hook verification accepts complete wiring and rejects missing shell guard" "0:2" "$_hk_vw:$_hk_bad"
rm -rf "$_hk_tmp"; cd "$ROOT"
_ag_end=$(grep -n 'dev-standards:managed end' "$ROOT/resources/AGENTS.md" | head -1 | cut -d: -f1); _ag_rf=$(grep -n '^## 本仓评审要点' "$ROOT/resources/AGENTS.md" | head -1 | cut -d: -f1)
report "T48 TC-1866 resources/AGENTS.md places 本仓评审要点 after managed end" "1" "$([[ -n "$_ag_end" && -n "$_ag_rf" && "$_ag_rf" -gt "$_ag_end" ]] && echo 1 || echo 0)"
_mg_tmp=$(mktemp -d); ( cd "$_mg_tmp" && git init -q && git config user.email t@t && git config user.name t && echo hi > README.md && git add -A && git commit -qm init ); bash "$ROOT/scripts/bootstrap.sh" --core "$_mg_tmp" >/dev/null 2>&1
# Case 1: legacy managed block + non-empty user tail; Case 2: empty user tail (EOF at M_END); Case 3: user tail already has 本仓评审要点 (no dupe)
printf '<!-- dev-standards:managed begin — old -->\n# A\n## 本仓评审要点（按仓定制承载面）\n- 失效形态：CUSTOM_XYJ_1\n## 关于你\nOLD_ROLE\n<!-- dev-standards:managed end — old -->\n\n## 用户笔记\nUSER_KEEP\n' > "$_mg_tmp/AGENTS.md"
( cd "$_mg_tmp" && git add -A && git commit -qm c1 ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_mg_tmp" >/dev/null 2>&1; ( cd "$_mg_tmp" && git add -A && git commit -qm u1 ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_mg_tmp" >/dev/null 2>&1
_m1=$(awk '/dev-standards:managed end/{s=1;next} s{print}' "$_mg_tmp/AGENTS.md"); _c1="$(grep -c CUSTOM_XYJ_1 <<< "$_m1"):$(grep -c USER_KEEP <<< "$_m1"):$(grep -c '^## 本仓评审要点' "$_mg_tmp/AGENTS.md"):$(grep -c OLD_ROLE <<< "$_m1")"
printf '<!-- dev-standards:managed begin — old -->\n# A\n## 本仓评审要点（按仓定制承载面）\n- 失效形态：CUSTOM_EMPTY_TAIL\n## 关于你\nOLD_ROLE\n<!-- dev-standards:managed end — old -->\n' > "$_mg_tmp/AGENTS.md"
( cd "$_mg_tmp" && git add -A && git commit -qm c2 ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_mg_tmp" >/dev/null 2>&1; ( cd "$_mg_tmp" && git add -A && git commit -qm u2 ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_mg_tmp" >/dev/null 2>&1
_m2=$(awk '/dev-standards:managed end/{s=1;next} s{print}' "$_mg_tmp/AGENTS.md"); _c2="$(grep -c CUSTOM_EMPTY_TAIL <<< "$_m2"):$(grep -c '^## 本仓评审要点' "$_mg_tmp/AGENTS.md")"
printf '<!-- dev-standards:managed begin — old -->\n# A\n## 本仓评审要点（按仓定制承载面）\n- 失效形态：OLD_STALE\n<!-- dev-standards:managed end — old -->\n\n## 本仓评审要点（按仓定制承载面）\n- 失效形态：USER_WINS\n' > "$_mg_tmp/AGENTS.md"
( cd "$_mg_tmp" && git add -A && git commit -qm c3 ); bash "$ROOT/scripts/bootstrap.sh" --upgrade "$_mg_tmp" >/dev/null 2>&1
_m3=$(awk '/dev-standards:managed end/{s=1;next} s{print}' "$_mg_tmp/AGENTS.md"); _c3="$(grep -c USER_WINS <<< "$_m3"):$(grep -c OLD_STALE <<< "$_m3"):$(grep -c '^## 本仓评审要点' "$_mg_tmp/AGENTS.md")"
report "T48 TC-1867 bootstrap --upgrade migrates legacy 本仓评审要点 (non-empty/empty tail & user-zone collision, idempotent)" "1:1:1:0|1:1|1:0:1" "$_c1|$_c2|$_c3"
rm -rf "$_mg_tmp"
# v5.2.3 regression (CHG-183): anti-bypass ratchet-only enforcement_mode & same-file >=3x REWORK-STOP / REWORK-AUDIT
new_repo; copy_gate_to scripts agent-gate; mkdir -p src docs/changes/CHG-926 .git/agent-governance; printf 'export const x=1;\n' > src/a.js; git add src/a.js
printf 'enforcement:\n  mode: strict\n' > .agent-governance.yml
_ab1=$(AGENT_GUARD_ENFORCEMENT_MODE=advisory bash scripts/agent-gate --stage staged 2>&1); _ab1rc=$?; _ab1r=$(AGENT_GUARD_ENFORCEMENT_MODE=ratchet bash scripts/agent-gate status --json 2>&1)
printf 'enforcement:\n  mode: ratchet\n' > .agent-governance.yml
_ab2=$(AGENT_GUARD_ENFORCEMENT_MODE=advisory bash scripts/agent-gate status --json 2>&1); _ab3=$(AGENT_GUARD_ENFORCEMENT_MODE=strict bash scripts/agent-gate status --json 2>&1)
report "T48 TC-1868 env advisory/ratchet cannot weaken explicit yml strict/ratchet while ratchet allows tightening to strict" "2:1:1:1:1" "$_ab1rc:$(grep -c 'ANTI-BYPASS' <<< "$_ab1"):$(grep -c '"enforcement_mode":"strict"' <<< "$_ab1r"):$(grep -c '"enforcement_mode":"ratchet"' <<< "$_ab2"):$(grep -c '"enforcement_mode":"strict"' <<< "$_ab3")"
seed_artifacts CHG-926 L1 claude/s-1; echo CHG-926 > .git/agent-governance/active-change
_rw1=$(bash scripts/agent-gate --stage pre-write --file src/a.js 2>&1); _rw2=$(bash scripts/agent-gate --stage pre-write --file src/a.js 2>&1); _rw3=$(bash scripts/agent-gate --stage pre-write --file src/a.js 2>&1); _rw3rc=$?
_rwa=$(bash -c '. "$1"; . "$2"; . "$3"; repo_root="$PWD"; is_code_path() { return 0; }; check_prewrite_heartbeat CHG-926' _ "$ROOT/resources/templates/lib-gate-docs.sh" "$ROOT/resources/templates/lib-gate-evidence.sh" "$ROOT/resources/templates/lib-json.sh" 2>&1)
_rwd=$(bash scripts/agent-gate dispatch review CHG-926 2>&1 || true)
report "T48 TC-1869 pre-write stays quiet on edits 1-2 and emits REWORK-STOP on edit 3 plus REWORK-AUDIT and dispatch rework_hotspots" "0:0:0:1:1:1" "$_rw3rc:$(grep -c 'REWORK-STOP' <<< "$_rw1"):$(grep -c 'REWORK-STOP' <<< "$_rw2"):$(grep -c 'REWORK-STOP.*src/a.js.*3x' <<< "$_rw3"):$(grep -c 'REWORK-AUDIT.*src/a.js(3x)' <<< "$_rwa"):$(grep -c 'rework_hotspots=src/a.js(3x)' <<< "$_rwd")"
# v5.2.4 regression (CHG-184): protocol-neutral Path/TargetFile stdin extraction & dynamic hook anti-fail-open/parent-dir contracts
rm -f .git/agent-governance/active-change; _pw1=$(printf '{"toolCall":{"args":{"Path":"src/a.js"}}}' | bash scripts/agent-gate --stage pre-write 2>&1); _pw1rc=$?; _pw2=$(printf '{"args":{"TargetFile":"src/a.js"}}' | bash scripts/agent-gate --stage pre-write 2>&1); _pw2rc=$?
report "T48 TC-1870 pre-write extracts PascalCase Path/TargetFile from stdin JSON and blocks with GATE-E43" "2:1:2:1" "$_pw1rc:$(grep -c 'GATE-E43' <<< "$_pw1"):$_pw2rc:$(grep -c 'GATE-E43' <<< "$_pw2")"
_pc=$(bash "$ROOT/resources/templates/install-hook-adapter.sh" --print-contract 2>&1); _pg=$(bash "$ROOT/resources/templates/install-hook-adapter.sh" --print-global-contract 2>&1); _pcj=$(python3 -c 'import sys,json; d=json.loads(sys.argv[1]); print(int("response_contract" in d and "working_dir_contract" in d))' "$_pc" 2>/dev/null || echo 0); _pgj=$(python3 -c 'import sys,json; d=json.loads(sys.argv[1]); s=" ".join(d["PreToolUse"]["router_script"]); print(int("response_contract" in d and "rev-parse --show-toplevel" in s and "TargetFile" in s))' "$_pg" 2>/dev/null || echo 0)
report "T48 TC-1871 print-contract & print-global-contract emit valid JSON with response_contract, repo-root resolution, and SKILL pointer" "1:1:1" "$_pcj:$_pgj:$(grep -c -- '--print-global-contract' "$ROOT/SKILL.md")"
# v5.2.5 regression (CHG-185): pre-cmd anti-bypass (--no-verify / -n / env / hooksPath) & dynamic command_guard contract
_cm1=$(printf '{"toolCall":{"args":{"CommandLine":"git commit -m \\"x\\" --no-verify"}}}' | bash scripts/agent-gate --stage pre-cmd 2>&1); _cm1rc=$?; _cm2=$(bash scripts/agent-gate --stage pre-cmd --cmd "git -C /tmp commit -n -m x" 2>&1); _cm2rc=$?; _cm3=$(bash scripts/agent-gate --stage pre-cmd --cmd "AGENT_GUARD_FRESH_CLONE=0 git commit -m x" 2>&1); _cm3rc=$?; _cm4=$(bash scripts/agent-gate --stage pre-cmd --cmd "git log -n 5" 2>&1); _cm4rc=$?
report "T48 TC-1872 pre-cmd blocks --no-verify, git commit -n, and bypass env with GATE-E125 while allowing normal git log -n" "2:1:2:2:0" "$_cm1rc:$(grep -c 'GATE-E125' <<< "$_cm1"):$_cm2rc:$_cm3rc:$_cm4rc"
_cg1=$(python3 -c 'import sys,json; d=json.loads(sys.argv[1]); print(int("pre-cmd" in d["events"]["PreToolUse"]["command_guard"]["command"]))' "$_pc" 2>/dev/null || echo 0); _cg2=$(python3 -c 'import sys,json; d=json.loads(sys.argv[1]); print(int("pre-cmd" in d["PreToolUse"]["command_guard"]["command"]))' "$_pg" 2>/dev/null || echo 0)
report "T48 TC-1873 print-contract & print-global-contract declare command_guard pre-cmd and SKILL mandates verify-wiring loop" "1:1:1" "$_cg1:$_cg2:$(grep -c 'pre-cmd' "$ROOT/SKILL.md")"
mkdir -p docs/changes/CHG-927; printf '{"change_id":"CHG-927","risk_level":"L1","spec_author":"a","implementation_owner":"b","test_owner":"c","review_owner":"d"}\n' > docs/changes/CHG-927/00-governance.json; printf '# 01-brief\n> 交付触发点：x\n> 背景输入：y\n## 1. 目标\n- REQ-1\n## 2. 用户整体确认记录\n- 确认结论：ok\n- 确认状态：已整体确认\n## 影响范围\n- src/a.js\n## 风险\n- low\n## 候选方案与取舍\n- A\n## 测试思路\n- unit\n' > docs/changes/CHG-927/01-brief.md; printf '# 03-verify\n> 交付触发点：x\n> 背景输入：y\n' > docs/changes/CHG-927/03-verify.md; printf '## 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=0\n\x60\x60\x60\n' >> docs/changes/CHG-927/03-verify.md; printf 'docs/\n' > .gitignore; echo CHG-927 > .git/agent-governance/active-change; git add .gitignore src/a.js; git -c user.email=t@t -c user.name=t commit -qm "feat: CHG-927 init" >/dev/null 2>&1; printf 'export const y=2;\n' > src/a.js; git add src/a.js; git -c user.email=t@t -c user.name=t commit -qm "feat: CHG-927 upd" >/dev/null 2>&1; _gi1=$(bash scripts/agent-gate --stage ci --base HEAD~1 2>&1); _gi1rc=$?; mv docs/changes/CHG-927 docs/changes/CHG-927.bak; _gi2=$(bash scripts/agent-gate --stage ci --base HEAD~1 2>&1); _gi2rc=$?; mv docs/changes/CHG-927.bak docs/changes/CHG-927; : > .gitignore; _gi3=$(bash scripts/agent-gate --stage ci --base HEAD~1 2>&1); _gi3rc=$?
report "T48 TC-1874 branch gate allows gitignored local complete docs, still blocks missing local docs or non-gitignored code-only diff" "0:2:1:2:1" "$_gi1rc:$_gi2rc:$(grep -c 'GATE-E66' <<< "$_gi2"):$_gi3rc:$(grep -c 'GATE-E66' <<< "$_gi3")"
_fc=$(bash scripts/agent-gate --stage pre-cmd --cmd "printf 'CHG-7' > .git/agent-governance/active-change" 2>&1); _fcrc=$?; _bt=$(mktemp -d); ( cd "$_bt" && git init -q ); _bo=$(bash "$ROOT/scripts/bootstrap.sh" --guard "$_bt" 2>&1 || true); rm -rf "$_bt"
report "T48 TC-1875 pre-push preserves active change, pre-cmd blocks forging active-change, and bootstrap reports missing wiring" "0:2:1:1" "$(grep -c '^ *scripts/agent-gate end' "$ROOT/resources/templates/pre-push" || true):$_fcrc:$(grep -c 'GATE-E125' <<< "$_fc"):$(grep -c 'ACTION REQUIRED:.*--print-contract.*--verify-wiring' <<< "$_bo")"
# v5.2.9 convergence & target-repo E2E (CHG-189 / FU-18801)
_e89=$(mktemp -d); ( cd "$_e89" && git init -q && git config user.email t@t && git config user.name t && echo init > README.md && git add -A && git commit -qm init && bash "$ROOT/scripts/bootstrap.sh" --all "$_e89" >/dev/null 2>&1 && echo 'project-owned notes' >> AGENTS.md && printf '# retired managed suite\n' > tests/run-tests.sh && printf '%s tests/run-tests.sh\n' "$(cksum tests/run-tests.sh | awk '{print $1}')" >> .dev-standards-manifest && git add -A && git commit -qm "chore: seed" && bash "$ROOT/scripts/bootstrap.sh" --upgrade --all "$_e89" >/dev/null 2>&1 && grep -qFx 'project-owned notes' AGENTS.md && grep -qF 'docs/methodologies/review-intelligence.md' AGENTS.md && git config core.hooksPath .githooks && git add -A && git commit -qm "chore: CHG-999 upgrade" >/dev/null 2>&1 ); _e89rc=$?
report "T48 TC-1890 target-repo upgrade prunes space-delimited manifest, clears ghost, fixes resources/methodologies link, and passes real git commit (E160)" "0:0:0:0" "$_e89rc:$([[ -f "$_e89/tests/run-tests.sh" ]] && echo 1 || echo 0):$(grep -c '"missing"' "$_e89/governance.manifest.json" 2>/dev/null || true):$(grep -c 'resources/methodologies/' "$_e89/AGENTS.md" 2>/dev/null || true)"; rm -rf "$_e89"
cp "$ROOT/resources/templates/session-gate.sh" scripts/session-gate.sh; _p89a=$(bash scripts/agent-gate --stage pre-cmd --cmd "git config core.hooksPath .githooks" 2>&1; echo $?); _p89b=$(bash scripts/agent-gate --stage pre-cmd --cmd 'git commit -m "fix --no-verify doc"' 2>&1; echo $?); _p89c=$(bash scripts/agent-gate --stage pre-write --file "/tmp/outside_repo.py" >/dev/null 2>&1; echo $?); _p89d=$(bash "$ROOT/resources/templates/install-hook-adapter.sh" --client codex >/dev/null 2>&1; echo $?)
_s89=$(printf '{"tool_name":"Edit","tool_input":{"file_path":"src/a.js"}}' | bash scripts/session-gate.sh check >/dev/null 2>&1; echo $?)
rm -f .agent-state/last-delivery.json; bash scripts/agent-gate --stage staged >/dev/null 2>&1 || true; _sh89=$(bash scripts/agent-gate --stage shift >/dev/null 2>&1; echo $?)
report "T48 TC-1891 pre-cmd/pre-write/codex/v5-session-gate/staged-shift convergence checks all pass" "0:0:0:0:0:0" "${_p89a##*$'\n'}:${_p89b##*$'\n'}:$_p89c:$_p89d:$_s89:$_sh89"
new_repo
_d=docs/changes/CHG-1
mkdir -p "$_d" .git/agent-governance
printf 'CHG-1\n' > .git/agent-governance/active-change
printf '{"change_id":"CHG-1","risk_level":"L2","spec_author":"s","implementation_owner":"i","test_owner":"t","review_owner":"r"}\n' > "$_d/00-governance.json"
cat > "$_d/01-brief.md" <<'EOF'
# Brief
> 交付触发点：确认后
> 背景输入：业务订单
## 用户整体确认记录
- 确认结论：用户确认订单统计与列表一致。
- 确认状态：已整体确认
## 影响范围
订单列表与统计。
## 风险
统计条件可能漂移。
## 候选方案与取舍
复用查询条件。
## 测试思路
对比列表与统计。
| REQ | 描述 | 验收 |
|---|---|---|
| REQ-1 | 订单计数 | 列表总数等于统计 |
EOF
cat > "$_d/02-design.md" <<'EOF'
# Design
## 业务影响
列表与统计共享订单查询。
## 风险
过滤条件可能不一致。
## 回滚策略
恢复原查询并回归。
## 既有范式关系
DES-1 REQ-1 T-1 复用订单查询。
## 历史相似检索
检索订单统计缺陷并验证两个入口。
EOF
printf '# Verify\n- TC-1 REQ-1 cmd: bash tests/orders.sh expect: count equals list\n## 执行记录\n待执行\n' > "$_d/03-verify.md"
printf '{"change_id":"CHG-1","rows":[{"req":"REQ-1","des":"DES-1","task":"T-1","tc":"TC-1","behavior":"true","status":"pending"}]}\n' > "$_d/rtvm.json"
cp "$_d/01-brief.md" "$_d/brief.saved"
python3 -c 'from pathlib import Path; p=Path("'"$_d"'/01-brief.md"); p.write_text(p.read_text().replace("| REQ-1 | 订单计数 | 列表总数等于统计 |", "| REQ-1 |   |   |"))'
bash scripts/agent-gate --stage spec >/dev/null 2>&1; _empty_spec=$?
mv "$_d/brief.saved" "$_d/01-brief.md"
report "T48 CHG-191 rejects an empty requirement row" 2 "$_empty_spec"
cp "$_d/rtvm.json" "$_d/rtvm.saved"
printf '{"change_id":"CHG-999","req":"REQ-1","rows":[]}\n' > "$_d/rtvm.json"
bash scripts/agent-gate --stage spec >/dev/null 2>&1; _empty_matrix=$?
mv "$_d/rtvm.saved" "$_d/rtvm.json"
report "T48 CHG-191 rejects empty or foreign RTVM" 2 "$_empty_matrix"
for _stage in spec design testplan; do bash scripts/agent-gate --stage "$_stage" >/dev/null 2>&1; done; cp "$_d/03-verify.md" "$_d/verify.saved"
bash scripts/agent-gate --stage pre-write --file src/order.py >/dev/null 2>&1; _ready=$?
printf '实际执行结果\n' >> "$_d/03-verify.md"
bash scripts/agent-gate --stage pre-write --file src/order.py >/dev/null 2>&1; _results=$?
printf -- '- TC-100 REQ-10 cmd: bash tests/orders.sh expect: count\n' > "$_d/03-verify.md"
bash scripts/agent-gate --stage testplan >/dev/null 2>&1; _mismatch=$?; printf '\x60\x60\x60text\n- TC-1 REQ-1 cmd: bash tests/orders.sh expect: count\n\x60\x60\x60\n' > "$_d/03-verify.md"; bash scripts/agent-gate --stage testplan >/dev/null 2>&1; _fenced=$?; printf '\x60\x60\x60\x60md\n\x60\x60\x60sh\n- TC-1 REQ-1 cmd: bash tests/orders.sh expect: count\n\x60\x60\x60\n\x60\x60\x60\x60\n' > "$_d/03-verify.md"; bash scripts/agent-gate --stage testplan >/dev/null 2>&1; _nested_fence=$?
mv "$_d/verify.saved" "$_d/03-verify.md"; cp "$_d/01-brief.md" "$_d/brief.saved"; printf '\n变更上游需求\n' >> "$_d/01-brief.md"
bash scripts/agent-gate --stage pre-write --file src/order.py >/dev/null 2>&1; _stale=$?
mv "$_d/brief.saved" "$_d/01-brief.md"; bash scripts/agent-gate --stage pre-write --file src/order.py >/dev/null 2>&1; _restored=$?; sed 's/CHG-1/CHG-9/' "$_d/rtvm.json" > "$_d/rtvm.tmp"; mv "$_d/rtvm.tmp" "$_d/rtvm.json"
bash scripts/agent-gate --stage pre-write --file src/order.py >/dev/null 2>&1; _foreign=$?
sed 's/CHG-9/CHG-1/' "$_d/rtvm.json" > "$_d/rtvm.tmp"; mv "$_d/rtvm.tmp" "$_d/rtvm.json"
report "T48 CHG-191 foreign RTVM invalidates receipt" "0:2" "$_restored:$_foreign"
report "T48 CHG-191 stage receipts bind inputs, ignore results and reject mismatched IDs" "0:0:2:2:2:2" "$_ready:$_results:$_mismatch:$_stale:$_fenced:$_nested_fence"
cp "$ROOT/resources/templates/install-hook-adapter.sh" scripts/install-hook-adapter
cp "$ROOT/resources/templates/session-gate.sh" scripts/session-gate.sh
bash scripts/install-hook-adapter --client codex >/dev/null 2>&1; _codex=$?
bash scripts/install-hook-adapter --verify-wiring .codex/hooks.json >/dev/null 2>&1; _valid=$?
cp .codex/hooks.json .codex/complete.json; _profiles=""; _setup_ok=1
for _part in complete session shell file session-gate.sh agent-gate patch; do
  python3 - "$_part" <<'PYHOOK' || _setup_ok=0
import json,sys; d=json.load(open(".codex/complete.json")); h=d["hooks"]; part=sys.argv[1]
if part=="session": assert h.pop("SessionStart")
if part in ("shell","file","patch"):
    entries=h["PreToolUse"]; matches=[i for i,e in enumerate(entries) if ("Bash" in e.get("matcher","")) == (part=="shell")]; assert len(matches)==1
    if part=="patch": assert "apply_patch" in entries[matches[0]]["matcher"]; entries[matches[0]]["matcher"]="Write|Edit"
    else: del entries[matches[0]]
json.dump(d,open(".codex/hooks.json","w"))
PYHOOK
  if [[ "$_part" == *-gate* ]]; then mv "scripts/$_part" "scripts/$_part.saved" || _setup_ok=0; fi
  _profile=$(AGENT_RUNTIME=codex bash "$GATE_SRC" runtime-profile --json --no-write); _profile_rc=$?
  if [[ "$_part" == *-gate* ]]; then mv "scripts/$_part.saved" "scripts/$_part" || _setup_ok=0; fi
  _profiles="$_profiles$_profile_rc:$(python3 -c 'import json,sys; d=json.load(sys.stdin);
print("full" if d["coverage_level"]=="full" else "partial" if d["coverage_level"] in ("unknown","write-tool-only","git-only") else "invalid")' <<< "$_profile") "
done
[[ "$_setup_ok" == 1 ]] || _profiles+=" setup-error"
bash scripts/install-hook-adapter --verify-wiring .codex/hooks.json >/dev/null 2>&1; _missing=$?
cp .codex/complete.json .codex/hooks.json; rm -f .codex/complete.json
report "T48 CHG-191 incomplete wiring is never full" "0:full 0:partial 0:partial 0:partial 0:partial 0:partial 0:partial " "$_profiles"
report "T48 CHG-191 Codex wiring requires patch interception" "0:0:2" "$_codex:$_valid:$_missing"
bash scripts/install-hook-adapter --client cursor >/dev/null 2>&1; _cursor=$?
_hook_out=$(printf '{"tool_name":"Write","tool_input":{"file_path":"README.md"}}' | bash scripts/agent-gate --cursor-hook pre-write)
grep -q '"permission":"allow"' <<< "$_hook_out"; _allow=$?
_hook_out=$(printf '{"tool_name":"Shell","tool_input":{"command":"git commit --no-verify"}}' | bash scripts/agent-gate --cursor-hook pre-cmd)
grep -q '"permission":"deny"' <<< "$_hook_out"; _deny=$?
bash scripts/install-hook-adapter --verify-wiring .cursor/hooks.json >/dev/null 2>&1; _cursor_wiring=$?
report "T48 CHG-191 Cursor hooks return decisions and block bypass" "0:0:0:0" "$_cursor:$_allow:$_deny:$_cursor_wiring"
python3 -c 'import json; p=".cursor/hooks.json"; d=json.load(open(p)); d["hooks"]["preToolUse"][0]["matcher"]="Write|Edit"; json.dump(d,open(p,"w"))'
bash scripts/install-hook-adapter --verify-wiring .cursor/hooks.json >/dev/null 2>&1
report "T48 CHG-191 Cursor accepts Write and Edit without Codex apply_patch" 0 $?
python3 - <<'PYTESTCURSOR'
import json
p=".cursor/hooks.json"
d=json.load(open(p))
h=d["hooks"]
h["preToolUse"]=[{"matcher":"Write","command":"scripts/agent-gate --stage pre-write"},
                 {"matcher":"Read","command":"echo user-hook"}]
h["stop"]=[{"command":"scripts/agent-gate --stage stop"}]
json.dump(d,open(p,"w"))
PYTESTCURSOR
bash scripts/install-hook-adapter --verify-wiring .cursor/hooks.json >/dev/null 2>&1; _legacy=$?
bash scripts/install-hook-adapter --client cursor >/dev/null 2>&1; _migrate=$?
bash scripts/install-hook-adapter --verify-wiring .cursor/hooks.json >/dev/null 2>&1; _migrated=$?
grep -q 'echo user-hook' .cursor/hooks.json; _preserved=$?
python3 -c 'import json; p=".cursor/hooks.json"; d=json.load(open(p)); d["hooks"]["preToolUse"][0]["failClosed"]=False; json.dump(d,open(p,"w"))'
bash scripts/install-hook-adapter --verify-wiring .cursor/hooks.json >/dev/null 2>&1; _open=$?
report "T48 CHG-191 migrates legacy Cursor safely and rejects fail-open hooks" "2:0:0:0:2" "$_legacy:$_migrate:$_migrated:$_preserved:$_open"
python3 -c 'import json; p="docs/changes/CHG-1/00-governance.json"; d=json.load(open(p)); d["risk_level"]="L1"; json.dump(d,open(p,"w"))'
bash scripts/agent-gate begin CHG-1 >/dev/null 2>&1
bash scripts/agent-gate --stage spec >/dev/null 2>&1
printf '## 3. 实跑原始输出\n\x60\x60\x60text\n# 粘贴真实命令输出与退出码\n\x60\x60\x60\n' > "$_d/03-verify.md"
_before=$(bash scripts/agent-gate next CHG-1 --json)
printf '## 3. 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=1\n\x60\x60\x60\n' > "$_d/03-verify.md"
_failed=$(bash scripts/agent-gate next CHG-1 --json); _hint=$(bash scripts/agent-gate advance CHG-1 2>&1); _hint_rc=$?
printf '## 3. 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=0\n\x60\x60\x60\n' > "$_d/03-verify.md"
_after=$(bash scripts/agent-gate next CHG-1 --json); _advance=$(bash scripts/agent-gate advance CHG-1 2>&1); _advance_rc=$?
report "T48 CHG-191 light change advances from implementation to delivery" "1:1" "$(grep -q '"current_stage":"implementation"' <<< "$_before" && echo 1 || echo 0):$(grep -q '"current_stage":"delivery"' <<< "$_after" && grep -q '"next_command":"scripts/agent-gate --stage stop"' <<< "$_after" && [[ "$_advance_rc" == 0 && "$_advance" == *"next: scripts/agent-gate --stage stop"* ]] && echo 1 || echo 0)"
report "T48 CHG-191 failed light run stays in implementation" 1 "$(grep -q '"current_stage":"implementation"' <<< "$_failed" && grep -q '"next_command":"scripts/agent-gate advance CHG-1"' <<< "$_failed" && [[ "$_hint_rc" == 1 && "$_hint" == *"record a successful run"* ]] && echo 1 || echo 0)"
printf '## 3. 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=1\n\x60\x60\x60\n\x60\x60\x60text\nexit_code=0\n\x60\x60\x60\n' > "$_d/03-verify.md"
_split=$(bash scripts/agent-gate next CHG-1 --json)
report "T48 CHG-191 light command and result must share a block" 1 "$(grep -q '"current_stage":"implementation"' <<< "$_split" && echo 1 || echo 0)"
printf '## 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=1\nexit_code=0\n\x60\x60\x60\n' > "$_d/03-verify.md"
_conflict=$(bash scripts/agent-gate next CHG-1 --json)
printf '## 实跑原始输出\n\x60\x60\x60text\ncmd: test orders\nexit_code=0\ncmd: <missing>\nexit_code=-1\n\x60\x60\x60\n' > "$_d/03-verify.md"
_invalid=$(bash scripts/agent-gate next CHG-1 --json)
report "T48 CHG-191 rejects conflicting and incomplete results" "1:1" "$(grep -q '"current_stage":"implementation"' <<< "$_conflict" && echo 1 || echo 0):$(grep -q '"current_stage":"implementation"' <<< "$_invalid" && echo 1 || echo 0)"
mkdir -p nested
_nested=$(cd nested && printf '{"tool_name":"Write","tool_input":{"file_path":"README.md"}}' | bash ../scripts/agent-gate --cursor-hook pre-write)
report "T48 CHG-191 Cursor resolves gate from a subdirectory" 1 "$(grep -q '"permission":"allow"' <<< "$_nested" && echo 1 || echo 0)"
rm -f "$(git rev-parse --git-path agent-governance/active-change)"
_nested=$(cd nested && printf '{"tool_name":"Write","tool_input":{"file_path":"../src/order.py"}}' | bash ../scripts/agent-gate --cursor-hook pre-write)
report "T48 CHG-191 Cursor guards relative source paths from a subdirectory" 1 "$(grep -q '"permission":"deny"' <<< "$_nested" && echo 1 || echo 0)"
new_repo
mkdir -p docs/changes/BATCH-191/ src
printf '{"change_id":"CHG-191"}\n' > docs/changes/BATCH-191/00-governance.json
printf 'batch card\n' > docs/changes/BATCH-191.md
git add docs/changes/BATCH-191 docs/changes/BATCH-191.md
git -c core.hooksPath=/dev/null -c user.name=test -c user.email=test@test commit -qm fixture
mkdir -p "$(git rev-parse --git-path agent-governance)"; printf 'CHG-191\n' > "$(git rev-parse --git-path agent-governance/active-change)"
git rm -q docs/changes/BATCH-191.md
_batch=$(bash scripts/agent-gate --stage staged 2>&1 || true)
report "T48 CHG-191 protects active batch card deletion" 1 "$(grep -c 'GATE-E24' <<< "$_batch" || true)"
mkdir -p docs/changes/CHG-191; printf 'code\n' > src/order.py; git add -f docs/project src/order.py; git -c core.hooksPath=/dev/null -c user.name=test -c user.email=test@test commit -qm "feat: CHG-191 code"
printf 'docs\n' > README.md; git add README.md; git -c core.hooksPath=/dev/null -c user.name=test -c user.email=test@test commit -qm "docs: CHG-191 update"; _pure=$(printf 'Merge CHG-191\n' | git -c user.name=test -c user.email=test@test commit-tree "HEAD^{tree}" -p HEAD -p HEAD~1); git update-ref HEAD "$_pure"
_review_tip=$(bash -c 'gate_src=$1; set -- status; source "$gate_src" >/dev/null; load_gate_cold; validate_delivery(){ echo delivery; }; _cold_hol_g6(){ echo review; }; a=$(_cold_review_face .); b=$(_cold_review_face . "$(_cold_review_commit CHG-191)"); [[ -n "$a" && "$a" == "$b" ]] && echo same; validate_stop' _ "$GATE_SRC")
report "T48 CHG-191 review checks latest snapshot after code then docs" "$(printf 'same\ndelivery\nreview')" "$_review_tip"
new_repo
_merge_base=$(git rev-parse HEAD)
_merge_other=$(printf 'other\n' | git -c user.name=test -c user.email=test@test commit-tree "HEAD^{tree}" -p HEAD)
mkdir -p src
printf 'merge resolution\n' > src/订单.py; _untracked=$(bash -c 'gate_src=$1; set -- status; source "$gate_src" >/dev/null; load_gate_staged; working_code_changed && echo yes' _ "$GATE_SRC")
git add src/订单.py; printf 'no id\n' > "$(git rev-parse --git-path test-msg)"; _msg=$(bash -c 'gate_src=$1; set -- status; source "$gate_src" >/dev/null; load_gate_staged; validate_commit_msg "$(git rev-parse --git-path test-msg)"' _ "$GATE_SRC" 2>&1 || true)
_merge=$(printf 'merge resolution\n' | git -c user.name=test -c user.email=test@test commit-tree "$(git write-tree)" -p HEAD -p "$_merge_other")
git update-ref HEAD "$_merge"
_merge_out=$(BASE="$_merge_base" bash -c 'gate_src=$1; set -- status; source "$gate_src" >/dev/null; load_gate_cold; validate_causal_dag ci "$BASE"' _ "$GATE_SRC" 2>&1 || true)
report "T48 CHG-191 checks untracked and staged Unicode paths" "yes:1" "$_untracked:$(grep -c GATE-E68 <<< "$_msg" || true)"
report "T48 CHG-191 rejects unattributed merge resolution" 1 "$(grep -c 'GATE-E163' <<< "$_merge_out" || true)"
# CHG-194 (v5.2.12): P0 v5 templates, _tc_map_check target assertions, pre-cmd/pre-write/enforcement/E164 CI
new_repo; mkdir -p src tests docs/changes/CHG-194T; printf 'test("ok", () => expect(1).toBe(1));\ndef test_login(): assert True\nfunc TestGo(t *T) {}\n#[test] fn rs_ok() {}\n' > tests/app.test.ts; printf 'export const x=1;\n' > src/a.ts
printf '# 04-review\n> 交付触发点：x\n> 背景输入：y\n- **生产主体**：claude / opus-4 / ses-1\n- **评审主体**：codex / gpt-5 / task-2\n## 2. 发现处置\n| 编号 | 发现 | 严重度 | 处置 | 证据 | 来源 |\n|---|---|---|---|---|---|\n| F1 | 空集崩溃 | 中 | 已修复 | a.ts:1 | 本次引入 |\n' > docs/changes/CHG-194T/04-review.md
printf '## TC 落点清单\n- TC-1: 由既有断言 tests/app.test.ts:1 承担（断言名：ok）\n- TC-2: 由既有断言 tests/app.test.ts:2 承担（断言名：test_login）\n- TC-3: 由既有断言 tests/app.test.ts:3 承担（断言名：TestGo）\n- TC-4: 由既有断言 tests/app.test.ts:4 承担（断言名：rs_ok）\n' > docs/changes/CHG-194T/03-verify.md
_r94=$(bash -c 'gate_src=$1; set -- status; source "$gate_src" >/dev/null; load_gate_cold; assert_finding_disposition docs/changes/CHG-194T docs/changes/CHG-194T/04-review.md && echo ok; printf "%s|%s|%s\n" "$(_cold_model_of docs/changes/CHG-194T/04-review.md 生产主体)" "$(_cold_model_of docs/changes/CHG-194T/04-review.md 评审主体)" "$(_tc_map_check docs/changes/CHG-194T/03-verify.md)"' _ "$GATE_SRC")
report "T48 TC-1941 v5 numbered 发现处置, separate L3 models, and non-bash _tc_map_check pass" "$(printf 'ok\nopus-4|gpt-5|')" "$_r94"
_p94=""; for _c in "git commit -anm x" 'git commit -anm "x"' "sh -c 'git commit --no-verify -m x'" "git -c core.hookspath=/dev/null commit -m x" "(git commit --no-verify -m x)" "chmod -x .githooks/pre-commit" "rm -f scripts/lib-gate-staged.sh" "AGENT_GUARD_SKIP_""VERIFY=1 git commit -m x" "git commit -mn x" 'git commit -am "fix -n flag"' 'git commit -m"fix -n flag"'; do bash scripts/agent-gate --stage pre-cmd --cmd "$_c" >/dev/null 2>&1; _p94="${_p94}$?:"; done
printf '{"command":"echo ok\\ngit commit --no-verify -m hi"}' | bash scripts/agent-gate --stage pre-cmd >/dev/null 2>&1; _p94="${_p94}$?:"
ln -sf ../src/a.ts docs/proxy.md; bash scripts/agent-gate --stage pre-write --file docs/proxy.md >/dev/null 2>&1; _p94="${_p94}$?:"; rm -f docs/proxy.md
bash scripts/agent-gate --stage pre-write --file .agent-governance.yml >/dev/null 2>&1; _p94="${_p94}$?:"
printf '{"tool_input":{"file_path":"C:\\\\Users\\\\dev\\\\repo\\\\src\\\\a.ts"}}' | bash scripts/agent-gate --stage pre-write >/dev/null 2>&1; _p94="${_p94}$?:"; printf '{"tool_input":{"file_path":"src\\\\a.ts"}}' | bash scripts/agent-gate --stage pre-write >/dev/null 2>&1; _p94="${_p94}$?:"
printf 'enforcement:\n  mode: strict\n' > .agent-governance.yml; git add .agent-governance.yml && git -c core.hooksPath=/dev/null commit -qm s; printf 'enforcement:\n  mode: advisory\n' > .agent-governance.yml
_p94="${_p94}$(bash scripts/agent-gate status --json | grep -c '"enforcement_mode":"strict"'):"; git checkout -- .agent-governance.yml
printf 'const k="%s%s";\n' "ghp_" "1234567890abcdef1234567890abcdef1234" > src/sec.ts; git add src/sec.ts && rm -f src/sec.ts
_p94="${_p94}$(bash scripts/agent-gate --stage staged 2>&1 | grep -c 'GATE-E164'):"; git -c core.hooksPath=/dev/null commit -qm leak
_p94="${_p94}$(bash scripts/agent-gate --stage ci --base HEAD~1 2>&1 | grep -c 'GATE-E164')"
report "T48 TC-1943 pre-cmd/pre-write/symlink/gov-file/Win-JSON/worktree-tamper/E164-CI hardening" "2:2:2:2:2:2:2:2:0:0:0:2:2:2:0:2:1:1:1" "$_p94"
cd "$ROOT"
}
# E160 豁免标注 — owner: geekma 期限: 2027-06-30 —— CHG-179 Tier3 降级（REQ-1795）使本文件中断言
# 由「rc=2 硬阻断」转为「rc=0 + WARN [Tier3-Retire @ <站点键>]」；非测试弱化，是 gate_soft 降级的应然行为。