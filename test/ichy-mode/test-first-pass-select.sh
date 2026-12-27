#!/usr/bin/env bash
# PdM が修正を既定の続きとして予告せず、spec / execute / review のモデルとエフォートを
# 初回レビューで must-fix が空になることを目指して選ぶ、という文書契約。
# 層: unit（SKILL.md と shared/hosts.md の固定文字列）。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-first-pass-select: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() {
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

lacks_text() {
  if grep -qF -- "$2" <<<"$1"; then
    fail "$3 still has: $2"
  fi
}

expect_drop_fails() {
  local label="$1" text="$2" needle="$3" rc bad
  bad="${text/"$needle"/}"
  [[ "$bad" != "$text" ]] || fail "fixture needle absent: $needle"
  set +e
  (
    has_text "$bad" "$needle" "$label"
  ) >/dev/null 2>&1
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label fixture without [$needle] should exit 1 (got ${rc})"
}

skill="skills/ichy-mode/SKILL.md"
hosts="shared/hosts.md"
mode="$(cat "$skill")"
hostdoc="$(cat "$hosts")"
seat="$(section "$skill" '## 席を外せる一言')"
models="$(section "$skill" '## モデルとホスト')"
steps="$(section "$skill" '## 手順')"
forbidden="$(section "$skill" '## やらないこと')"
pick="$(awk '
  $0 == "## 難易度で一覧から選ぶ" { f=1; next }
  f && /^## / { exit }
  f { print }
' "$hosts")"

[[ -n "$seat" ]] || fail "missing ## 席を外せる一言"
[[ -n "$models" ]] || fail "missing ## モデルとホスト"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$forbidden" ]] || fail "missing ## やらないこと"
[[ -n "$pick" ]] || fail "missing ## 難易度で一覧から選ぶ"

# AC-001: 修正を既定の続きとして予告しない
no_announce='この一文を含むユーザへの進行の発言では、修正が続くことを既定の続きとして予告しない。'
has_text "$seat" "$no_announce" '席を外せる一言'
has_text "$seat" 'ループは残す。must-fix が出たときの `fix` は、そのときに行う。' '席を外せる一言'
has_text "$forbidden" '修正が続くことを既定の続きとして予告すること。' 'やらないこと'
expect_drop_fails '席を外せる一言' "$seat" "$no_announce"

# AC-002: spec / execute / review は初回通過を目指して選ぶ
aim='`spec` / `execute` / `review` では、モデルとエフォートを、初回レビューで must-fix が空になることを目指して選ぶ。'
has_text "$models" "$aim" 'モデルとホスト'
has_text "$models" '判断は親が行い、順序表は作らない。' 'モデルとホスト'
has_text "$steps" '`spec` / `execute` / `review` では、この起動のモデルとエフォートを、初回レビューで must-fix が空になることを目指して選ぶ。' '手順'
has_text "$steps" '`spec` / 初回の `execute` / 初回の `review` は、初回レビューで must-fix が空になることを目指すので、軽いとみなして下げない。' '手順'
has_text "$forbidden" '`spec` / `execute` / `review` のモデルとエフォートを、初回レビューで must-fix が空になることを目指さずに選ぶこと。' 'やらないこと'
expect_drop_fails 'モデルとホスト' "$models" "$aim"

# AC-003: hosts.md も同じ目指しを書き、手順は SKILL.md に任せる
has_text "$pick" '`spec` / `execute` / `review` では、初回レビューで must-fix が空になることを目指して選ぶ。' 'hosts.md 選び方'
has_text "$pick" '`spec` / `execute` / `review` では、初回レビューで must-fix が空になることを目指して段を選ぶ。' 'hosts.md エフォート'
has_text "$pick" '判断の手順は ichy-mode の SKILL.md にある。' 'hosts.md'
expect_drop_fails 'hosts.md' "$pick" '`spec` / `execute` / `review` では、初回レビューで must-fix が空になることを目指して選ぶ。'

# AC-004: 席の意味と文言非固定は残し、引用の固定文は書かない
has_text "$seat" '意味は、これから先は対話が無く、席を外してよい、である。' '席を外せる一言'
has_text "$seat" '文言は固定しない。PdM がその場で1文にする。' '席を外せる一言'
lacks_text "$mode" 'できあがったら内容を確かめ、続けて実装 → レビュー → 修正へ進みます。' 'SKILL.md'
lacks_text "$hostdoc" 'できあがったら内容を確かめ、続けて実装 → レビュー → 修正へ進みます。' 'hosts.md'

# AC-006: 幅とループの既存規則は残る
has_text "$models" '`reviewer` と `techlead` が `same`〜`stronger`、`implementer` と `staff` が `weaker`〜`same`' 'モデルとホスト'
has_text "$steps" '次の周の `fix` を起動するのは、渡したレポートに対する `list-findings.sh --must-fix` が1行以上のときだけ。' '手順'
has_text "$steps" 'この起動の難易度で1件を選ぶ' '手順'
has_text "$steps" '判断が付かないときは開始時エフォート' '手順'

echo "test-first-pass-select: OK"
