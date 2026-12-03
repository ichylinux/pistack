#!/usr/bin/env bash
# cleanup-reviews.sh の回帰テスト（bash 3.2 でも動くこと）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CR="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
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

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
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
  mkdir -p "$dir/.pistack/sessions"
  mk_report "$dir/.pistack/sessions/2025-01-01-$slug-001-REVIEW.md" "$@"
}

mk_seq() { # <dir> <slug> <nnn> <status|-> [findings...]
  local dir="$1" slug="$2" nnn="$3"
  shift 3
  mkdir -p "$dir/.pistack/sessions"
  mk_report "$dir/.pistack/sessions/2025-01-01-$slug-$nnn-REVIEW.md" "$@"
}

mk_spec() { # <dir> <slug> <nnn> <status|-> [findings...]
  local dir="$1" slug="$2" nnn="$3"
  shift 3
  mkdir -p "$dir/.pistack/sessions"
  mk_report "$dir/.pistack/sessions/2025-01-01-$slug-$nnn-SPEC.md" "$@"
}

# --- ドライランは何も消さない ---
d="$tmpd/dry"
mkdir -p "$d/tmp"
mk_case "$d" ok ok
mk_case "$d" done fixed R-001:high:fixed
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [REVIEW][ok' "ok should be a delete candidate"
assert_contains "$out" 'DELETE [REVIEW][fixed' "fixed should be a delete candidate"
assert_contains "$out" 'dry run: 2 file(s) would be deleted' "dry run summary"
[[ -f "$d/.pistack/sessions/2025-01-01-ok-001-REVIEW.md" ]] || fail "dry run must not delete"

assert_contains "$out" "# dir: $d/.pistack/sessions (dry-run)" "pistack is selected without a dir arg"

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
assert_contains "$out" "deleted 4 file(s); 4 left in $d/.pistack/sessions" "default delete set"
for gone in ok done nosfindings replaced; do
  [[ ! -e "$d/.pistack/sessions/2025-01-01-$gone-001-REVIEW.md" ]] || fail "$gone should be deleted"
done
for kept in openone partialone inconsistent nostatus; do
  [[ -f "$d/.pistack/sessions/2025-01-01-$kept-001-REVIEW.md" ]] || fail "$kept should be kept"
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
[[ -f "$d/.pistack/sessions/2025-01-01-replaced-001-REVIEW.md" ]] || fail "--keep-superseded must keep the file"

# --- superseded SPEC も --keep-superseded で残す ---
d="$tmpd/superseded-spec"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 superseded
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [SPEC][superseded' "superseded SPEC is a delete target by default"
out="$(cd "$d" && "$CR" --keep-superseded)"
assert_contains "$out" 'KEEP   [SPEC][superseded' "superseded SPEC is labelled SPEC"
assert_contains "$out" 'superseded; kept by --keep-superseded' "SPEC keep-superseded reason"
out="$(cd "$d" && "$CR" --keep-superseded --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "only the REVIEW is deleted with --keep-superseded"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "--keep-superseded must keep the superseded SPEC"

# --- --keep-latest は同じタイトル（同 slug）の最新だけ残す ---
d="$tmpd/latest"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 fixed R-001:high:fixed
mk_case "$d" other fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "older report should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "newest report should be kept"
[[ -f "$d/.pistack/sessions/2025-01-01-other-001-REVIEW.md" ]] || fail "newest of another title should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "keep-latest reason"

# 同一 mtime でもゼロ詰め NNN の辞書順で 010 を最新とする
# （002 vs 010 の比較なので、数値比較ではなく文字列比較でも正しく動く）
d="$tmpd/same-mtime"
mkdir -p "$d/tmp"
mk_seq "$d" title 002 fixed R-001:high:fixed
mk_seq "$d" title 010 fixed R-001:high:fixed
touch -t 202501010000 "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" "$d/.pistack/sessions/2025-01-01-title-010-REVIEW.md"
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "same-mtime older sequence should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-010-REVIEW.md" ]] || fail "same-mtime larger sequence should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "same-mtime keep-latest reason"

# R-002: 4桁 NNN でも数値として最新を選ぶ（"1000" < "999" の文字列比較で逆転させない）
d="$tmpd/four-digit"
mkdir -p "$d/tmp"
mk_seq "$d" title 999 fixed R-001:high:fixed
mk_seq "$d" title 1000 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-999-REVIEW.md" ]] || fail "4-digit older sequence should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-1000-REVIEW.md" ]] || fail "4-digit larger sequence should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "4-digit keep-latest reason"

# R-005: 生成側と掃除側で slug 解析が一致する（同じタイトルが同セッションになる）
d="$tmpd/cross-parse"
mkdir -p "$d/tmp"
(cd "$d" && "$NF" "topic 2" >/dev/null)
(cd "$d" && "$NF" "topic 2" >/dev/null)
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/.pistack/sessions/$(date +%Y-%m-%d)-topic-2-001-REVIEW.md" ]] || fail "new-review-file and cleanup should agree on the slug"
[[ -f "$d/.pistack/sessions/$(date +%Y-%m-%d)-topic-2-002-REVIEW.md" ]] || fail "newest generated report should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "cross-script slug agreement"

