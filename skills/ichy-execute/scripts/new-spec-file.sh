#!/usr/bin/env bash
# Create an empty SPEC file with a deterministic name and print its path.
#
#   new-spec-file.sh "<spec title>" [--dir <dir>] [--no-touch-old]
#
# Naming: <YYYY-MM-DD>-<slug>-<NNN>-SPEC.md, in the same namespace as the
# ichy-review reports. NNN is shared by SPEC, REVIEW and ASK: it is the max NNN
# among the files with the same slug (-SPEC.md, -REVIEW.md and -ASK.md) + 1,
# starting at 001, even across different dates.
# Revision: if a SPEC with the same slug already exists, the new file records
# it in `supersedes` and the old SPEC's `status` becomes `superseded` unless
# --no-touch-old is given. REVIEW files are never modified. If the old SPEC has
# no `status:` line, the script fails instead of leaving a half-superseded pair.
# Location, in order:
#   1. --dir <dir>
#   2. non-empty $SPEC_DIR
#   3. <cwd>/.pistack/sessions
# This script creates the directory (mode 700 only when this process creates
# it). The default path also creates <cwd>/.pistack the same way when it is
# missing. Numbering counts only the files in that directory.
# The same slug is numbered under a lock at <parent>/tmp/locks/num-<slug>.lock
# when <parent> is named .pistack, else <parent>/claims/num-<slug>.lock.
# A timeout exits non-zero and creates no file.
# Run it from the project root; do not cd into the skill directory.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create an empty SPEC file with a deterministic name and print its path.

  new-spec-file.sh "<spec title>" [--dir <dir>] [--no-touch-old]

Naming: <YYYY-MM-DD>-<slug>-<NNN>-SPEC.md in the same namespace as the ichy-review
reports. NNN is shared by SPEC, REVIEW and ASK (max NNN among the same-slug
SPEC, REVIEW and ASK files + 1), starting at 001.
Revision: a new SPEC with the same slug records the previous SPEC in `supersedes`
and sets the old SPEC's `status` to `superseded` unless --no-touch-old is given.
REVIEW files are never modified.
Location, in order:
  1. --dir <dir>
  2. non-empty $SPEC_DIR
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
touch_old=1
while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)
      [[ $# -ge 2 ]] || { echo "new-spec-file: --dir needs a value" >&2; exit 1; }
      dir_arg="$2"
      shift 2
      ;;
    --no-touch-old)
      touch_old=0
      shift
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
      echo "new-spec-file: unknown option: $1" >&2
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

dir="${dir_arg:-${SPEC_DIR:-}}"
if [[ -z "$dir" ]]; then
  ns="$PWD/.pistack"
  dir="$ns/sessions"
  if [[ -L "$ns" ]]; then
    echo "new-spec-file: refusing symlink: $ns" >&2
    exit 1
  fi
  if [[ -L "$dir" ]]; then
    echo "new-spec-file: refusing symlink: $dir" >&2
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
    echo "new-spec-file: refusing symlink: $ns" >&2
    exit 1
  fi
  if [[ -L "$dir" || ! -d "$dir" ]]; then
    echo "new-spec-file: refusing symlink: $dir" >&2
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
    echo "new-spec-file: refusing symlink: $dir" >&2
    exit 1
  fi
  created=0
  if [[ ! -d "$dir" ]]; then
    mkdir -p "$dir"
    created=1
  fi
  if [[ -L "$dir" || ! -d "$dir" ]]; then
    echo "new-spec-file: refusing symlink: $dir" >&2
    exit 1
  fi
  if [[ "$created" -eq 1 ]]; then
    chmod 700 "$dir"
  fi
fi
dir="$(cd "$dir" && pwd)"

date_str="$(date +%Y-%m-%d)"

slug="$(
  printf '%s' "$title" |
    tr '[:upper:]' '[:lower:]' |
    tr -s '[:space:]' '-' |
    sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
)"
# 最大40文字。C/POSIX では ${var:0:n} がバイト単位になり UTF-8 を分断するため、
# 符号点を数えて切る。呼び出しはコマンド置換なので、ここでの LC_ALL=C は外に出ない。
# new-review-file.sh / new-ask-file.sh と同じ規則・同じ上限。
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

# YAML double-quoted scalar: fold line breaks/tabs to spaces, escape \ and ".
yaml_escape() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# Headings and the changelog stay on one line even for an accidental newline.
display_title="$(printf '%s' "$title" | tr '\n\r\t' '   ')"

