#!/usr/bin/env bash
# cleanup-reviews.sh の回帰テスト（bash 3.2 でも動くこと）
set -euo pipefail

# 利用者のグローバル / システムの git 設定（hooksPath、gpgsign など）に左右されない。
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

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

# 既存の削除期待は、一致する RETRO がある前提のままにする。
# session_date は cleanup と同じく、その slug の SPEC / REVIEW の最古日付。
seed_slug_retro() { # <sessions_dir> <slug>
  local sessions="$1" slug="$2" f base date best="" retro_dir retro b
  local ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  for f in "$sessions"/*-SPEC.md "$sessions"/*-REVIEW.md; do
    base="${f##*/}"
    [[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-[0-9]+-(SPEC|REVIEW)\.md$ ]] || continue
    [[ "${BASH_REMATCH[2]}" == "$slug" ]] || continue
    date="${BASH_REMATCH[1]}"
    if [[ -z "$best" || "$date" < "$best" ]]; then
      best="$date"
    fi
  done
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  [[ -n "$best" ]] || return 0
  retro_dir="$(dirname "$sessions")/retrospecives"
  mkdir -p "$retro_dir"
  retro="$retro_dir/$best-$slug-RETRO.md"
  ng=0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  for f in "$retro_dir"/*-RETRO.md; do
    b="${f##*/}"
    [[ "$b" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-RETRO\.md$ ]] || continue
    [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
    if [[ "$f" == "$retro" ]]; then
      continue
    fi
    rm -f -- "$f"
  done
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
  cat >"$retro" <<EOF
---
title: "t"
slug: "$slug"
session_date: $best
date: $best
session_id: "not-used"
status: draft
---
EOF
}

seed_retro() { # <workdir>
  local sessions="$1/.pistack/sessions" f base slug seen=""
  local ng=0
  [[ -d "$sessions" ]] || return 0
  shopt -q nullglob && ng=1
  shopt -s nullglob
  for f in "$sessions"/*-SPEC.md "$sessions"/*-REVIEW.md; do
    base="${f##*/}"
    [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(SPEC|REVIEW)\.md$ ]] || continue
    slug="${BASH_REMATCH[1]}"
    if grep -qxF -- "$slug" <<<"$seen"; then
      continue
    fi
    seen="${seen}${slug}"$'\n'
    seed_slug_retro "$sessions" "$slug"
  done
  [[ "$ng" -eq 1 ]] || shopt -u nullglob
}

note_session_retro() { # <file>
  local file="$1" base slug sessions
  base="${file##*/}"
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]+-(SPEC|REVIEW)\.md$ ]] || return 0
  case "$file" in
    */.pistack/sessions/*) ;;
    *) return 0 ;;
  esac
  slug="${BASH_REMATCH[1]}"
  sessions="$(dirname "$file")"
  [[ "${sessions##*/}" == "sessions" ]] || return 0
  seed_slug_retro "$sessions" "$slug"
}

drop_retros() { # <workdir>
  rm -rf -- "$1/.pistack/retrospecives"
}

