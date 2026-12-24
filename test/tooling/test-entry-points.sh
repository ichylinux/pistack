#!/usr/bin/env bash
# ichy-mode が ichy-setup を除く ichy-* スキルの唯一の入口であること（SKILL.md / README）を検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-entry-points: FAIL: $*" >&2
  exit 1
}

desc_of() { # <skill>
  awk '/^description: / { sub(/^description: /, ""); print; exit }' "$ROOT/skills/$1/SKILL.md"
}

has() { # <file> <needle> <message>
  grep -qF -- "$2" "$ROOT/$1" || fail "$3 ($2)"
}

lacks() { # <file> <needle> <message>
  if grep -qF -- "$2" "$ROOT/$1"; then
    fail "$3 ($2)"
  fi
}

ask_only_triggers=('質問して' '聞き出して' 'インタビューして' '要件を確認したい')
worker_triggers=(
  'ADRにして' 'ADRにまとめて' '決定をドキュメントに'
  '解決済みのレビュー結果を削除' 'レビュー結果を掃除' '古いレビューレポートを片付けて'
  '実装して' '機能を作って' '仕様を起こして'
  'レビュー対応' '指摘に対応' '指摘を直して'
  '振り返り' 'レトロスペクティブ' '学びを残して' '決定を残して'
  'レビューして' 'コードレビュー' '設計レビュー' 'ドキュメントレビュー'
)
# ワーカーから移した語ではなく、もともと ichy-mode にあった語
mode_triggers=('新機能を作って' 'セッション完了まで進めて' 'PdMとして回して')

mode_desc="$(desc_of ichy-mode)"
for word in 'only entry point' 'ichy-setup' '実装して' '仕様だけ先に' 'レビューして' 'レビューして直して' '指摘に対応して' 'セッション完了' '解決済みを掃除して' '振り返り' 'ADRにまとめる' 'タスクメモ' 'フェーズ' '未完了セッション' "${worker_triggers[@]}" "${mode_triggers[@]}"; do
  case "$mode_desc" in
    *"$word"*) ;;
    *) fail "ichy-mode description lacks: $word" ;;
  esac
done

for skill in ichy-adr ichy-ask ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review; do
  desc="$(desc_of "$skill")"
  case "$desc" in
    *'Use when'* | *'Use before'* | *'Use after'* | *'Use for'* | *'Use to'* | *'Use if'* | *'or when asked'*) fail "$skill description still has a direct-invocation trigger" ;;
  esac
  for word in "${worker_triggers[@]}" "${ask_only_triggers[@]}"; do
    case "$desc" in
      *"$word"*) fail "$skill description still has a direct-invocation trigger word: $word" ;;
    esac
  done
  case "$desc" in
    *'not a direct entry point'*) ;;
    *) fail "$skill description must say it is not a direct entry point" ;;
  esac
done

ask_desc="$(desc_of ichy-ask)"
case "$ask_desc" in
  *'inline in ichy-mode'*) ;;
  *) fail "ichy-ask description must say the PdM runs it inline in ichy-mode" ;;
esac
case "$ask_desc" in
  *'does not accept standalone question requests'*) ;;
  *) fail "ichy-ask description must reject standalone question requests" ;;
esac

for skill in ichy-adr ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review; do
  has "skills/$skill/SKILL.md" '直接実行の入口ではない' "$skill body must say it is not a direct entry point"
done
has skills/ichy-ask/SKILL.md '単独実行の入口ではない' 'ichy-ask body must say it is not a standalone entry point'
has skills/ichy-ask/SKILL.md '単独の質問依頼は受け付けない' 'ichy-ask body must reject standalone question requests'
has skills/ichy-mode/SKILL.md '唯一の入口' 'ichy-mode body must state it is the only entry point'
lacks skills/ichy-mode/SKILL.md 'ユーザが直接 RETRO を ADR へまとめるとき' 'ichy-mode must not permit direct ichy-adr entry'

readme_section() { # <readme> <heading-regex>
  awk -v re="$2" '
    $0 ~ re { f = 1; next }
    /^## / && f { exit }
    f { print }
  ' "$ROOT/$1"
}