# slug が部分一致しても別タイトルは巻き込まない（title と title-extra）
d="$tmpd/slug"
mkdir -p "$d/tmp"
mk_case "$d" title fixed R-001:high:fixed
mk_case "$d" title-extra fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" 'nothing to delete' "different slugs are independent"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "title should be kept"
[[ -f "$d/.pistack/sessions/2025-01-01-title-extra-001-REVIEW.md" ]] || fail "title-extra should be kept"

# slug に数字を含んでも末尾の NNN を連番として読み、最新を選ぶ
# （貪欲マッチで slug 末尾の "-2" ではなく "-002" を NNN とする）
d="$tmpd/numeric-slug"
mkdir -p "$d/tmp"
mk_seq "$d" topic-2 001 fixed R-001:high:fixed
mk_seq "$d" topic-2 002 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-topic-2-001-REVIEW.md" ]] || fail "numeric slug older report should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-topic-2-002-REVIEW.md" ]] || fail "numeric slug newest report should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "numeric slug keep-latest reason"

# --keep-latest は SPEC / REVIEW を問わずファイル名順の最新1件を残す
# （001-SPEC + 002-REVIEW -> REVIEW を残す）
d="$tmpd/latest-spec-old"
mkdir -p "$d/tmp"
mk_spec "$d" title 001 implemented
mk_seq "$d" title 002 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "latest across SPEC/REVIEW"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "older SPEC should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "newest REVIEW should be kept"
assert_contains "$out" 'newest file for this session (--keep-latest)' "newest REVIEW reason"

# （001-REVIEW + 002-SPEC -> SPEC を残す）
d="$tmpd/latest-spec-new"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 implemented
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "latest across REVIEW/SPEC"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "older REVIEW should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "newest SPEC should be kept"
assert_contains "$out" 'KEEP   [SPEC][implemented' "newest SPEC is labelled SPEC"

# R-005: 同一日付・同一 NNN の SPEC と REVIEW は SPEC を新しいとみなす（R-003）
# 既定は未レビュー SPEC としてセッションごと残し、--keep-latest では SPEC だけ残す
d="$tmpd/same-nnn"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" draft
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'newer SPEC pending review' "same-NNN SPEC is treated as the newest file"
assert_contains "$out" 'nothing to delete (2 file(s) checked)' "same-NNN session is kept as pending"
assert_not_contains "$out" 'DELETE' "same-NNN session deletes nothing by default"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "same-NNN REVIEW must survive --apply"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "same-NNN SPEC must survive --apply"
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "--keep-latest keeps one file of a same-NNN session"
assert_contains "$out" 'newest file for this session (--keep-latest)' "same-NNN keep-latest reason"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "same-NNN older REVIEW should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "same-NNN SPEC should be the single survivor"

# --- status ok + open 指摘の不整合も未解決扱い（is_resolved の ok 分岐） ---
d="$tmpd/ok-open"
mkdir -p "$d/tmp"
mk_case "$d" okopen ok R-001:high:open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'unresolved (status=ok, open 1/1)' "ok with open finding"
assert_contains "$out" 'nothing to delete' "ok+open is kept"
[[ -f "$d/.pistack/sessions/2025-01-01-okopen-001-REVIEW.md" ]] || fail "ok+open must be kept"

# low / info だけの open は解決済み。must-fix と question は残す。
d="$tmpd/low-only"
mkdir -p "$d/tmp"
mk_case "$d" lows open R-001:low:open R-002:info:open R-003:Low:open
mk_case "$d" withmed open R-001:low:open R-002:medium:open
mk_case "$d" asked partial R-001:low:open R-002:info:question
mk_case "$d" fixedlow fixed R-001:low:open
mk_case "$d" nitopen open R-001:nit:open
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [REVIEW][open' "low and info only is deletable"
assert_contains "$out" 'DELETE [REVIEW][fixed' "fixed with an open low is deletable"
assert_contains "$out" 'unresolved (status=open, open 2/2)' "medium keeps the session"
assert_contains "$out" 'unresolved (status=partial, open 1/2)' "question keeps the session"
assert_contains "$out" 'unresolved (status=open, open 1/1)' "unknown severity stays unresolved"
for gone in lows fixedlow; do
  printf '%s\n' "$out" | grep -F "2025-01-01-$gone-001-REVIEW.md" | grep -q 'DELETE' ||
    fail "$gone should be a DELETE line"
done
for kept in withmed asked nitopen; do
  printf '%s\n' "$out" | grep -F "2025-01-01-$kept-001-REVIEW.md" | grep -q 'KEEP' ||
    fail "$kept should be a KEEP line"
done

# --- セッション（同じタイトル）に未解決が残る間は 001 からすべて残す ---
d="$tmpd/session"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 open R-001:high:open R-002:low:fixed
mk_case "$d" other fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'session unresolved (see 2025-01-01-title-002-REVIEW.md)' "older report of unresolved session"
assert_contains "$out" "deleted 1 file(s); 2 left in $d/.pistack/sessions" "only resolved sessions are deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "001 of unresolved session must be kept"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "unresolved report must be kept"
[[ ! -e "$d/.pistack/sessions/2025-01-01-other-001-REVIEW.md" ]] || fail "resolved session should be deleted"

# セッションが解決したら 001 からまとめて削除
sed -i -e 's/^status: open/status: fixed/' -e 's/^- 状態: open/- 状態: fixed/' "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "resolved session deleted from 001"

# --- 解決済み REVIEW と同じセッションの SPEC はまとめて削除する（SPEC が先に作られている） ---
d="$tmpd/spec-mixed"
mkdir -p "$d/.pistack/sessions"
cat >"$d/.pistack/sessions/2025-01-01-withspec-001-SPEC.md" <<'EOF'
---
status: implemented
---
### R-001 [high] spec findings must not be counted

- 状態: open
EOF
mk_seq "$d" withspec 002 fixed R-001:high:fixed
# コマンド置換の非0終了で無言終了しないよう、rc を取って診断する（R-003）
set +e
out="$(cd "$d" && "$CR" --apply)"
rc=$?
set -e
assert_status 0 "$rc" "cleanup should succeed with a SPEC next to a REVIEW"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "REVIEW and SPEC are deleted together"
assert_contains "$out" 'DELETE [REVIEW][fixed' "DELETE line labels REVIEW"
assert_contains "$out" 'DELETE [SPEC][implemented' "DELETE line labels SPEC"
spec_line="$(printf '%s\n' "$out" | grep '2025-01-01-withspec-001-SPEC.md')"
assert_not_contains "$spec_line" 'open ' "SPEC line must not show findings counts"
[[ ! -e "$d/.pistack/sessions/2025-01-01-withspec-001-SPEC.md" ]] || fail "SPEC of a resolved session should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-withspec-002-REVIEW.md" ]] || fail "resolved REVIEW should be deleted"

