#!/usr/bin/env bash
# list-retro-targets.sh の回帰テスト。
# cleanup が DELETE と判定するセッションと、解決済みだが git 追跡のため
# KEEP になるセッションを TARGET 行に出し、同じ slug の ASK を添える。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LST="$ROOT/skills/ichy-retrospective/scripts/list-retro-targets.sh"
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
printf '%s\n' "$out" | grep -qF '2025-01-02-open' && fail "unresolved session must not be listed"
printf '%s\n' "$out" | grep -qF '2025-01-03-spec' && fail "SPEC-only session must not be listed"
printf '%s\n' "$out" | grep -qF 'notes-ASK.md' && fail "misnamed ASK must not be listed"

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
printf '%s\n' "$out2" | awk -F'\t' '$1 == "TARGET" { print $2 }' | grep -qxF later &&
  fail "a session with a newer pending SPEC must not be a target"
printf '%s\n' "$out2" | grep -qF '2025-01-05-later-003-ASK.md' &&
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

# 解決済みだが git 追跡中のセッションは DELETE にならない。蒸留の対象には残す。
# must-fix が open の追跡セッションは対象にしない。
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
tracked_out="$("$LST" "$ts")"
printf '%s\n' "$tracked_out" | awk -F'\t' '$1 == "TARGET" && $2 == "committed" { found = 1 } END { exit(found ? 0 : 1) }' ||
  fail "a resolved tracked session should still be a TARGET"
printf '%s\n' "$tracked_out" | awk -F'\t' '$1 == "TARGET" && $2 == "openmed" { found = 1 } END { exit(found ? 0 : 1) }' &&
  fail "a tracked session with an open must-fix must not be a TARGET"

echo "test-list-retro-targets: OK"
