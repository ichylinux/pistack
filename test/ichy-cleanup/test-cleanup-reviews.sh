#!/usr/bin/env bash
# cleanup-reviews.sh の回帰テスト（bash 3.2 でも動くこと）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-cleanup-reviews: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  [[ "$1" == *"$2"* ]] || fail "$3"
}

assert_not_contains() {
  [[ "$1" != *"$2"* ]] || fail "$3"
}

# mk_report <file> <status|-> [<ID>:<severity>:<state> ...]
mk_report() {
  local file="$1" status="$2" spec id rest sev state
  {
    echo '---'
    echo 'title: "t"'
    [[ "$status" == "-" ]] || echo "status: $status"
    echo '---'
    echo
    echo '## 指摘事項'
    echo
    shift 2
    if [[ $# -eq 0 ]]; then
      echo 'なし'
    fi
    for spec in "$@"; do
      id="${spec%%:*}"
      rest="${spec#*:}"
      sev="${rest%%:*}"
      state="${rest#*:}"
      echo "### $id [$sev] 指摘"
      echo "- 観点: correctness"
      echo "- 場所: a.go:1"
      echo "- 問題: p"
      echo "- 状態: $state"
      echo
    done
    echo '## テスト / UAT'
    echo
  } >"$file"
}

mk_case() { # <dir> <slug> <status|-> [findings...]
  local dir="$1" slug="$2"
  shift 2
  mkdir -p "$dir/tmp/pistack"
  mk_report "$dir/tmp/pistack/2025-01-01-REVIEW-$slug-001.md" "$@"
}

mk_seq() { # <dir> <slug> <nnn> <status|-> [findings...]
  local dir="$1" slug="$2" nnn="$3"
  shift 3
  mkdir -p "$dir/tmp/pistack"
  mk_report "$dir/tmp/pistack/2025-01-01-REVIEW-$slug-$nnn.md" "$@"
}

# --- ドライランは何も消さない ---
d="$tmpd/dry"
mkdir -p "$d/tmp"
mk_case "$d" ok ok
mk_case "$d" done fixed R-001:high:fixed
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [ok' "ok should be a delete candidate"
assert_contains "$out" 'DELETE [fixed' "fixed should be a delete candidate"
assert_contains "$out" 'dry run: 2 report(s) would be deleted' "dry run summary"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-ok-001.md" ]] || fail "dry run must not delete"

# dir 引数なし + tmp/ 自動選択
assert_contains "$out" "# dir: tmp/pistack (dry-run)" "tmp/ auto-selected without dir arg"

# --- 既定の削除対象と残す対象 ---
d="$tmpd/apply"
mkdir -p "$d/tmp"
mk_case "$d" ok ok
mk_case "$d" done fixed R-001:high:fixed R-002:low:wontfix
mk_case "$d" nosfindings open
mk_case "$d" openone open R-001:high:open
mk_case "$d" partialone partial R-001:high:fixed R-002:med:open
mk_case "$d" inconsistent fixed R-001:high:open
mk_case "$d" nostatus - R-001:high:fixed
mk_case "$d" replaced superseded R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 4 report(s); 4 left in tmp/pistack' "default delete set"
for gone in ok done nosfindings replaced; do
  [[ ! -e "$d/tmp/pistack/2025-01-01-REVIEW-$gone-001.md" ]] || fail "$gone should be deleted"
done
for kept in openone partialone inconsistent nostatus; do
  [[ -f "$d/tmp/pistack/2025-01-01-REVIEW-$kept-001.md" ]] || fail "$kept should be kept"
done
assert_contains "$out" 'unresolved (status=open, open 1/1)' "open reason"
assert_contains "$out" 'unresolved (status=partial, open 1/2)' "partial reason"
assert_contains "$out" 'unresolved (status=fixed, open 1/1)' "inconsistent status reason"
assert_contains "$out" 'no status in frontmatter' "missing status reason"

# --- superseded は既定で消す（--keep-superseded で残す） ---
d="$tmpd/superseded"
mkdir -p "$d/tmp"
mk_case "$d" replaced superseded R-001:high:fixed
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE' "superseded is a delete target by default"
out="$(cd "$d" && "$CR" --keep-superseded)"
assert_contains "$out" 'superseded; kept by --keep-superseded' "keep-superseded reason"
out="$(cd "$d" && "$CR" --keep-superseded --apply)"
assert_contains "$out" 'nothing to delete' "superseded kept with flag"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-replaced-001.md" ]] || fail "--keep-superseded must keep the file"

# --- --keep-latest は同じタイトル（同 slug）の最新だけ残す ---
d="$tmpd/latest"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 fixed R-001:high:fixed
mk_case "$d" other fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "older report should be deleted"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-002.md" ]] || fail "newest report should be kept"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-other-001.md" ]] || fail "newest of another title should be kept"
assert_contains "$out" 'newest report for this title (--keep-latest)' "keep-latest reason"

# slug が部分一致しても別タイトルは巻き込まない（title と title-extra）
d="$tmpd/slug"
mkdir -p "$d/tmp"
mk_case "$d" title fixed R-001:high:fixed
mk_case "$d" title-extra fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" 'nothing to delete' "different slugs are independent"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "title should be kept"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-extra-001.md" ]] || fail "title-extra should be kept"

