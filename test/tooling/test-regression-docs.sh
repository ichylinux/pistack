#!/usr/bin/env bash
# 回帰（regression）の打ち切り規則が各スキル文書に書かれていることを確認する（文書契約）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-regression-docs: FAIL: $*" >&2
  exit 1
}

# <relative path> <fixed string> <message>
expect_doc() {
  grep -qF -- "$2" "$ROOT/$1" || fail "$1 lacks: $3 ($2)"
}

# ichy-mode: 原因ベースの打ち切りと、retro / cleanup を止める条件
expect_doc skills/ichy-mode/SKILL.md "回帰の打ち切り（原因ベース）" "ichy-mode names the cause-based stop"
expect_doc skills/ichy-mode/SKILL.md "list-findings.sh <report> --regression" "ichy-mode checks --regression after a review"
expect_doc skills/ichy-mode/SKILL.md "が空で、かつ \`--regression\` も空で抜けたときだけ" "ichy-mode gates retro on both counts"
expect_doc skills/ichy-mode/SKILL.md "regression で止まるとき" "ichy-mode keeps retro and cleanup off on a regression stop"
expect_doc skills/ichy-mode/SKILL.md "そこで周を止める" "ichy-mode stops the cycle at the regression"

# ichy-review: 分類と状態
expect_doc skills/ichy-review/SKILL.md "回帰（fix 由来）" "ichy-review defines the fix-derived class"
expect_doc skills/ichy-review/SKILL.md "新規（fix と無関係）" "ichy-review defines the new class"
expect_doc skills/ichy-review/SKILL.md "- 状態: regression" "ichy-review writes the regression state"
expect_doc skills/ichy-review/SKILL.md "- 分類:" "ichy-review writes the classification line"

# ichy-fix: 対象外と --regression
expect_doc skills/ichy-fix/SKILL.md "--regression" "ichy-fix documents --regression"
expect_doc skills/ichy-fix/SKILL.md "| regression |" "ichy-fix has a regression state row"

# ichy-cleanup / ichy-retrospective: 未解決として扱う
expect_doc skills/ichy-cleanup/SKILL.md "\`question\` と \`regression\` は重要度に関係なく未解決" "ichy-cleanup treats regression as unresolved"
expect_doc skills/ichy-retrospective/SKILL.md "または \`regression\`） | 対象外" "ichy-retrospective excludes a regression session"
expect_doc skills/ichy-retrospective/scripts/list-retro-targets.sh "a regression (fix 由来の回帰)" "list-retro-targets names the regression exclusion"

# shared/hosts.md: ホストごとの一覧1本
expect_doc shared/hosts.md "\`[pi]\` の \`pool\`" "hosts.md documents the one list per host"

echo "test-regression-docs: OK"
