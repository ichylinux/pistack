#!/usr/bin/env bash
# Create an empty review report with a deterministic name and print its path.
#
#   new-review-file.sh "<review title>" [--supersede-previous]
#
# Naming: <YYYY-MM-DD>-<slug>-<NNN>-REVIEW.md
# One title = one review/fix session. NNN is that session's own sequence and is
# shared with the SPEC and ASK files: the max NNN among the files with the same
# slug (-SPEC.md, -REVIEW.md and -ASK.md) + 1, starting at 001. A new title starts a new
# session and restarts at 001. Only the current naming is counted; files in the
# old <YYYY-MM-DD>-REVIEW-<slug>-<NNN>.md form are ignored.
# Location: <cwd>/.pistack/sessions. This script creates that directory, and
# <cwd>/.pistack when it is missing (mode 700 only when this process creates
# each one). Numbering counts only the files in the session directory.
# The same slug is numbered under a lock at <cwd>/.pistack/tmp/locks/num-<slug>.lock.
# A timeout exits non-zero and creates no file.
# Legacy names in that directory do not affect the sequence.
# Run it from the project root; do not cd elsewhere.
# The front matter starts with "written: no": the report is not finished until
# finish-review.sh changes it to yes.
#
# --supersede-previous (a re-review): the previous report is the newest REVIEW
# of the same slug whose status is not superseded, by session-classify.sh
# is_newer (NNN order, not mtime). Its front matter status becomes superseded
# and the new report's supersedes lists its file name. stderr gets
# "supersede: <absolute path of the previous report>" and "fix-log: yes" when
# its ## 対応ログ has an entry, or "fix-log: no". With no previous report,
# stderr gets "supersede: none". When the previous report has no status line
# in its front matter, the script exits 1 and creates nothing. Without the
# flag, no other report is changed and supersedes stays [].
set -euo pipefail

supersede_previous=0
title_args=()
for arg in "$@"; do
  if [[ "$arg" == "--supersede-previous" ]]; then
    supersede_previous=1
  else
    title_args+=("$arg")
  fi
done
title="${title_args[*]:-}"
if [[ -z "${title// /}" ]]; then
  echo "usage: $(basename "$0") <review title> [--supersede-previous]" >&2
  exit 1
fi

date_str="$(date +%Y-%m-%d)"

