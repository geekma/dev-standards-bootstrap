#!/usr/bin/env python3
"""Optional pure-stdlib fastpath for dev-standards-bootstrap (P3-3a / CHG-173).

Strictly stdlib-only (sys, re). Disabled cleanly via AGENT_GUARD_FORCE_BASH=1.
Every subcommand maintains byte-for-byte stdout/stderr/exit-code parity with Bash/awk.
"""
import csv
import datetime
import glob
import io
import json
import os
import re
import sys


def _jesc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\t", " ").replace("\r", " ").replace("\n", " ")


def _hesc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def cmd_metrics_summary(args):
    if len(args) not in (11, 15, 17):
        sys.stderr.write("lib-fastpath: metrics-summary expects 11, 15 or 17 args\n")
        return 2
    jmode, rpt, cutoff_s, retire, rrecall, dbugs_s, desc_s, derate, dfps_s, dreop_s, drrate = args[:11]
    cutoff = int(cutoff_s) if cutoff_s.lstrip("-").isdigit() else 0
    dbugs = int(dbugs_s) if dbugs_s.lstrip("-").isdigit() else 0
    desc = int(desc_s) if desc_s.lstrip("-").isdigit() else 0
    dfps = int(dfps_s) if dfps_s.lstrip("-").isdigit() else 0
    dreop = int(dreop_s) if dreop_s.lstrip("-").isdigit() else 0

    c = l0 = l1 = l2 = l3 = ready = rr = ftot = fint = fpre = fr_tot = dfreq = fpc = 0
    lts = []
    frc = {}

    for line in sys.stdin.read().splitlines():
        if '"change_id":' in line:
            c += 1
            if '"risk_level":"L0"' in line:
                l0 += 1
            elif '"risk_level":"L1"' in line:
                l1 += 1
            elif '"risk_level":"L2"' in line:
                l2 += 1
            elif '"risk_level":"L3"' in line:
                l3 += 1
            is_r = 1 if '"delivery_ready":true' in line else 0
            if is_r:
                ready += 1
            m = re.search(r'"changelog_ts":([0-9]+)', line)
            if m:
                ts = int(m.group(1))
                if is_r and (cutoff <= 0 or ts >= cutoff):
                    dfreq += 1
            m = re.search(r'"intent_to_changelog_s":([0-9]+)', line)
            if m:
                lts.append(int(m.group(1)) / 3600.0)
            m = re.search(r'"review_rounds":([0-9]+)', line)
            if m:
                rv = int(m.group(1))
                rr += rv
                if rv <= 1:
                    fpc += 1
            m = re.search(r'"findings_total":([0-9]+)', line)
            if m:
                ftot += int(m.group(1))
            m = re.search(r'"findings_introduced":([0-9]+)', line)
            if m:
                fint += int(m.group(1))
            m = re.search(r'"findings_pre_existing":([0-9]+)', line)
            if m:
                fpre += int(m.group(1))
        if '"friction_code":' in line:
            m_fc = re.search(r'"friction_code":"([^"]+)"', line)
            if m_fc:
                fc = m_fc.group(1)
                m_cnt = re.search(r'"count":([0-9]+)', line)
                if m_cnt:
                    fn = int(m_cnt.group(1))
                    fr_tot += fn
                    frc[fc] = frc.get(fc, 0) + fn

    top_code = "none"
    top_n = 0
    if c > 0:
        ravg = f"{rr / c:.2f}"
        fprate = f"{fpc / c:.4f}"
    else:
        ravg = "null"
        fprate = "null"
    for k, val in sorted(frc.items()):
        if val > top_n or (val == top_n and k < top_code):
            top_n = val
            top_code = k
    lts.sort()
    nl = len(lts)
    if nl > 0:
        lt_med = f"{lts[(nl + 1) // 2 - 1]:.2f}"
        p9i = min((nl * 9 + 9) // 10, nl)
        lt_p90 = f"{lts[p9i - 1]:.2f}"
    else:
        lt_med = "null"
        lt_p90 = "null"
    cfr = f"{desc / (ready + desc):.2f}" if (ready + desc) > 0 else "null"

    doc_overhead, eng_ratio, beh_ratio, esc_rule_rate = (args[11], args[12], args[13], args[14]) if len(args) >= 15 else ("null", "null", "null", "null")
    doc_base, hard_codes = (args[15], args[16]) if len(args) >= 17 else ("null", "null")
    if rpt == "md":
        sys.stdout.write(
            "# Governance Metrics Report\n\n| Metric | Value |\n|---|---|\n"
            f"| Changes (Ready) | {c} ({ready}) |\n| Delivery Freq (30d) | {dfreq} |\n"
            f"| Lead Time Median / P90 (h) | {lt_med} / {lt_p90} |\n| Local Change Failure Rate | {cfr} |\n"
            f"| First Pass Rate / Recall | {fprate} / {rrecall} |\n| Top Friction | {top_code} ({top_n}, total={fr_tot}) |\n"
            f"| Rule Retirement Candidates | {retire} |\n| doc_overhead_ratio | {doc_overhead} |\n| doc_overhead_base | {doc_base} |\n| engineering_finding_ratio | {eng_ratio} |\n| behavior_tc_ratio | {beh_ratio} |\n| escaped_defect_to_rule_rate | {esc_rule_rate} |\n| hard_gate_codes | {hard_codes} |\n"
        )
    elif rpt == "html":
        sys.stdout.write(
            '<!doctype html><html><head><meta charset="utf-8"><title>Governance Metrics</title>'
            "<style>body{font-family:system-ui,sans-serif;max-width:780px;margin:2rem auto;padding:0 1rem}"
            "table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccc;padding:6px 10px;text-align:left}</style></head><body>"
            "<h1>Governance Metrics Report</h1><table><tr><th>Metric</th><th>Value</th></tr>"
            f"<tr><td>Changes (Ready)</td><td>{c} ({ready})</td></tr><tr><td>Delivery Freq (30d)</td><td>{dfreq}</td></tr>"
            f"<tr><td>Lead Time Median / P90 (h)</td><td>{lt_med} / {lt_p90}</td></tr><tr><td>Local Change Failure Rate</td><td>{cfr}</td></tr>"
            f"<tr><td>Top Friction</td><td>{_hesc(top_code)} ({top_n})</td></tr><tr><td>Rule Retirement Candidates</td><td>{_hesc(retire)}</td></tr><tr><td>doc_overhead_ratio</td><td>{doc_overhead}</td></tr><tr><td>doc_overhead_base</td><td>{_hesc(doc_base)}</td></tr><tr><td>engineering_finding_ratio</td><td>{eng_ratio}</td></tr><tr><td>behavior_tc_ratio</td><td>{beh_ratio}</td></tr><tr><td>escaped_defect_to_rule_rate</td><td>{esc_rule_rate}</td></tr><tr><td>hard_gate_codes</td><td>{hard_codes}</td></tr></table></body></html>\n"
        )
    elif jmode == "1":
        sys.stdout.write(
            f'{{"changes":{c},"by_risk":{{"L0":{l0},"L1":{l1},"L2":{l2},"L3":{l3}}},"delivery_ready":{ready},'
            f'"review_rounds":{rr},"findings_total":{ftot},"findings_introduced":{fint},"findings_pre_existing":{fpre},'
            f'"friction_events":{fr_tot},"top_friction":"{_jesc(top_code)}","bugs_total":{dbugs},"escaped_bugs":{desc},'
            f'"escape_rate":{derate},"fingerprints_total":{dfps},"reopened_fingerprints":{dreop},'
            f'"same_fp_reopen_rate":{drrate},"rework_rounds_avg":{ravg},"first_pass_rate":{fprate},'
            f'"review_recall":{rrecall},"lead_time_median_h":{lt_med},"lead_time_p90_h":{lt_p90},'
            f'"delivery_freq_30d":{dfreq},"local_change_failure_rate":{cfr},"rule_retirement_candidates":{retire},' \
            f'"doc_overhead_ratio":{doc_overhead},"engineering_finding_ratio":{eng_ratio},"behavior_tc_ratio":{beh_ratio},"escaped_defect_to_rule_rate":{esc_rule_rate},"doc_overhead_base":"{_jesc(doc_base)}","hard_gate_codes":{hard_codes}}}\n'
        )
    else:
        sys.stdout.write(
            f"metrics summary: changes={c} (L0={l0} L1={l1} L2={l2} L3={l3}) delivery_ready={ready}\n"
            f"metrics dora: lead_time_median_h={lt_med} lead_time_p90_h={lt_p90} delivery_freq_30d={dfreq} local_change_failure_rate={cfr}\n"
            f"metrics reviews: rounds={rr} findings_total={ftot} introduced={fint} pre_existing={fpre}\n"
            f"metrics friction: events={fr_tot} top={top_code} ({top_n}) retirement={retire}\n"
            f"metrics review: rework_rounds_avg={ravg} first_pass_rate={fprate} review_recall={rrecall}\n"
            f"metrics defects: bugs={dbugs} escaped={desc} escape_rate={derate} fingerprints={dfps} reopened={dreop} same_fp_reopen_rate={drrate}\n"
            f"metrics budget: doc_overhead_ratio={doc_overhead} doc_overhead_base={doc_base} engineering_finding_ratio={eng_ratio} behavior_tc_ratio={beh_ratio} escaped_defect_to_rule_rate={esc_rule_rate}\n"
            f"metrics gates: hard_gate_codes={hard_codes} (Tier2-HardBlock UNION GATE_SOFT_DENY; target <=25)\n"
        )
    return 0


def cmd_friction(args):
    if len(args) != 3:
        sys.stderr.write("lib-fastpath: friction expects 3 args\n")
        return 2
    top = int(args[0])
    jmode = int(args[1])
    path = args[2]

    tot = 0
    bc = {}
    bk = {}
    bchg = {}
    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.rstrip("\r\n")
            cols = line.split("\t")
            if len(cols) < 2:
                continue
            code = cols[0]
            cid = cols[2] if len(cols) >= 4 and cols[2] != "" else "-"
            kind = cols[3] if len(cols) >= 4 and cols[3] != "" else "DIE"
            tot += 1
            bc[code] = bc.get(code, 0) + 1
            bk[kind] = bk.get(kind, 0) + 1
            if cid != "-":
                bchg[cid] = bchg.get(cid, 0) + 1

    sorted_codes = sorted(bc.items(), key=lambda kv: (-kv[1], kv[0]))
    sorted_changes = sorted(bchg.items(), key=lambda kv: (-kv[1], kv[0]))
    sorted_kinds = sorted(bk.items(), key=lambda kv: kv[0])
    top3_n = sum(v for _, v in sorted_codes[:3])
    top3_pct = (top3_n * 100.0 / tot) if tot > 0 else 0.0

    if jmode == 1:
        kinds_str = ",".join(f'"{_jesc(k)}":{v}' for k, v in sorted_kinds)
        codes_str = ",".join(f'{{"code":"{_jesc(k)}","count":{v}}}' for k, v in sorted_codes[:top])
        chgs_str = ",".join(f'{{"change_id":"{_jesc(k)}","count":{v}}}' for k, v in sorted_changes[:top])
        sys.stdout.write(
            f'{{"total":{tot},"top3_share_pct":{top3_pct:.1f},"by_kind":{{{kinds_str}}},"by_code":[{codes_str}],"by_change":[{chgs_str}]}}\n'
        )
    else:
        lines = [
            f"friction-report: total={tot}",
            f"  Top-3 blocker share: {top3_pct:.1f}%",
            "  by_kind:" + "".join(f" {k}={v}" for k, v in sorted_kinds),
            "  top_codes:",
        ]
        for k, v in sorted_codes[:top]:
            lines.append(f"    {k:<14} {v}")
        if sorted_changes:
            lines.append("  top_changes:")
            for k, v in sorted_changes[:top]:
                lines.append(f"    {k:<14} {v}")
        sys.stdout.write("\n".join(lines) + "\n")
    return 0


def _pc_trim(s):
    s = re.sub(r"^[ \t`]+|[ \t`]+$", "", s)
    s = re.sub(r"<!--[^>]*-->", "", s)
    return re.sub(r"^[ \t]+|[ \t]+$", "", s)


def cmd_plan_check(args):
    if len(args) != 2:
        sys.stderr.write("lib-fastpath: plan-check expects 2 args\n")
        return 2
    jmode = int(args[0])
    path = args[1]

    ci, cdep, cst, cest, cact = 1, 3, 5, -1, -1
    order = []
    seen = {}
    depstr = {}
    est = {}
    rc = 0
    rsum = 0.0
    done_c = 0
    blk_c = 0

    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for raw in fh:
            line = raw.rstrip("\r\n")
            if not re.match(r"^[ \t]*\|", line):
                continue
            parts = line.split("|")
            nf = len(parts)
            if nf < 4:
                continue
            f1 = _pc_trim(parts[1])
            if re.match(r"^-+$", f1):
                continue
            if f1 == "任务" or re.match(r"^(task|id)([ \t（(]|编号|$)", f1, re.I):
                for i in range(1, nf - 1):
                    h = _pc_trim(parts[i]).lower()
                    if re.match(r"^(任务|task|id)", h):
                        ci = i
                    elif re.search(r"依赖|depend", h):
                        cdep = i
                    elif re.search(r"状态|status", h):
                        cst = i
                    elif re.search(r"预估|est_h|est", h):
                        cest = i
                    elif re.search(r"实耗|actual_h|actual", h):
                        cact = i
                continue
            tid = _pc_trim(parts[ci]) if 0 <= ci < nf - 1 else ""
            tid = re.sub(r"（.*$", "", tid)
            tid = re.sub(r"\(.*$", "", tid)
            tid = _pc_trim(tid)
            if not re.match(r"^(T|TASK)[-A-Za-z0-9_]*[0-9]", tid):
                continue
            if tid not in seen:
                order.append(tid)
                seen[tid] = len(order)
            depstr[tid] = _pc_trim(parts[cdep]) if 0 <= cdep < nf - 1 else ""
            st = _pc_trim(parts[cst]) if 0 <= cst < nf - 1 else ""
            if re.search(r"完成|done", st):
                done_c += 1
            elif re.search(r"阻断|blocked", st):
                blk_c += 1
            eh = _pc_trim(parts[cest]) if 0 <= cest < nf - 1 else ""
            ah = _pc_trim(parts[cact]) if 0 <= cact < nf - 1 else ""
            if re.match(r"^[0-9]+(\.[0-9]+)?$", eh) and float(eh) > 0:
                est_val = float(eh)
                if re.match(r"^[0-9]+(\.[0-9]+)?$", ah) and float(ah) > 0:
                    rc += 1
                    rsum += float(ah) / est_val
            else:
                est_val = 1.0
            est[tid] = est_val

    indeg = {u: 0 for u in order}
    fout = {u: 0 for u in order}
    adj = {u: [] for u in order}
    has_edge = set()
    for u in order:
        ds = depstr[u]
        if ds != "" and ds != "无" and ds.lower() != "none" and ds != "-":
            for tok in re.split(r"[,;\s]+", ds):
                d = _pc_trim(tok)
                if d == "" or d == "无" or d == "-":
                    continue
                if d not in seen:
                    sys.stderr.write(f"plan-check: ERROR: task {u} depends on unknown task {d}\n")
                    return 1
                if (d, u) not in has_edge:
                    has_edge.add((d, u))
                    adj[d].append(u)
                    indeg[u] += 1
                    fout[d] += 1

    queue = []
    dist = {}
    prev = {}
    for u in order:
        if indeg[u] == 0:
            queue.append(u)
            dist[u] = est[u]
            prev[u] = ""
    qh = 0
    vis = 0
    while qh < len(queue):
        u = queue[qh]
        qh += 1
        vis += 1
        for v in adj[u]:
            if dist[u] + est[v] > dist.get(v, 0.0):
                dist[v] = dist[u] + est[v]
                prev[v] = u
            indeg[v] -= 1
            if indeg[v] == 0:
                queue.append(v)

    n = len(order)
    if vis < n:
        sys.stderr.write("plan-check: ERROR: dependency cycle detected\n")
        return 1

    mx = -1.0
    endn = ""
    for u in order:
        if dist[u] > mx:
            mx = dist[u]
            endn = u
    cp_list = []
    bn = endn
    bscore = -1.0
    cur = endn
    while cur != "":
        cp_list.append(cur)
        sc = est[cur] * 100.0 + fout[cur]
        if sc > bscore:
            bscore = sc
            bn = cur
        cur = prev.get(cur, "")
    cp_list.reverse()
    cp = " -> ".join(cp_list)
    cps = ",".join(f'"{x}"' for x in cp_list)
    ratio = f"{rsum / rc:.2f}" if rc > 0 else "null"

    if jmode == 1:
        sys.stdout.write(
            f'{{"status":"ok","tasks":{n},"completed":{done_c},"blocked":{blk_c},'
            f'"critical_path":[{cps}],"bottleneck":"{bn}","avg_est_ratio":{ratio}}}\n'
        )
    else:
        sys.stdout.write(
            f"plan-check: ok tasks={n} completed={done_c} blocked={blk_c} "
            f'critical_path={cp or "none"} bottleneck={bn or "none"} avg_est_ratio={ratio}\n'
        )
    return 0


def cmd_json_extract(args):
    if len(args) < 2:
        sys.stderr.write("lib-fastpath: json-extract expects <json-line> <key...>\n")
        return 2
    rec = args[0]
    vals = []
    for k in args[1:]:
        m = re.search(rf'.*"{re.escape(k)}"\s*:\s*"([^"]*)"', rec)
        vals.append(m.group(1) if m else "")
    sys.stdout.write("\t".join(vals) + "\n")
    return 0


def _jf(line, key):
    m = re.search(rf'"{re.escape(key)}"\s*:\s*"([^"]*)"', line)
    return m.group(1) if m else ""


def cmd_rtvm_check(args):
    if len(args) != 2:
        sys.stderr.write("lib-fastpath: rtvm-check expects <mode> <file>\n")
        return 2
    mode, path = args
    inrows = False
    has_rows = False
    has_cid = False
    bad = 0
    tot = 0
    ok = 0

    with open(path, "r", encoding="utf-8", errors="replace") as fh:
        for nr, raw in enumerate(fh, 1):
            line = raw.rstrip("\n").replace("\r", "")
            if re.search(r'"change_id"\s*:\s*"[^"]+"', line):
                has_cid = True
            if re.search(r'"rows"\s*:\s*\[', line):
                inrows = True
                has_rows = True
            if not inrows:
                continue
            if "]" in line:
                inrows = False
                if "{" not in line:
                    continue
            if re.search(r'"rows"\s*:\s*\[\s*\]', line):
                continue
            if re.search(r'"rows"\s*:\s*\[', line) and not re.search(r'"rows"\s*:\s*\[\s*\{', line):
                continue
            if re.match(r"^[ \t]*[\]}]+[ \t]*,?[ \t]*$", line):
                continue
            if re.match(r"^[ \t]*$", line):
                continue
            tot += 1
            if re.search(r"\}\s*,?\s*\{", line):
                sys.stderr.write(f"ERR\t{nr}\tconcatenated row objects\n")
                bad += 1
                continue
            req = _jf(line, "req")
            des = _jf(line, "des")
            task = _jf(line, "task")
            tc = _jf(line, "tc")
            st = _jf(line, "status")
            if not re.match(r"^REQ-[0-9]+$", req):
                sys.stderr.write(f"ERR\t{nr}\tinvalid req ({req})\n")
                bad += 1
                continue
            if des == "":
                sys.stderr.write(f"ERR\t{nr}\tempty des\n")
                bad += 1
                continue
            if task == "":
                sys.stderr.write(f"ERR\t{nr}\tempty task\n")
                bad += 1
                continue
            if tc != "-" and not re.match(r"^TC-[0-9]+([, ]+TC-[0-9]+)*$", tc):
                sys.stderr.write(f"ERR\t{nr}\tinvalid tc ({tc})\n")
                bad += 1
                continue
            if st not in ("verified", "pending", "waived", "failed"):
                sys.stderr.write(f"ERR\t{nr}\tinvalid status ({st})\n")
                bad += 1
                continue
            ok += 1
            if mode == "rows":
                sys.stdout.write(f"{req}\t{des}\t{task}\t{tc}\t{st}\n")

    if not has_cid or not has_rows:
        sys.stderr.write("ERR\t0\tmissing change_id or rows array\n")
        bad += 1
    if mode == "stats":
        sys.stdout.write(f"{tot}\t{ok}\t{bad}\n")
    return 1 if bad > 0 else 0


def cmd_hook_verify(args):
    if len(args) != 3:
        return 2
    import json, os, re, shlex, sys

    try:
        with open(args[0], encoding="utf-8") as f:
            hooks = json.load(f).get("hooks", {})
    except (ValueError, OSError, AttributeError):
        sys.exit(1)

    path = os.path.normpath(args[0]).replace("\\", "/")
    family = args[2] or ("cursor" if path.endswith(".cursor/hooks.json") else
                             "codex" if path.endswith(".codex/hooks.json") else
                             "generic" if path.endswith(".agents/hooks.json") else "claude")
    if family not in ("cursor", "codex", "claude", "generic") or not isinstance(hooks, dict):
        sys.exit(1)
    scripts_dir = args[1]
    if not all(os.path.isfile(os.path.join(os.getcwd(), scripts_dir, name))
               for name in ("session-gate.sh", "agent-gate")):
        sys.exit(1)

    def commands(event):
        entries = hooks.get(event, [])
        if not isinstance(entries, list):
            return
        for entry in entries:
            if not isinstance(entry, dict):
                continue
            if family == "cursor":
                if "hooks" in entry or (event == "preToolUse" and entry.get("failClosed") is not True):
                    continue
                items = [entry]
            else:
                items = entry.get("hooks", [])
            if not isinstance(items, list):
                continue
            for item in items:
                if isinstance(item, dict) and item.get("type", "command") == "command" and not item.get("async") and isinstance(item.get("command"), str):
                    yield entry.get("matcher", ""), item["command"]

    def invokes(command, script, args):
        root = os.getcwd()
        if args == ["--stage", "stop"] and command.endswith(" >/dev/null"):
            command = command[:-len(" >/dev/null")]
        command = command.replace('$(git rev-parse --show-toplevel)', root)
        command = command.replace('${CLAUDE_PROJECT_DIR:-.}', root)
        if re.search(r'[\n;|&<>]|\$\(', command):
            return False
        try:
            words = shlex.split(command)
        except ValueError:
            return False
        if words and words[0] == "MSYS_NO_PATHCONV=1":
            words = words[1:]
        if words and os.path.basename(words[0]) in ("bash", "bash.exe", "sh"):
            words = words[1:]
        return bool(words and os.path.realpath(words[0]) == os.path.realpath(os.path.join(root, scripts_dir, script)) and words[1:] == args)

    def matches(pattern, names):
        try:
            return any(re.fullmatch(pattern, name) for name in names)
        except (TypeError, re.error):
            return False

    if family == "cursor":
        start = any(not m and invokes(c, "session-gate.sh", ["start"]) for m, c in commands("sessionStart"))
        pre = list(commands("preToolUse"))
        write = any(matches(m, ("Write",)) and invokes(c, "agent-gate", ["--cursor-hook", "pre-write"]) for m, c in pre)
        edit = any(matches(m, ("Edit",)) and invokes(c, "agent-gate", ["--cursor-hook", "pre-write"]) for m, c in pre)
        shell = any(matches(m, ("Shell",)) and invokes(c, "agent-gate", ["--cursor-hook", "pre-cmd"]) for m, c in pre)
        stop = any(invokes(c, "agent-gate", ["--cursor-hook", "stop"]) for _, c in commands("stop"))
    else:
        starts = [m for m, c in commands("SessionStart") if invokes(c, "session-gate.sh", ["start"])]
        start = all(any(not m or matches(m, (source,)) for m in starts) for source in ("startup", "resume", "clear", "compact", "fork"))
        pre = list(commands("PreToolUse"))
        guarded = [m for m, c in pre if invokes(c, "agent-gate", ["--stage", "pre-write"])]
        write = any(matches(m, ("Write",) if family != "generic" else ("Write", "write_file")) for m in guarded)
        edit = any(matches(m, ("Edit",) if family != "generic" else ("Edit", "edit_file", "replace")) for m in guarded)
        shell = any(matches(m, ("Bash",) if family != "generic" else ("Bash", "Shell", "run_command")) and invokes(c, "agent-gate", ["--stage", "pre-cmd"]) for m, c in pre)
        stop = any(invokes(c, "agent-gate", ["--stage", "stop"]) for _, c in commands("Stop"))
        if family == "codex":
            write = write and any(matches(m, ("apply_patch",)) for m in guarded)
    sys.exit(0 if start and write and edit and shell and stop else 1)


def cmd_runtime_inspect(args):
    if len(args) != 1:
        sys.stderr.write("lib-fastpath: runtime-inspect expects <cfg>\n")
        return 2
    try:
        with open(args[0], "r", encoding="utf-8") as fh:
            d = json.load(fh)
    except Exception:
        return 0
    hooks = d.get("hooks") if isinstance(d, dict) else {}
    if not isinstance(hooks, dict):
        hooks = {}
    evs = [str(k) for k in hooks.keys()]
    pm = "unknown"
    for lst in hooks.values():
        if not isinstance(lst, list):
            continue
        for e in lst:
            if not isinstance(e, dict):
                continue
            m = str(e.get("matcher", "") or "")
            for hk in (e.get("hooks") if isinstance(e.get("hooks"), list) else [e]):
                cmd = hk.get("command", "") if isinstance(hk, dict) else ""
                if "agent-gate" in str(cmd) and "pre-write" in str(cmd):
                    pm = m if m else "all"
                    break
    bwi = '"unknown"'
    if pm not in ("", "unknown"):
        bwi = "true" if (pm in ("all", "*") or re.search(r'(^|\W)(bash|shell)(\W|$)', pm, re.I)) else "false"
    sys.stdout.write(json.dumps(evs, ensure_ascii=False, separators=(",", ":")) + "\t" + pm + "\t" + bwi + "\n")
    return 0


def cmd_doctor_hooks(args):
    if len(args) not in (1, 2):
        sys.stderr.write("lib-fastpath: doctor-hooks expects <settings> [scripts_dir]\n")
        return 2
    sdir = args[1] if len(args) == 2 and args[1] else "scripts"
    try:
        with open(args[0], "r", encoding="utf-8") as fh:
            d = json.load(fh)
    except Exception:
        sys.stdout.write("invalid JSON\n")
        return 0
    hooks = d.get("hooks") or {}
    anchor = '"${CLAUDE_PROJECT_DIR:-.}"/'

    def norm(c):
        c = c or ""
        c = re.sub(r'^MSYS_NO_PATHCONV=1\s+(?:"[^"]*?bash(?:\.exe)?"|(?:[^\n]*[/\\\s])?bash(?:\.exe)?)\s+', "", c)
        c = re.sub(r"^bash\s+", "", c)
        if c.startswith(anchor):
            c = c[len(anchor):]
        return re.sub(r"^\./", "", c)

    wirings = [
        ("SessionStart", "", f"{sdir}/session-gate.sh start"),
        ("PreToolUse", "Edit|Write", f"{sdir}/agent-gate --stage pre-write"),
        ("PreToolUse", "Bash", f"{sdir}/agent-gate --stage pre-cmd"),
        ("Stop", "", f"{sdir}/agent-gate --stage stop"),
        ("UserPromptSubmit", "", f"{sdir}/session-gate.sh count turn"),
        ("PostToolUse", "Bash|Grep|Glob|Read|Task", f"{sdir}/session-gate.sh count tool -"),
        ("PreToolUse", "Bash|Edit|Write|Task|Grep|Glob|Read", f"{sdir}/session-gate.sh check"),
    ]
    counts = {w: 0 for w in wirings}
    for st, lst in (hooks.items() if isinstance(hooks, dict) else []):
        if not isinstance(lst, list):
            continue
        for e in lst:
            if not isinstance(e, dict):
                continue
            m = e.get("matcher") or ""
            for hk in e.get("hooks") or []:
                if isinstance(hk, dict):
                    k = (st, m, norm(hk.get("command")))
                    if k in counts:
                        counts[k] += 1
    dups = [f"{k[0]}({k[1]})={v}" for k, v in counts.items() if v > 1]
    miss = [f"{k[0]}({k[1]})" for k, v in counts.items() if v == 0]
    if dups:
        sys.stdout.write("duplicate hooks: " + ", ".join(dups) + "\n")
    elif miss:
        sys.stdout.write("missing hooks: " + ", ".join(miss) + "\n")
    return 0


def _read_ds_version(repo_root):
    for rel in ("docs/DEVELOPMENT_STANDARDS.md", "resources/DEVELOPMENT_STANDARDS.md"):
        p = os.path.join(repo_root, rel)
        if os.path.isfile(p):
            try:
                with open(p, "r", encoding="utf-8", errors="replace") as fh:
                    m = re.search(r"规范版本：v([0-9]+\.[0-9]+\.[0-9]+)", fh.read())
                    if m:
                        return m.group(1)
            except Exception:
                pass
    return "unknown"


def cmd_export_evidence(args):
    if len(args) not in (6, 7, 8):
        sys.stderr.write("lib-fastpath: export-evidence expects <fmt> <repo_root> <chg> <sbom> <sast> <secret> [change_root] [change_dir]\n")
        return 2
    fmt, root, cid, sbom_p, sast_p, secret_p = args[:6]
    chg_root = args[6] if len(args) >= 7 and args[6] else os.path.join(root, "docs", "changes")
    cdir_arg = args[7] if len(args) >= 8 and args[7] else ""
    if fmt not in ("sarif", "json", "csv"):
        sys.stderr.write(f"agent-gate: export invalid format '{fmt}' (expected sarif|json|csv)\n")
        return 2
    now_utc = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    if not cid:
        ac = os.path.join(root, ".git", "agent-governance", "active-change")
        if os.path.isfile(ac):
            try:
                with open(ac, "r", encoding="utf-8", errors="replace") as fh:
                    cid = fh.read().strip()
            except Exception:
                cid = ""
    if not cid:
        cid = "none"
    cdir = cdir_arg if (cid != "none" and cdir_arg) else (os.path.join(chg_root, cid) if cid != "none" else "")
    cdir_rel = os.path.relpath(cdir, root).replace("\\", "/") if cdir else ""
    evidence = []
    if cdir and os.path.isfile(os.path.join(cdir, "00-governance.json")):
        try:
            with open(os.path.join(cdir, "00-governance.json"), "r", encoding="utf-8", errors="replace") as fh:
                raw_g = fh.read().strip()
            try:
                gd = json.loads(raw_g)
            except Exception:
                gd = json.loads(raw_g.splitlines()[0])
            evidence.append({
                "kind": "governance",
                "rule_id": "GOV-META",
                "severity": "note",
                "status": "pass",
                "source": f"{cdir_rel}/00-governance.json",
                "detail": f"risk_level={gd.get('risk_level', 'unknown')}",
            })
        except Exception:
            pass
    if cdir and os.path.isfile(os.path.join(cdir, "rtvm.json")):
        try:
            with open(os.path.join(cdir, "rtvm.json"), "r", encoding="utf-8", errors="replace") as fh:
                rd = json.load(fh)
            rows = rd.get("rows") if isinstance(rd, dict) else []
            if isinstance(rows, list):
                ver = sum(1 for r in rows if isinstance(r, dict) and r.get("status") in ("verified", "waived"))
                bad = [r for r in rows if isinstance(r, dict) and r.get("status") not in ("verified", "waived")]
                evidence.append({
                    "kind": "rtvm",
                    "rule_id": "RTVM-MATRIX",
                    "severity": "warning" if bad else "note",
                    "status": "warn" if bad else "pass",
                    "source": f"{cdir_rel}/rtvm.json",
                    "detail": f"verified={ver}/{len(rows)}",
                })
        except Exception:
            pass
    fr_f = os.path.join(root, ".agent-state", "gate-friction.tsv")
    if os.path.isfile(fr_f):
        counts = {}
        try:
            with open(fr_f, "r", encoding="utf-8", errors="replace") as fh:
                for raw in fh:
                    cols = raw.rstrip("\r\n").split("\t")
                    if len(cols) >= 1 and cols[0]:
                        counts[cols[0]] = counts.get(cols[0], 0) + 1
        except Exception:
            pass
        for code, cnt in sorted(counts.items()):
            evidence.append({
                "kind": "friction",
                "rule_id": code,
                "severity": "error" if code == "GATE-E164" else "warning",
                "status": "fail" if code == "GATE-E164" else "warn",
                "source": ".agent-state/gate-friction.tsv",
                "detail": f"events={cnt}",
            })
    for rp in sorted(set(glob.glob(os.path.join(root, ".agent-state", "rcpt-*.json")) + glob.glob(os.path.join(root, ".agent-state", "evidence", "*-receipt.json")))):
        try:
            with open(rp, "r", encoding="utf-8", errors="replace") as fh:
                rd = json.load(fh)
            ec = rd.get("exit_code", -1)
            evidence.append({
                "kind": "receipt",
                "rule_id": "RUN-STAMP",
                "severity": "note" if ec == 0 else "error",
                "status": "pass" if ec == 0 else "fail",
                "source": os.path.relpath(rp, root).replace("\\", "/"),
                "detail": f"exit_code={ec} ci_run={rd.get('ci_run_id', '')}",
            })
        except Exception:
            pass

    sig_dir = os.path.join(root, ".agent-state", "signals")
    explicit_sbom, explicit_sast, explicit_secret = bool(sbom_p), bool(sast_p), bool(secret_p)
    if not sbom_p and os.path.isfile(os.path.join(sig_dir, "sbom.json")):
        sbom_p = os.path.join(sig_dir, "sbom.json")
    if not sast_p:
        for cand in ("sast.sarif", "sast.json"):
            if os.path.isfile(os.path.join(sig_dir, cand)):
                sast_p = os.path.join(sig_dir, cand)
                break
    if not secret_p and os.path.isfile(os.path.join(sig_dir, "secret.json")):
        secret_p = os.path.join(sig_dir, "secret.json")

    sbom_sig = {"present": False, "format": "none", "components": 0}
    if sbom_p:
        try:
            with open(sbom_p, "r", encoding="utf-8", errors="replace") as fh:
                sd = json.load(fh)
            if isinstance(sd, dict) and sd.get("bomFormat") == "CycloneDX":
                n = len(sd.get("components") or [])
                sbom_sig = {"present": True, "format": "cyclonedx", "components": n}
            elif isinstance(sd, dict) and sd.get("spdxVersion"):
                n = len(sd.get("packages") or [])
                sbom_sig = {"present": True, "format": "spdx", "components": n}
            else:
                sbom_sig = {"present": True, "format": "unknown", "components": 0}
            evidence.append({
                "kind": "sbom", "rule_id": "SBOM-SIGNAL", "severity": "note", "status": "pass",
                "source": os.path.basename(sbom_p),
                "detail": f"format={sbom_sig['format']} components={sbom_sig['components']}",
            })
        except Exception as exc:
            if explicit_sbom:
                sys.stderr.write(f"agent-gate: export invalid --sbom JSON ({sbom_p}): {exc}\n")
                return 2

    sast_sig = {"present": False, "findings": 0}
    if sast_p:
        try:
            with open(sast_p, "r", encoding="utf-8", errors="replace") as fh:
                sd = json.load(fh)
            res_list = []
            for run in (sd.get("runs") or [] if isinstance(sd, dict) else []):
                if isinstance(run, dict) and isinstance(run.get("results"), list):
                    res_list.extend(run["results"])
            sast_sig = {"present": True, "findings": len(res_list)}
            for r in res_list[:20]:
                if not isinstance(r, dict):
                    continue
                rid = str(r.get("ruleId") or "SAST")
                lvl = str(r.get("level") or "warning")
                msg = str((r.get("message") or {}).get("text") or "")[:120]
                evidence.append({
                    "kind": "sast", "rule_id": rid, "severity": lvl, "status": "warn",
                    "source": os.path.basename(sast_p), "detail": msg,
                })
            if not res_list:
                evidence.append({
                    "kind": "sast", "rule_id": "SAST-SIGNAL", "severity": "note", "status": "pass",
                    "source": os.path.basename(sast_p), "detail": "findings=0",
                })
        except Exception as exc:
            if explicit_sast:
                sys.stderr.write(f"agent-gate: export invalid --sast JSON ({sast_p}): {exc}\n")
                return 2

    sec_sig = {"present": False, "findings": 0, "redacted": True}
    if secret_p:
        try:
            with open(secret_p, "r", encoding="utf-8", errors="replace") as fh:
                sd = json.load(fh)
            items = sd if isinstance(sd, list) else (sd.get("results") or sd.get("findings") or [] if isinstance(sd, dict) else [])
            sec_sig = {"present": True, "findings": len(items), "redacted": True}
            for it in items[:20]:
                if not isinstance(it, dict):
                    continue
                rid = str(it.get("RuleID") or it.get("rule_id") or it.get("DetectorName") or "SECRET")
                loc = str(it.get("File") or it.get("file") or "redacted")
                evidence.append({
                    "kind": "secret", "rule_id": rid, "severity": "error", "status": "fail",
                    "source": os.path.basename(secret_p), "detail": f"file={loc} [REDACTED]",
                })
        except Exception as exc:
            if explicit_secret:
                sys.stderr.write(f"agent-gate: export invalid --secret JSON ({secret_p}): {exc}\n")
                return 2

    signals = {"sbom": sbom_sig, "sast": sast_sig, "secret": sec_sig}
    if fmt == "json":
        sys.stdout.write(json.dumps({
            "schema_version": "1",
            "change_id": cid,
            "exported_at": now_utc,
            "evidence": evidence,
            "signals": signals,
        }, ensure_ascii=False) + "\n")
    elif fmt == "csv":
        buf = io.StringIO()
        w = csv.writer(buf, lineterminator="\n")
        w.writerow(["change_id", "kind", "rule_id", "severity", "status", "source", "detail"])
        for ev in evidence:
            w.writerow([cid, ev["kind"], ev["rule_id"], ev["severity"], ev["status"], ev["source"], ev["detail"]])
        sys.stdout.write(buf.getvalue())
    else:
        sarif_results = []
        for ev in evidence:
            sarif_results.append({
                "ruleId": ev["rule_id"],
                "level": ev["severity"] if ev["severity"] in ("error", "warning", "note") else "note",
                "message": {"text": f"[{ev['kind']}:{ev['status']}] {ev['detail']}"},
                "locations": [{"physicalLocation": {"artifactLocation": {"uri": ev["source"]}}}],
            })
        sarif_doc = {
            "$schema": "https://json.schemastore.org/sarif-2.1.0.json",
            "version": "2.1.0",
            "runs": [{
                "tool": {"driver": {"name": "dev-standards-bootstrap", "version": _read_ds_version(root)}},
                "results": sarif_results,
                "properties": {"change_id": cid, "exported_at": now_utc, "signals": signals},
            }],
        }
        sys.stdout.write(json.dumps(sarif_doc, ensure_ascii=False) + "\n")
    return 0


def main():
    if len(sys.argv) < 2:
        sys.stderr.write("usage: lib-fastpath.py <metrics-summary|friction|plan-check|json-extract|rtvm-check|runtime-inspect|doctor-hooks|export-evidence> ...\n")
        return 2
    sub, args = sys.argv[1], sys.argv[2:]
    handlers = {
        "metrics-summary": cmd_metrics_summary,
        "friction": cmd_friction,
        "plan-check": cmd_plan_check,
        "json-extract": cmd_json_extract,
        "rtvm-check": cmd_rtvm_check,
        "runtime-inspect": cmd_runtime_inspect,
        "hook-verify": cmd_hook_verify,
        "doctor-hooks": cmd_doctor_hooks,
        "export-evidence": cmd_export_evidence,
    }
    fn = handlers.get(sub)
    if fn is None:
        sys.stderr.write(f"lib-fastpath: unknown subcommand '{sub}'\n")
        return 2
    return fn(args)


if __name__ == "__main__":
    sys.exit(main())
