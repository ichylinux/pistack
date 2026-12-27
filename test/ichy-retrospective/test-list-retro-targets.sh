#!/usr/bin/env bash
# list-retro-targets.sh の回帰テスト。
# cleanup が DELETE と判定するセッションと、RETRO が無いため KEEP になる
# 解決済みセッションを TARGET 行に出し、同じ slug の ASK を添える。
# git 追跡は削除条件ではない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LST="$ROOT/skills/ichy-retrospective/scripts/list-retro-targets.sh"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-list-retro-targets: FAIL: $*" >&2
  exit 1
}

mk_review() { # <file> <status> [<state>]
  local file="$1" status="$2" state="${3:-}"
  {
    echo '---'
    echo "status: $status"
    echo '---'
    echo
    if [[ -n "$state" ]]; then
      echo '### R-001 [high] sample'
      echo "- 状態: $state"
    else
      echo 'なし'
    fi
  } >"$file"
}

mk_simple() { # <file> <status>
  printf '%s\n' '---' "status: $2" '---' >"$1"
}

write_matching_retro() { # <sessions_dir> <date> <slug>
  local sessions="$1" date="$2" slug="$3" retro_dir
  retro_dir="$(dirname "$sessions")/retrospecives"
  mkdir -p "$retro_dir"
  cat >"$retro_dir/$date-$slug-RETRO.md" <<EOF
---
slug: "$slug"
session_date: $date
---
EOF
}

d="$tmpd/proj"
s="$d/.pistack/sessions"
mkdir -p "$s"
# 解決済み: TARGET と、その ASK
mk_review "$s/2025-01-01-done-001-REVIEW.md" fixed fixed
mk_simple "$s/2025-01-01-done-002-ASK.md" done
# 未解決: TARGET にせず、ASK も出さない
mk_review "$s/2025-01-02-open-001-REVIEW.md" open open
mk_simple "$s/2025-01-02-open-002-ASK.md" done
# SPEC のみ: TARGET にしない
mk_simple "$s/2025-01-03-spec-001-SPEC.md" draft
mk_simple "$s/2025-01-03-spec-002-ASK.md" done
# 解決済みで複数ファイル: TARGET は1行、最小 NNN のファイル
mk_simple "$s/2025-01-04-multi-001-SPEC.md" implemented
mk_review "$s/2025-01-04-multi-002-REVIEW.md" fixed
mk_review "$s/2025-01-04-multi-003-REVIEW.md" ok
mk_simple "$s/2025-01-04-multi-004-ASK.md" done
# 新形式でない ASK は無視する
mk_simple "$s/notes-ASK.md" done
# done と multi は slug と最古日付が一致する RETRO がある。TARGET は DELETE 行から出る。
write_matching_retro "$s" 2025-01-01 done
write_matching_retro "$s" 2025-01-04 multi

out="$("$LST" "$s")"
targets="$(printf '%s\n' "$out" | awk -F'\t' '$1 == "TARGET" { print $2 }' | sort)"
asks="$(printf '%s\n' "$out" | awk -F'\t' '$1 == "ASK" { print $2 }' | sort)"
[[ "$targets" == $'done\nmulti' ]] || fail "unexpected TARGET slugs: [$targets]"
[[ "$asks" == $'done\nmulti' ]] || fail "unexpected ASK slugs: [$asks]"

assert_row() { # <kind> <slug> <path> <msg>
  printf '%s\n' "$out" | awk -F'\t' -v k="$1" -v g="$2" -v p="$3" '
    $1 == k && $2 == g && $3 == p { found = 1 }
    END { exit(found ? 0 : 1) }
  ' || fail "$4"
}
assert_row TARGET done "$s/2025-01-01-done-001-REVIEW.md" "resolved REVIEW should be a TARGET row"
assert_row ASK done "$s/2025-01-01-done-002-ASK.md" "the ASK of a TARGET session should be an ASK row"
assert_row TARGET multi "$s/2025-01-04-multi-001-SPEC.md" "TARGET should name the lowest NNN file"
assert_row ASK multi "$s/2025-01-04-multi-004-ASK.md" "the ASK of a multi-file TARGET session should be listed"