# --- R-001: 解決済み REVIEW の後に作られた未レビューの SPEC は消さない（セッションごと残す） ---
d="$tmpd/spec-pending"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 draft
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'KEEP   [SPEC][draft' "pending draft SPEC is kept"
assert_contains "$out" 'newer SPEC pending review' "pending SPEC reason"
assert_contains "$out" 'session has newer SPEC pending review (see 2025-01-01-title-002-SPEC.md)' "older REVIEW is kept with the pending SPEC"
assert_contains "$out" 'nothing to delete (2 file(s) checked)' "pending SPEC keeps the whole session"
assert_not_contains "$out" 'DELETE' "nothing is deleted while a newer SPEC is pending review"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "resolved REVIEW must survive while a newer SPEC is pending"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "draft SPEC must survive --apply"

# R-005: 日付が逆転していても NNN が大きい SPEC を未レビューとして残す（R-001）
d="$tmpd/date-reversed-pending"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-02-title-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" draft
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'newer SPEC pending review' "date-reversed SPEC is still the newest by NNN"
assert_contains "$out" 'session has newer SPEC pending review (see 2025-01-01-title-002-SPEC.md)' "date-reversed REVIEW is kept"
assert_contains "$out" 'nothing to delete (2 file(s) checked)' "date-reversed session is kept"
assert_not_contains "$out" 'DELETE' "date-reversed session prints no DELETE line"
[[ -f "$d/.pistack/sessions/2025-01-02-title-001-REVIEW.md" ]] || fail "date-reversed resolved REVIEW must survive"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "date-reversed pending SPEC must survive"

# その SPEC がレビューされれば（大きい NNN の REVIEW ができれば）セッションは解決して削除できる
mk_seq "$d" title 003 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "reviewed SPEC no longer blocks cleanup"

# --- SPEC の status は解決判定に混ぜない（draft でも、より新しい REVIEW があれば削除） ---
d="$tmpd/spec-draft-resolved"
mkdir -p "$d/tmp"
mk_spec "$d" title 001 draft
mk_seq "$d" title 002 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "SPEC status does not block a resolved session"
assert_contains "$out" 'DELETE [SPEC][draft' "draft SPEC is labelled and deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "older draft SPEC of a resolved session should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "resolved REVIEW should be deleted"

# --- SPEC のみのセッションは削除しない（未レビューの仕様を消さない） ---
d="$tmpd/spec-only"
mkdir -p "$d/tmp"
mk_spec "$d" only 001 draft
mk_spec "$d" blocked 001 blocked
mk_spec "$d" done 001 implemented
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'KEEP   [SPEC][draft' "draft SPEC is kept"
assert_contains "$out" 'KEEP   [SPEC][blocked' "blocked SPEC is kept"
assert_contains "$out" 'KEEP   [SPEC][implemented' "implemented SPEC is kept without a REVIEW"
assert_contains "$out" 'spec only; no REVIEW in session' "spec-only reason"
assert_contains "$out" 'nothing to delete (3 file(s) checked)' "spec-only session is not deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-only-001-SPEC.md" ]] || fail "draft SPEC must survive --apply"
[[ -f "$d/.pistack/sessions/2025-01-01-blocked-001-SPEC.md" ]] || fail "blocked SPEC must survive --apply"
[[ -f "$d/.pistack/sessions/2025-01-01-done-001-SPEC.md" ]] || fail "implemented SPEC must survive without a REVIEW"

# R-005: SPEC のみのセッションでも --keep-latest は最新1件だけ残す（R-002）
d="$tmpd/spec-only-keep-latest"
mkdir -p "$d/tmp"
mk_spec "$d" solo 001 draft
mk_spec "$d" solo 002 draft
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "--keep-latest applies to a SPEC-only session"
assert_contains "$out" 'newest file for this session (--keep-latest)' "SPEC-only keep-latest reason"
[[ ! -e "$d/.pistack/sessions/2025-01-01-solo-001-SPEC.md" ]] || fail "older SPEC of a SPEC-only session should be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-solo-002-SPEC.md" ]] || fail "newest SPEC of a SPEC-only session should be kept"
# フラグなしでは従来どおり spec only として残る
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'spec only; no REVIEW in session' "SPEC-only session without --keep-latest is still kept"
assert_contains "$out" 'nothing to delete (1 file(s) checked)' "SPEC-only session is not deleted without --keep-latest"
[[ -f "$d/.pistack/sessions/2025-01-01-solo-002-SPEC.md" ]] || fail "SPEC-only session must survive a plain --apply"