write_retro() { # <workdir> <slug> <session_date> [--no-session-id]
  local dir="$1" slug="$2" date="$3" no_id=0 retro_dir retro
  if [[ "${4:-}" == "--no-session-id" ]]; then
    no_id=1
  fi
  retro_dir="$dir/.pistack/retrospecives"
  mkdir -p "$retro_dir"
  retro="$retro_dir/$date-$slug-RETRO.md"
  {
    echo '---'
    echo 'title: "t"'
    printf 'slug: "%s"\n' "$slug"
    echo "session_date: $date"
    echo "date: $date"
    if [[ "$no_id" -eq 0 ]]; then
      echo 'session_id: "other/1999-01-01/9"'
    fi
    echo 'status: draft'
    echo '---'
  } >"$retro"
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
  note_session_retro "$file"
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
# 書き終えていない雛形は残るので、最新を指摘なしで書き終えた状態にする
bash "$ROOT/skills/ichy-review/scripts/finish-review.sh" "$d/.pistack/sessions/$(date +%Y-%m-%d)-topic-2-002-REVIEW.md" >/dev/null
seed_retro "$d"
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
mk_case "$d" regr partial R-001:low:regression
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [REVIEW][open' "low and info only is deletable"
assert_contains "$out" 'DELETE [REVIEW][fixed' "fixed with an open low is deletable"
assert_contains "$out" 'unresolved (status=open, open 2/2)' "medium keeps the session"
assert_contains "$out" 'unresolved (status=partial, open 1/2)' "question keeps the session"
assert_contains "$out" 'unresolved (status=open, open 1/1)' "unknown severity stays unresolved"
for gone in lows fixedlow; do
  grep -F "2025-01-01-$gone-001-REVIEW.md" <<<"$out" | grep 'DELETE' >/dev/null ||
    fail "$gone should be a DELETE line"
done
for kept in withmed asked nitopen regr; do
  grep -F "2025-01-01-$kept-001-REVIEW.md" <<<"$out" | grep 'KEEP' >/dev/null ||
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

# --- git 管理下かどうかは削除条件にしない。--allow-tracked は未知オプション ---
assert_not_contains "$(cat "$CR")" '--allow-tracked' "script has no --allow-tracked"
assert_not_contains "$(cat "$CR")" 'is_tracked' "script has no is_tracked"
# git と副コマンドのあいだの -C "<dir>" や --literal-pathspecs などのグローバルオプションも許す。
git_call_re='git([[:space:]]+(-C[[:space:]]+[^[:space:]]+|--[a-z-]+))*[[:space:]]+'
forbidden_git() { # <script-path> <subcommand-regex>
  grep -Eq "${git_call_re}$2" "$1"
}
for sub in 'add[[:space:]]+-A' 'commit[[:space:]]+-a' 'checkout' 'rm([[:space:]]|$)'; do
  if forbidden_git "$CR" "$sub"; then
    fail "script must not call git $sub"
  fi
done
sed 's/^deleted=0$/git -C "$repo_root" add -A\ndeleted=0/' "$CR" >"$tmpd/cr-add-a.sh"
forbidden_git "$tmpd/cr-add-a.sh" 'add[[:space:]]+-A' || fail "forbidden git pattern must catch git -C <dir> add -A"
assert_contains "$(cat "$CR")" 'rev-parse --show-toplevel' "script resolves the repo toplevel"
assert_contains "$(cat "$CR")" 'commit -m' "script commits with an explicit message"
# 新しめの git は index の完全一致を優先するので振る舞いでは差が出ない。グロブ解釈を明示で止める。
assert_contains "$(cat "$CR")" 'git --literal-pathspecs -C "$repo_root" commit' "script commits with literal pathspecs"
adr002="$(awk 'BEGIN { p=0 } /^## ADR-002 / { p=1; print; next } /^## / { if (p) exit } p { print }' "$ROOT/.pistack/adr/cleanup.md")"
assert_not_contains "$adr002" '--allow-tracked' "ADR-002 drops --allow-tracked"
assert_contains "$adr002" '`--force` は書かない' "ADR-002 still refuses --force"

if command -v git >/dev/null 2>&1; then
  commit_all() { # <dir>
    (
      cd "$1"
      git init -q .
      git config user.email t@example.com
      git config user.name t
      git add -A
      git commit -qm init
    )
  }

  d="$tmpd/git"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  commit_all "$d"
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply 2>"$tmpd/git-ok.err")"
  assert_contains "$out" 'DELETE [REVIEW][fixed' "tracked REVIEW is a delete candidate"
  assert_not_contains "$out" 'tracked by git' "tracked REVIEW has no tracked reason"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "tracked REVIEW deleted without a flag"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "tracked REVIEW should be deleted"
  [[ -f "$d/.pistack/retrospecives/2025-01-01-tracked-RETRO.md" ]] || fail "RETRO must survive a tracked delete"
  [[ "$(git -C "$d" rev-parse HEAD)" != "$head_before" ]] || fail "tracked delete should advance HEAD"
  [[ "$(git -C "$d" rev-list --count "$head_before"..HEAD)" == "1" ]] || fail "tracked delete is one commit"
  [[ "$(git -C "$d" log -1 --format=%s)" == "chore(cleanup): 完了した ichy セッションを削除" ]] || fail "cleanup commit subject"
  [[ -z "$(git -C "$d" log -1 --format=%b)" ]] || fail "cleanup commit message is one line"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD)"
  [[ "$names" == ".pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "commit contains only the deleted REVIEW (got $names)"
  porcelain="$(git -C "$d" -c color.ui=false status --porcelain)"
  [[ -z "$porcelain" ]] || fail "tracked delete should leave a clean worktree (got $porcelain)"
  top="$(git -C "$d" rev-parse --show-toplevel)"
  assert_contains "$out" "committed 1 deletion(s) in $top" "tracked delete reports the commit"
  case "$out" in
    *"deleted 1 file(s); 0 left in $d/.pistack/sessions"*committed\ 1\ deletion\(s\)*) ;;
    *) fail "committed line must follow the deleted summary" ;;
  esac
  [[ ! -s "$tmpd/git-ok.err" ]] || fail "successful commit should be quiet on stderr"

  d="$tmpd/git-reject-flag"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  commit_all "$d"
  set +e
  out="$(cd "$d" && "$CR" --allow-tracked --apply 2>"$tmpd/allow.err")"
  ec=$?
  set -e
  assert_status 1 "$ec" "--allow-tracked should exit 1"
  assert_contains "$(cat "$tmpd/allow.err")" 'unknown option: --allow-tracked' "--allow-tracked is an unknown option"
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "--allow-tracked must not delete"

  # 追跡済み SPEC と、その後の未追跡 REVIEW は両方消える
  d="$tmpd/git-spec"
  mkdir -p "$d/tmp"
  mk_spec "$d" tracked 001 implemented
  commit_all "$d"
  mk_seq "$d" tracked 002 fixed R-001:high:fixed
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply)"
  assert_not_contains "$out" 'tracked by git' "mixed session has no tracked reason"
  assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "tracked SPEC and untracked REVIEW are both deleted"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-001-SPEC.md" ]] || fail "tracked SPEC should be deleted"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-002-REVIEW.md" ]] || fail "untracked REVIEW should be deleted with the SPEC"
  [[ "$(git -C "$d" rev-list --count "$head_before"..HEAD)" == "1" ]] || fail "mixed session is one commit"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD)"
  [[ "$names" == ".pistack/sessions/2025-01-01-tracked-001-SPEC.md" ]] || fail "commit contains only the tracked SPEC (got $names)"
  top="$(git -C "$d" rev-parse --show-toplevel)"
  assert_contains "$out" "committed 1 deletion(s) in $top" "mixed session commits only the tracked file"

  d="$tmpd/git-unresolved"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked open R-001:high:open
  commit_all "$d"
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'unresolved (status=open, open 1/1)' "tracked unresolved stays unresolved"
  assert_not_contains "$out" 'tracked by git' "tracked unresolved has no tracked reason"
  assert_not_contains "$out" 'committed ' "tracked unresolved does not commit"
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "tracked unresolved REVIEW must stay"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "keeping a tracked file must not commit"

  d="$tmpd/git-spec-only"
  mkdir -p "$d/tmp"
  mk_spec "$d" solo 001 draft
  commit_all "$d"
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'spec only; no REVIEW in session' "tracked SPEC-only stays spec only"
  assert_not_contains "$out" 'tracked by git' "tracked SPEC-only has no tracked reason"
  [[ -f "$d/.pistack/sessions/2025-01-01-solo-001-SPEC.md" ]] || fail "tracked SPEC-only must stay"

  d="$tmpd/git-no-retro"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  drop_retros "$d"
  commit_all "$d"
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'no RETRO for this session; run ichy-retrospective first' "tracked session without RETRO stays"
  assert_not_contains "$out" 'tracked by git' "missing RETRO is not a tracked reason"
  assert_not_contains "$out" 'committed ' "missing RETRO is not committed"
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "tracked session without RETRO must stay"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "missing RETRO must not commit"

  # 未追跡だけならコミットしない
  d="$tmpd/git-untracked-only"
  mkdir -p "$d"
  echo base >"$d/keep.txt"
  (
    cd "$d"
    git init -q .
    git config user.email t@example.com
    git config user.name t
    git add keep.txt
    git commit -qm init
  )
  mkdir -p "$d/tmp"
  mk_case "$d" loose fixed R-001:high:fixed
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "untracked-only session is deleted"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-loose-001-REVIEW.md" ]] || fail "untracked REVIEW should be deleted"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "untracked-only delete must not commit"
  assert_not_contains "$out" 'committed ' "untracked-only delete reports no commit"

  # ドライランは HEAD も index も動かさない
  d="$tmpd/git-dry"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  commit_all "$d"
  head_before="$(git -C "$d" rev-parse HEAD)"
  cp "$d/.git/index" "$tmpd/index-dry"
  out="$(cd "$d" && "$CR")"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "dry-run must not move HEAD"
  cmp -s "$d/.git/index" "$tmpd/index-dry" || fail "dry-run must not touch the index"
  [[ -f "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "dry-run must keep the file"
  assert_contains "$out" 'dry run:' "dry-run still reports the dry run line"
  assert_not_contains "$out" 'committed ' "dry-run must not report a commit"

  # リポジトリ外では従来どおり削除し、コミットしない
  d="$tmpd/outside-git"
  mkdir -p "$d/tmp"
  mk_case "$d" plain fixed R-001:high:fixed
  if git -C "$d" rev-parse --show-toplevel >/dev/null 2>&1; then
    fail "outside-git fixture must not be inside a repository"
  fi
  set +e
  out="$(cd "$d" && "$CR" --apply 2>"$tmpd/outside.err")"
  ec=$?
  set -e
  assert_status 0 "$ec" "outside a repository should exit 0"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "outside a repository still deletes"
  assert_not_contains "$out" 'committed ' "outside a repository does not commit"
  assert_not_contains "$(cat "$tmpd/outside.err")" 'cleanup-reviews: commit failed:' "outside a repository is not a commit error"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-plain-001-REVIEW.md" ]] || fail "outside a repository should delete the file"

  # 無関係なステージ済み変更を巻き込まない
  d="$tmpd/git-partial"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  echo base >"$d/other.txt"
  echo base >"$d/dirty.txt"
  commit_all "$d"
  echo staged >"$d/other.txt"
  git -C "$d" add -- other.txt
  echo unstaged >>"$d/dirty.txt"
  echo loose >"$d/loose.txt"
  out="$(cd "$d" && "$CR" --apply)"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD)"
  [[ "$names" == ".pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "partial commit contains only the session file (got $names)"
  [[ "$(git -C "$d" log -1 --format=%s)" == "chore(cleanup): 完了した ichy セッションを削除" ]] || fail "partial commit subject"
  staged="$(git -C "$d" diff --cached --name-only)"
  [[ "$staged" == "other.txt" ]] || fail "unrelated staged file must stay staged (got $staged)"
  unstaged="$(git -C "$d" diff --name-only)"
  [[ "$unstaged" == "dirty.txt" ]] || fail "unrelated unstaged edit must stay unstaged (got $unstaged)"
  [[ -f "$d/loose.txt" ]] || fail "unrelated untracked file must stay"
  assert_not_contains "$out" 'other.txt' "summary does not mention the unrelated file"
  top="$(git -C "$d" rev-parse --show-toplevel)"
  assert_contains "$out" "committed 1 deletion(s) in $top" "partial commit reports one deletion"

  # index にだけあるファイル（git add 済み・未コミット）は追跡済みとみなさない
  d="$tmpd/git-index-only"
  mkdir -p "$d"
  echo base >"$d/keep.txt"
  (
    cd "$d"
    git init -q .
    git config user.email t@example.com
    git config user.name t
    git add keep.txt
    git commit -qm init
  )
  mkdir -p "$d/tmp"
  mk_case "$d" staged fixed R-001:high:fixed
  git -C "$d" add -- .pistack/sessions
  head_before="$(git -C "$d" rev-parse HEAD)"
  set +e
  out="$(cd "$d" && "$CR" --apply 2>"$tmpd/index-only.err")"
  ec=$?
  set -e
  assert_status 0 "$ec" "index-only session should exit 0"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "index-only session is deleted"
  assert_not_contains "$out" 'committed ' "index-only delete reports no commit"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "index-only delete must not commit"
  [[ ! -s "$tmpd/index-only.err" ]] || fail "index-only delete should be quiet on stderr (got $(cat "$tmpd/index-only.err"))"

  # HEAD にあるものと index にだけあるものが混ざるとき、コミットは HEAD 側だけ
  d="$tmpd/git-index-mixed"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  commit_all "$d"
  mk_case "$d" staged fixed R-001:high:fixed
  git -C "$d" add -- .pistack/sessions
  head_before="$(git -C "$d" rev-parse HEAD)"
  set +e
  out="$(cd "$d" && "$CR" --apply 2>"$tmpd/index-mixed.err")"
  ec=$?
  set -e
  assert_status 0 "$ec" "mixed HEAD / index-only should exit 0"
  assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "mixed HEAD / index-only both deleted"
  [[ "$(git -C "$d" rev-list --count "$head_before"..HEAD)" == "1" ]] || fail "mixed HEAD / index-only is one commit"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD)"
  [[ "$names" == ".pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "commit contains only the HEAD file (got $names)"
  top="$(git -C "$d" rev-parse --show-toplevel)"
  assert_contains "$out" "committed 1 deletion(s) in $top" "mixed HEAD / index-only commits one deletion"

  # パスはグロブではなく文字どおりに扱う
  d="$tmpd/git-literal"
  mkdir -p "$d/tmp"
  mk_case "$d" '[ab]' fixed R-001:high:fixed
  mk_case "$d" a open R-001:high:open
  commit_all "$d"
  echo 'unstaged edit' >>"$d/.pistack/sessions/2025-01-01-a-001-REVIEW.md"
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" --apply)"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-[ab]-001-REVIEW.md" ]] || fail "bracket slug REVIEW should be deleted"
  [[ "$(git -C "$d" rev-list --count "$head_before"..HEAD)" == "1" ]] || fail "literal pathspec delete is one commit"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD)"
  [[ "$names" == ".pistack/sessions/2025-01-01-[ab]-001-REVIEW.md" ]] || fail "commit contains only the bracket slug file (got $names)"
  unstaged="$(git -C "$d" diff --name-only)"
  [[ "$unstaged" == ".pistack/sessions/2025-01-01-a-001-REVIEW.md" ]] || fail "glob-matching file must stay unstaged (got $unstaged)"

  # コミット失敗時は削除が残り、exit 1
  d="$tmpd/git-hook"
  mkdir -p "$d/tmp"
  mk_case "$d" tracked fixed R-001:high:fixed
  commit_all "$d"
  mkdir -p "$d/.git/hooks"
  cat >"$d/.git/hooks/pre-commit" <<'EOF'
#!/bin/sh
echo "hook refused" >&2
exit 1
EOF
  chmod +x "$d/.git/hooks/pre-commit"
  head_before="$(git -C "$d" rev-parse HEAD)"
  set +e
  out="$(cd "$d" && "$CR" --apply 2>"$tmpd/hook.err")"
  ec=$?
  set -e
  assert_status 1 "$ec" "failed commit should exit 1"
  assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "failed commit still reports the deletion"
  assert_not_contains "$out" 'committed ' "failed commit does not report committed"
  [[ "$(wc -l <"$tmpd/hook.err" | tr -d ' ')" == "1" ]] || fail "commit failure is one stderr line"
  assert_contains "$(cat "$tmpd/hook.err")" 'cleanup-reviews: commit failed:' "commit failure prefix"
  assert_contains "$(cat "$tmpd/hook.err")" 'hook refused' "commit failure includes the hook message"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-tracked-001-REVIEW.md" ]] || fail "failed commit must not restore the file"
  [[ "$(git -C "$d" rev-parse HEAD)" == "$head_before" ]] || fail "failed commit must not move HEAD"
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
assert_not_contains "$out" '--allow-tracked' "--help does not mention --allow-tracked"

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
seed_retro "$d"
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

# --- ASK だけの slug も、すべて done ならセッションとして扱う ---
d="$tmpd/ask-only"
mkdir -p "$d/.pistack/sessions"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-02-only-002-ASK.md"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-02-only-001-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ASK][done' "an ASK-only done session is checked"
assert_contains "$out" 'no RETRO for this session; run ichy-retrospective first' "an ASK-only session without a RETRO is kept"
assert_contains "$out" 'nothing to delete' "an ASK-only session without a RETRO is not deleted"
[[ -f "$d/.pistack/sessions/2025-01-02-only-001-ASK.md" ]] || fail "an ASK-only ASK must survive without a RETRO"

# RETRO の session_date は最古の ASK 日付。一致すれば削除する。
mkdir -p "$d/.pistack/retrospecives"
cat >"$d/.pistack/retrospecives/2025-01-02-only-RETRO.md" <<'EOF'
---
slug: "only"
session_date: 2025-01-02
---
EOF
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'DELETE [ASK][done' "a matching RETRO deletes the ASK-only session"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "both ASKs are deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-02-only-001-ASK.md" ]] || fail "the first ASK should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-01-02-only-002-ASK.md" ]] || fail "the second ASK should be deleted"

