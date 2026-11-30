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

echo "test-docs-tmp-pistack: OK"