# --- SPEC の status は解決判定に混ぜない（draft でも REVIEW が解決済みなら削除） ---
# （REVIEW が後のケースは上で検証済み。ここでは SPEC のみ・superseded の扱いを見る）
d="$tmpd/spec-all-superseded"
mkdir -p "$d/tmp"
mk_spec "$d" old 001 superseded
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [SPEC][superseded' "superseded-only session is no longer a dead end"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "superseded-only session is deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-old-001-SPEC.md" ]] || fail "superseded-only SPEC should be deleted"

# --- R-004: --keep-latest / --keep-superseded で残った superseded SPEC は、次の cleanup で消せる ---
d="$tmpd/keep-latest-superseded-spec"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 superseded
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "--keep-latest keeps the newest superseded SPEC"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "newest superseded SPEC should be kept"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "leftover superseded SPEC is deletable next time"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "leftover superseded SPEC should not be a dead end"

# R-005: 解決済みセッションの superseded SPEC は既定の --apply でも実際に消える（AC-006）
d="$tmpd/superseded-spec-apply"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 superseded
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "superseded SPEC is deleted by default --apply"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "resolved REVIEW should be deleted with the superseded SPEC"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "superseded SPEC should be deleted by default"

d="$tmpd/keep-both-flags"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 superseded
out="$(cd "$d" && "$CR" --keep-latest --keep-superseded --apply)"
assert_contains "$out" 'superseded; kept by --keep-superseded' "--keep-superseded wins over --keep-latest for the SPEC"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "superseded SPEC must be kept with --keep-superseded"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "leftover SPEC after both flags is deletable next time"

# --- 未解決 REVIEW と同じセッションの SPEC は status にかかわらず残す ---
d="$tmpd/spec-unresolved"
mkdir -p "$d/tmp"
mk_spec "$d" title 001 implemented
mk_seq "$d" title 002 open R-001:high:open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'KEEP   [SPEC][implemented' "SPEC line labels SPEC"
assert_contains "$out" 'session unresolved (see 2025-01-01-title-002-REVIEW.md)' "SPEC is kept with an unresolved session"
assert_contains "$out" 'nothing to delete (2 file(s) checked)' "unresolved session keeps every file"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "SPEC must be kept with an open REVIEW"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "open REVIEW must be kept"

# --- 新形式でない *-SPEC.md は探索しない ---
d="$tmpd/spec-noise"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/notes-SPEC.md" implemented
mk_case "$d" normal fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply 2>"$tmpd/spec-noise-err")"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "misnamed *-SPEC.md is not counted"
assert_contains "$(cat "$tmpd/spec-noise-err")" 'ignoring notes-SPEC.md' "misnamed *-SPEC.md warns"
[[ -f "$d/.pistack/sessions/notes-SPEC.md" ]] || fail "misnamed *-SPEC.md must not be deleted"

# --- 旧 tmp/ 直下は対象外（一覧に出さず、絶対に消さない） ---
d="$tmpd/legacy-skipped"
mkdir -p "$d/tmp" "$d/.pistack/sessions"
mk_report "$d/tmp/2025-01-01-legacy-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" open R-001:high:open
mk_report "$d/.pistack/sessions/2025-01-01-other-001-REVIEW.md" fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "only pistack is scanned"
assert_not_contains "$out" '2025-01-01-legacy-001-REVIEW.md' "legacy tmp/ report is not listed"
[[ -f "$d/tmp/2025-01-01-legacy-001-REVIEW.md" ]] || fail "legacy tmp/ report must not be deleted"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "open namespace report must be kept"
[[ ! -e "$d/.pistack/sessions/2025-01-01-other-001-REVIEW.md" ]] || fail "resolved namespace report should be deleted"

# --- 旧形式 YYYY-MM-DD-REVIEW-<slug>-<NNN>.md は探索しない（後方互換なし） ---
d="$tmpd/oldname-skipped"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply 2>"$tmpd/oldname-err")"
assert_contains "$out" "no *-SPEC.md / *-REVIEW.md in $d/.pistack/sessions" "old-format filename is not scanned"
assert_contains "$(cat "$tmpd/oldname-err")" 'legacy report(s) ignored' "old-format filename shows a legacy hint"
[[ -f "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" ]] || fail "old-format filename must not be deleted"

# --- 旧形式（open）+ 新形式（fixed）の混在: 旧形式は別セッション扱いで残す ---
d="$tmpd/legacy-mixed"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" open R-001:high:open
mk_report "$d/.pistack/sessions/2025-01-01-new-001-REVIEW.md" fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply 2>"$tmpd/legacy-mixed-err")"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "mixed dir deletes only the new format"
assert_not_contains "$out" 'REVIEW-old-001.md' "legacy report is not listed"
assert_contains "$(cat "$tmpd/legacy-mixed-err")" 'legacy report(s) ignored' "mixed dir shows a legacy hint"
[[ -f "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" ]] || fail "legacy report must survive a mixed-directory cleanup"
[[ ! -e "$d/.pistack/sessions/2025-01-01-new-001-REVIEW.md" ]] || fail "resolved new-format report should be deleted"