# done でない ASK が1件でもあれば、RETRO があっても残す。
d="$tmpd/ask-only-open"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-02-02-part-001-ASK.md"
printf '%s\n' '---' 'status: in-progress' '---' >"$d/.pistack/sessions/2025-02-02-part-002-ASK.md"
cat >"$d/.pistack/retrospecives/2025-02-02-part-RETRO.md" <<'EOF'
---
slug: "part"
session_date: 2025-02-02
---
EOF
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ASK][in-progress' "an unfinished ASK-only session is kept"
assert_contains "$out" 'ASK not done (status=in-progress)' "the keep reason names the status"
[[ -f "$d/.pistack/sessions/2025-02-02-part-002-ASK.md" ]] || fail "an unfinished ASK must survive"

# 最古の ASK 日付だけが session_date になる（より後の ASK 日付では一致しない）。
d="$tmpd/ask-only-date"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-03-01-multiask-001-ASK.md"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-03-05-multiask-002-ASK.md"
cat >"$d/.pistack/retrospecives/2025-03-05-multiask-RETRO.md" <<'EOF'
---
slug: "multiask"
session_date: 2025-03-05
---
EOF
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" "RETRO date mismatch (retro=2025-03-05 session=2025-03-01); run fix-retro-start-date.sh" "a RETRO at a later ASK date is a date mismatch (ASK-only: E is the latest ASK date)"
[[ -f "$d/.pistack/sessions/2025-03-01-multiask-001-ASK.md" ]] || fail "the earlier ASK must survive"
rm -f "$d/.pistack/retrospecives/2025-03-05-multiask-RETRO.md"
cat >"$d/.pistack/retrospecives/2025-03-01-multiask-RETRO.md" <<'EOF'
---
slug: "multiask"
session_date: 2025-03-01
---
EOF
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" "deleted 2 file(s)" "the earliest ASK date matches the RETRO"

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

# --- git 管理下の ASK も、解決済みセッションなら一緒に削除する ---
if command -v git >/dev/null 2>&1; then
  d="$tmpd/git-ask"
  mkdir -p "$d/.pistack/sessions"
  mk_report "$d/.pistack/sessions/2025-01-01-sess-001-REVIEW.md" fixed R-001:high:fixed
  printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-sess-002-ASK.md"
  (
    cd "$d"
    git init -q .
    git config user.email t@example.com
    git config user.name t
    git add -A
    git commit -qm init
  )
  head_before="$(git -C "$d" rev-parse HEAD)"
  out="$(cd "$d" && "$CR" .pistack --apply)"
  assert_not_contains "$out" 'tracked by git' "a tracked ASK has no tracked reason"
  assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "a tracked ASK is deleted with the session"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-sess-002-ASK.md" ]] || fail "the tracked ASK should be deleted"
  [[ ! -e "$d/.pistack/sessions/2025-01-01-sess-001-REVIEW.md" ]] || fail "the tracked REVIEW should be deleted with the ASK"
  [[ -f "$d/.pistack/retrospecives/2025-01-01-sess-RETRO.md" ]] || fail "RETRO must survive a tracked ASK delete"
  [[ "$(git -C "$d" rev-list --count "$head_before"..HEAD)" == "1" ]] || fail "tracked ASK and REVIEW are one commit"
  names="$(git -C "$d" diff-tree --no-commit-id --name-only -r HEAD | sort)"
  expected="$(printf '%s\n' .pistack/sessions/2025-01-01-sess-001-REVIEW.md .pistack/sessions/2025-01-01-sess-002-ASK.md | sort)"
  [[ "$names" == "$expected" ]] || fail "commit contains the REVIEW and the ASK (got $names)"
  top="$(git -C "$d" rev-parse --show-toplevel)"
  assert_contains "$out" "committed 2 deletion(s) in $top" "tracked ASK session reports two deletions"
else
  echo "test-cleanup-reviews: skip git ASK checks (git not found)" >&2
fi

retro_keep='no RETRO for this session; run ichy-retrospective first'

# --- RETRO が slug と最古 session_date で一致すれば削除する。session_id は見ない ---
d="$tmpd/retro-match"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" title 2025-01-01
retro="$d/.pistack/retrospecives/2025-01-01-title-RETRO.md"
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'DELETE [REVIEW][fixed' "matching RETRO dry-run deletes the REVIEW"
assert_contains "$out" 'DELETE [SPEC][implemented' "matching RETRO dry-run deletes the SPEC"
assert_contains "$out" 'dry run: 2 file(s) would be deleted' "matching RETRO dry-run count"
[[ -f "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "dry-run must keep the REVIEW"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "matching RETRO deletes the session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-SPEC.md" ]] || fail "SPEC should be deleted when RETRO matches"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-002-REVIEW.md" ]] || fail "REVIEW should be deleted when RETRO matches"
[[ -f "$retro" ]] || fail "RETRO must survive cleanup"

# --- RETRO ディレクトリが無い、または空なら削除しない ---
d="$tmpd/retro-missing"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" title fixed R-001:high:fixed
drop_retros "$d"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "missing RETRO dir keeps the session"
assert_contains "$out" 'nothing to delete' "missing RETRO dir deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "session must survive when the RETRO dir is missing"
[[ ! -e "$d/.pistack/retrospecives" ]] || fail "cleanup must not create the RETRO dir"

d="$tmpd/retro-empty"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" title fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "empty RETRO dir keeps the session"
assert_contains "$out" 'nothing to delete' "empty RETRO dir deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "session must survive an empty RETRO dir"

# --- 別 slug / 別 session_date の RETRO では削除しない ---
d="$tmpd/retro-other-slug"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" title fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" other 2025-01-01
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "RETRO for another slug keeps the session"
assert_contains "$out" 'nothing to delete' "another slug RETRO deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "session must survive another slug's RETRO"

d="$tmpd/retro-other-date"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" title fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" title 2025-02-02
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "RETRO with another session_date keeps the session"
assert_contains "$out" 'nothing to delete' "another session_date deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "session must survive another session_date"

# --- session_id の無い旧 RETRO でも slug と session_date が一致すれば削除する ---
d="$tmpd/retro-old"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" title fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" title 2025-01-01 --no-session-id
if grep -q '^session_id:' "$d/.pistack/retrospecives/2025-01-01-title-RETRO.md"; then
  fail "old RETRO fixture must not have session_id"
fi
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "old RETRO deletes the resolved session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "old RETRO should allow deletion"
[[ -f "$d/.pistack/retrospecives/2025-01-01-title-RETRO.md" ]] || fail "old RETRO must survive cleanup"

# --- ASK も同じ RETRO ゲートに従う ---
d="$tmpd/retro-ask"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-sess-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-01-sess-002-REVIEW.md" fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-sess-003-ASK.md"
drop_retros "$d"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'KEEP   [ASK][done' "ASK is kept when the session has no RETRO"
assert_contains "$out" "$retro_keep" "ASK keep reason is the missing RETRO"
assert_contains "$out" 'nothing to delete' "ASK and the session stay without a RETRO"
[[ -f "$d/.pistack/sessions/2025-01-01-sess-003-ASK.md" ]] || fail "ASK must survive without a RETRO"
[[ -f "$d/.pistack/sessions/2025-01-01-sess-002-REVIEW.md" ]] || fail "REVIEW must survive without a RETRO"
write_retro "$d" sess 2025-01-01
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [ASK][done' "ASK is deleted once the RETRO matches"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "ASK is deleted with the session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-sess-003-ASK.md" ]] || fail "ASK should be deleted with a matching RETRO"
[[ -f "$d/.pistack/retrospecives/2025-01-01-sess-RETRO.md" ]] || fail "RETRO must survive ASK deletion"

# --- session_date は最古の SPEC / REVIEW 日付。slug は分割しない ---
d="$tmpd/retro-earliest"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-02-title-002-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" title 2025-01-02
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "RETRO date mismatch (retro=2025-01-02 session=2025-01-01); run fix-retro-start-date.sh" "a later session_date does not unlock the slug"
assert_contains "$out" 'nothing to delete' "later session_date deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "earlier file must survive a later RETRO"
[[ -f "$d/.pistack/sessions/2025-01-02-title-002-REVIEW.md" ]] || fail "later file must survive a later-only RETRO"
write_retro "$d" title 2025-01-01
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "earliest session_date deletes the whole slug"
[[ ! -e "$d/.pistack/sessions/2025-01-01-title-001-REVIEW.md" ]] || fail "earlier file should be deleted with the earliest RETRO"
[[ ! -e "$d/.pistack/sessions/2025-01-02-title-002-REVIEW.md" ]] || fail "later file should be deleted with the slug"

# --- frontmatter に slug または session_date が無い RETRO は振り返り済みではない ---
d="$tmpd/retro-no-slug"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" noslug fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
cat >"$d/.pistack/retrospecives/2025-01-01-noslug-RETRO.md" <<'EOF'
---
title: "t"
session_date: 2025-01-01
status: draft
---
EOF
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "RETRO without slug keeps the session"
assert_contains "$out" 'nothing to delete' "RETRO without slug deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-noslug-001-REVIEW.md" ]] || fail "session must survive a RETRO that has no slug"