check_readme() { # <readme> <heading-regex> <lang>
  local file="$1" re="$2" lang="$3" section
  section="$(readme_section "$file" "$re")"
  case "$section" in
    *'ichy-autonomous'*'ichy-mode'*'ichy-setup'*) ;;
    *) fail "$file skill list must name ichy-autonomous, ichy-mode, and ichy-setup as the entry points" ;;
  esac
  if [[ "$lang" == ja ]]; then
    case "$section" in
      *'直接の入口は `ichy-autonomous`、`ichy-mode`、`ichy-setup` である'*) ;;
      *) fail "$file skill list must state the direct entry points" ;;
    esac
    case "$section" in
      *'配布リンクされるのは `ichy-autonomous`、`ichy-mode`、`ichy-setup` の3つだけ'*) ;;
      *) fail "$file skill list must say only ichy-autonomous, ichy-mode, and ichy-setup are distributed" ;;
    esac
    case "$section" in
      *'内部スキル7つは3ホストともリンクされずスラッシュ候補に出ない'*) ;;
      *) fail "$file skill list must say internal skills are not linked or slash candidates" ;;
    esac
  else
    case "$section" in
      *'The direct entry points are `ichy-autonomous`, `ichy-mode`, and `ichy-setup`'*) ;;
      *) fail "$file skill list must state the direct entry points" ;;
    esac
    case "$section" in
      *'Only `ichy-autonomous`, `ichy-mode`, and `ichy-setup` are distributed as links'*) ;;
      *) fail "$file skill list must say only ichy-autonomous, ichy-mode, and ichy-setup are distributed" ;;
    esac
    case "$section" in
      *'seven internal skills'*'slash candidates'*) ;;
      *) fail "$file skill list must say internal skills are not linked or slash candidates" ;;
    esac
  fi
  local skill
  for skill in ichy-adr ichy-ask ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review; do
    if grep -qF -- "### $skill" <<<"$section"; then
      local body
      body="$(awk -v target="### $skill" '
        $0 == target { f = 1; next }
        /^### / && f { exit }
        f { print }
      ' <<<"$section")"
      if grep -qE '(^|[[:space:]`])/(skill[:-])?'"$skill"'([^a-z-]|$)' <<<"$body"; then
        fail "$file $skill entry still has an invocation hint"
      fi
    else
      fail "$file is missing the $skill entry"
    fi
  done
  for skill in ichy-autonomous ichy-mode ichy-setup; do
    case "$file:$lang:$skill" in
      README.md:ja:ichy-autonomous) want='/skill:ichy-autonomous' ;;
      README.md:ja:ichy-mode) want='/skill:ichy-mode' ;;
      README.md:ja:ichy-setup) want='/skill:ichy-setup' ;;
      README.en.md:en:ichy-autonomous) want='/skill:ichy-autonomous' ;;
      README.en.md:en:ichy-mode) want='/skill:ichy-mode' ;;
      README.en.md:en:ichy-setup) want='/skill:ichy-setup' ;;
    esac
    body="$(awk -v target="### $skill" '
      $0 == target { f = 1; next }
      /^### / && f { exit }
      f { print }
    ' <<<"$section")"
    grep -qF -- "$want" <<<"$body" || fail "$file $skill entry should keep $want"
  done
}

check_readme README.md '^## スキル一覧$' ja
check_readme README.en.md '^## Skills$' en

check_setup() { # <readme> <heading-regex> <lang>
  local file="$1" re="$2" lang="$3" section
  section="$(readme_section "$file" "$re")"
  [[ -n "$section" ]] || fail "$file setup section is missing"
  if [[ "$lang" == ja ]]; then
    local needle
    for needle in \
      '`ichy-autonomous`、`ichy-mode`、`ichy-setup` の3つだけ' \
      '内部スキル7つ' \
      'リンクされず' \
      'スラッシュ候補に出ない' \
      '古い内部スキルのリンク' \
      './scripts/link.sh' \
      '--unlink' \
      'skills/<name>/SKILL.md'; do
      grep -qF -- "$needle" <<<"$section" || fail "$file setup must mention: $needle"
    done
  else
    local needle
    for needle in \
      'Only `ichy-autonomous`, `ichy-mode`, and `ichy-setup` are distributed as links' \
      'seven internal skills' \
      'not linked' \
      'slash candidates' \
      'Old internal skill links' \
      './scripts/link.sh' \
      '--unlink' \
      'skills/<name>/SKILL.md'; do
      grep -qF -- "$needle" <<<"$section" || fail "$file setup must mention: $needle"
    done
  fi
}

check_setup README.md '^## セットアップ$' ja
check_setup README.en.md '^## Setup$' en

echo "test-entry-points: OK"