# --- R-010: 旧形式でない *-REVIEW-* は legacy として数えない ---
d="$tmpd/nonlegacy-review-name"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/notes-REVIEW-bar.md" fixed R-001:high:fixed
mk_case "$d" normal fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply 2>"$tmpd/nonlegacy-err")"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "valid report is still cleaned"
assert_not_contains "$(cat "$tmpd/nonlegacy-err")" 'legacy report(s) ignored' "non-legacy *-REVIEW-* must not be counted as legacy"
assert_not_contains "$(cat "$tmpd/nonlegacy-err")" 'ignoring notes-REVIEW-bar.md' "non-legacy *-REVIEW-* is silently ignored"
[[ -f "$d/.pistack/sessions/notes-REVIEW-bar.md" ]] || fail "non-legacy *-REVIEW-* must not be deleted"

# --- R-014: legacy ヒントの件数（旧形式 2 件 + 無関係 1 件 + 新形式 1 件 → 2） ---
d="$tmpd/legacy-count"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-REVIEW-alpha-001.md" open R-001:high:open
mk_report "$d/.pistack/sessions/2025-01-02-REVIEW-beta-001.md" open R-001:high:open
mk_report "$d/.pistack/sessions/notes-REVIEW-bar.md" fixed R-001:high:fixed
mk_case "$d" current fixed R-001:high:fixed
out="$(cd "$d" && "$CR" 2>"$tmpd/legacy-count-err")"
assert_contains "$out" 'dry run: 1 file(s) would be deleted' "only the new-format report is a candidate"
assert_contains "$(cat "$tmpd/legacy-count-err")" '2 legacy report(s) ignored' "legacy hint counts only old-format names"
assert_not_contains "$(cat "$tmpd/legacy-count-err")" '3 legacy report(s) ignored' "legacy hint must not count non-legacy names"

d="$tmpd/alias"
mkdir -p "$d/.pistack/sessions" "$tmpd/cleanup-fb/pistack"
mk_report "$d/.pistack/sessions/2025-01-01-home-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$tmpd/cleanup-fb/pistack/2025-01-01-foreign-001-REVIEW.md" fixed R-001:high:fixed
for alias in .pistack ".pistack/" ./.pistack; do
  out="$(cd "$d" && CLEANUP_REVIEWS_TMP_DIR="$tmpd/cleanup-fb" "$CR" "$alias")"
  assert_contains "$out" "2025-01-01-home-001-REVIEW.md" "alias $alias selects pistack"
  assert_not_contains "$out" "foreign" "alias $alias does not read the fallback"
  assert_contains "$out" "# dir: $d/.pistack/sessions (dry-run)" "alias $alias prints the report home"
done
out="$(cd "$d" && CLEANUP_REVIEWS_TMP_DIR="$tmpd/cleanup-fb" "$CR")"
assert_contains "$out" "2025-01-01-home-001-REVIEW.md" "no argument selects pistack"
assert_not_contains "$out" "foreign" "no argument does not read the fallback"
out="$(cd "$d" && CLEANUP_REVIEWS_TMP_DIR="$tmpd/cleanup-fb" "$CR" --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-home-001-REVIEW.md" ]] || fail "home report should be deleted"
[[ -f "$tmpd/cleanup-fb/pistack/2025-01-01-foreign-001-REVIEW.md" ]] || fail "fallback report must survive"

d="$tmpd/literal-tmp"
mkdir -p "$d/tmp" "$d/.pistack/sessions"
mk_report "$d/tmp/2025-01-01-lit-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-home-001-REVIEW.md" open R-001:high:open
for alias in tmp tmp/ ./tmp; do
  out="$(cd "$d" && "$CR" "$alias")"
  assert_contains "$out" "2025-01-01-lit-001-REVIEW.md" "argument $alias reads the tmp directory"
  assert_not_contains "$out" "2025-01-01-home-001-REVIEW.md" "argument $alias does not read pistack"
done

d="$tmpd/missing-home"
mkdir -p "$d" "$tmpd/missing-fb/pistack"
mk_report "$tmpd/missing-fb/pistack/2025-01-01-foreign-001-REVIEW.md" fixed R-001:high:fixed
set +e
out="$(cd "$d" && CLEANUP_REVIEWS_TMP_DIR="$tmpd/missing-fb" "$CR" --apply 2>"$tmpd/missing-home.err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "missing pistack should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/missing-home.err")" "not found: $d/.pistack/sessions" "missing pistack says not found"
[[ ! -e "$d/.pistack" ]] || fail "cleanup must not create pistack"
[[ -f "$tmpd/missing-fb/pistack/2025-01-01-foreign-001-REVIEW.md" ]] || fail "missing home must not delete the fallback"

# 空のテンプレートが最新でも、未解決の古いレポートがあればセッションは未解決
d="$tmpd/session-template"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 open R-001:high:open
mk_seq "$d" title 003 open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'nothing to delete' "unresolved older report blocks the session"
assert_contains "$out" 'session unresolved (see 2025-01-01-title-002-REVIEW.md)' "template is kept too"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "001 must be kept with empty template"
[[ -f "$d/.pistack/sessions/2025-01-01-title-003-REVIEW.md" ]] || fail "template must be kept with unresolved session"

# superseded もセッションが解決済みなら既定で削除
d="$tmpd/session-superseded"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 superseded R-001:high:open
mk_seq "$d" title 002 fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "superseded deleted in resolved session"