d="$tmpd/retro-no-date"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" nodate fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
cat >"$d/.pistack/retrospecives/2025-01-01-nodate-RETRO.md" <<'EOF'
---
title: "t"
slug: "nodate"
status: draft
---
EOF
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "RETRO without session_date keeps the session"
assert_contains "$out" 'nothing to delete' "RETRO without session_date deletes nothing"
[[ -f "$d/.pistack/sessions/2025-01-01-nodate-001-REVIEW.md" ]] || fail "session must survive a RETRO that has no session_date"

# --- ASK のファイル名日付は session_date を動かさない ---
d="$tmpd/retro-ask-date"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-askdate-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-05-askdate-002-REVIEW.md" fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2024-12-01-askdate-003-ASK.md"
drop_retros "$d"
write_retro "$d" askdate 2025-01-01
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [SPEC][implemented' "ASK filename date does not block the SPEC"
assert_contains "$out" 'DELETE [REVIEW][fixed' "ASK filename date does not block the REVIEW"
assert_contains "$out" 'DELETE [ASK][done' "ASK is deleted with the session when session_date ignores the ASK date"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "ASK date is not the session_date"
[[ ! -e "$d/.pistack/sessions/2024-12-01-askdate-003-ASK.md" ]] || fail "ASK should be deleted when RETRO matches the SPEC date"
[[ ! -e "$d/.pistack/sessions/2025-01-01-askdate-001-SPEC.md" ]] || fail "SPEC should be deleted when RETRO matches its date"
[[ ! -e "$d/.pistack/sessions/2025-01-05-askdate-002-REVIEW.md" ]] || fail "REVIEW should be deleted when RETRO matches the SPEC date"

# --- CRLF の RETRO でも slug と session_date が一致すれば削除する ---
d="$tmpd/retro-crlf"
mkdir -p "$d/.pistack/sessions"
mk_case "$d" t fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
printf '%s\r\n' '---' 'slug: "t"' 'session_date: 2025-01-01' '---' >"$d/.pistack/retrospecives/2025-01-01-t-RETRO.md"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "CRLF RETRO deletes the resolved session"
[[ ! -e "$d/.pistack/sessions/2025-01-01-t-001-REVIEW.md" ]] || fail "CRLF RETRO should allow deletion"
[[ -f "$d/.pistack/retrospecives/2025-01-01-t-RETRO.md" ]] || fail "CRLF RETRO must survive cleanup"

# 引用符を含む slug は、RETRO の \" を戻してから一致する
d="$tmpd/retro-quote-slug"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
q_slug='a "b" c'
mk_report "$d/.pistack/sessions/2025-01-01-$q_slug-001-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
cat >"$d/.pistack/retrospecives/2025-01-01-$q_slug-RETRO.md" <<'EOF'
---
title: "t"
slug: "a \"b\" c"
session_date: 2025-01-01
status: draft
---
EOF
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [REVIEW][fixed' "quoted slug RETRO deletes the REVIEW"
assert_contains "$out" "deleted 1 file(s)" "quoted slug RETRO deletes one file"
[[ ! -e "$d/.pistack/sessions/2025-01-01-$q_slug-001-REVIEW.md" ]] || fail "quoted slug session should be deleted"

# バックスラッシュを含む slug は、RETRO の \\ を戻してから一致する
d="$tmpd/retro-backslash-slug"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
bs_slug='a\b'
mk_report "$d/.pistack/sessions/2025-01-01-$bs_slug-001-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
mkdir -p "$d/.pistack/retrospecives"
cat >"$d/.pistack/retrospecives/2025-01-01-$bs_slug-RETRO.md" <<'EOF'
---
title: "t"
slug: "a\\b"
session_date: 2025-01-01
status: draft
---
EOF
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [REVIEW][fixed' "backslash slug RETRO deletes the REVIEW"
assert_contains "$out" "deleted 1 file(s)" "backslash slug RETRO deletes one file"
[[ ! -e "$d/.pistack/sessions/2025-01-01-$bs_slug-001-REVIEW.md" ]] || fail "backslash slug session should be deleted"

# --keep-latest で最古日付のファイルを消すと session_date が動き、既存 RETRO は一致しない
d="$tmpd/keep-latest-retro-date"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-keepdate-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-02-keepdate-002-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
write_retro "$d" keepdate 2025-01-01
out="$(cd "$d" && "$CR" --keep-latest --apply)"
assert_contains "$out" "deleted 1 file(s)" "keep-latest deletes the older file when the RETRO matches"
[[ ! -e "$d/.pistack/sessions/2025-01-01-keepdate-001-SPEC.md" ]] || fail "keep-latest should delete the older SPEC"
[[ -f "$d/.pistack/sessions/2025-01-02-keepdate-002-REVIEW.md" ]] || fail "keep-latest should keep the newer REVIEW"
[[ -f "$d/.pistack/retrospecives/2025-01-01-keepdate-RETRO.md" ]] || fail "the original RETRO must survive keep-latest"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "after keep-latest the shifted session_date does not match the old RETRO"
assert_contains "$out" 'nothing to delete' "the leftover stays until a RETRO matches the new session_date"
[[ -f "$d/.pistack/sessions/2025-01-02-keepdate-002-REVIEW.md" ]] || fail "leftover REVIEW must stay"
write_retro "$d" keepdate 2025-01-02
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "deleted 1 file(s)" "a RETRO for the new session_date deletes the leftover"
[[ ! -e "$d/.pistack/sessions/2025-01-02-keepdate-002-REVIEW.md" ]] || fail "leftover should be deleted once the new RETRO exists"

# --- 同タイトルの RETRO は1本: sessions に後続セッションの開始日があれば、
#     前のセッションを消した後の後続セッションも同じ RETRO で削除する ---
write_merged_retro() { # <workdir> <slug> <session_date> <id>...
  local dir="$1" slug="$2" date="$3" retro
  shift 3
  mkdir -p "$dir/.pistack/retrospecives"
  retro="$dir/.pistack/retrospecives/$date-$slug-RETRO.md"
  {
    echo '---'
    echo 'title: "t"'
    printf 'slug: "%s"\n' "$slug"
    echo "session_date: $date"
    printf 'session_id: "%s"\n' "$1"
    echo 'sessions:'
    for id in "$@"; do
      printf '  - "%s"\n' "$id"
    done
    echo "date: $date"
    echo 'status: draft'
    echo '---'
  } >"$retro"
}

d="$tmpd/retro-sessions"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-02-02-later-003-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-02-03-later-004-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-02-02-other-001-REVIEW.md" fixed R-001:high:fixed
mk_report "$d/.pistack/sessions/2025-02-02-open-001-REVIEW.md" open R-001:high:open
drop_retros "$d"
# 前のセッション（2025-01-01）だけを記録した RETRO では、後続セッションは残る
write_merged_retro "$d" later 2025-01-01 "later/2025-01-01/1"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" "$retro_keep" "a RETRO without the later start date keeps the later session"
assert_contains "$out" 'nothing to delete' "an unrecorded later session deletes nothing"
[[ -f "$d/.pistack/sessions/2025-02-02-later-003-SPEC.md" ]] || fail "an unrecorded later session must stay"
# 後続セッションを追記した RETRO（sessions に 2025-02-02）なら削除する
write_merged_retro "$d" later 2025-01-01 "later/2025-01-01/1" "later/2025-02-02/3"
write_merged_retro "$d" open 2025-01-01 "open/2025-01-01/1" "open/2025-02-02/1"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'DELETE [SPEC][implemented' "a recorded later session deletes its SPEC"
assert_contains "$out" 'DELETE [REVIEW][fixed' "a recorded later session deletes its REVIEW"
assert_contains "$out" "deleted 2 file(s)" "only the recorded later session is deleted"
[[ ! -e "$d/.pistack/sessions/2025-02-02-later-003-SPEC.md" ]] || fail "the recorded later SPEC should be deleted"
[[ ! -e "$d/.pistack/sessions/2025-02-03-later-004-REVIEW.md" ]] || fail "the recorded later REVIEW should be deleted"
[[ -f "$d/.pistack/sessions/2025-02-02-other-001-REVIEW.md" ]] || fail "another slug must stay"
[[ -f "$d/.pistack/sessions/2025-02-02-open-001-REVIEW.md" ]] || fail "an unresolved session must stay even when recorded"
[[ -f "$d/.pistack/retrospecives/2025-01-01-later-RETRO.md" ]] || fail "the RETRO must survive cleanup"

# new-retro-file.sh が追記した RETRO でも同じ流れで削除できる（retro -> cleanup）
NR="$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh"
d="$tmpd/retro-sessions-flow"
mkdir -p "$d/.pistack/sessions"
mk_report "$d/.pistack/sessions/2025-01-01-flow-001-SPEC.md" implemented
mk_report "$d/.pistack/sessions/2025-01-01-flow-002-REVIEW.md" fixed R-001:high:fixed
drop_retros "$d"
retro_flow="$("$NR" "$d/.pistack/sessions/2025-01-01-flow-002-REVIEW.md" 2>/dev/null)"
[[ -f "$retro_flow" ]] || fail "the first retro must exist"
out="$(cd "$d" && "$CR" "$d/.pistack/sessions/2025-01-01-flow-002-REVIEW.md" --apply)"
assert_contains "$out" "deleted 2 file(s)" "the first session is deleted with its RETRO"
# mk_report はセッション配下だと RETRO を差し替えるので、外で作ってから移す
mkdir -p "$d/stage"
mk_report "$d/stage/2025-03-03-flow-003-SPEC.md" implemented
mk_report "$d/stage/2025-03-03-flow-004-REVIEW.md" fixed R-001:high:fixed
mv "$d/stage/"*.md "$d/.pistack/sessions/"
out="$(cd "$d" && "$CR" "$d/.pistack/sessions/2025-03-03-flow-004-REVIEW.md" --apply)"
assert_contains "$out" "$retro_keep" "the later session waits for its retro"
retro_flow2="$("$NR" "$d/.pistack/sessions/2025-03-03-flow-004-REVIEW.md" 2>/dev/null)"
[[ "$retro_flow2" == "$retro_flow" ]] || fail "the later session appends to the same RETRO (got $retro_flow2)"
[[ -f "$retro_flow2" ]] || fail "the returned RETRO path must exist"
out="$(cd "$d" && "$CR" "$d/.pistack/sessions/2025-03-03-flow-004-REVIEW.md" --apply)"
assert_contains "$out" "deleted 2 file(s); 0 left in $d/.pistack/sessions" "the later session is deleted with the shared RETRO"
[[ -f "$retro_flow" ]] || fail "the shared RETRO must survive cleanup"

# --- SPEC / REVIEW のあるセッションでも、done でない ASK があれば丸ごと残す ---
# integration: SPEC + 解決済み REVIEW + in-progress ASK + 一致する RETRO
d="$tmpd/ask-open-with-review"
mkdir -p "$d/.pistack/sessions"
mk_spec "$d" talk 001 implemented
mk_seq "$d" talk 002 fixed R-001:high:fixed
printf '%s\n' '---' 'status: in-progress' '---' >"$d/.pistack/sessions/2025-01-01-talk-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [SPEC][implemented' "the SPEC is kept while an ASK is not done"
assert_contains "$out" 'KEEP   [REVIEW][fixed' "the REVIEW is kept while an ASK is not done"
assert_contains "$out" 'KEEP   [ASK][in-progress' "the ASK is kept while it is not done"
assert_not_contains "$out" 'DELETE [' "nothing is deleted while an ASK is not done"
[[ "$(printf '%s\n' "$out" | grep -c 'ASK not done (status=in-progress)')" -eq 3 ]] ||
  fail "every file of the session names the unfinished ASK"
assert_contains "$out" 'nothing to delete' "--apply deletes nothing while an ASK is not done"
for f in 2025-01-01-talk-001-SPEC.md 2025-01-01-talk-002-REVIEW.md 2025-01-01-talk-003-ASK.md; do
  [[ -f "$d/.pistack/sessions/$f" ]] || fail "$f must survive while an ASK is not done"
done

# 同じ構成で --keep-latest と --keep-superseded を付けても1件も消さない
out="$(cd "$d" && "$CR" .pistack --keep-latest --keep-superseded --apply)"
assert_not_contains "$out" 'DELETE [' "history flags do not delete a session with an unfinished ASK"
assert_contains "$out" 'ASK not done (status=in-progress)' "history flags keep the ASK reason"
assert_contains "$out" 'nothing to delete' "history flags delete nothing"

# ASK を done にすると従来どおり全部消える
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-talk-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'DELETE [ASK][done' "a done ASK is deleted with its session"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "the session is deleted once every ASK is done"

# done と done でない ASK が混ざっていれば、両方の ASK を残す。status が無い ASK も done ではない
d="$tmpd/ask-mixed-with-review"
mkdir -p "$d/.pistack/sessions"
mk_seq "$d" mix 001 fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-mix-002-ASK.md"
printf '%s\n' '---' 'title: "t"' '---' >"$d/.pistack/sessions/2025-01-01-mix-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ASK][done' "a done ASK is kept beside an unfinished one"
assert_contains "$out" 'KEEP   [ASK][unknown' "an ASK without status is kept"
assert_contains "$out" 'ASK not done (status=unknown)' "an ASK without status is not done"
[[ -f "$d/.pistack/sessions/2025-01-01-mix-002-ASK.md" ]] || fail "the done ASK must survive beside an unfinished one"
[[ -f "$d/.pistack/sessions/2025-01-01-mix-001-REVIEW.md" ]] || fail "the REVIEW must survive beside an unfinished ASK"

# 未解決の REVIEW は ASK の理由より優先する
d="$tmpd/ask-open-unresolved"
mkdir -p "$d/.pistack/sessions"
mk_spec "$d" busyask 001 implemented
mk_seq "$d" busyask 002 open R-001:high:open
printf '%s\n' '---' 'status: in-progress' '---' >"$d/.pistack/sessions/2025-01-01-busyask-003-ASK.md"
out="$(cd "$d" && "$CR" .pistack)"
assert_contains "$out" 'unresolved (status=open' "an unresolved REVIEW keeps its own reason"
assert_contains "$out" 'session unresolved (see 2025-01-01-busyask-002-REVIEW.md)' "the session reason wins over the ASK"
assert_not_contains "$out" 'ASK not done' "the ASK reason comes after the unresolved reason"

# ARENA も同じ理由で残す
d="$tmpd/ask-open-arena"
mkdir -p "$d/.pistack/sessions"
mk_seq "$d" arenask 001 fixed R-001:high:fixed
printf '%s\n' '---' 'status: in-progress' '---' >"$d/.pistack/sessions/2025-01-01-arenask-002-ASK.md"
printf '%s\n' '---' 'title: "t"' '---' >"$d/.pistack/sessions/2025-01-01-arenask-003-ARENA.md"
out="$(cd "$d" && "$CR" .pistack --apply)"
assert_contains "$out" 'KEEP   [ARENA]' "the ARENA is kept while an ASK is not done"
[[ "$(printf '%s\n' "$out" | grep 'KEEP   \[ARENA\]' | grep -c 'ASK not done (status=in-progress)')" -eq 1 ]] ||
  fail "the ARENA names the unfinished ASK"
[[ -f "$d/.pistack/sessions/2025-01-01-arenask-003-ARENA.md" ]] || fail "the ARENA must survive while an ASK is not done"

# abandoned の ASK（セッショントークを打ち切った記録）も done ではない。RETRO があっても、
# --slug 付きの --apply でも、何も消さない
d="$tmpd/ask-abandoned"
mkdir -p "$d/.pistack/sessions"
printf '%s\n' '---' 'status: abandoned' '---' >"$d/.pistack/sessions/2025-01-01-ab-001-ASK.md"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-ab-002-ASK.md"
mk_spec "$d" ab 003 implemented
mk_seq "$d" ab 004 fixed R-001:high:fixed
[[ -f "$d/.pistack/retrospecives/2025-01-01-ab-RETRO.md" ]] || fail "fixture should have a matching RETRO"
for args in "--apply" "--slug ab --apply"; do
  # shellcheck disable=SC2086
  out="$(cd "$d" && "$CR" $args)"
  assert_not_contains "$out" 'DELETE [' "an abandoned ASK keeps its session ($args)"
  [[ "$(printf '%s\n' "$out" | grep -c 'ASK not done (status=abandoned; the slug has a SPEC or REVIEW)')" -eq 4 ]] ||
    fail "every file of the session names the abandoned ASK ($args)"
  assert_contains "$out" 'nothing to delete' "an abandoned ASK deletes nothing ($args)"
done
for f in 2025-01-01-ab-001-ASK.md 2025-01-01-ab-002-ASK.md 2025-01-01-ab-003-SPEC.md 2025-01-01-ab-004-REVIEW.md; do
  [[ -f "$d/.pistack/sessions/$f" ]] || fail "$f must survive while an ASK is abandoned"
done

# --- 取りやめた ASK だけの slug ---
d="$tmpd/abandoned-only"
s="$d/.pistack/sessions"
mkdir -p "$s" "$d/.pistack/claims"
git init -q "$d"
gd() { git -C "$d" -c user.email=t@t -c user.name=t -c commit.gpgsign=false "$@"; }
git -C "$d" config user.email t@t
git -C "$d" config user.name t
ab_ask() { # <slug> <NNN> <status> [前提の行]
  printf '%s\n' '---' "title: \"$1\"" "status: $3" '---' '' '## 前提' '' "${4:-- 既知の事実: なし}" '' '## 質問と回答' >"$s/2025-01-01-$1-$2-ASK.md"
}
ab_ask gone 001 abandoned
ab_ask mixed 001 done
ab_ask mixed 002 abandoned
ab_ask 'glob[a]*' 001 abandoned
ab_ask phase 001 abandoned '- フェーズ: 2/3'
ab_ask phase 002 done
ab_ask phasedone 001 done '- フェーズ: 1/3'
ab_ask phasedone 002 abandoned
ab_ask open 001 abandoned
ab_ask open 002 in-progress
ab_ask waits 001 ready
ab_ask waits 002 abandoned
ab_ask onlydone 001 done
ab_ask busy 001 abandoned
ab_ask edited 001 abandoned
ab_ask staged 001 abandoned
ab_ask hidden 001 abandoned
ab_ask ignored 001 abandoned
ab_ask partnew 001 abandoned
ab_ask specd 001 abandoned
mk_spec "$d" specd 002 implemented
printf '%s\n' '*-ignored-*' >"$d/.gitignore"
gd add -A
gd commit -qm init
ab_ask untracked 001 abandoned
ab_ask partnew 002 done
ab_ask addonly 001 abandoned
gd add -- "$s/2025-01-01-addonly-001-ASK.md"
echo more >>"$s/2025-01-01-edited-001-ASK.md"
cp "$s/2025-01-01-staged-001-ASK.md" "$tmpd/staged.orig"
echo more >>"$s/2025-01-01-staged-001-ASK.md"
gd add -- "$s/2025-01-01-staged-001-ASK.md"
cp "$tmpd/staged.orig" "$s/2025-01-01-staged-001-ASK.md"
gd update-index --assume-unchanged .pistack/sessions/2025-01-01-hidden-001-ASK.md
echo more >>"$s/2025-01-01-hidden-001-ASK.md"
printf 'host=other\nowner=o\npid=1\nstarted_at=1\nheartbeat_at=%s\nchild_running=1\n' "$(date +%s)" >"$d/.pistack/claims/busy.claim"

keep_row() { # <output> <slug> <NNN> <reason>
  grep -qxF "KEEP"$'\t'"$2"$'\t'"ASK"$'\t'"$s/2025-01-01-$2-$3-ASK.md"$'\t'"$4" <<<"$1" || fail "KEEP row for $2-$3: $4 ($1)"
}
git_state() { gd rev-parse HEAD; cksum <"$d/.git/index"; }
state0="$(git_state)"
out="$(cd "$d" && "$CR" --porcelain 2>/dev/null)"
[[ "$(git_state)" == "$state0" ]] || fail "a dry run must not move HEAD or the index"
got="$(printf '%s\n' "$out" | awk -F'\t' '$1 == "DELETE" { n = split($4, p, "/"); print p[n] }' | sort)"
want="$(printf '%s\n' '2025-01-01-glob[a]*-001-ASK.md' 2025-01-01-gone-001-ASK.md 2025-01-01-mixed-001-ASK.md 2025-01-01-mixed-002-ASK.md | sort)"
[[ "$got" == "$want" ]] || fail "deletable abandoned ASKs: [$got]"
keep_row "$out" phase 002 'abandoned, but a phase ASK is kept (see 2025-01-01-phase-001-ASK.md)'
keep_row "$out" phasedone 002 'abandoned, but a phase ASK is kept (see 2025-01-01-phasedone-001-ASK.md)'
keep_row "$out" open 001 'ASK not done (status=in-progress)'
keep_row "$out" waits 002 'ASK not done (status=ready)'
keep_row "$out" onlydone 001 'no RETRO for this session; run ichy-retrospective first'
for x in untracked ignored addonly; do
  keep_row "$out" "$x" 001 "abandoned, but cannot be restored from git: not in git HEAD (see 2025-01-01-$x-001-ASK.md)"
done
keep_row "$out" partnew 001 'abandoned, but cannot be restored from git: not in git HEAD (see 2025-01-01-partnew-002-ASK.md)'
for x in edited staged hidden; do
  keep_row "$out" "$x" 001 "abandoned, but cannot be restored from git: uncommitted changes (see 2025-01-01-$x-001-ASK.md)"
done
grep -q "^SKIP"$'\t'"busy"$'\t' <<<"$out" || fail "a held slug is skipped"
out="$(cd "$d" && "$CR")"
assert_contains "$out" "DELETE [ASK][abandoned ] $s/2025-01-01-gone-001-ASK.md" "the text row request-menu.sh reads"
assert_contains "$out" 'phase-001-ASK.md  <- abandoned, but a phase ASK is kept' "the text KEEP row has the reason"
# 振り返りの対象には出ない
out="$(cd "$d" && "$ROOT/skills/ichy-retrospective/scripts/list-retro-targets.sh")"
assert_not_contains "$out" 'gone' "an abandoned ASK is not a retro target"

# --slug と明示パス（自動の cleanup）は、取りやめた ASK を消さない
out="$(cd "$d" && "$CR" --apply --slug gone --slug mixed)"
[[ "$(grep -c 'KEEP .*ASK not done (status=abandoned)$' <<<"$out")" -eq 3 ]] || fail "--slug keeps abandoned ASKs ($out)"
(cd "$d" && "$CR" --apply "$s/2025-01-01-specd-002-SPEC.md" >/dev/null)
[[ -f "$s/2025-01-01-gone-001-ASK.md" && -f "$s/2025-01-01-mixed-002-ASK.md" ]] || fail "automatic runs must keep abandoned ASKs"

left0="$(ls "$s" | wc -l)"
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 4 file(s)' "apply deletes the abandoned ASKs"
assert_contains "$out" 'committed 4 deletion(s)' "the deletions are committed"
[[ "$(ls "$s" | wc -l)" -eq $((left0 - 4)) ]] || fail "only the 4 files are deleted"
[[ ! -e "$s/2025-01-01-gone-001-ASK.md" ]] || fail "the abandoned ASK is deleted"
gd cat-file -e 'HEAD~1:.pistack/sessions/2025-01-01-gone-001-ASK.md' || fail "the content stays in history"

# 判定の後、rm の前に変わった slug は丸ごと残す。
# 最後の slug（zz）の判定で呼ばれる git を合図に、判定済みの slug を書き換える（時間に頼らない）。
real_git="$(command -v git)"
for mode in text porcelain; do
  d="$tmpd/abandoned-race-$mode"
  s="$d/.pistack/sessions"
  mkdir -p "$s" "$d/.pistack/claims" "$d/bin"
  git init -q "$d"
  git -C "$d" config user.email t@t
  git -C "$d" config user.name t
  for x in aa-reopened ab-recommitted ac-claimed ad-newask ae-newspec af-pair ag-gone ah-same zz; do
    ab_ask "$x" 001 abandoned
  done
  ab_ask af-pair 002 abandoned
  gd add .pistack/sessions
  gd commit -qm init
  cat >"$d/bin/git" <<EOF
#!/usr/bin/env bash
if [[ "\$*" == *2025-01-01-zz-001-ASK.md* && ! -e "$d/raced" ]]; then
  : >"$d/raced"
  bash "$d/race.sh" >/dev/null
fi
exec "$real_git" "\$@"
EOF
  chmod +x "$d/bin/git"
  cat >"$d/race.sh" <<EOF
set -e
cd "$s"
reopen() { sed 's/^status: .*/status: in-progress/' "\$1" >"$d/tmp"; cat "$d/tmp" >"\$1"; }
reopen 2025-01-01-aa-reopened-001-ASK.md
echo 'new answer' >>2025-01-01-aa-reopened-001-ASK.md
reopen 2025-01-01-ab-recommitted-001-ASK.md
"$real_git" commit -qm reopen -- 2025-01-01-ab-recommitted-001-ASK.md
printf 'host=other\nowner=o\npid=1\nstarted_at=1\nheartbeat_at=%s\nchild_running=1\n' "\$(date +%s)" >"$d/.pistack/claims/ac-claimed.claim"
cp 2025-01-01-ad-newask-001-ASK.md 2025-01-02-ad-newask-002-ASK.md
cp 2025-01-01-ae-newspec-001-ASK.md 2025-01-02-ae-newspec-002-SPEC.md
echo 'new answer' >>2025-01-01-af-pair-002-ASK.md
rm 2025-01-01-ag-gone-001-ASK.md
EOF
  if [[ "$mode" == porcelain ]]; then
    out="$(cd "$d" && PATH="$d/bin:$PATH" "$CR" --apply --porcelain 2>"$d/err")"
    summary="$(cat "$d/err")"
  else
    out="$(cd "$d" && PATH="$d/bin:$PATH" "$CR" --apply)"
    summary="$out"
  fi
  late() { # <slug> <NNN> <reason>
    if [[ "$mode" == porcelain ]]; then
      keep_row "$out" "$1" "$2" "changed during cleanup: $3"
    else
      keeps="$(grep '^KEEP ' <<<"$out" || true)"
      grep -qF "$s/2025-01-01-$1-$2-ASK.md  <- changed during cleanup: $3" <<<"$keeps" ||
        fail "late KEEP for $1-$2: $3 ($out)"
    fi
  }
  [[ -e "$d/raced" ]] || fail "the race hook must run ($mode)"
  late aa-reopened 001 'ASK not done (status=in-progress)'
  late ab-recommitted 001 'ASK not done (status=in-progress)'
  late ad-newask 001 'ASK files were added'
  late ae-newspec 001 'the slug has a SPEC or REVIEW (see 2025-01-02-ae-newspec-002-SPEC.md)'
  late af-pair 001 'abandoned, but cannot be restored from git: uncommitted changes (see 2025-01-01-af-pair-002-ASK.md)'
  late af-pair 002 'abandoned, but cannot be restored from git: uncommitted changes (see 2025-01-01-af-pair-002-ASK.md)'
  late ag-gone 001 'ASK is gone (see 2025-01-01-ag-gone-001-ASK.md)'
  grep -q '^SKIP.*ac-claimed-001-ASK\.md' <<<"$out" || fail "a slug claimed after the check is skipped ($mode)"
  grep -qxF 'new answer' "$s/2025-01-01-aa-reopened-001-ASK.md" || fail "the late answer is kept ($mode)"
  for x in ab-recommitted-001 ac-claimed-001 ad-newask-001 ae-newspec-001 af-pair-001 af-pair-002; do
    [[ -f "$s/2025-01-01-$x-ASK.md" ]] || fail "a slug changed after the check is kept whole: $x ($mode)"
  done
  [[ ! -e "$s/2025-01-01-ah-same-001-ASK.md" && ! -e "$s/2025-01-01-zz-001-ASK.md" ]] || fail "unchanged slugs are deleted ($mode)"
  assert_contains "$summary" 'deleted 2 file(s)' "only real deletions are counted ($mode)"
  assert_contains "$summary" 'committed 2 deletion(s)' "only real deletions are committed ($mode)"
  got="$(gd show --name-only --format= HEAD | sort)"
  want="$(printf '%s\n' .pistack/sessions/2025-01-01-ah-same-001-ASK.md .pistack/sessions/2025-01-01-zz-001-ASK.md)"
  [[ "$got" == "$want" ]] || fail "the commit holds only the deleted files ($mode): [$got]"
done

# リポジトリの外では残す
d="$tmpd/abandoned-norepo"
s="$d/.pistack/sessions"
mkdir -p "$s"
ab_ask gone 001 abandoned
out="$(cd "$d" && GIT_CEILING_DIRECTORIES="$tmpd" "$CR" --apply)"
assert_contains "$out" 'cannot be restored from git: not in a git repository (see 2025-01-01-gone-001-ASK.md)' "outside a repository"
[[ -f "$s/2025-01-01-gone-001-ASK.md" ]] || fail "an ASK outside a repository is kept"

# ready の ASK（ヒアリングを終え、実装を待つ記録）も done ではない。ASK だけの slug は、
# 一致する RETRO があっても、--slug 付きの --apply でも、何も消さない
d="$tmpd/ask-ready"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
printf '%s\n' '---' 'status: ready' '---' >"$d/.pistack/sessions/2025-04-04-waiting-001-ASK.md"
cat >"$d/.pistack/retrospecives/2025-04-04-waiting-RETRO.md" <<'EOF'
---
slug: "waiting"
session_date: 2025-04-04
---
EOF
for args in "--apply" "--slug waiting --apply"; do
  # shellcheck disable=SC2086
  out="$(cd "$d" && "$CR" $args)"
  assert_contains "$out" 'KEEP   [ASK][ready' "a ready ASK-only session is kept ($args)"
  assert_contains "$out" 'ASK not done (status=ready)' "the keep reason names ready ($args)"
  assert_not_contains "$out" 'DELETE [' "a ready ASK deletes nothing ($args)"
  assert_contains "$out" 'nothing to delete' "a ready ASK-only session is not deleted ($args)"
done
[[ -f "$d/.pistack/sessions/2025-04-04-waiting-001-ASK.md" ]] || fail "a ready ASK must survive"

# SPEC と解決済み REVIEW と一致する RETRO があっても、同じ slug の ready の ASK はセッションを残す。
# その ASK を finalize-ask.sh --status done で閉じると、ASK not done の理由が消えて削除対象になる
d="$tmpd/ask-ready-spec"
mkdir -p "$d/.pistack/sessions"
printf '%s\n' '---' 'status: ready' '---' '' '## 質問と回答' '' '### Q-001 q' '- 回答: a' '- 確度: 確定' '' '## わかったこと' \
  >"$d/.pistack/sessions/2025-01-01-rs-001-ASK.md"
mk_spec "$d" rs 002 implemented
mk_seq "$d" rs 003 fixed R-001:high:fixed
[[ -f "$d/.pistack/retrospecives/2025-01-01-rs-RETRO.md" ]] || fail "fixture should have a matching RETRO"
out="$(cd "$d" && "$CR" --apply)"
assert_not_contains "$out" 'DELETE [' "a ready ASK keeps its session with a SPEC"
[[ "$(printf '%s\n' "$out" | grep -c 'ASK not done (status=ready)')" -eq 3 ]] ||
  fail "every file of the session names the ready ASK"
for f in 2025-01-01-rs-001-ASK.md 2025-01-01-rs-002-SPEC.md 2025-01-01-rs-003-REVIEW.md; do
  [[ -f "$d/.pistack/sessions/$f" ]] || fail "$f must survive while an ASK is ready"
done
bash "$ROOT/skills/ichy-ask/scripts/finalize-ask.sh" "$d/.pistack/sessions/2025-01-01-rs-001-ASK.md" --status done >/dev/null
out="$(cd "$d" && "$CR")"
assert_not_contains "$out" 'ASK not done' "closing the ready ASK with done removes the keep reason"
assert_contains "$out" 'DELETE [ASK]' "the closed ASK becomes a delete candidate"

# --- --slug は対象の slug だけを扱う（ASK だけのセッションも含む） ---
d="$tmpd/slug-filter"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/retrospecives"
mk_seq "$d" alpha 001 fixed R-001:high:fixed
mk_seq "$d" gamma 001 fixed R-001:high:fixed
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-01-alpha-002-ASK.md"
printf '%s\n' '---' 'status: done' '---' >"$d/.pistack/sessions/2025-01-03-beta-001-ASK.md"
printf '%s\n' '---' 'slug: "beta"' 'session_date: 2025-01-03' '---' >"$d/.pistack/retrospecives/2025-01-03-beta-RETRO.md"
out="$(cd "$d" && "$CR" --slug alpha --slug beta)"
assert_contains "$out" 'DELETE [REVIEW]' "--slug keeps the selected REVIEW in scope"
assert_contains "$out" '2025-01-01-alpha-002-ASK.md' "--slug keeps the selected ASK in scope"
assert_contains "$out" '2025-01-03-beta-001-ASK.md' "--slug covers an ASK-only session"
assert_not_contains "$out" 'gamma' "an unselected slug is not printed"
out="$(cd "$d" && "$CR" --slug alpha --slug beta --apply)"
assert_contains "$out" "deleted 3 file(s); 0 left in $d/.pistack/sessions" "--slug deletes only the selected sessions"
[[ ! -e "$d/.pistack/sessions/2025-01-01-alpha-001-REVIEW.md" ]] || fail "--slug alpha should delete its REVIEW"
[[ ! -e "$d/.pistack/sessions/2025-01-01-alpha-002-ASK.md" ]] || fail "--slug alpha should delete its ASK"
[[ ! -e "$d/.pistack/sessions/2025-01-03-beta-001-ASK.md" ]] || fail "--slug beta should delete the ASK-only session"
[[ -f "$d/.pistack/sessions/2025-01-01-gamma-001-REVIEW.md" ]] || fail "an unselected slug must survive"
assert_not_contains "$out" 'gamma' "an unselected slug is not printed on --apply"

# --slug は明示パスと併用できない。値が無い・空のときも拒否する
gamma="$d/.pistack/sessions/2025-01-01-gamma-001-REVIEW.md"
for case_name in missing empty explicit; do
  set +e
  case "$case_name" in
    missing) (cd "$d" && "$CR" --slug) >/dev/null 2>"$tmpd/slug.err" ;;
    empty) (cd "$d" && "$CR" --slug '') >/dev/null 2>"$tmpd/slug.err" ;;
    explicit) (cd "$d" && "$CR" "$gamma" --slug gamma --apply) >/dev/null 2>"$tmpd/slug.err" ;;
  esac
  ec=$?
  set -e
  assert_status 1 "$ec" "--slug misuse should exit 1: $case_name"
  [[ -s "$tmpd/slug.err" ]] || fail "--slug misuse should explain on stderr: $case_name"