# NNN is shared by SPEC, REVIEW and ASK: count all three forms with the same slug.
# The previous SPEC (highest NNN among SPEC files) is the one to supersede.
source "${BASH_SOURCE[0]%/*}/../../ichy-cleanup/scripts/number-lock.sh"
number_lock_hold "$dir" "$slug" "new-spec-file" || exit 1
max=0
prev=""
shopt -s nullglob
for existing in "$dir"/*-SPEC.md "$dir"/*-REVIEW.md "$dir"/*-ASK.md "$dir"/*-ARENA.md; do
  base="${existing##*/}"
  # <YYYY-MM-DD>-<slug>-<NNN>-(SPEC|REVIEW|ASK).md（slug は貪欲に取り、末尾の数字を NNN とする）
  [[ "$base" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-([0-9]+)-(SPEC|REVIEW|ASK|ARENA)\.md$ ]] || continue
  [[ "${BASH_REMATCH[1]}" == "$slug" ]] || continue
  seq_n="${BASH_REMATCH[2]}"
  kind_n="${BASH_REMATCH[3]}"
  if [[ ! "$seq_n" =~ ^[0-9]{1,15}$ ]]; then
    echo "new-spec-file: sequence out of range: $base" >&2
    exit 1
  fi
  n=$((10#$seq_n))
  if [[ "$kind_n" == "SPEC" ]] && [[ -z "$prev" || "$n" -gt "$((10#${prev_n:-0}))" ]]; then
    prev="$existing"
    prev_n="$n"
  fi
  ((n > max)) && max=$n
done
printf -v rev '%03d' $((max + 1))
candidate="$dir/$date_str-$slug-$rev-SPEC.md"
while [[ -e "$candidate" ]]; do
  printf -v rev '%03d' $((10#$rev + 1))
  candidate="$dir/$date_str-$slug-$rev-SPEC.md"
done

if [[ -n "$prev" ]]; then
  supersedes="[\"${prev##*/}\"]"
  change_note="改版（${prev##*/} を置換）"
else
  supersedes="[]"
  change_note="初版"
fi

has_frontmatter() {
  awk 'NR == 1 && /^---\r?$/ { found = 1 } END { exit(found ? 0 : 1) }' "$1"
}
frontmatter_has_status() {
  awk '
    NR == 1 && /^---\r?$/ { in_fm = 1; next }
    in_fm && /^---\r?$/ { exit }
    in_fm && /^status: / { found = 1; exit }
    END { exit(found ? 0 : 1) }
  ' "$1"
}
if [[ -n "$prev" && "$touch_old" -eq 1 ]]; then
  if [[ -L "$prev" ]]; then
    echo "new-spec-file: refusing to update a symlink: ${prev##*/}" >&2
    exit 1
  fi
  if has_frontmatter "$prev"; then
    frontmatter_has_status "$prev" || {
      echo "new-spec-file: old SPEC has no status line: ${prev##*/}" >&2
      exit 1
    }
  elif ! grep -q '^status: ' "$prev"; then
    echo "new-spec-file: old SPEC has no status line: ${prev##*/}" >&2
    exit 1
  fi
fi

owner="${SPEC_OWNER:-${PI_AGENT_NAME:-agent}}"

number_lock_confirm || {
  echo "new-spec-file: numbering lock lost" >&2
  exit 1
}

cat >"$candidate" <<EOF
---
title: "$(yaml_escape "$title")"
slug: "$(yaml_escape "$slug")"
number: $rev
date: $date_str
owner: "$(yaml_escape "$owner")"
status: draft
supersedes: $supersedes
---

# SPEC: $display_title

## 1. 目的と背景

- 解決する問題:
- なぜ今か:
- 参照した根拠: （README / issue / 既存コード / ユーザ発話。path:line があれば書く）

## 2. ユーザーとユースケース

- 主な利用者:
- 代表的なユースケース:
  1.

## 3. スコープ

### やること

-

### やらないこと

-

## 4. 要件

### 機能要件

- [ ] FR-001:

### 非機能要件

- [ ] NFR-001:

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。

- [ ] AC-001:

## 6. 設計方針

- 変更するファイル / モジュール:
- 既存パターンとの整合:
- データ・API・権限:
- 代替案と却下理由:

## 7. テスト計画

| ID | 層 | ケース | 期待結果 |
| --- | --- | --- | --- |
| AC-001 | unit |  |  |

- 自動化できない残余と理由:
- 手動で確認する場合の操作と合格条件:

## 8. 未解決の質問

<!--
blocking は「決まらないとスコープ・振る舞い・AC が変わる」ものだけ。
non-blocking は前提を置いて進めてよいもの。
- [ ] Q-001 [blocking] <質問>（決まらないと変わるもの: スコープ / 振る舞い / AC）
- [ ] Q-002 [non-blocking] <質問>（置いた前提: ...）
blocking が1件でもあれば status: blocked にして実装しない。
-->

- なし

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
- 検証コマンドと結果:
- 残課題:

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| $date_str | $rev | $change_note |
EOF

if [[ -n "$prev" && "$touch_old" -eq 1 ]]; then
  old_tmp="$prev.ichy-tmp.$$"
  awk '
    BEGIN { in_fm = 0; done = 0; saw_fm = 0 }
    NR == 1 && /^---\r?$/ { in_fm = 1; saw_fm = 1; print; next }
    in_fm && /^---\r?$/ { in_fm = 0; print; next }
    saw_fm == 1 && in_fm && done == 0 && /^status: / { print "status: superseded"; done = 1; next }
    saw_fm == 0 && done == 0 && /^status: / { print "status: superseded"; done = 1; next }
    { print }
  ' "$prev" >"$old_tmp"
  cat "$old_tmp" >"$prev"
  rm -f "$old_tmp"
fi

chmod 600 "$candidate"
printf '%s\n' "$candidate"