# セッションが未解決なら superseded も残す
d="$tmpd/session-superseded-blocked"
mkdir -p "$d/tmp"
mk_seq "$d" title 001 superseded R-001:high:open
mk_seq "$d" title 002 open R-001:high:open
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'nothing to delete' "superseded kept while session unresolved"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "superseded must be kept with open session"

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
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "tracked file must be kept"
  out="$(cd "$d" && "$CR" --allow-tracked --apply)"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "tracked file deleted with --allow-tracked"

  # SPEC も git 管理下なら既定で残し、--allow-tracked で削除する
  d="$tmpd/git-spec"
  mkdir -p "$d/tmp"
  mk_spec "$d" tracked 001 implemented
  (
    cd "$d"
    git init -q .
    git config user.email t@example.com
    git config user.name t
    git add -A
    git commit -qm init
  )
  mk_seq "$d" tracked 002 fixed R-001:high:fixed
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'KEEP   [SPEC][implemented' "tracked SPEC is labelled SPEC"
  assert_contains "$out" 'tracked by git; pass --allow-tracked to delete' "tracked SPEC reason"
  assert_contains "$out" "deleted 1 file(s); 1 left in $d/.pistack/sessions" "only the untracked REVIEW is deleted"
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-SPEC.md" ]] || fail "tracked SPEC must be kept"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-002-REVIEW.md" ]] || fail "untracked REVIEW should be deleted"
  # SPEC だけでは未レビュー扱いで消せないので、解決済み REVIEW を足してから許可する
  mk_seq "$d" tracked 003 fixed R-001:high:fixed
  out="$(cd "$d" && "$CR" --allow-tracked --apply)"
  assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "tracked SPEC deleted with --allow-tracked"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-001-SPEC.md" ]] || fail "tracked SPEC should be deleted with --allow-tracked"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-003-REVIEW.md" ]] || fail "new REVIEW should be deleted with the SPEC"
else
  echo "test-cleanup-reviews: skip git checks (git not found)" >&2
fi

# --- 単一ファイル指定 / 対象なし ---
d="$tmpd/single"
mkdir -p "$d/tmp"
mk_case "$d" ok ok
echo 'not a report' >"$d/.pistack/sessions/notes.md"
out="$("$CR" "$d/.pistack/sessions/2025-01-01-ok-001-REVIEW.md" --apply)"
assert_contains "$out" 'deleted 1 file(s); 0' "single file argument"
out="$(cd "$d" && "$CR")"
assert_contains "$out" "no *-SPEC.md / *-REVIEW.md in $d/.pistack/sessions" "non-review files are ignored"
mkdir -p "$d/empty"
out="$("$CR" "$d/empty")"
assert_contains "$out" 'no *-SPEC.md / *-REVIEW.md' "empty dir message"

# --- 明示パスは同じディレクトリ・同じ slug のセッション全体を対象にする ---
d="$tmpd/explicit-session"
mkdir -p "$d/tmp"
mk_spec "$d" withspec 001 implemented
mk_seq "$d" withspec 002 fixed R-001:high:fixed
mk_seq "$d" other 001 fixed R-001:high:fixed
out="$("$CR" "$d/.pistack/sessions/2025-01-01-withspec-001-SPEC.md" --apply)"
assert_contains "$out" 'deleted 2 file(s); 0 left in' "explicit SPEC targets the whole session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-withspec-001-SPEC.md" ]] || fail "explicit SPEC should delete itself"
[[ ! -e "$d/.pistack/sessions/2025-01-01-withspec-002-REVIEW.md" ]] || fail "explicit SPEC should delete the session REVIEW"
[[ -f "$d/.pistack/sessions/2025-01-01-other-001-REVIEW.md" ]] || fail "another slug must be left alone"

# 明示パスで SPEC のみのセッションを渡しても削除しない（FR-005 + FR-010）
d="$tmpd/explicit-spec-only"
mkdir -p "$d/tmp"
mk_spec "$d" solo 001 draft
out="$("$CR" "$d/.pistack/sessions/2025-01-01-solo-001-SPEC.md" --apply)"
assert_contains "$out" 'KEEP   [SPEC][draft' "explicit SPEC-only session is labelled SPEC"
assert_contains "$out" 'spec only; no REVIEW in session' "explicit SPEC-only session reason"
assert_contains "$out" 'nothing to delete (1 file(s) checked)' "explicit SPEC-only session is not deleted"
assert_not_contains "$out" 'deleted ' "explicit SPEC-only session prints no deleted line"
[[ -f "$d/.pistack/sessions/2025-01-01-solo-001-SPEC.md" ]] || fail "explicit SPEC-only session must survive --apply"

d="$tmpd/explicit-session-review"
mkdir -p "$d/tmp"
mk_spec "$d" title 001 implemented
mk_seq "$d" title 002 fixed R-001:high:fixed
out="$("$CR" "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" --apply)"
assert_contains "$out" 'deleted 2 file(s); 0 left in' "explicit REVIEW targets the whole session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "explicit REVIEW should delete the session SPEC"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "explicit REVIEW should delete itself"