# --- status ok + open 指摘の不整合も未解決扱い（is_resolved の ok 分岐） ---
d="$tmpd/ok-open"
mkdir -p "$d/tmp"
mk_case "$d" okopen ok R-001:high:open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'unresolved (status=ok, open 1/1)' "ok with open finding"
assert_contains "$out" 'nothing to delete' "ok+open is kept"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-okopen-001.md" ]] || fail "ok+open must be kept"

# --- セッション（同じタイトル）に未解決が残る間は 001 からすべて残す ---
d="$tmpd/session"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 open R-001:high:open R-002:low:fixed
mk_case "$d" other fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'session unresolved (see 2025-01-01-REVIEW-title-002.md)' "older report of unresolved session"
assert_contains "$out" 'deleted 1 report(s); 2 left in tmp/pistack' "only resolved sessions are deleted"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "001 of unresolved session must be kept"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-002.md" ]] || fail "unresolved report must be kept"
[[ ! -e "$d/tmp/pistack/2025-01-01-REVIEW-other-001.md" ]] || fail "resolved session should be deleted"

# セッションが解決したら 001 からまとめて削除
sed -i -e 's/^status: open/status: fixed/' -e 's/^- 状態: open/- 状態: fixed/' "$d/tmp/pistack/2025-01-01-REVIEW-title-002.md"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 2 report(s); 0 left in tmp/pistack' "resolved session deleted from 001"

# --- 旧 tmp/ 直下は対象外（一覧に出さず、絶対に消さない） ---
d="$tmpd/legacy-skipped"
mkdir -p "$d/tmp/pistack"
mk_report "$d/tmp/2025-01-01-REVIEW-legacy-001.md" fixed R-001:high:fixed
mk_report "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" open R-001:high:open
mk_report "$d/tmp/pistack/2025-01-01-REVIEW-other-001.md" fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 1 report(s); 1 left in tmp/pistack' "only tmp/pistack is scanned"
assert_not_contains "$out" '2025-01-01-REVIEW-legacy-001.md' "legacy tmp/ report is not listed"
[[ -f "$d/tmp/2025-01-01-REVIEW-legacy-001.md" ]] || fail "legacy tmp/ report must not be deleted"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "open namespace report must be kept"
[[ ! -e "$d/tmp/pistack/2025-01-01-REVIEW-other-001.md" ]] || fail "resolved namespace report should be deleted"

