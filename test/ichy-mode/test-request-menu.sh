#!/usr/bin/env bash
# request-menu.sh: 依頼なし一覧の番号付けと回答の解決。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
RM="$ROOT/skills/ichy-mode/scripts/request-menu.sh"
MODE="$ROOT/skills/ichy-mode/SKILL.md"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

export GIT_CONFIG_GLOBAL=/dev/null
export GIT_CONFIG_NOSYSTEM=1
unset PI_SESSION_ID || true
export CURSOR_SESSION_ID=menu-self

fail() {
  echo "test-request-menu: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$1" == "$2" ]] || fail "$3 (expected [$2], got [$1])"
}

review() { # <path> <status> <state>
  mkdir -p "$(dirname "$1")"
  printf -- '---\ntitle: "t"\nstatus: %s\n---\n\n## 指摘事項\n\n### R-001 [high] x\n- 場所: a:1\n- 問題: p\n- 状態: %s\n\n## 対応ログ\n' "$2" "$3" >"$1"
}

ask() { # <dir> <title> <date> <nnn> <status>
  local slug
  slug="$(bash "$ROOT/skills/ichy-cleanup/scripts/session-slug.sh" "$2")"
  printf -- '---\ntitle: "%s"\nslug: "%s"\nnumber: %s\ndate: %s\ninterviewer: "agent"\nstatus: %s\n---\n\n# ASK\n' \
    "$2" "$slug" "$4" "$3" "$5" >"$1/$3-$slug-$4-ASK.md"
}

# setup <dir> <state> <asks> <retro 0|1>
setup() {
  local w="$1" state="$2" k="$3" retro="$4" s i
  s="$w/.pistack/sessions"
  mkdir -p "$s"
  case "$state" in
    resume)
      review "$s/2026-01-01-one-001-REVIEW.md" open open
      ;;
    choose)
      review "$s/2026-01-01-one-001-REVIEW.md" open open
      review "$s/2026-01-02-two-001-REVIEW.md" open open
      ;;
    busy)
      review "$s/2026-01-01-one-001-REVIEW.md" open open
      mkdir -p "$w/.pistack/claims"
      now="$(date +%s)"
      printf 'host=menu-other-host\nowner=menu-other\npid=\nstarted_at=%s\nheartbeat_at=%s\nchild_running=1\n' "$now" "$now" \
        >"$w/.pistack/claims/one.claim"
      ;;
  esac
  i=0
  while ((i < k)); do
    i=$((i + 1))
    ask "$s" "memo $i" "2026-02-0$i" 001 in-progress
  done
  if [[ "$retro" == 1 ]]; then
    review "$s/2026-01-03-done-001-REVIEW.md" fixed fixed
  fi
}

menu() { # <dir>
  (cd "$1" && bash "$RM" build)
}
kinds() { # menu output -> "n:kind ..." on one line
  printf '%s\n' "$1" | awk -F'\t' 'NR > 1 && NF >= 5 { printf "%s%s:%s", sep, $1, $2; sep = " " }'
}

n=0
for state in "no open session" resume choose busy; do
  for k in 0 1 2; do
    for retro in 0 1; do
      n=$((n + 1))
      w="$tmpd/case-$n"
      setup "$w" "$state" "$k" "$retro"
      out="$(menu "$w")"
      assert_eq "$(printf '%s\n' "$out" | head -n 1)" "state=$state" "state for $state k=$k retro=$retro"
      expect=()
      i=0
      while ((i < k)); do i=$((i + 1)); expect+=("ask"); done
      case "$state" in
        resume) expect+=(resume implement spec-only) ;;
        choose) expect+=(session session) ;;
        busy) expect+=(other-request wait) ;;
      esac
      [[ "$retro" == 1 ]] && expect+=(retro)
      want=""
      i=0
      for e in ${expect[@]+"${expect[@]}"}; do
        i=$((i + 1))
        want+="${want:+ }$i:$e"
      done
      assert_eq "$(kinds "$out")" "$want" "rows for $state k=$k retro=$retro"
      if ((${#expect[@]} == 0)); then
        assert_eq "$(printf '%s\n' "$out" | sed -n 2p)" "prompt=free-text" "free-text prompt"
      fi
      # 各番号を resolve すると、その行の kind になる。範囲外は reprompt。
      i=0
      for e in ${expect[@]+"${expect[@]}"}; do
        i=$((i + 1))
        got="$(cd "$w" && bash "$RM" resolve --answer "$i" | cut -f1)"
        assert_eq "$got" "kind=$e" "resolve $i for $state k=$k retro=$retro"
      done
      set +e
      got="$(cd "$w" && bash "$RM" resolve --answer "$((i + 1))")"
      rc=$?
      set -e
      assert_eq "$rc/$got" "1/reprompt" "out of range for $state k=$k retro=$retro"
    done
  done
done

# resume・k=1・振り返りありで 4 は「仕様だけ先に」（振り返りではない）。
w="$tmpd/resume-k1"
setup "$w" resume 1 1
assert_eq "$(cd "$w" && bash "$RM" resolve --answer 4 | cut -f1)" "kind=spec-only" "4 is spec-only"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer 5 | cut -f1)" "kind=retro" "5 is retro"
got="$(cd "$w" && bash "$RM" resolve --answer 2)"
[[ "$got" == $'kind=resume\tslug=one\tpath='*"/2026-01-01-one-001-REVIEW.md" ]] || fail "resume row: $got"
got="$(cd "$w" && bash "$RM" resolve --answer 1)"
[[ "$got" == $'kind=ask\tslug=memo-1\tpath='*"-ASK.md" ]] || fail "ask row: $got"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer '新しい機能を作って' | cut -f1)" "kind=free-text" "free text request"

# choose の自由記述: slug かパスに一致すれば行、振り返りは依頼、それ以外は reprompt。
w="$tmpd/choose-free"
setup "$w" choose 1 1
got="$(cd "$w" && bash "$RM" resolve --answer two)"
[[ "$got" == $'kind=session\tslug=two\tpath='* ]] || fail "choose by slug: $got"
p="$(printf '%s\n' "$got" | tr '\t' '\n' | sed -n 's/^path=//p')"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer "$p" | cut -f2)" "slug=two" "choose by path"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer '振り返り' | cut -f1)" "kind=retro" "retro by text"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer 'memo-1' || true)" "reprompt" "ASK rows are chosen by number only"
assert_eq "$(cd "$w" && bash "$RM" resolve --answer 'something else' || true)" "reprompt" "unknown free text in choose"

# 手順の文言: 番号は build の出力をそのまま使う。
grep -qF 'request-menu.sh build' "$MODE" || fail "ichy-mode should use request-menu.sh build"
grep -qF 'request-menu.sh resolve --answer' "$MODE" || fail "ichy-mode should use request-menu.sh resolve"
grep -qF 'PdM は番号を数えず、ずれも足さない。' "$MODE" || fail "ichy-mode should not count numbers"
if grep -qF '表の番号自体は書き換えない。' "$MODE"; then
  fail "the confusing rewrite rule should be gone"
fi

echo "test-request-menu: OK"
