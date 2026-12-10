#!/usr/bin/env bash
# new-retro-file.sh --porcelain の status（created / appended / skipped）と next_decision、
# 追記時の stderr の next-decision、retro-slugs.sh の絞り込み、cleanup-reviews.sh --porcelain を固定する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
RSL="$ROOT/skills/ichy-retrospective/scripts/retro-slugs.sh"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
RETRO_SKILL="$ROOT/skills/ichy-retrospective/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-retro-porcelain: FAIL: $*" >&2
  exit 1
}

d="$tmpd/proj"
s="$d/.pistack/sessions"
r="$d/.pistack/retrospecives"
mkdir -p "$s"
printf -- '---\ntitle: "Demo"\nstatus: implemented\n---\n' >"$s/2025-01-01-demo-001-SPEC.md"
printf -- '---\nstatus: fixed\n---\n\n### R-001 [high] x\n- 状態: fixed\n' >"$s/2025-01-01-demo-002-REVIEW.md"

# created: 雛形の D-001 は数えないので next_decision は D-001
out="$(bash "$NR" "$s/2025-01-01-demo-001-SPEC.md" --porcelain 2>"$tmpd/err")"
retro="$r/2025-01-01-demo-RETRO.md"
[[ "$out" == $'status=created\tslug=demo\tpath='"$retro"$'\tnext_decision=D-001' ]] || fail "created ($out)"

# skipped
out="$(bash "$NR" "$s/2025-01-01-demo-002-REVIEW.md" --porcelain 2>"$tmpd/err")"
[[ "$out" == $'status=skipped\tslug=demo\tpath='"$retro"$'\tnext_decision=D-001' ]] || fail "skipped ($out)"
grep -qF "skip (exists): $retro" "$tmpd/err" || fail "skip keeps the stderr line"

# 決定を D-001..D-007 にし、フェンス内に ### D-099 の例を置く
python3 - "$retro" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
blocks = "".join("### D-%03d decision %d\n\n- 背景: b\n- 決定: d\n- 理由: r\n- 影響: i\n\n" % (n, n) for n in range(1, 8))
example = "```markdown\n### D-099 例\n```\n\n"
s = s.replace("### D-001 <決定の一行>\n\n- 背景:\n- 決定:\n- 理由:\n- 影響:\n\n", example + blocks, 1)
open(p, "w", encoding="utf-8").write(s)
PY
grep -qF '### D-099' "$retro" || fail "fixture: fenced example"
grep -qF '### D-007' "$retro" || fail "fixture: D-007"

# appended: 開始ファイルを消して別日の SPEC を作る
rm -f "$s/2025-01-01-demo-"*
printf -- '---\ntitle: "Demo v2"\nstatus: draft\n---\n' >"$s/2025-02-02-demo-001-SPEC.md"
out="$(bash "$NR" "$s/2025-02-02-demo-001-SPEC.md" --porcelain 2>"$tmpd/err")"
[[ "$out" == $'status=appended\tslug=demo\tpath='"$retro"$'\tnext_decision=D-008' ]] || fail "appended ($out)"
grep -qxF "next-decision: D-008" "$tmpd/err" || fail "append prints next-decision on stderr ($(cat "$tmpd/err"))"
grep -qF "append: $retro" "$tmpd/err" || fail "append keeps the stderr line"

# --porcelain なしの追記でも next-decision は stderr に出て、stdout はパスだけ
rm -f "$s/2025-02-02-demo-"*
printf -- '---\ntitle: "Demo v3"\nstatus: draft\n---\n' >"$s/2025-03-03-demo-001-SPEC.md"
out="$(bash "$NR" "$s/2025-03-03-demo-001-SPEC.md" 2>"$tmpd/err")"
[[ "$out" == "$retro" ]] || fail "stdout stays the path without --porcelain ($out)"
grep -qxF "next-decision: D-008" "$tmpd/err" || fail "plain append prints next-decision"

