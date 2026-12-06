#!/usr/bin/env python3
"""Optional pure-stdlib fastpath for dev-standards-bootstrap (P3-3a / CHG-173).

Strictly stdlib-only (sys, re). Disabled cleanly via AGENT_GUARD_FORCE_BASH=1.
Every subcommand maintains byte-for-byte stdout/stderr/exit-code parity with Bash/awk.
"""
import re
import sys


def _jesc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\t", " ").replace("\r", " ").replace("\n", " ")


def _hesc(s):
    return s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


def cmd_metrics_summary(args):
    if len(args) != 11:
        sys.stderr.write("lib-fastpath: metrics-summary expects 11 args\n")
        return 2
    jmode, rpt, cutoff_s, retire, rrecall, dbugs_s, desc_s, derate, dfps_s, dreop_s, drrate = args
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

    if rpt == "md":
        sys.stdout.write(
            "# Governance Metrics Report\n\n| Metric | Value |\n|---|---|\n"
            f"| Changes (Ready) | {c} ({ready}) |\n| Delivery Freq (30d) | {dfreq} |\n"
            f"| Lead Time Median / P90 (h) | {lt_med} / {lt_p90} |\n| Local Change Failure Rate | {cfr} |\n"
            f"| First Pass Rate / Recall | {fprate} / {rrecall} |\n| Top Friction | {top_code} ({top_n}, total={fr_tot}) |\n"
            f"| Rule Retirement Candidates | {retire} |\n"
        )
    elif rpt == "html":
        sys.stdout.write(
            '<!doctype html><html><head><meta charset="utf-8"><title>Governance Metrics</title>'
            "<style>body{font-family:system-ui,sans-serif;max-width:780px;margin:2rem auto;padding:0 1rem}"
            "table{border-collapse:collapse;width:100%}th,td{border:1px solid #ccc;padding:6px 10px;text-align:left}</style></head><body>"
            "<h1>Governance Metrics Report</h1><table><tr><th>Metric</th><th>Value</th></tr>"
            f"<tr><td>Changes (Ready)</td><td>{c} ({ready})</td></tr><tr><td>Delivery Freq (30d)</td><td>{dfreq}</td></tr>"
            f"<tr><td>Lead Time Median / P90 (h)</td><td>{lt_med} / {lt_p90}</td></tr><tr><td>Local Change Failure Rate</td><td>{cfr}</td></tr>"
            f"<tr><td>Top Friction</td><td>{_hesc(top_code)} ({top_n})</td></tr><tr><td>Rule Retirement Candidates</td><td>{_hesc(retire)}</td></tr></table></body></html>\n"
        )
    elif jmode == "1":
        sys.stdout.write(
            f'{{"changes":{c},"by_risk":{{"L0":{l0},"L1":{l1},"L2":{l2},"L3":{l3}}},"delivery_ready":{ready},'
            f'"review_rounds":{rr},"findings_total":{ftot},"findings_introduced":{fint},"findings_pre_existing":{fpre},'
            f'"friction_events":{fr_tot},"top_friction":"{_jesc(top_code)}","bugs_total":{dbugs},"escaped_bugs":{desc},'
            f'"escape_rate":{derate},"fingerprints_total":{dfps},"reopened_fingerprints":{dreop},'
            f'"same_fp_reopen_rate":{drrate},"rework_rounds_avg":{ravg},"first_pass_rate":{fprate},'
            f'"review_recall":{rrecall},"lead_time_median_h":{lt_med},"lead_time_p90_h":{lt_p90},'
            f'"delivery_freq_30d":{dfreq},"local_change_failure_rate":{cfr},"rule_retirement_candidates":{retire}}}\n'
        )
    else:
        sys.stdout.write(
            f"metrics summary: changes={c} (L0={l0} L1={l1} L2={l2} L3={l3}) delivery_ready={ready}\n"
            f"metrics dora: lead_time_median_h={lt_med} lead_time_p90_h={lt_p90} delivery_freq_30d={dfreq} local_change_failure_rate={cfr}\n"
            f"metrics reviews: rounds={rr} findings_total={ftot} introduced={fint} pre_existing={fpre}\n"
            f"metrics friction: events={fr_tot} top={top_code} ({top_n}) retirement={retire}\n"
            f"metrics review: rework_rounds_avg={ravg} first_pass_rate={fprate} review_recall={rrecall}\n"
            f"metrics defects: bugs={dbugs} escaped={desc} escape_rate={derate} fingerprints={dfps} reopened={dreop} same_fp_reopen_rate={drrate}\n"
        )
    return 0


def _fr_jesc(s):
    return s.replace("\\", "\\\\").replace('"', '\\"').replace("\r", "").replace("\t", " ")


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
        kinds_str = ",".join(f'"{_fr_jesc(k)}":{v}' for k, v in sorted_kinds)
        codes_str = ",".join(f'{{"code":"{_fr_jesc(k)}","count":{v}}}' for k, v in sorted_codes[:top])
        chgs_str = ",".join(f'{{"change_id":"{_fr_jesc(k)}","count":{v}}}' for k, v in sorted_changes[:top])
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


def _fmt_num(x):
    if float(x).is_integer():
        return str(int(x))
    return f"{x:g}"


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


def main():
    if len(sys.argv) < 2:
        sys.stderr.write("usage: lib-fastpath.py <metrics-summary|friction|plan-check|json-extract|rtvm-check> ...\n")
        return 2
    sub, args = sys.argv[1], sys.argv[2:]
    handlers = {
        "metrics-summary": cmd_metrics_summary,
        "friction": cmd_friction,
        "plan-check": cmd_plan_check,
        "json-extract": cmd_json_extract,
        "rtvm-check": cmd_rtvm_check,
    }
    fn = handlers.get(sub)
    if fn is None:
        sys.stderr.write(f"lib-fastpath: unknown subcommand '{sub}'\n")
        return 2
    return fn(args)


if __name__ == "__main__":
    sys.exit(main())
