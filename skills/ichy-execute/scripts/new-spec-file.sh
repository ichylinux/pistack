#!/usr/bin/env bash
# Create an empty SPEC file with a deterministic name and print its path.
#
#   new-spec-file.sh "<spec title>" [--dir <dir>] [--no-touch-old]
#
# Naming: <YYYY-MM-DD>-<slug>.md. A second spec with the same title on the
# same day gets -002, -003, ... Its frontmatter records `number` and
# `supersedes` (the previous file), and the previous file's `status` becomes
# `superseded` unless --no-touch-old is given.
# Location, in order:
#   1. --dir <dir>
#   2. $SPEC_DIR
#   3. <cwd>/docs/specs if it exists
#   4. <cwd>/specs if it exists
#   5. <cwd>/docs/specs (created)
# Run it from the project root; do not cd into the skill directory.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Create an empty SPEC file with a deterministic name and print its path.

  new-spec-file.sh "<spec title>" [--dir <dir>] [--no-touch-old]

Naming: <YYYY-MM-DD>-<slug>.md. A second spec with the same title on the same
day gets -002, -003, ... and records the replaced file in `supersedes`.
Location, in order:
  1. --dir <dir>
  2. $SPEC_DIR
  3. <cwd>/docs/specs if it exists
  4. <cwd>/specs if it exists
  5. <cwd>/docs/specs (created)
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
  if [[ -d "$PWD/docs/specs" ]]; then
    dir="$PWD/docs/specs"
  elif [[ -d "$PWD/specs" ]]; then
    dir="$PWD/specs"
  else
    dir="$PWD/docs/specs"
  fi
fi
mkdir -p "$dir"
dir="$(cd "$dir" && pwd)"

date_str="$(date +%Y-%m-%d)"

slug="$(
  printf '%s' "$title" |
    tr '[:upper:]' '[:lower:]' |
    tr -s '[:space:]' '-' |
    sed -e 's#[/\\:*?"<>|]#-#g' -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//'
)"
slug="${slug:0:20}"
[[ -n "$slug" ]] || slug="spec"

# YAML double-quoted scalar: fold line breaks/tabs to spaces, escape \ and ".
yaml_escape() {
  printf '%s' "$1" | tr '\n\r\t' '   ' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

# Headings and the changelog stay on one line even for an accidental newline.
display_title="$(printf '%s' "$title" | tr '\n\r\t' '   ')"

base="$dir/$date_str-$slug.md"
rev=1
prev=""
candidate="$base"
if [[ -e "$base" ]]; then
  rev=2
  prev="$base"
  while :; do
    printf -v suffix '%03d' "$rev"
    next="$dir/$date_str-$slug-$suffix.md"
    [[ -e "$next" ]] || break
    prev="$next"
    rev=$((rev + 1))
  done
  candidate="$next"
fi
printf -v rev_str '%03d' "$rev"

if [[ -n "$prev" ]]; then
  supersedes="[\"${prev##*/}\"]"
  change_note="改版（${prev##*/} を置換）"
else
  supersedes="[]"
  change_note="初版"
fi

owner="${SPEC_OWNER:-${PI_AGENT_NAME:-agent}}"

cat >"$candidate" <<EOF
---
title: "$(yaml_escape "$title")"
slug: $slug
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
| $date_str | $rev_str | $change_note |
EOF

if [[ -n "$prev" && "$touch_old" -eq 1 ]]; then
  old_tmp="$prev.ichy-tmp.$$"
  awk '
    BEGIN { done = 0 }
    done == 0 && /^status: / { print "status: superseded"; done = 1; next }
    { print }
  ' "$prev" >"$old_tmp"
  cat "$old_tmp" >"$prev"
  rm -f "$old_tmp"
fi

printf '%s\n' "$candidate"