done
[[ -f "$gamma" ]] || fail "a rejected --slug call deletes nothing"

# --slug の値に別のオプションは取らない（--slug --apply を apply なしの成功にしない）
set +e
(cd "$d" && "$CR" --slug --apply) >"$tmpd/slug.out" 2>"$tmpd/slug.err"
ec=$?
set -e
assert_status 1 "$ec" "--slug followed by an option should exit 1"
grep -qF -- '--apply' "$tmpd/slug.err" || fail "--slug misuse should name the option on stderr"
[[ -f "$gamma" ]] || fail "--slug --apply deletes nothing"

# 指定外の slug が他の実行に保持されていても、その SKIP [busy] 行は出さない
d="$tmpd/slug-busy"
mkdir -p "$d/.pistack/sessions" "$d/.pistack/claims"
mk_seq "$d" mine 001 fixed R-001:high:fixed
mk_seq "$d" theirs 001 fixed R-001:high:fixed
printf 'host=remote\nowner=bob\npid=1\nstarted_at=%s\nheartbeat_at=%s\nchild_running=0\n' \
  "$(date +%s)" "$(date +%s)" >"$d/.pistack/claims/theirs.claim"
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'SKIP [busy]' "fixture: the held slug is skipped without --slug"
assert_contains "$out" 'theirs' "fixture: the held slug is printed without --slug"
out="$(cd "$d" && "$CR" --slug mine --apply)"
assert_not_contains "$out" 'SKIP [busy]' "--slug does not print SKIP for an unselected held slug"
assert_not_contains "$out" 'theirs' "--slug does not print an unselected held slug"
assert_contains "$out" "deleted 1 file(s); 0 left in $d/.pistack/sessions" "--slug deletes the selected free session"
[[ -f "$d/.pistack/sessions/2025-01-01-theirs-001-REVIEW.md" ]] || fail "the unselected held slug must survive"

