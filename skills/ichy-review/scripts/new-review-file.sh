#!/usr/bin/env bash
# Create an empty review report with a deterministic name and print its path.
#
#   new-review-file.sh "<review title>"
#
# Naming: <YYYY-MM-DD>-REVIEW-<slug>-<NNN>.md   (NNN starts at 001, zero padded)
# Location: <current dir>/tmp if it exists, otherwise /tmp
# Run it from the project root (the directory holding tmp/); do not cd elsewhere.
set -euo pipefail

if [[ $# -lt 1 || -z "${*// /}" ]]; then
  echo "usage: $(basename "$0") <review title>" >&2
  exit 1
fi

title="$*"
date_str="$(date +%Y-%m-%d)"

slug="$(
  printf '%s' "$title" |
    tr '[:upper:]' '[:lower:]' |
    tr -s '[:space:]' '-' |
    sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
)"
slug="${slug:0:60}"
[[ -n "$slug" ]] || slug="review"

if [[ -d "$PWD/tmp" ]]; then
  dir="$PWD/tmp"
else
  dir="/tmp"
fi

n=1
while :; do
  printf -v seq '%03d' "$n"
  candidate="$dir/$date_str-REVIEW-$slug-$seq.md"
  [[ -e "$candidate" ]] || break
  n=$((n + 1))
done

reviewer="${REVIEWER:-${PI_AGENT_NAME:-agent}}"

cat >"$candidate" <<EOF
---
title: "$title"
date: $date_str
reviewer: $reviewer
target: TBD
scope: TBD
severity: { critical: 0, high: 0, medium: 0, low: 0, info: 0 }
status: open
supersedes: []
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
1件1ブロック。ID は R-001 から連番。重要度は critical / high / medium / low / info。
該当なしの場合は「なし」と明記する。
-->

### R-001 [high] 指摘タイトル

- 場所: path/to/file:123
- 問題:
- 根拠:
- 修正案:
- 確認方法:
- 状態: open

## 良い点

## 未確認・前提

## 次のアクション

## 対応ログ

<!-- 他エージェントはここに追記する。指摘本文は書き換えない。 -->
EOF

printf '%s\n' "$candidate"