# 未解決・SPEC のみ・未レビュー SPEC の ASK は出さない（孤児の ASK は対象外）
grep -qF '2025-01-02-open' <<<"$out" && fail "unresolved session must not be listed"
grep -qF '2025-01-03-spec' <<<"$out" && fail "SPEC-only session must not be listed"
grep -qF 'notes-ASK.md' <<<"$out" && fail "misnamed ASK must not be listed"

# 明示パス: 同じ slug のセッションだけ
single="$("$LST" "$s/2025-01-01-done-001-REVIEW.md")"
[[ "$(printf '%s\n' "$single" | awk -F'\t' '$1 == "TARGET" { print $2 }')" == "done" ]] ||
  fail "explicit REVIEW path should select only its session"
[[ "$(printf '%s\n' "$single" | awk -F'\t' '$1 == "ASK" { print $2 }')" == "done" ]] ||
  fail "explicit REVIEW path should keep its ASK"

# 未解決セッションを明示しても TARGET は出ない
empty="$("$LST" "$s/2025-01-02-open-001-REVIEW.md")"
[[ -z "$empty" ]] || fail "unresolved explicit session should print nothing"

# 既定（引数なし）は <cwd>/.pistack/sessions
default_out="$(cd "$d" && "$LST")"
[[ "$default_out" == "$out" ]] || fail "default target directory should be <cwd>/.pistack/sessions"