# 保持者: 通常の出力はハーネスを付け、porcelain は host:owner のまま
theirs="$d/.pistack/sessions/2025-01-01-theirs-001-REVIEW.md"
grep -qxF "SKIP [busy] $theirs  <- remote:bob" <<<"$(cd "$d" && "$CR")" || fail "holder without a harness"
row="$(cd "$d" && "$CR" --porcelain 2>/dev/null | grep '^SKIP')"
printf 'harness=claude\n' >>"$d/.pistack/claims/theirs.claim"
grep -qxF "SKIP [busy] $theirs  <- remote/claude:bob" <<<"$(cd "$d" && "$CR")" || fail "holder with a harness"
[[ "$(cd "$d" && "$CR" --porcelain 2>/dev/null | grep '^SKIP')" == "$row" && "$row" == *$'\tremote:bob' ]] ||
  fail "the porcelain holder must stay host:owner ($row)"

# 一致しない --slug は exit 0 で何も消さず、他 slug のパスを出さず、絞り込みの結果だと分かる文言にする
set +e
out="$(cd "$d" && "$CR" --slug nosuch --slug other --apply)"
ec=$?
set -e
assert_status 0 "$ec" "an unmatched --slug exits 0"
assert_contains "$out" "no session for --slug nosuch,other in $d/.pistack/sessions" "an unmatched --slug says the filter matched nothing"
assert_not_contains "$out" 'theirs' "an unmatched --slug does not print other slugs"
assert_not_contains "$out" 'no *-SPEC.md / *-REVIEW.md' "an unmatched --slug is not reported as an empty directory"
[[ -f "$d/.pistack/sessions/2025-01-01-theirs-001-REVIEW.md" ]] || fail "an unmatched --slug deletes nothing"

