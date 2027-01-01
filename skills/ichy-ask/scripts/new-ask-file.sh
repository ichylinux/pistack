#!/usr/bin/env bash
# Create an empty ASK record with a deterministic name and print its path.
#
#   new-ask-file.sh "<ask title>" [--dir <dir>]
#
# Naming: <YYYY-MM-DD>-<slug>-<NNN>-ASK.md, in the same namespace as the
# ichy-review reports and the ichy-execute specs. NNN is shared by SPEC, REVIEW
# and ASK: it is the max NNN among the files with the same slug (all three
# suffixes) + 1, starting at 001, even across different dates.
# Location, in order:
#   1. --dir <dir>
#   2. non-empty $ASK_DIR
#   3. <cwd>/.pistack/sessions
# This script creates the directory (mode 700 only when this process creates
# it). The default path also creates <cwd>/.pistack the same way when it is
# missing. The file is 0600. Numbering counts only the files in that directory.
# The same slug is numbered under a lock at <parent>/tmp/locks/num-<slug>.lock
# when <parent> is named .pistack, else <parent>/claims/num-<slug>.lock.
# A timeout exits non-zero and creates no file.
# Run it from the project root; do not cd into the skill directory.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create an empty ASK record with a deterministic name and print its path.

  new-ask-file.sh "<ask title>" [--dir <dir>]

Naming: <YYYY-MM-DD>-<slug>-<NNN>-ASK.md in the same namespace as the
ichy-review reports and the ichy-execute specs. NNN is shared by SPEC, REVIEW
and ASK (max NNN among the same-slug files + 1), starting at 001.
Location, in order:
  1. --dir <dir>
  2. non-empty $ASK_DIR
  3. <cwd>/.pistack/sessions
This script creates the directory (mode 700 only when this process creates it).
The default path also creates <cwd>/.pistack the same way when it is missing.
Run it from the project root; do not cd into the skill directory.
EOF
}

if [[ $# -lt 1 ]]; then
  usage
  exit 1
fi

title=""
dir_arg=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      [[ $# -ge 2 ]] || { echo "new-ask-file: --dir needs a value" >&2; exit 1; }
      dir_arg="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        title="${title:+$title }$1"
        shift
      done
      ;;
    -*)
      echo "new-ask-file: unknown option: $1" >&2
      usage
      exit 1
      ;;
    *)
      title="${title:+$title }$1"
      shift
      ;;
  esac
done

if [[ -z "${title//[[:space:]]/}" ]]; then
  usage
  exit 1
fi

dir="${dir_arg:-${ASK_DIR:-}}"
if [[ -z "$dir" ]]; then
  ns="$PWD/.pistack"
  dir="$ns/sessions"
  if [[ -L "$ns" ]]; then
    echo "new-ask-file: refusing symlink: $ns" >&2
    exit 1
  fi
  if [[ -L "$dir" ]]; then
    echo "new-ask-file: refusing symlink: $dir" >&2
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
    echo "new-ask-file: refusing symlink: $ns" >&2
    exit 1
  fi
  if [[ -L "$dir" || ! -d "$dir" ]]; then
    echo "new-ask-file: refusing symlink: $dir" >&2
    exit 1
  fi
  if [[ "$ns_created" -eq 1 ]]; then
    chmod 700 "$ns"
  fi
  if [[ "$dir_created" -eq 1 ]]; then
    chmod 700 "$dir"
  fi
else
  if [[ -L "$dir" ]]; then
    echo "new-ask-file: refusing symlink: $dir" >&2
    exit 1
  fi
  created=0
  if [[ ! -d "$dir" ]]; then
    mkdir -p "$dir"
    created=1
  fi
  if [[ -L "$dir" || ! -d "$dir" ]]; then
    echo "new-ask-file: refusing symlink: $dir" >&2
    exit 1
  fi
  if [[ "$created" -eq 1 ]]; then
    chmod 700 "$dir"
  fi
fi
dir="$(cd "$dir" && pwd)"

date_str="$(date +%Y-%m-%d)"

source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/slug-lib.sh"
source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/frontmatter-lib.sh"
slug="$(claim_slug_from_title "$title")"

# Headings stay on one line even for an accidental newline.
display_title="$(printf '%s' "$title" | tr '\n\r\t' '   ')"

# NNN is shared by SPEC, REVIEW and ASK: count all three forms with the same slug.
source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/number-lock.sh"
number_lock_hold "$dir" "$slug" "new-ask-file" || exit 1
max=0
shopt -s nullglob
for existing in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md "$dir"/*-ARENA.md; do
  base="${existing##*/}"
  # <YYYY-MM-DD>-<slug>-<NNN>-(SPEC|REVIEW|ASK).md（slug は貪欲に取り、末尾の数字を NNN とする）
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-(SPEC|REVIEW|ASK|ARENA)\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq_n="${BASH_REMATCH[2]}"
  if [[ ! "$seq_n" =~ ^[0-9]{1,15}$ ]]; then
    echo "new-ask-file: sequence out of range: $base" >&2
    exit 1
  fi
  n=$((10#$seq_n))
  ((n > max)) && max=$n
done
printf -v seq '%03d' $((max + 1))
candidate="$dir/$date_str-$slug-$seq-ASK.md"
while [[ -e "$candidate" ]]; do
  printf -v seq '%03d' $((10#$seq + 1))
  candidate="$dir/$date_str-$slug-$seq-ASK.md"
done

interviewer="${ASK_INTERVIEWER:-${PI_AGENT_NAME:-agent}}"

number_lock_confirm || {
  echo "new-ask-file: numbering lock lost" >&2
  exit 1
}

cat >"$candidate" <<EOF
---
title: "$(yaml_escape "$title")"
slug: "$(yaml_escape "$slug")"
number: $seq
date: $date_str
interviewer: "$(yaml_escape "$interviewer")"
status: in-progress
---

# ASK: $display_title

## 目的

- 明らかにしたいこと:
- 回答の使い道: （SPEC / 実装 / 判断メモ / なし）

## 前提

- 既知の事実:
- 参照した根拠: （README / issue / 既存コード。path:line があれば書く）

## 質問と回答

<!--
1問1ブロック。ID は Q-001 から連番。回答はユーザの言葉を意味を変えずに書き、
推測で補わない。確度は 確定 / 暫定 / 未回答 のいずれか。
1問答えるごとに追記する（まとめて後で書かない）。

### Q-001 <質問>
- なぜ聞くか:
- 選択肢: （あれば。無ければ「なし」）
- 回答:
- 確度: 未回答
- 反映先: （SPEC / 実装 / 判断メモ / なし）
- 備考:
-->

### Q-001

- なぜ聞くか:
- 選択肢:
- 回答:
- 確度: 未回答
- 反映先:
- 備考:

## わかったこと

-

## 未解決・追加で聞きたいこと

- なし

## 次のアクション

-
EOF

chmod 600 "$candidate"
printf '%s\n' "$candidate"
