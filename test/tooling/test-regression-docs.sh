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

# ichy-mode: 回帰の再 fix（1回だけ、強いモデルは任意、記録はファイル）
M=skills/ichy-mode/SKILL.md
expect_doc $M "## 回帰の再 fix" "ichy-mode has the re-fix section"
expect_doc $M "next=refix-regression" "ichy-mode acts on refix-regression"
expect_doc $M "fix-record.sh refix --report" "ichy-mode records the re-fix before it starts"
expect_doc $M "fix-record.sh fix --report" "ichy-mode records the model of each fix"
expect_doc $M "fix-record.sh show --latest" "ichy-mode reads the last fix model from the file"
expect_doc $M "PdM より強い要素も選んでよい" "the re-fix may pick a model above the PdM"
expect_doc $M "強いモデルを使うことは許可であって義務ではない" "the stronger model is optional"
expect_doc $M "同じモデルで直せる見込みがあれば、同じモデルで再 fix する" "the same model can fix the regression"
expect_doc $M "強いモデルが一覧に無いことだけを理由に止めない" "no stronger model in the list does not stop the re-fix"
expect_doc $M "通常は、手順の3の規則で一覧を \`implementer\` の幅で絞り" "the re-fix normally uses the implementer range"
expect_doc $M "直前の \`fix\` より強い方が直せると判断するときだけ、この1回に限り上限 \`same\` を使わず" "only a judged stronger model bypasses the range"
expect_doc $M "通常の幅では選ばない強いモデルを選ぶときに一覧の外か \`inherit\` を選ぶこと" "the stronger choice must stay inside the list"
expect_doc $M "強いモデルが一覧に無いことだけを理由に再 fix をやめること" "ichy-mode forbids stopping only for a missing stronger model"
expect_doc $M "通常の \`implementer\` の幅で選んだときは" "the re-fix usage-limit restart keeps the normal range"
expect_doc $M "強いモデルで行うと判断したときは" "the re-fix usage-limit restart excludes non-strong models"
expect_doc $M "refix --report <最新 REVIEW> --model <モデル>" "ichy-mode records the re-fix model value"
expect_doc $M "親のモデルが分からない（\`none\`）ときは \`-\` を渡す" "the re-fix records an unknown parent model"
expect_doc $M "\`今回の範囲\` は \`回帰の再 fix: " "ichy-mode names the regressions in the task"
expect_doc $M "前回の REVIEW の絶対パス" "the re-fix task names the previous REVIEW path"
expect_doc $M "条件を満たさないときと同じに扱う" "a failed re-fix record is treated as unmet conditions"
expect_doc $M "loop-next.sh --request resume" "a resume decides the re-fix from the files"
expect_doc $M "または回帰の再 fix を行ってループに入ったあと" "a resume that ran the re-fix owns the loop"
expect_doc $M "1ループにつき1回" "the re-fix is once per loop"
expect_doc $M "--start <loop-next.sh に渡した --start>" "the record uses the start of the loop"
expect_doc skills/ichy-fix/SKILL.md "\`回帰の再 fix: <ID>, ...\` があるときだけ" "ichy-fix fixes a regression only when the task names it"
expect_doc skills/ichy-fix/SKILL.md "\`- 状態: regression\` を \`fixed\` に変えてよい" "ichy-fix may close a named regression"
expect_doc skills/ichy-review/SKILL.md "前回レポートで回帰だった指摘" "ichy-review keeps a leftover regression a regression"
expect_doc shared/hosts.md "回帰の再 fix との関係" "hosts.md covers the re-fix"
expect_doc shared/hosts.md "モデルは通常どおり一覧を \`implementer\` の幅で絞って選ぶ" "hosts.md re-fix normally uses the implementer range"
expect_doc shared/hosts.md "強いモデルが一覧に無いことだけを理由に止めない" "hosts.md does not stop for a missing stronger model"
expect_doc shared/hosts.md "強いモデルを使った方が直せると判断するときだけ、\`implementer\` の幅に絞らずに一覧から強い要素を選ぶ" "hosts.md only bypasses the range for a judged stronger model"
expect_doc shared/hosts.md "回帰の再 fix のどちらでも、親のモデルも分からなければ \`-\`" "hosts.md defines the unknown record value for the re-fix"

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
