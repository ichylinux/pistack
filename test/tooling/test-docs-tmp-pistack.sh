#!/usr/bin/env bash
# レポートの保存先・探索先が README と各 SKILL.md で揃っていることの契約テスト
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-docs-tmp-pistack: FAIL: $*" >&2
  exit 1
}

has() { # <file> <needle>
  grep -qF -- "$2" "$1" || fail "$1 should mention: $2"
}

lacks() { # <file> <needle>
  if grep -qF -- "$2" "$1"; then
    fail "$1 still has the old wording: $2"
  fi
}

for skill in ichy-review ichy-fix ichy-cleanup ichy-mode; do
  has "skills/$skill/SKILL.md" 'tmp/pistack'
done
has README.md 'tmp/pistack'

lacks README.md 'レポート保存先: 実行ディレクトリに `tmp/` があれば `tmp/`、なければ `/tmp/`'
lacks README.md '既定の対象: カレントの `tmp/`（無ければ `/tmp/`）で最新の'
lacks README.md 'カレントの `tmp/` 配下のみ（`tmp/` が無いときだけ `/tmp/`）'
lacks README.md '子のレポートはそのディレクトリの `tmp/` に出る'
lacks README.md '両方から数える'
lacks README.md '両方を1つの集合として'
lacks skills/ichy-review/SKILL.md '両方から数える'
lacks skills/ichy-review/SKILL.md '旧レポートはそのまま読める'
lacks skills/ichy-fix/SKILL.md 'と `tmp/`（旧）の両方を非再帰で探索'
lacks skills/ichy-cleanup/SKILL.md '両方をまたぐ'

lacks skills/ichy-review/SKILL.md '保存先はカレントの `tmp/` があればそこ、なければ `/tmp/`'
lacks skills/ichy-review/SKILL.md 'レポートは `tmp/` 配下に置く。'
lacks skills/ichy-fix/SKILL.md 'レポートは `tmp/` 配下のまま。'
lacks skills/ichy-cleanup/SKILL.md 'レポートはカレントの `tmp/` 配下のみ'
lacks skills/ichy-mode/SKILL.md '子のレポートはそのディレクトリの `tmp/` に出る'

# レポート名は YYYY-MM-DD-<slug>-<NNN>-REVIEW.md（REVIEW は末尾）
has README.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has README.md '*-REVIEW.md'
has skills/ichy-review/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-fix/SKILL.md '*-REVIEW.md'
has skills/ichy-cleanup/SKILL.md 'YYYY-MM-DD-<slug>-<NNN>-REVIEW.md'
has skills/ichy-mode/SKILL.md '*-REVIEW.md'

# 旧形式は「探索されない・移行にはリネームが必要」と明記する（後方互換なし）。
# 旧形式名を移行手順として説明に含めるのは許可する（現行のファイル名として案内しない）。
for doc in README.md skills/ichy-review/SKILL.md; do
  has "$doc" '旧形式'
  has "$doc" 'リネーム'
done
lacks README.md 'ファイル名: `YYYY-MM-DD-REVIEW-'

# スクリプトは旧形式の glob を探索に使わない（旧形式の検出・ヒント表示は許可）
for script in \
  skills/ichy-review/scripts/new-review-file.sh \
  skills/ichy-fix/scripts/list-findings.sh \
  skills/ichy-cleanup/scripts/cleanup-reviews.sh; do
  has "$script" '*-REVIEW.md'
  if grep -nE '(for [A-Za-z_]+ in|files=\()[^#]*-REVIEW-\*\.md' "$script" >/dev/null; then
    fail "$script scans legacy report globs"
  fi
done

# 明示パスも新形式名が必要（cleanup は検証する。list-findings は読み取り専用で非対称）— R-012
has skills/ichy-cleanup/SKILL.md '明示パス'
has skills/ichy-cleanup/SKILL.md 'not a report name'
has README.md 'not a report name'
lacks skills/ichy-cleanup/SKILL.md '明示パスを渡したときを除く'

echo "test-docs-tmp-pistack: OK"