# --- RETRO date mismatch の fix 行: 全ファイルが SKIP [busy] の slug には出さない ---
mk_fm() { printf '%s\n' '---' "status: $2" '---' >"$1"; }
mk_mm_retro() { # <dir> <slug> <date>
  mkdir -p "$1/.pistack/retrospecives"
  printf '%s\n' '---' "slug: \"$2\"" "session_date: $3" "session_id: \"$2/$3/1\"" 'sessions:' "  - \"$2/$3/1\"" '---' >"$1/.pistack/retrospecives/$3-$2-RETRO.md"
}
mk_claim() { # <dir> <slug>
  mkdir -p "$1/.pistack/claims"
  printf 'host=remote\nowner=bob\npid=1\nstarted_at=%s\nheartbeat_at=%s\nchild_running=0\n' \
    "$(date +%s)" "$(date +%s)" >"$1/.pistack/claims/$2.claim"
}
for kind in ask spec; do
  d="$tmpd/mm-busy-$kind"
  mkdir -p "$d/.pistack/sessions"
  mk_fm "$d/.pistack/sessions/2025-03-01-aa-001-ASK.md" done
  if [[ "$kind" == ask ]]; then
    mk_fm "$d/.pistack/sessions/2025-03-05-aa-002-ASK.md" done
  else
    mk_fm "$d/.pistack/sessions/2025-03-01-aa-002-SPEC.md" implemented
    mk_fm "$d/.pistack/sessions/2025-03-05-aa-003-REVIEW.md" fixed
  fi
  mk_mm_retro "$d" aa 2025-03-05
  out="$(cd "$d" && "$CR")"
  assert_contains "$out" 'RETRO date mismatch' "mismatch fixture ($kind) shows the reason when free"
  assert_contains "$out" 'fix: aa:' "mismatch fixture ($kind) shows fix line when free"
  mk_claim "$d" aa
  out="$(cd "$d" && "$CR")"
  assert_contains "$out" 'SKIP [busy]' "busy fixture ($kind) is skipped"
  assert_not_contains "$out" 'fix:' "no fix line for a fully busy slug ($kind)"