# .pistack が無いときは cleanup と同じく not found で止まり、ディレクトリを作らない
mkdir -p "$tmpd/empty"
set +e
(cd "$tmpd/empty" && "$LST" >/dev/null 2>"$tmpd/missing.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing sessions should exit 1 (got $ec)"
grep -qF "not found" "$tmpd/missing.err" || fail "missing sessions should say not found"
[[ ! -e "$tmpd/empty/.pistack" ]] || fail "list-retro-targets must not create .pistack"

# cleanup の判定が変われば対象も変わる（未レビュー SPEC ができるとセッションごと外れる）
mk_review "$s/2025-01-05-later-001-REVIEW.md" fixed fixed
mk_simple "$s/2025-01-05-later-002-SPEC.md" draft
mk_simple "$s/2025-01-05-later-003-ASK.md" done
out2="$("$LST" "$s")"
awk -F'\t' '$1 == "TARGET" { print $2 }' <<<"$out2" | grep -xF later >/dev/null &&
  fail "a session with a newer pending SPEC must not be a target"
grep -qF '2025-01-05-later-003-ASK.md' <<<"$out2" &&
  fail "the ASK of a pending SPEC session must not be listed"

# ASK が最古 NNN でも、TARGET の日付と RETRO 名の日付は SPEC/REVIEW の最小 NNN で一致する
cat >"$s/2025-01-01-askfirst-001-ASK.md" <<'EOF'
---
title: "From Ask"
status: done
---
EOF
cat >"$s/2025-02-02-askfirst-002-SPEC.md" <<'EOF'
---
title: "From Spec"
status: implemented
---
EOF
mk_review "$s/2025-02-02-askfirst-003-REVIEW.md" fixed fixed
out="$("$LST" "$s")"
assert_row TARGET askfirst "$s/2025-02-02-askfirst-002-SPEC.md" \
  "TARGET should be the lowest SPEC/REVIEW even when an ASK has a lower NNN"
assert_row ASK askfirst "$s/2025-01-01-askfirst-001-ASK.md" \
  "the earlier ASK is still an ASK row and not the TARGET"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
retro_out="$("$NR" "$s/2025-02-02-askfirst-002-SPEC.md" 2>"$tmpd/askfirst.err")"
retro_expected="$d/.pistack/retrospecives/2025-02-02-askfirst-RETRO.md"
[[ "$retro_out" == "$retro_expected" ]] ||
  fail "RETRO date should match the TARGET date (got $retro_out)"
retro_body="$(cat "$retro_expected")"
[[ "$retro_body" == *'title: "From Spec"'* ]] ||
  fail "RETRO title should come from the lowest SPEC/REVIEW, not the ASK"
[[ "$retro_body" == *'session_date: 2025-02-02'* ]] ||
  fail "session date should be the TARGET file's date"
[[ "$retro_body" == *'session_id: "askfirst/2025-02-02/2"'* ]] ||
  fail "session id NNN should be the lowest SPEC/REVIEW"
[[ "$retro_body" != *"$s/2025-01-01-askfirst-001-ASK.md"* ]] ||
  fail "the ASK path must not be recorded in the RETRO"
[[ "$retro_body" != *'.pistack/sessions'* ]] ||
  fail "the RETRO must not reference session files"
[[ "$retro_body" != *'title: "From Ask"'* ]] ||
  fail "ASK title must not name the RETRO"
ask_listed="$("$LST" "$s")"
printf '%s\n' "$ask_listed" | awk -F'\t' -v p="$s/2025-02-02-askfirst-002-SPEC.md" '
  $1 == "TARGET" && $3 == p { found = 1 }
  END { exit(found ? 0 : 1) }
' || fail "askfirst stays a TARGET after its RETRO exists"
ask_clean="$("$CR" "$s/2025-02-02-askfirst-002-SPEC.md")"
grep -q 'DELETE \[SPEC\]' <<<"$ask_clean" ||
  fail "cleanup should DELETE the askfirst SPEC once the RETRO exists"

# low / info だけの open は解決済みなので TARGET になる。
cat >"$s/2025-03-03-nits-001-REVIEW.md" <<'EOF'
---
status: open
---

### R-001 [low] leftover
- 状態: open

### R-002 [info] note
- 状態: open
EOF
mk_simple "$s/2025-03-03-nits-002-ASK.md" done
nits="$("$LST" "$s/2025-03-03-nits-001-REVIEW.md")"
printf '%s\n' "$nits" | awk -F'\t' '$1 == "TARGET" && $2 == "nits" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a review with only low and info open should be a TARGET"
printf '%s\n' "$nits" | awk -F'\t' '$1 == "ASK" && $2 == "nits" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "the ASK of a low-only session should be listed"

# 同居する同 slug は、現存するファイル全体が1セッション。TARGET は slug ごとに1行（最古日付の最小 NNN）。
# 後日分は RETRO の作成後に new-retro-file.sh が追記する。
cd_s="$tmpd/coexist"
cs="$cd_s/.pistack/sessions"
mkdir -p "$cs"
printf '%s\n' '---' 'title: "Sess A"' '---' >"$cs/2025-01-01-two-001-SPEC.md"
mk_review "$cs/2025-01-01-two-002-REVIEW.md" fixed fixed
printf '%s\n' '---' 'title: "Sess B"' '---' >"$cs/2025-02-02-two-003-SPEC.md"
mk_review "$cs/2025-02-02-two-004-REVIEW.md" fixed fixed
co_out="$("$LST" "$cs")"
co_rows="$(printf '%s\n' "$co_out" | awk -F'\t' '$1 == "TARGET" { print $3 }')"
[[ "$co_rows" == "$cs/2025-01-01-two-001-SPEC.md" ]] ||
  fail "a same-slug set of files should be one TARGET row (got [$co_rows])"
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
co_a="$("$NR" "$cs/2025-01-01-two-001-SPEC.md" 2>/dev/null)"
[[ "$co_a" == "$cd_s/.pistack/retrospecives/2025-01-01-two-RETRO.md" ]] ||
  fail "the TARGET should name the start date RETRO (got $co_a)"
[[ "$(find "$cd_s/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "one title should be one RETRO"

# 複数日の1セッション（SPEC が先、REVIEW が後）は TARGET 1行。SPEC だけの日付を分けない。
sp="$tmpd/span"
ss="$sp/.pistack/sessions"
mkdir -p "$ss"
printf '%s\n' '---' 'title: "Multi Day"' 'status: implemented' '---' >"$ss/2026-12-03-multi-002-SPEC.md"
printf '%s\n' '---' 'status: done' '---' >"$ss/2026-12-03-multi-001-ASK.md"
mk_review "$ss/2026-12-04-multi-003-REVIEW.md" fixed fixed
span_out="$("$LST" "$ss")"
span_targets="$(printf '%s\n' "$span_out" | awk -F'\t' '$1 == "TARGET" { print $3 }')"
[[ "$span_targets" == "$ss/2026-12-03-multi-002-SPEC.md" ]] ||
  fail "a multi-day session should be one TARGET on the SPEC date (got [$span_targets])"
[[ "$(printf '%s\n' "$span_out" | awk -F'\t' '$1 == "TARGET"' | wc -l)" -eq 1 ]] ||
  fail "a SPEC-only date of a continued session must not be a second TARGET"
[[ "$(printf '%s\n' "$span_out" | awk -F'\t' '$1 == "ASK"' | wc -l)" -eq 1 ]] ||
  fail "the continued session lists its ASK once"
printf '%s\n' "$span_out" | awk -F'\t' -v p="$ss/2026-12-03-multi-001-ASK.md" '
  $1 == "ASK" && $3 == p { found = 1 }
  END { exit(found ? 0 : 1) }
' || fail "the ASK of a multi-day session should be listed"
span_retro="$("$NR" "$ss/2026-12-04-multi-003-REVIEW.md" 2>/dev/null)"
[[ "$span_retro" == "$sp/.pistack/retrospecives/2026-12-03-multi-RETRO.md" ]] ||
  fail "the one TARGET should produce one RETRO on the SPEC date (got $span_retro)"
[[ "$(find "$sp/.pistack/retrospecives" -name '*RETRO.md' | wc -l)" -eq 1 ]] ||
  fail "a multi-day session must produce one RETRO"

# 同じ slug の ASK は、日付に関係なくすべて、唯一の TARGET の後ろに付く。
ad="$tmpd/asksplit"
as="$ad/.pistack/sessions"
mkdir -p "$as"
printf '%s\n' '---' 'title: "Sess A"' 'status: implemented' '---' >"$as/2025-01-01-pair-001-SPEC.md"
mk_review "$as/2025-01-01-pair-002-REVIEW.md" fixed fixed
printf '%s\n' '---' 'status: done' '---' >"$as/2025-01-01-pair-003-ASK.md"
printf '%s\n' '---' 'title: "Sess B"' 'status: implemented' '---' >"$as/2025-02-02-pair-004-SPEC.md"
mk_review "$as/2025-02-02-pair-005-REVIEW.md" fixed fixed
printf '%s\n' '---' 'status: done' '---' >"$as/2025-02-02-pair-006-ASK.md"
pair_out="$("$LST" "$as")"
pair_expected="$(printf '%s\n' \
  "$(printf 'TARGET\tpair\t%s' "$as/2025-01-01-pair-001-SPEC.md")" \
  "$(printf 'ASK\tpair\t%s' "$as/2025-01-01-pair-003-ASK.md")" \
  "$(printf 'ASK\tpair\t%s' "$as/2025-02-02-pair-006-ASK.md")")"
[[ "$pair_out" == "$pair_expected" ]] ||
  fail "one TARGET should be followed by every ASK of the slug (got [$pair_out])"
pair_clean="$("$CR" "$as")"
grep -qF 'no RETRO for this session; run ichy-retrospective first' <<<"$pair_clean" ||
  fail "a session without a RETRO must be kept with the no RETRO reason"
grep -q 'DELETE \[' <<<"$pair_clean" &&
  fail "a session without a RETRO must not be a DELETE line"

# 解決済みで git 追跡中、RETRO が無いセッションは no RETRO で KEEP され、蒸留対象に残る。
# must-fix が open の追跡セッションは対象にしない。
grep -qF 'tracked by git' "$LST" && fail "list-retro-targets must not match a tracked KEEP reason"
grep -qF 'no RETRO for this session' "$LST" || fail "list-retro-targets must keep the no RETRO branch"
td="$tmpd/tracked"
ts="$td/.pistack/sessions"
mkdir -p "$ts"
git -C "$td" init -q
git -C "$td" config user.email "retro@example.com"
git -C "$td" config user.name "retro"
mk_review "$ts/2025-04-04-committed-001-REVIEW.md" fixed fixed
cat >"$ts/2025-04-04-openmed-001-REVIEW.md" <<'EOF'
---
status: open
---

### R-001 [medium] still open
- 状態: open
EOF
git -C "$td" add -- .pistack
git -C "$td" -c commit.gpgsign=false commit -q -m "sessions"
tracked_clean="$("$CR" "$ts")"
grep -qF 'no RETRO for this session; run ichy-retrospective first' <<<"$tracked_clean" ||
  fail "a tracked session without a RETRO must be kept for no RETRO"
grep -qF 'tracked by git' <<<"$tracked_clean" &&
  fail "a tracked session must not be kept for git tracking"
tracked_out="$("$LST" "$ts")"
printf '%s\n' "$tracked_out" | awk -F'\t' '$1 == "TARGET" && $2 == "committed" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a resolved tracked session without a RETRO should still be a TARGET"
printf '%s\n' "$tracked_out" | awk -F'\t' '$1 == "TARGET" && $2 == "openmed" { found = 1 } END { exit(found ? 0 : 1) }' &&
  fail "a tracked session with an open must-fix must not be a TARGET"

# 追跡中でも一致する RETRO があれば DELETE になり、TARGET に残る。
sd="$tmpd/tracked-retro"
ss="$sd/.pistack/sessions"
mkdir -p "$ss"
git -C "$sd" init -q
git -C "$sd" config user.email "retro@example.com"
git -C "$sd" config user.name "retro"
mk_review "$ss/2025-05-05-shipped-001-REVIEW.md" fixed fixed
git -C "$sd" add -- .pistack
git -C "$sd" -c commit.gpgsign=false commit -q -m "shipped"
write_matching_retro "$ss" 2025-05-05 shipped
shipped_clean="$("$CR" "$ss")"
grep -q 'DELETE \[' <<<"$shipped_clean" ||
  fail "a tracked session with a matching RETRO must be a DELETE line"
grep -qF 'tracked by git' <<<"$shipped_clean" &&
  fail "a tracked session with a RETRO must not be kept for git tracking"
shipped_out="$("$LST" "$ss")"
printf '%s\n' "$shipped_out" | awk -F'\t' '$1 == "TARGET" && $2 == "shipped" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a tracked session with a matching RETRO should be a TARGET"

# --- ASK だけの done セッションは TARGET。開始日は最古の ASK 日付、TARGET は最小 NNN ---
ao="$tmpd/ask-only"
aos="$ao/.pistack/sessions"
mkdir -p "$aos"
printf '%s\n' '---' 'title: "Ask Only"' 'status: done' '---' >"$aos/2025-06-06-askonly-001-ASK.md"
printf '%s\n' '---' 'title: "Later Ask"' 'status: done' '---' >"$aos/2025-06-07-askonly-002-ASK.md"
printf '%s\n' '---' 'status: in-progress' '---' >"$aos/2025-06-08-askopen-001-ASK.md"
ao_out="$("$LST" "$aos")"
ao_rows="$(printf '%s\n' "$ao_out" | awk -F'\t' '$1 == "TARGET" { print $2" "$3 }')"
[[ "$ao_rows" == "askonly $aos/2025-06-06-askonly-001-ASK.md" ]] ||
  fail "an ASK-only done session should be one TARGET on its earliest ASK date (got [$ao_rows])"
grep -qF '2025-06-08-askopen-001-ASK.md' <<<"$ao_out" &&
  fail "an ASK-only in-progress session must not be listed"
ao_asks="$(printf '%s\n' "$ao_out" | awk -F'\t' '$1 == "ASK" { print $3 }' | sort)"
ao_expected="$(printf '%s\n' "$aos/2025-06-06-askonly-001-ASK.md" "$aos/2025-06-07-askonly-002-ASK.md" | sort)"
[[ "$ao_asks" == "$ao_expected" ]] || fail "both ASKs should be ASK rows (got [$ao_asks])"

# new-retro-file は ASK の最古日付と最小 NNN で RETRO を作る。
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
ao_retro="$("$NR" "$aos/2025-06-06-askonly-001-ASK.md" 2>"$tmpd/askonly.err")"
[[ "$ao_retro" == "$ao/.pistack/retrospecives/2025-06-06-askonly-RETRO.md" ]] ||
  fail "ASK-only RETRO date should be the earliest ASK date (got $ao_retro)"
ao_body="$(cat "$ao_retro")"
[[ "$ao_body" == *'session_date: 2025-06-06'* ]] || fail "ASK-only session_date"
[[ "$ao_body" == *'session_id: "askonly/2025-06-06/1"'* ]] || fail "ASK-only session_id"
[[ "$ao_body" == *'title: "Ask Only"'* ]] || fail "ASK-only title should come from the start ASK"
# RETRO ができたので cleanup は DELETE、TARGET からは外れる（DELETE [ASK] は拾わない）
ao_clean="$("$CR" "$aos")"
grep -q 'DELETE \[ASK\]' <<<"$ao_clean" ||
  fail "cleanup should DELETE the ASK-only session once the RETRO exists"
ao_after="$("$LST" "$aos")"
grep -qF 'askonly' <<<"$ao_after" && fail "an ASK-only session with a RETRO must not be listed"

# --- 解決済みの SPEC / REVIEW に done でない ASK が残るセッションは、cleanup が
# ASK not done で残しても TARGET に出る。ASK だけで done でないセッションは出さない ---
an="$tmpd/ask-not-done"
ans="$an/.pistack/sessions"
mkdir -p "$ans"
mk_simple "$ans/2025-07-07-pend-001-ASK.md" in-progress
mk_simple "$ans/2025-07-07-pend-002-SPEC.md" implemented
mk_review "$ans/2025-07-07-pend-003-REVIEW.md" fixed fixed
mk_simple "$ans/2025-07-08-gaveup-001-ASK.md" abandoned
mk_simple "$ans/2025-07-08-gaveup-002-ASK.md" done
mk_simple "$ans/2025-07-08-gaveup-003-SPEC.md" implemented
mk_review "$ans/2025-07-08-gaveup-004-REVIEW.md" fixed fixed
mk_simple "$ans/2025-07-09-onlyask-001-ASK.md" in-progress
# 未解決の REVIEW は ASK より先に判定され、TARGET にならない
mk_simple "$ans/2025-07-10-stillopen-001-ASK.md" in-progress
mk_review "$ans/2025-07-10-stillopen-002-REVIEW.md" open open
an_clean="$("$CR" "$ans")"
grep -qF '2025-07-07-pend-003-REVIEW.md  <- ASK not done (status=in-progress)' <<<"$an_clean" ||
  fail "cleanup should keep the pend session for its in-progress ASK"
an_out="$("$LST" "$ans")"
an_targets="$(printf '%s\n' "$an_out" | awk -F'\t' '$1 == "TARGET" { print $2" "$3 }' | sort)"
an_expected="$(printf '%s\n' "gaveup $ans/2025-07-08-gaveup-003-SPEC.md" "pend $ans/2025-07-07-pend-002-SPEC.md" | sort)"
[[ "$an_targets" == "$an_expected" ]] ||
  fail "resolved sessions kept for ASK not done should be TARGETs (got [$an_targets])"
printf '%s\n' "$an_out" | awk -F'\t' '$1 == "ASK" && $2 == "pend" && $3 ~ /pend-001-ASK[.]md$/ { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "the in-progress ASK should follow its TARGET"
grep -qF 'onlyask' <<<"$an_out" && fail "an ASK-only session with an in-progress ASK must not be listed"
grep -qF 'stillopen' <<<"$an_out" && fail "an unresolved session must not be listed even with an in-progress ASK"
# ready の ASK（実装を待つ記録）だけの slug は、終わったセッションではないので出さない
mk_simple "$ans/2025-07-11-waiting-001-ASK.md" ready
mk_simple "$ans/2025-07-11-waiting-002-ASK.md" done
write_matching_retro "$ans" 2025-07-11 waiting
ready_out="$("$LST" "$ans")"
grep -qF 'waiting' <<<"$ready_out" && fail "an ASK-only session with a ready ASK must not be listed"
ready_clean="$("$CR" "$ans")"
[[ "$ready_clean" == *'2025-07-11-waiting-001-ASK.md  <- ASK not done (status=ready)'* ]] ||
  fail "cleanup should keep the ready ASK-only session"
rm -f "$ans"/2025-07-11-waiting-*-ASK.md "$an/.pistack/retrospecives/2025-07-11-waiting-RETRO.md"
# SPEC と解決済み REVIEW がある slug の ready の ASK は done ではないので、TARGET と ASK 行に出る
mk_simple "$ans/2025-07-12-readyspec-001-ASK.md" ready
mk_simple "$ans/2025-07-12-readyspec-002-SPEC.md" implemented
mk_review "$ans/2025-07-12-readyspec-003-REVIEW.md" fixed fixed
rs_out="$("$LST" "$ans")"
printf '%s\n' "$rs_out" | awk -F'\t' '$1 == "TARGET" && $2 == "readyspec" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a resolved session with a ready ASK should be a TARGET"
printf '%s\n' "$rs_out" | awk -F'\t' '$1 == "ASK" && $2 == "readyspec" && $3 ~ /readyspec-001-ASK[.]md$/ { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "the ready ASK should follow its TARGET"
rm -f "$ans"/2025-07-12-readyspec-*
# RETRO があっても ASK not done のまま残り、TARGET に出続ける（変更前の DELETE 行と同じ集合）
write_matching_retro "$ans" 2025-07-07 pend
an_after="$("$LST" "$ans")"
printf '%s\n' "$an_after" | awk -F'\t' '$1 == "TARGET" && $2 == "pend" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a session with a RETRO and an in-progress ASK should stay a TARGET"

# RETRO date mismatch の slug は TARGET にしない。no RETRO の slug は TARGET のまま。
md="$tmpd/mismatch"
ms="$md/.pistack/sessions"
mkdir -p "$ms" "$md/.pistack/retrospecives"
printf '%s\n' '---' 'status: implemented' '---' >"$ms/2025-01-01-mm-001-SPEC.md"
mk_review "$ms/2025-01-02-mm-002-REVIEW.md" fixed fixed
printf '%s\n' '---' 'status: implemented' '---' >"$ms/2025-01-01-nr-001-SPEC.md"
mk_review "$ms/2025-01-01-nr-002-REVIEW.md" fixed fixed
printf '%s\n' '---' 'slug: "mm"' 'session_date: 2025-01-02' 'date: 2025-01-02' '---' >"$md/.pistack/retrospecives/2025-01-02-mm-RETRO.md"
mm_out="$("$LST" "$ms")"
[[ "$mm_out" == "$(printf 'TARGET\tnr\t%s' "$ms/2025-01-01-nr-001-SPEC.md")" ]] ||
  fail "a date-mismatch slug is not a TARGET and a no-RETRO slug is (got [$mm_out])"

# 最新の SPEC が ready の未実装のセッションは、TARGET も ASK も出さない
ud="$tmpd/unimpl"
us="$ud/.pistack/sessions"
mkdir -p "$us"
mk_simple "$us/2025-01-01-un-001-SPEC.md" ready
mk_review "$us/2025-01-01-un-002-REVIEW.md" ok
mk_simple "$us/2025-01-01-un-003-ASK.md" done
mk_simple "$us/2025-01-01-un-004-ARENA.md" done
no_un() { # <msg>
  local got path
  got="$("$LST" "$us")"
  [[ -z "$got" ]] || fail "$1: [$got]"
  for path in "$us/2025-01-01-un-001-SPEC.md" "$us/2025-01-01-un-002-REVIEW.md"; do
    got="$("$LST" "$path")"
    [[ -z "$got" ]] || fail "$1 ($path): [$got]"
  done
}
for ask in done in-progress; do
  mk_simple "$us/2025-01-01-un-003-ASK.md" "$ask"
  rm -rf "$ud/.pistack/retrospecives"
  no_un "an unimplemented session without a RETRO (ASK $ask)"
  write_matching_retro "$us" 2025-01-01 un
  no_un "an unimplemented session with a RETRO (ASK $ask)"
done
got="$(cd "$ud" && "$CR")"
[[ "$got" == *'SPEC not implemented'* && "$got" != *'ASK not done'* ]] ||
  fail "the SPEC reason comes before ASK not done: $got"
# implementing（実装の途中）も、TARGET も ASK も出さない
mk_simple "$us/2025-01-01-un-001-SPEC.md" implementing
mk_simple "$us/2025-01-01-un-003-ASK.md" done
rm -rf "$ud/.pistack/retrospecives"
no_un "an implementing session without a RETRO"
write_matching_retro "$us" 2025-01-01 un
no_un "an implementing session with a RETRO"
# implemented にすると対象に出て、cleanup で消える
mk_simple "$us/2025-01-01-un-001-SPEC.md" implemented
mk_simple "$us/2025-01-01-un-003-ASK.md" done
got="$("$LST" "$us")"
[[ "$got" == *"$(printf 'TARGET\tun\t')"* && "$got" == *"$(printf 'ASK\tun\t')"* ]] ||
  fail "an implemented session is a target: [$got]"
(cd "$ud" && "$CR" --apply >/dev/null)
[[ -z "$(ls "$us")" ]] || fail "an implemented session must be deleted: $(ls "$us")"

echo "test-list-retro-targets: OK"