# --- R-001: 新形式でない *-REVIEW.md は対象外（削除しない） ---
d="$tmpd/noise"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/notes-REVIEW.md" ok
mk_case "$d" normal fixed R-001:high:fixed
out="$(cd "$d" && "$CR" --apply 2>"$tmpd/noise-err")"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "misnamed *-REVIEW.md is not counted"
assert_contains "$(cat "$tmpd/noise-err")" 'ignoring notes-REVIEW.md' "misnamed *-REVIEW.md warns"
[[ -f "$d/.pistack/sessions/notes-REVIEW.md" ]] || fail "misnamed *-REVIEW.md must not be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-normal-001-REVIEW.md" ]] || fail "valid resolved report should be deleted"

# --- R-009: 明示パスは新形式のみ受け付ける（旧形式・非レポート名は exit 1 で削除しない） ---
d="$tmpd/explicit-invalid"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-SPEC-old-001.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/notes-REVIEW.md" fixed R-001:high:fixed
set +e
"$CR" "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" --apply >/dev/null 2>"$tmpd/explicit-old-err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "legacy explicit path should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/explicit-old-err")" 'not a report name' "legacy explicit path is rejected"
[[ -f "$d/.pistack/sessions/2025-01-01-REVIEW-old-001.md" ]] || fail "rejected legacy explicit path must not be deleted"

set +e
"$CR" "$d/.pistack/sessions/notes-REVIEW.md" --apply >/dev/null 2>"$tmpd/explicit-notes-err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "non-report explicit path should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/explicit-notes-err")" 'not a report name' "non-report explicit path is rejected"
[[ -f "$d/.pistack/sessions/notes-REVIEW.md" ]] || fail "rejected non-report explicit path must not be deleted"

set +e
"$CR" "$d/.pistack/sessions/2025-01-01-SPEC-old-001.md" --apply >/dev/null 2>"$tmpd/explicit-spec-old-err"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "old-style explicit SPEC path should exit 1 (got $ec)"
assert_contains "$(cat "$tmpd/explicit-spec-old-err")" 'not a report name' "old-style explicit SPEC path is rejected"
[[ -f "$d/.pistack/sessions/2025-01-01-SPEC-old-001.md" ]] || fail "rejected old-style SPEC path must not be deleted"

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

# --- 閉じていないフェンスは指摘0件として削除しない ---
d="$tmpd/unclosed"
mkdir -p "$d/.pistack/sessions"
cat >"$d/.pistack/sessions/2025-01-01-fence-001-REVIEW.md" <<'EOF'
---
status: fixed
---