done

# --- SKILL.md の判定表と手順に、done でない ASK と --slug が書かれている（文書契約） ---
skill_doc="$ROOT/skills/ichy-cleanup/SKILL.md"
grep -qF '| SPEC / REVIEW があり、同じ slug に `done` でない ASK が残る | 残す |' "$skill_doc" ||
  fail "SKILL.md must list the unfinished-ASK row for sessions with SPEC / REVIEW"
grep -qF '`--slug <slug>`（繰り返し可）は、ディレクトリ実行（引数なしを含む）の対象を、その slug の SPEC / REVIEW / ASK / ARENA だけに絞る。' "$skill_doc" ||
  fail "SKILL.md must describe --slug"
grep -qF '`abandoned`（セッショントークを打ち切った ASK）も `in-progress` も `ready`（ヒアリングを終え、実装を待つ ASK）も、status の無い ASK も `done` ではない。' "$skill_doc" ||
  fail "SKILL.md must say an abandoned or ready ASK is not done"
grep -qF '解除するには、`finalize-ask.sh <ask> --status in-progress` で開き直してタスクメモから回答を終える' "$skill_doc" ||
  fail "SKILL.md must describe how to release a session kept by an unfinished ASK"

# --- 未実装のセッション: 最新の SPEC が ready なら丸ごと残す ---
mk_fm_file() { printf '%s\n' '---' "status: $2" '---' >"$1"; }
mk_unimpl() { # <dir> <spec status>
  rm -rf "$1"
  mkdir -p "$1/.pistack/sessions" "$1/.pistack/retrospecives"
  mk_fm_file "$1/.pistack/sessions/2025-01-01-un-001-SPEC.md" "$2"
  mk_fm_file "$1/.pistack/sessions/2025-01-01-un-002-REVIEW.md" ok
  mk_fm_file "$1/.pistack/sessions/2025-01-01-un-003-ASK.md" done
  mk_fm_file "$1/.pistack/sessions/2025-01-01-un-004-ARENA.md" done
  printf '%s\n' '---' 'slug: "un"' 'session_date: 2025-01-01' '---' >"$1/.pistack/retrospecives/2025-01-01-un-RETRO.md"
}
count_files() { find "$1/.pistack/sessions" -type f | wc -l | tr -d ' '; }
why='SPEC not implemented (status=ready; see 2025-01-01-un-001-SPEC.md)'
d="$tmpd/unimpl"
mk_unimpl "$d" ready
out="$(cd "$d" && "$CR" --apply)"
assert_not_contains "$out" 'DELETE' "an unimplemented session has no DELETE row"
assert_contains "$out" 'nothing to delete' "an unimplemented session deletes nothing"
[[ "$(grep -cF -- "<- $why" <<<"$out")" == 4 ]] || fail "every file of an unimplemented session is kept for the SPEC: $out"
[[ "$(count_files "$d")" == 4 ]] || fail "unimplemented session files must survive"
for args in '--slug un' '.pistack/sessions/2025-01-01-un-001-SPEC.md' \
  '.pistack/sessions/2025-01-01-un-002-REVIEW.md' '--keep-latest --keep-superseded'; do
  # shellcheck disable=SC2086
  out="$(cd "$d" && "$CR" $args --apply)"
  assert_not_contains "$out" 'DELETE' "an unimplemented session is kept with $args"
  [[ "$(count_files "$d")" == 4 ]] || fail "unimplemented session files must survive $args"
done
for args in --keep-latest --keep-superseded; do
  out="$(cd "$d" && "$CR" "$args" --apply)"
  [[ "$(count_files "$d")" == 4 ]] || fail "unimplemented session files must survive $args"
done
out="$(cd "$d" && "$CR" --porcelain 2>/dev/null)"
[[ "$(awk -F'\t' -v w="$why" '$1 == "KEEP" && $5 == w' <<<"$out" | wc -l | tr -d ' ')" == 4 ]] ||
  fail "porcelain must keep all four rows with the reason: $out"

# 最新の SPEC の status に従う
d="$tmpd/unimpl-newer"
mk_unimpl "$d" ready
rm "$d/.pistack/sessions/"*-00[234]-*
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-002-SPEC.md" implemented
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-003-REVIEW.md" ok
out="$(cd "$d" && "$CR" --apply)"
assert_contains "$out" 'deleted 3 file(s)' "a newer implemented SPEC releases the session"
d="$tmpd/unimpl-superseded"
mk_unimpl "$d" ready
rm "$d/.pistack/sessions/"*-00[234]-*
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-002-SPEC.md" superseded
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-003-REVIEW.md" ok
out="$(cd "$d" && "$CR" --apply)"
[[ "$(grep -cF -- "<- $why" <<<"$out")" == 3 ]] || fail "a superseded SPEC does not hide the ready one: $out"
[[ "$(count_files "$d")" == 3 ]] || fail "all three files must survive"

# 先に見る理由は変えない
d="$tmpd/unimpl-open"
mk_unimpl "$d" ready
printf '%s\n' '---' 'status: open' '---' '' '### R-001 [high] x' '- 状態: open' >"$d/.pistack/sessions/2025-01-01-un-002-REVIEW.md"
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'unresolved (status=open' "an open REVIEW keeps its reason"
assert_contains "$out" 'session unresolved (see' "the other files keep the unresolved reason"
assert_not_contains "$out" 'SPEC not implemented' "unresolved comes first"
rm "$d/.pistack/sessions/2025-01-01-un-002-REVIEW.md"
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'spec only; no REVIEW in session' "spec only comes first"
assert_not_contains "$out" 'SPEC not implemented' "spec only comes first (all rows)"
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-002-REVIEW.md" ok
mk_fm_file "$d/.pistack/sessions/2025-01-01-un-005-SPEC.md" ready
out="$(cd "$d" && "$CR")"
assert_contains "$out" 'newer SPEC pending review' "a pending SPEC comes first"
assert_not_contains "$out" 'SPEC not implemented' "pending comes first (all rows)"
out="$(cd "$d" && "$CR" --keep-latest --apply)"
[[ -f "$d/.pistack/sessions/2025-01-01-un-005-SPEC.md" && ! -e "$d/.pistack/sessions/2025-01-01-un-001-SPEC.md" &&
  ! -e "$d/.pistack/sessions/2025-01-01-un-002-REVIEW.md" ]] || fail "--keep-latest keeps only the pending SPEC: $out"

# 実装の途中で止まった implementing の SPEC も、ready と同じく丸ごと残す
d="$tmpd/unimpl-implementing"
mk_unimpl "$d" implementing
why_impl='SPEC not implemented (status=implementing; see 2025-01-01-un-001-SPEC.md)'
for args in '' '--slug un' '.pistack/sessions/2025-01-01-un-001-SPEC.md' \
  '.pistack/sessions/2025-01-01-un-002-REVIEW.md' '--keep-latest' '--keep-superseded'; do
  # shellcheck disable=SC2086
  out="$(cd "$d" && "$CR" $args --apply)"
  assert_not_contains "$out" 'DELETE' "an implementing session is kept with [$args]"
  [[ "$(grep -cF -- "<- $why_impl" <<<"$out")" == 4 ]] || fail "every file names the implementing SPEC [$args]: $out"
  [[ "$(count_files "$d")" == 4 ]] || fail "implementing session files must survive [$args]"
done
# draft と blocked は、解決済みならこれまでどおり削除する
for st in draft blocked; do
  d="$tmpd/unimpl-$st"
  mk_unimpl "$d" "$st"
  out="$(cd "$d" && "$CR" --apply)"
  assert_contains "$out" 'deleted 4 file(s)' "a resolved $st session is still deleted"
done

grep -qF '`SPEC not implemented (status=<status>; see <spec>)`' "$skill_doc" ||
  fail "SKILL.md must describe the unimplemented reason"
grep -qF '| セッションが解決済みで、最新の SPEC が `ready` か `implementing` | 残す |' "$skill_doc" ||
  fail "SKILL.md must list the unimplemented row"

echo "test-cleanup-reviews: OK"
