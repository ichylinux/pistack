#!/usr/bin/env bash
# ichy-mode SKILL.md の短縮後の形。依頼種別、トークン数、行長、定型を機械判定する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-skill-shape: FAIL: $*" >&2
  exit 1
}

skill="skills/ichy-mode/SKILL.md"
[[ -f "$skill" ]] || fail "missing $skill"

section() { # <file> <heading>
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() { # <text> <needle> <where>
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

lacks_text() { # <text> <needle> <where>
  if grep -qF -- "$2" <<<"$1"; then
    fail "$3 still has: $2"
  fi
}

body="$(cat "$skill")"
kind="$(section "$skill" '## 依頼種別')"
steps="$(section "$skill" '## 手順')"
patterns="$(section "$skill" '## 標準パターン')"
resume="$(section "$skill" '## 未完了セッション')"
report="$(sed -n '/^## 報告フォーマット$/,$p' "$skill")"

[[ -n "$kind" ]] || fail "missing ## 依頼種別"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$patterns" ]] || fail "missing ## 標準パターン"
[[ -n "$resume" ]] || fail "missing ## 未完了セッション"
[[ -n "$report" ]] || fail "missing ## 報告フォーマット"

# AC-001: 依頼種別と残す見出し
origin_line="$(grep -nxF -- '## origin の取得' "$skill" | cut -d: -f1)"
snap_line="$(grep -nxF -- '## PdM 基準のスナップショット' "$skill" | cut -d: -f1)"
kind_line="$(grep -nxF -- '## 依頼種別' "$skill" | cut -d: -f1)"
choice_line="$(grep -nxF -- '## 選択肢の提示' "$skill" | cut -d: -f1)"
[[ -n "$origin_line" && -n "$snap_line" && -n "$kind_line" && -n "$choice_line" ]] ||
  fail "missing heading line numbers"
[[ "$origin_line" -lt "$snap_line" && "$snap_line" -lt "$kind_line" && "$kind_line" -lt "$choice_line" ]] ||
  fail "## 依頼種別 must sit after origin/snapshot and before 選択肢の提示"

for heading in \
  '## 原則' \
  '## ADR' \
  '## セッション完了のコミット' \
  '## Issue の番号' \
  '## モデルとホスト' \
  '## origin の取得' \
  '## PdM 基準のスナップショット' \
  '## 依頼種別' \
  '## 選択肢の提示' \
  '## 手順' \
  '## テストリソースのロック' \
  '## 実績の記録と統計' \
  '## セッショントーク' \
  '## フェーズへの分割' \
  '## 仕様の委譲' \
  '## 席を外せる一言' \
  '## 委譲の一言' \
  '## 未完了セッション' \
  '## 標準パターン' \
  '## 回帰の再 fix' \
  '## arena' \
  '## サブエージェントへのタスク文（テンプレート）' \
  '## 利用上限' \
  '## 接続の中断' \
  '## 失敗時' \
  '## やらないこと' \
  '## 報告フォーマット'
do
  grep -qxF -- "$heading" "$skill" || fail "missing heading: $heading"
done

for name in \
  '依頼なし' \
  '実装して' \
  '仕様だけ先に' \
  'レビューして' \
  'レビューして直して' \
  '指摘に対応して' \
  'セッション完了' \
  '解決済みを掃除して' \
  '振り返り' \
  'ADRにまとめる' \
  '続き' \
  '未コミットのレビュー'
do
  has_text "$kind" "$name" '依頼種別'
done

for keyword in \
  '新機能を作って' \
  '機能を作って' \
  '仕様を起こして' \
  'コードレビュー' \
  '設計レビュー' \
  'ドキュメントレビュー' \
  'レビュー対応' \
  '指摘に対応' \
  '指摘を直して' \
  'セッション完了まで進めて' \
  '解決済みのレビュー結果を削除' \
  'レビュー結果を掃除' \
  '古いレビューレポートを片付けて' \
  'レトロスペクティブ' \
  '学びを残して' \
  '決定を残して' \
  'ADRにして' \
  'ADRにまとめて' \
  '決定をドキュメントに'
do
  has_text "$kind" "$keyword" '依頼種別 keywords'
done

has_text "$kind" 'Issue の番号' '依頼種別 経路'
has_text "$kind" 'セッショントーク' '依頼種別 経路'
has_text "$kind" 'フェーズへの分割' '依頼種別 経路'
has_text "$kind" '仕様の委譲' '依頼種別 経路'
has_text "$kind" '標準パターン' '依頼種別 経路'
has_text "$kind" '席を外せる一言' '依頼種別 経路'
has_text "$kind" '委譲の一言' '依頼種別 経路'
has_text "$kind" 'サブエージェントへのタスク文' '依頼種別 経路'
has_text "$kind" 'モデルとホスト' '依頼種別 経路'
has_text "$kind" '回帰の再 fix' '依頼種別 経路'
has_text "$kind" 'arena' '依頼種別 経路'
has_text "$kind" 'セッション完了のコミット' '依頼種別 経路'
has_text "$kind" '未完了セッション' '依頼種別 経路'
has_text "$kind" '## 選択肢の提示' '依頼種別 経路'
has_text "$kind" '## ADR' '依頼種別 経路'
has_text "$kind" '利用上限と接続の中断' '依頼種別 経路'

# R-001: 続き 行は再開先の状態が要求する節を列挙する
cont_row="$(printf '%s\n' "$kind" | grep -F '| `続き` |' || true)"
[[ -n "$cont_row" ]] || fail "missing 続き row"
[[ "$(printf '%s\n' "$cont_row" | wc -l | tr -d ' ')" -eq 1 ]] || fail "続き row is not unique"
for needle in \
  '再開先の状態が要求する節' \
  'セッショントーク' \
  '標準パターン' \
  'サブエージェントへのタスク文' \
  'モデルとホスト' \
  '席を外せる一言' \
  '委譲の一言' \
  'フェーズへの分割' \
  'Issue の番号' \
  'セッション完了のコミット' \
  '仕様の委譲' \
  '回帰の再 fix' \
  'arena'
do
  has_text "$cont_row" "$needle" '続き 行'
done

# AC-002: 経路外の節を適用しない。分割して読み込みを減らす文は無い
has_text "$kind" '経路表に無い節の規則はその実行では適用しない' '依頼種別'
has_text "$kind" 'ホストが SKILL.md 全文を載せること自体は変えない' '依頼種別'
lacks_text "$body" '別ファイルへ分割' 'SKILL.md'
lacks_text "$body" '読み込みを減らす' 'SKILL.md'

# AC-003 / AC-004: o200k のトークン数と行長
python3 - "$skill" <<'PY' || fail "token or line-length check failed"
import sys
try:
    import tiktoken
except ImportError:
    sys.stderr.write("tiktoken is required\n")
    sys.exit(1)

path = sys.argv[1]
text = open(path, encoding="utf-8").read()
enc = tiktoken.get_encoding("o200k_base")
total = len(enc.encode(text))
if total >= 56029 or total > 45000:
    sys.stderr.write(f"token count {total} is not under 56029 and at most 45000\n")
    sys.exit(1)

over = []
for i, line in enumerate(text.splitlines(), 1):
    if line.startswith("description:"):
        continue
    n = len(enc.encode(line))
    if n > 220:
        over.append(f"{i}:{n}")
if over:
    sys.stderr.write("lines over 220 tokens: " + ", ".join(over) + "\n")
    sys.exit(1)
print(f"tokens={total}")
PY

# AC-005: 定型、依頼キーワード、報告見出し、description
want_desc='description: Act as the product manager for ichy-* work, the only entry point for ichy-* requests other than ichy-setup (ichy-setup stays a direct entry point; ichy-autonomous is internal, started only by ichy-durable). Take a user request, decompose it, run ichy-execute/ichy-review/ichy-fix/ichy-retrospective/ichy-cleanup as isolated subagents (one child process each), and report only the aggregated result. Use for every ichy-* request — implement a feature (実装して, 新機能を作って, 機能を作って, 仕様を起こして), spec only first (仕様だけ先に), review (レビューして, コードレビュー, 設計レビュー, ドキュメントレビュー), review and fix (レビューして直して, レビュー対応, 指摘に対応して, 指摘に対応, 指摘を直して), session completion (セッション完了まで進めて), clean up resolved sessions (解決済みを掃除して, 解決済みのレビュー結果を削除, レビュー結果を掃除, 古いレビューレポートを片付けて), retrospective (振り返り, レトロスペクティブ, 学びを残して, 決定を残して), ADR (ADRにまとめる, ADRにして, ADRにまとめて, 決定をドキュメントに), task memos, phases, and resuming unfinished sessions (タスクメモ, フェーズ, 未完了セッションの再開), or to run these steps without polluting the current context (PdMとして回して).'
got_desc="$(awk '/^description:/{print; exit}' "$skill")"
[[ "$got_desc" == "$want_desc" ]] || fail "description line changed"

has_text "$body" '番号で答えてください（自由記述も可）。' '定型'
has_text "$body" '依頼を文章で書いてください。' '定型'
for heading in \
  '## ichy-mode' \
  '- 依頼:' \
  '- 結果:' \
  '- コミット:' \
  '- 実行:' \
  '- モデル:' \
  '- レポート:' \
  '- 残:' \
  '- 他:' \
  '- 範囲外:' \
  '- 次:'
do
  has_text "$report" "$heading" '報告フォーマット'
done

# AC-006: 既存コマンドの stdout に寄せる
for cmd in \
  'request-menu.sh build --save' \
  'request-menu.sh resolve --answer' \
  '--from' \
  'pick-resume-session.sh' \
  'loop-next.sh' \
  'review-state.sh' \
  'latest-session-file.sh' \
  'session-scope.sh --slug' \
  'session-commit.sh' \
  'retro-slugs.sh --status created,appended' \
  'cleanup-reviews.sh' \
  'find-ask.sh'
do
  has_text "$body" "$cmd" 'FR-007 commands'
done
has_text "$resume" '再開の判定はこのコマンドだけが行う' '未完了セッション'
has_text "$steps" 'loop-next.sh' '手順'
has_text "$steps" '出口は `state=resolved` のときだけ' '手順'
has_text "$body" '`commit=<短いハッシュ>`' 'セッション完了のコミット'
has_text "$body" '1800' 'claim TTL'
has_text "$body" 'ICHY_CLAIM_TTL_SECONDS' 'claim TTL'
has_text "$body" '引用の有無やファイル名の一致だけでは決めない' 'out の判断'

# AC-007: ループ出口の正本は手順の5
has_text "$steps" 'ループ出口の `retro` を1回だけにし' '手順'
has_text "$steps" '件数は再確認しない' '手順'
has_text "$steps" '`レビューして` 単独、`仕様だけ先に`、`解決済みを掃除して` はループが無いので retro しない' '手順'
has_text "$patterns" 'ループ出口は手順の5に従う' '標準パターン'
has_text "$patterns" '手順の5に従う' '標準パターン'
lacks_text "$patterns" 'list-findings.sh --must-fix' '標準パターン'
has_text "$resume" '手順の5に従う' '未完了セッション'
lacks_text "$resume" 'ループ出口の `retro` を1回だけにし' '未完了セッション'

# R-001 / R-002: ASK と振り返り cleanup の絶対パス
gate="$(section "$skill" '## セッショントーク')"
task="$(section "$skill" '## サブエージェントへのタスク文（テンプレート）')"
[[ -n "$gate" ]] || fail "missing ## セッショントーク"
[[ -n "$task" ]] || fail "missing ## サブエージェントへのタスク文（テンプレート）"
has_text "$gate" '`<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス' 'セッショントーク'
has_text "$gate" 'プロジェクトルートで実行する。`ichy-ask` のディレクトリへ移動しない。' 'セッショントーク'
has_text "$gate" 'bash <ichy-ask-dir>/scripts/new-ask-file.sh' 'セッショントーク'
has_text "$gate" 'bash <ichy-ask-dir>/scripts/find-ask.sh' 'セッショントーク'
has_text "$gate" 'bash <ichy-ask-dir>/scripts/append-ask-answer.sh' 'セッショントーク'
has_text "$gate" 'bash <ichy-ask-dir>/scripts/finalize-ask.sh' 'セッショントーク'
has_text "$task" '`<ichy-retrospective-dir>` は `skills/ichy-retrospective` の絶対パス' 'タスク文'
has_text "$task" 'bash <ichy-retrospective-dir>/scripts/retro-slugs.sh --status created,appended' 'タスク文'
has_text "$steps" 'skills/ichy-fix/scripts/list-findings.sh <report> --open' '手順'

echo "test-skill-shape: OK"
