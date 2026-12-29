#!/usr/bin/env bash
# Create an empty ARENA record next to a session's SPEC / REVIEW and print its path.
#
#   new-arena-file.sh --session <abs path of a SPEC, REVIEW, or ASK of the session>
#
# Naming: <YYYY-MM-DD>-<slug>-<NNN>-ARENA.md in the same directory as --session.
# NNN is shared with SPEC, REVIEW, ASK, and ARENA: the max NNN among the same
# slug + 1. The slug comes from the session file name, so the title rules of
# the other creators are not repeated here.
# The same slug is numbered under the numbering lock used by new-spec-file.sh.
# A timeout exits non-zero and creates no file.
set -euo pipefail

usage() {
  echo "usage: $(basename "$0") --session <abs path of a session file>" >&2
}

session=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session)
      [[ $# -ge 2 ]] || { usage; exit 1; }
      session="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "new-arena-file: unexpected argument: $1" >&2
      usage
      exit 1
      ;;
  esac
done

[[ -n "$session" ]] || { usage; exit 1; }
base="${session##*/}"
dir="$(cd "$(dirname "$session")" && pwd -P)"
[[ "$base" =~ ^([0-9]{4}-[0-9]{2}-[0-9]{2})-(.+)-[0-9]+-(SPEC|REVIEW|ASK|ARENA)\.md$ ]] || {
  echo "new-arena-file: not a session file name: $base" >&2
  exit 1
}
date_str="${BASH_REMATCH[1]}"
slug="${BASH_REMATCH[2]}"
[[ -f "$session" ]] || { echo "new-arena-file: missing session file: $session" >&2; exit 1; }
if [[ -L "$session" ]]; then
  echo "new-arena-file: refusing symlink: $session" >&2
  exit 1
fi

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/number-lock.sh"
number_lock_hold "$dir" "$slug" "new-arena-file" || exit 1
max=0
shopt -s nullglob
for existing in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md "$dir"/*-ARENA.md; do
  b="${existing##*/}"
  [[ "$b" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-(SPEC|REVIEW|ASK|ARENA)\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq_n="${BASH_REMATCH[2]}"
  if [[ ! "$seq_n" =~ ^[0-9]{1,15}$ ]]; then
    echo "new-arena-file: sequence out of range: $b" >&2
    exit 1
  fi
  n=$((10#$seq_n))
  ((n > max)) && max=$n
done
printf -v seq '%03d' $((max + 1))
candidate="$dir/$date_str-$slug-$seq-ARENA.md"
while [[ -e "$candidate" ]]; do
  printf -v seq '%03d' $((10#$seq + 1))
  candidate="$dir/$date_str-$slug-$seq-ARENA.md"
done

number_lock_confirm || {
  echo "new-arena-file: numbering lock lost" >&2
  exit 1
}

cat >"$candidate" <<EOT
---
slug: "$slug"
number: $seq
date: $date_str
status: running
---

# ARENA: $slug

## Frame（ルーブリック）

- techlead が作ったルーブリック（3〜6項目）。

## 候補

- 候補の列（PdM が implementer の幅から選んだ2〜3件。一覧の並びでは選ばない）と、各候補の worktree / ブランチ。

## ジャッジ

- 親と別 provider の reviewer による採点と base の推薦。

## 統合

- 統合役が寄せ集めた部分と、base の理由、各 graft の出所、却下した部分と理由。

## 候補差分

- 候補ごとの diff stat とパッチ（arena の finish が書く）。

## 検証と残回帰

- 統合後の検証コマンドと結果。再レビューの回帰（残れば ID とタイトル）。
EOT
printf '%s\n' "$candidate"
