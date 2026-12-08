#!/usr/bin/env bash
# cleanup-reviews.sh の ARENA 扱いの回帰テスト（ASK と同じ session 判定に従う）。
set -euo pipefail

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-cleanup-arena: FAIL: $*" >&2
  exit 1
}

# <dir> <slug> <review status> <finding state>: 同 slug の SPEC 付き REVIEW と RETRO
mk_session() {
  local dir="$1" slug="$2" status="$3" state="$4"
  local sessions="$dir/.pistack/sessions" retro_dir="$dir/.pistack/retrospecives"
  mkdir -p "$sessions" "$retro_dir"
  {
    echo '---'
    echo 'title: "t"'
    echo "status: $status"
    echo '---'
    echo
    echo '## 指摘事項'
    echo
    echo "### R-001 [high] 指摘"
    echo "- 観点: correctness"
    echo "- 場所: a.go:1"
    echo "- 問題: p"
    echo "- 状態: $state"
    echo
    echo '## テスト / UAT'
    echo
  } >"$sessions/2025-01-01-$slug-001-REVIEW.md"
  printf -- '---\nstatus: draft\n---\n# spec\n' >"$sessions/2025-01-01-$slug-000-SPEC.md"
  printf -- '---\ntitle: "t"\nslug: "%s"\nsession_date: 2025-01-01\ndate: 2025-01-01\nstatus: draft\n---\n' "$slug" \
    >"$retro_dir/2025-01-01-$slug-RETRO.md"
  printf '# arena\n' >"$sessions/2025-01-01-$slug-002-ARENA.md"
}

# 解決済み（fixed）のセッションと、未解決（open）のセッション
d="$tmpd/w"
mk_session "$d" fin fixed fixed
mk_session "$d" open open open
printf '# lone\n' >"$d/.pistack/sessions/2025-01-01-lone-001-ARENA.md"

out="$(cd "$d" && "$CR")"
[[ "$out" == *"DELETE [ARENA]"* ]] || fail "ARENA of a resolved session should be a delete candidate: $out"
[[ "$out" == *"2025-01-01-fin-002-ARENA.md"* ]] || fail "fin ARENA should be listed: $out"
[[ "$out" == *"KEEP   [ARENA]"*"2025-01-01-open-002-ARENA.md"* ]] || fail "open session ARENA should be kept: $out"
[[ "$out" != *"lone-001-ARENA.md"* ]] || fail "a lone ARENA must not be listed at all: $out"
[[ -f "$d/.pistack/sessions/2025-01-01-fin-002-ARENA.md" ]] || fail "dry run must not delete"

(cd "$d" && "$CR" --apply >/dev/null)
[[ ! -e "$d/.pistack/sessions/2025-01-01-fin-002-ARENA.md" ]] || fail "resolved session ARENA should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-fin-001-REVIEW.md" ]] || fail "resolved session REVIEW should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-open-002-ARENA.md" ]] || fail "unresolved session ARENA must stay"
[[ -f "$d/.pistack/sessions/2025-01-01-lone-001-ARENA.md" ]] || fail "lone ARENA must stay"
[[ -f "$d/.pistack/retrospecives/2025-01-01-fin-RETRO.md" ]] || fail "RETRO must stay"

echo "test-cleanup-arena: OK"