# --- tmp/ 無し: fallback は <dir>/pistack のみ（<dir> 直下は見ない） ---
fb="$tmpd/fallback-root"
mkdir -p "$fb/pistack" "$tmpd/no-tmp-here"
mk_report "$fb/2025-01-01-REVIEW-root-001.md" fixed R-001:high:fixed
mk_report "$fb/pistack/2025-01-01-REVIEW-ns-001.md" fixed R-001:high:fixed
out="$(cd "$tmpd/no-tmp-here" && CLEANUP_REVIEWS_TMP_DIR="$fb" "$CR" --apply)"
assert_contains "$out" 'deleted 1 report(s); 0 left in' "fallback uses <dir>/pistack only"
[[ -f "$fb/2025-01-01-REVIEW-root-001.md" ]] || fail "fallback root report must be left alone"
[[ ! -e "$fb/pistack/2025-01-01-REVIEW-ns-001.md" ]] || fail "pistack fallback report should be deleted"

# 空のテンプレートが最新でも、未解決の古いレポートがあればセッションは未解決
d="$tmpd/session-template"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 open R-001:high:open
mk_seq "$d" title 003 open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'nothing to delete' "unresolved older report blocks the session"
assert_contains "$out" 'session unresolved (see 2025-01-01-REVIEW-title-002.md)' "template is kept too"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "001 must be kept with empty template"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-003.md" ]] || fail "template must be kept with unresolved session"

# superseded もセッションが解決済みなら既定で削除
d="$tmpd/session-superseded"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 superseded R-001:high:open
mk_seq "$d" title 002 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 2 report(s); 0 left in tmp/pistack' "superseded deleted in resolved session"

# セッションが未解決なら superseded も残す
d="$tmpd/session-superseded-blocked"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 superseded R-001:high:open
mk_seq "$d" title 002 open R-001:high:open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'nothing to delete' "superseded kept while session unresolved"
[[ -f "$d/tmp/pistack/2025-01-01-REVIEW-title-001.md" ]] || fail "superseded must be kept with open session"

# --- git 管理下は既定で残す ---
if command -v git >/dev/null 2>&1; then
  d="$tmpd/git"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  (
    cd "$d"
    git init -q .
    git config user.email t@example.com
    git config user.name t
    git add -A
    git commit -qm init
  )
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'tracked by git; pass --allow-tracked to delete' "tracked reason"
  [[ -f "$d/tmp/pistack/2025-01-01-REVIEW-tracked-001.md" ]] || fail "tracked file must be kept"
  out="$(cd "$d" && "$CR" --allow-tracked --apply)"
  assert_contains "$out" 'deleted 1 report(s); 0 left in tmp/pistack' "tracked file deleted with --allow-tracked"
else
  echo "test-cleanup-reviews: skip git checks (git not found)" >&2
fi

# --- 単一ファイル指定 / 対象なし ---
d="$tmpd/single"
mkdir -p "$d/tmp"
mk_case "$d" ok ok
echo 'not a report' >"$d/tmp/pistack/notes.md"
out="$("$CR" "$d/tmp/pistack/2025-01-01-REVIEW-ok-001.md" --apply)"
assert_contains "$out" 'deleted 1 report(s); 0' "single file argument"
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'no *-REVIEW-*.md in tmp/pistack' "non-review files are ignored"
mkdir -p "$d/empty"
out="$("$CR" "$d/empty")"
assert_contains "$out" 'no *-REVIEW-*.md' "empty dir message"

# --- 引数エラー ---
set +e
"$CR" --nope >/dev/null 2>&1
[[ $? -eq 1 ]] || fail "unknown option should exit 1"
"$CR" "$tmpd/no-such-dir" >/dev/null 2>&1
[[ $? -eq 1 ]] || fail "missing path should exit 1"
out="$("$CR" --help 2>&1)"
ec=$?
set -e
[[ $ec -eq 0 ]] || fail "--help should exit 0"
assert_contains "$out" 'usage:' "--help prints usage"

echo "test-cleanup-reviews: OK"