# retro-slugs.sh: skipped は出さない。実在と slug を確かめる
mkdir -p "$r"
printf -- '---\nslug: "other"\n---\n' >"$r/2025-01-05-other-RETRO.md"
printf -- '---\nslug: "skip-me"\n---\n' >"$r/2025-01-06-skip-me-RETRO.md"
lines="$(printf '%s\n' \
  "RETRO: status=created"$'\t'"slug=demo"$'\t'"path=$retro"$'\t'"next_decision=D-008" \
  "status=appended"$'\t'"slug=other"$'\t'"path=$r/2025-01-05-other-RETRO.md" \
  "status=skipped"$'\t'"slug=skip-me"$'\t'"path=$r/2025-01-06-skip-me-RETRO.md" \
  "status=created"$'\t'"slug=ghost"$'\t'"path=$r/none-RETRO.md" \
  "status=created"$'\t'"slug=liar"$'\t'"path=$r/2025-01-05-other-RETRO.md" \
  "status=created"$'\t'"slug=demo"$'\t'"path=$retro" \
  "unrelated line")"
out="$(printf '%s\n' "$lines" | bash "$RSL" --status created,appended 2>"$tmpd/err")"
[[ "$out" == $'demo\nother' ]] || fail "retro-slugs output ($out)"
grep -qF 'missing RETRO' "$tmpd/err" || fail "a missing RETRO is reported"
grep -qF 'slug mismatch' "$tmpd/err" || fail "a slug mismatch is reported"
set +e
printf '%s\n' "status=skipped"$'\t'"slug=skip-me"$'\t'"path=$r/2025-01-06-skip-me-RETRO.md" | bash "$RSL" --status created,appended >/dev/null 2>&1
ec=$?
bash "$RSL" </dev/null >/dev/null 2>&1
ec2=$?
set -e
[[ "$ec" -eq 1 ]] || fail "no slug exits 1 (got $ec)"
[[ "$ec2" -eq 2 ]] || fail "missing --status exits 2 (got $ec2)"

# cleanup-reviews.sh --porcelain: ASK not done で残る行の slug が列で取れる
c="$tmpd/clean"
cs="$c/.pistack/sessions"
mkdir -p "$cs" "$c/.pistack/retrospecives"
printf -- '---\nstatus: ok\n---\n\n## 指摘事項\n\nなし\n' >"$cs/2025-04-01-keep-001-REVIEW.md"
printf -- '---\nstatus: in-progress\n---\n' >"$cs/2025-04-01-keep-002-ASK.md"
printf -- '---\nslug: "keep"\nsession_date: 2025-04-01\n---\n' >"$c/.pistack/retrospecives/2025-04-01-keep-RETRO.md"
printf -- '---\nstatus: ok\n---\n\n## 指摘事項\n\nなし\n' >"$cs/2025-04-02-gone-001-REVIEW.md"
printf -- '---\nslug: "gone"\nsession_date: 2025-04-02\n---\n' >"$c/.pistack/retrospecives/2025-04-02-gone-RETRO.md"
out="$(cd "$c" && bash "$CR" --porcelain 2>"$tmpd/err")"
printf '%s\n' "$out" | grep -qxF $'KEEP\tkeep\tREVIEW\t'"$cs/2025-04-01-keep-001-REVIEW.md"$'\tASK not done (status=in-progress)' ||
  fail "KEEP row ($out)"
printf '%s\n' "$out" | grep -qxF $'DELETE\tgone\tREVIEW\t'"$cs/2025-04-02-gone-001-REVIEW.md"$'\t' || fail "DELETE row ($out)"
printf '%s\n' "$out" | grep -q 'dry run' && fail "the summary goes to stderr"
grep -qF 'dry run: 1 file(s)' "$tmpd/err" || fail "summary on stderr ($(cat "$tmpd/err"))"

grep -qF 'retro-slugs.sh --status created,appended' "$MODE" || fail "ichy-mode SKILL.md must pick cleanup slugs with retro-slugs.sh"
grep -qF -- '--porcelain' "$RETRO_SKILL" || fail "ichy-retrospective SKILL.md must use --porcelain"
grep -qF 'next-decision' "$RETRO_SKILL" || fail "ichy-retrospective SKILL.md must number appended decisions from next-decision"

echo "test-retro-porcelain: OK"