```javascript
const x = 1

### R-001 [high] still open
- 状態: open
EOF
out="$(cd "$d" && "$CR" .pistack)"
assert_contains "$out" "unclosed comment or code fence" "unclosed fence is kept"
[[ -f "$d/.pistack/sessions/2025-01-01-fence-001-REVIEW.md" ]] || fail "unclosed fence report must survive dry-run"
out="$(cd "$d" && "$CR" .pistack --apply)"
[[ -f "$d/.pistack/sessions/2025-01-01-fence-001-REVIEW.md" ]] || fail "unclosed fence report must survive --apply"

# --- 閉じていない HTML コメントも削除しない ---
d="$tmpd/unclosed-comment"
mkdir -p "$d/.pistack/sessions"
cat >"$d/.pistack/sessions/2025-01-01-cmt-001-REVIEW.md" <<'EOF'
---
status: fixed
---

See HTML comments: <!--

### R-001 [high] hidden
- 状態: open
EOF
out="$(cd "$d" && "$CR" .pistack --apply)"
[[ -f "$d/.pistack/sessions/2025-01-01-cmt-001-REVIEW.md" ]] || fail "unclosed comment report must survive --apply"
assert_contains "$out" "unclosed comment or code fence" "unclosed comment is kept"

# --- CRLF の fixed は解決済み ---
d="$tmpd/crlf"
mkdir -p "$d/.pistack/sessions"
printf '%s\r\n' '---' 'status: fixed' '---' '' '### R-001 [high] crlf' '- 状態: fixed' \
  >"$d/.pistack/sessions/2025-01-01-crlf-001-REVIEW.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
[[ ! -e "$d/.pistack/sessions/2025-01-01-crlf-001-REVIEW.md" ]] || fail "CRLF fixed report should be deleted"
assert_contains "$out" "deleted 1 file(s)" "CRLF fixed report is deleted"

# --- 範囲外の連番では削除しない ---
d="$tmpd/huge"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-huge-001-REVIEW.md" fixed R-001:high:fixed
: >"$d/.pistack/sessions/2025-01-01-huge-99999999999999999999-REVIEW.md"
set +e
out="$(cd "$d" && "$CR" .pistack --apply 2>"$tmpd/huge.err")"
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "oversized sequence should fail cleanup (got $ec)"
assert_contains "$(cat "$tmpd/huge.err")" "sequence out of range" "oversized sequence message"
[[ -f "$d/.pistack/sessions/2025-01-01-huge-001-REVIEW.md" ]] || fail "cleanup must not delete when a sequence is out of range"

# --- 解決済みセッションの ASK は SPEC / REVIEW と一緒に削除する ---
d="$tmpd/ask-deleted"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-sess-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-01-sess-002-REVIEW.md" fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-sess-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack)"
assert_contains "$out" 'DELETE [ASK][done' "dry run lists the ASK as a delete candidate"
assert_contains "$out" 'dry run: 3 file(s) would be deleted' "the ASK is counted in the dry-run total"
[[ -f "$d/.pistack/sessions/2025-01-01-sess-003-ASK.md" ]] || fail "dry run must not delete the ASK"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "the ASK is deleted with the session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-sess-001-SPEC.md" ]] || fail "SPEC should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-sess-002-REVIEW.md" ]] || fail "REVIEW should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-01-sess-003-ASK.md" ]] || fail "ASK should be deleted with its session"

# --- 未解決セッションの ASK は残す（ASK だけ孤児にしない） ---
d="$tmpd/ask-unresolved"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-open-001-REVIEW.md" open R-001:high:open
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-open-002-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ASK][done' "an unresolved session keeps its ASK"
assert_contains "$out" 'session unresolved (see 2025-01-01-open-001-REVIEW.md)' "the ASK keep reason names the blocking REVIEW"
[[ -f "$d/.pistack/sessions/2025-01-01-open-002-ASK.md" ]] || fail "unresolved ASK must survive --apply"

# --- SPEC だけのセッションの ASK も残す ---
d="$tmpd/ask-spec-only"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-solo-001-SPEC.md" draft
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-solo-002-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ASK][done' "a SPEC-only session keeps its ASK"
assert_contains "$out" 'spec only; no REVIEW in session' "the ASK keep reason is spec only"
[[ -f "$d/.pistack/sessions/2025-01-01-solo-002-ASK.md" ]] || fail "SPEC-only ASK must survive --apply"

# --- --keep-latest / --keep-superseded でも ASK は残さない ---
d="$tmpd/ask-keep-latest"
mkdir -p "$d/.pistack/sessions"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_seq "$d" title 002 fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-title-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack --keep-latest --apply)"
assert_contains "$out" "deleted 2 file(s); 1 left in $d/.pistack/sessions" "--keep-latest keeps one REVIEW and still deletes the ASK"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "--keep-latest should keep the newest REVIEW"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-003-ASK.md" ]] || fail "--keep-latest must not keep the ASK"

d="$tmpd/ask-keep-superseded"
mkdir -p "$d/.pistack/sessions"
mk_seq "$d" title 001 fixed R-001:high:fixed
mk_spec "$d" title 002 superseded
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-title-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack --keep-superseded --apply)"
assert_contains "$out" "deleted 2 file(s); 1 left in $d/.pistack/sessions" "--keep-superseded keeps the SPEC and still deletes the ASK"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-SPEC.md" ]] || fail "--keep-superseded should keep the superseded SPEC"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-003-ASK.md" ]] || fail "--keep-superseded must not keep the ASK"

# --- ASK だけの slug（SPEC / REVIEW が無い）は探索しない ---
d="$tmpd/ask-only"
mkdir -p "$d/.pistack/sessions"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-only-001-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" "no *-SPEC.md / *-REVIEW.md in $d/.pistack/sessions" "an ASK-only session is out of scope"
[[ -f "$d/.pistack/sessions/2025-01-01-only-001-ASK.md" ]] || fail "an ASK-only session must survive cleanup"

# --- 新形式でない ASK は数えない・消さない ---
d="$tmpd/ask-noise"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-ok-001-REVIEW.md" fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/notes-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "a misnamed *-ASK.md is not counted"
[[ -f "$d/.pistack/sessions/notes-ASK.md" ]] || fail "a misnamed *-ASK.md must not be deleted"

# --- ASK を明示パスで渡すと従来どおり拒否する ---
d="$tmpd/ask-explicit"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-sess-001-REVIEW.md" fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-sess-002-ASK.md"
set +e
out="$(cd "$d" && "$CR" .pistack/sessions/2025-01-01-sess-002-ASK.md 2>"$tmpd/ask.err")"
ec=$?
set -e
assert_status 1 "$ec" "ASK path should be rejected"
assert_contains "$(cat "$tmpd/ask.err")" "not a report name" "ASK rejection message"

# --- git 管理下の ASK は既定で残し、--allow-tracked で削除する ---
if command -v git >/dev/null 2>&1; then
  make_tracked_ask_repo() { # <dir>
    local repo="$1"
    mkdir -p "$repo/.pistack/sessions"
    mk_report "$repo/.pistack/sessions/2025-01-01-sess-001-REVIEW.md" fixed R-001:high:fixed
    printf '%s\n' '---' 'status: done' '---' >"$repo/.pistack/sessions/2025-01-01-sess-002-ASK.md"
    (
      cd "$repo"
      git init -q .
      git config user.email t@example.com
      git config user.name t
      git add -A
      git commit -qm init
    )
  }

  d="$tmpd/git-ask-kept"
  make_tracked_ask_repo "$d"
  out="$(cd "$d" && "$CR" .pistack --apply)"
  assert_contains "$out" 'KEEP   [ASK][done' "a tracked ASK is kept by default"
  assert_contains "$out" 'tracked by git; pass --allow-tracked to delete' "the tracked ASK reason"
  [[ -f "$d/.pistack/sessions/2025-01-01-sess-002-ASK.md" ]] || fail "a tracked ASK must survive a plain --apply"

  d="$tmpd/git-ask-deleted"
  make_tracked_ask_repo "$d"
  out="$(cd "$d" && "$CR" .pistack --allow-tracked --apply)"
  assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "--allow-tracked deletes the tracked ASK with the session"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-sess-002-ASK.md" ]] || fail "the tracked ASK should be deleted with --allow-tracked"
else
  echo "test-cleanup-reviews: skip git ASK checks (git not found)" >&2
fi

echo "test-cleanup-reviews: OK"