slug="$(
  printf '%s' "$title" |
    tr '[:upper:]' '[:lower:]' |
    tr -s '[:space:]' '-' |
    sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
)"
# 最大40文字。C/POSIX では ${var:0:n} がバイト単位になり UTF-8 を分断するため、
# 符号点を数えて切る。呼び出しはコマンド置換なので、ここでの LC_ALL=C は外に出ない。
# new-spec-file.sh / new-ask-file.sh と同じ規則・同じ上限。
truncate_slug_chars() {
  local s="$1" out="" b o
  local i=0 n=0 len=0 width=0 k=0 co=0
  LC_ALL=C
  len=${#s}
  while [[ "$i" -lt "$len" && "$n" -lt 40 ]]; do
    b="${s:i:1}"
    o=$(printf '%d' "'$b")
    [[ "$o" -ge 0 ]] || o=$((o + 256))
    if [[ "$o" -le 127 ]]; then
      width=1
    elif [[ "$o" -ge 192 && "$o" -le 223 ]]; then
      width=2
    elif [[ "$o" -ge 224 && "$o" -le 239 ]]; then
      width=3
    elif [[ "$o" -ge 240 && "$o" -le 247 ]]; then
      width=4
    else
      break
    fi
    [[ $((i + width)) -le "$len" ]] || break
    k=1
    while [[ "$k" -lt "$width" ]]; do
      co=$(printf '%d' "'${s:i+k:1}")
      [[ "$co" -ge 0 ]] || co=$((co + 256))
      [[ "$co" -ge 128 && "$co" -le 191 ]] || break
      k=$((k + 1))
    done
    [[ "$k" -eq "$width" ]] || break
    out+="${s:i:width}"
    i=$((i + width))
    n=$((n + 1))
  done
  printf '%s' "$out"
}
slug="$(truncate_slug_chars "$slug")"
[[ -n "$slug" ]] || slug="untitled"

fold_ws() {
  printf '%s' "$1" | tr '\n\r\t' '   '
}
yaml_escape() {
  printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}
title="$(fold_ws "$title")"

ns="$PWD/.pistack"
dir="$ns/sessions"
if [[ -L "$ns" ]]; then
  echo "new-review-file: refusing symlink: $ns" >&2
  exit 1
fi
if [[ -L "$dir" ]]; then
  echo "new-review-file: refusing symlink: $dir" >&2
  exit 1
fi
ns_created=0
if [[ ! -d "$ns" ]]; then
  mkdir "$ns"
  ns_created=1
fi
dir_created=0
if [[ ! -d "$dir" ]]; then
  mkdir "$dir"
  dir_created=1
fi
if [[ -L "$ns" || ! -d "$ns" ]]; then
  echo "new-review-file: refusing symlink: $ns" >&2
  exit 1
fi
if [[ -L "$dir" || ! -d "$dir" ]]; then
  echo "new-review-file: refusing symlink: $dir" >&2
  exit 1
fi
if [[ "$ns_created" -eq 1 ]]; then
  chmod 700 "$ns"
fi
if [[ "$dir_created" -eq 1 ]]; then
  chmod 700 "$dir"
fi

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/number-lock.sh"
source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/session-classify.sh"
number_lock_hold "$dir" "$slug" "new-review-file" || exit 1
max=0
prev=""
shopt -s nullglob
# 採番は SPEC / REVIEW / ASK で共有する（SPEC 001 の後の REVIEW は 002）。
for existing in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md "$dir"/*-ARENA.md; do
  base="${existing##*/}"
  # <YYYY-MM-DD>-<slug>-<NNN>-(SPEC|REVIEW|ASK).md（slug は貪欲に取り、末尾の数字を NNN とする）
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-(SPEC|REVIEW|ASK|ARENA)\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq_n="${BASH_REMATCH[2]}"
  kind_n="${BASH_REMATCH[3]}"
  if [[ ! "$seq_n" =~ ^[0-9]{1,15}$ ]]; then
    echo "new-review-file: sequence out of range: $base" >&2
    exit 1
  fi
  n=$((10#$seq_n))
  ((n > max)) && max=$n
  if [[ "$supersede_previous" -eq 1 && "$kind_n" == "REVIEW" ]]; then
    [[ "$(report_status "$existing")" == "superseded" ]] && continue
    if [[ -z "$prev" ]] || is_newer "$existing" "$prev"; then
      prev="$existing"
    fi
  fi
done
printf -v seq '%03d' $((max + 1))
candidate="$dir/$date_str-$slug-$seq-REVIEW.md"
while [[ -e "$candidate" ]]; do
  printf -v seq '%03d' $((10#$seq + 1))
  candidate="$dir/$date_str-$slug-$seq-REVIEW.md"
done

supersedes="[]"
if [[ -n "$prev" ]]; then
  if [[ -L "$prev" ]]; then
    echo "new-review-file: refusing to update a symlink: ${prev##*/}" >&2
    exit 1
  fi
  if ! awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    in_fm && /^---\r?$/ { exit }
    in_fm && /^status:/ { found = 1; exit }
    END { exit(found ? 0 : 1) }
  ' "$prev"; then
    echo "new-review-file: previous report has no status line: ${prev##*/}" >&2
    exit 1
  fi
  supersedes="[\"$(yaml_escape "${prev##*/}")\"]"
fi

reviewer="$(fold_ws "${REVIEWER:-${PI_AGENT_NAME:-agent}}")"

# written: no は書きかけの印で、finish-review.sh が yes にする。session-classify.sh の
# is_review_unfinished が読む。target / scope の TBD と要約の案内文は、written 行の無い
# 古い REVIEW の判定に has_review_placeholder が使う。変えるときは両方を合わせる。
number_lock_confirm || {
  echo "new-review-file: numbering lock lost" >&2
  exit 1
}

cat >"$candidate" <<EOF
---
title: "$(yaml_escape "$title")"
number: $seq
date: $date_str
reviewer: "$(yaml_escape "$reviewer")"
target: TBD
scope: TBD
severity: { critical: 0, high: 0, medium: 0 }
status: open
written: no
supersedes: $supersedes
---

# REVIEW: $title

## 対象と範囲

- 対象:
- 範囲外:
- 参照した根拠:

## 要約

（3行以内。判定: OK / 要修正 / 要相談）

## 指摘事項

<!--
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium の3段だけ（low / info は書かない）。
指摘にするのは、入力や状態 → 誤った結果・クラッシュ・規約違反の具体的な失敗シナリオを示せるものだけ。
「こうした方が良い」だけのものは書かない。失敗シナリオは必須で、空にしない。
観点は correctness / edge-cases / errors / security / performance / readability / tests / consistency。
再レビューの指摘は分類（回帰（fix 由来） / 新規（fix と無関係））を書き、回帰は状態 regression にする。初回は分類を書かない。
該当なしの場合は「なし」と明記し、フロントマターの status を ok にする。

コピー用の雛形（このコメント内なので list-findings は読まない）:

### R-001 [high] 指摘タイトル
- 観点: correctness
- 分類: （再レビューのみ: 回帰（fix 由来） / 新規（fix と無関係））
- 前回: （再レビューのみ: 前回レポートで同じ欠陥の R-###。別の欠陥には書かない）
- 場所: path/to/file:123
- 問題:
- 失敗シナリオ: （入力や状態 → 誤った結果 / クラッシュ / 規約違反）
- 根拠:
- 修正案:
- 確認方法:
- 状態: open
-->

なし

## テスト / UAT

- 既存の自動テスト: （網羅 / 部分的 / なし）
- 追加すべき自動テスト: （unit / integration / e2e、ケース、期待結果）
- 自動化できない残余と理由:
- 手動で確認する場合の手順: （操作 → 期待結果。自動化できるものをここに書かない）
- 合格条件:

## 良い点

## 未確認・前提

## 次のアクション

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
EOF

chmod 600 "$candidate"

if [[ -n "$prev" ]]; then
  old_tmp="$prev.ichy-tmp.$$"
  awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; print; next }
    in_fm && /^---\r?$/ { in_fm = 0; print; next }
    in_fm && done == 0 && /^status:/ { print "status: superseded"; done = 1; next }
    { print }
  ' "$prev" >"$old_tmp"
  cat "$old_tmp" >"$prev"
  rm -f "$old_tmp"
  printf 'supersede: %s\n' "$prev" >&2
  # 対応ログに、コメントの外の記入が1行でもあるか
  if awk '
    /^## 対応ログ/ { in_log = 1; next }
    in_log && /^## / { in_log = 0 }
    !in_log { next }
    region == "comment" { if ($0 ~ /-->/) region = ""; next }
    /<!--/ { if ($0 !~ /-->/) region = "comment"; next }
    /[^ \t\r]/ { found = 1; exit }
    END { exit(found ? 0 : 1) }
  ' "$prev"; then
    printf 'fix-log: yes\n' >&2
  else
    printf 'fix-log: no\n' >&2
  fi
elif [[ "$supersede_previous" -eq 1 ]]; then
  printf 'supersede: none\n' >&2
fi
printf '%s\n' "$candidate"
