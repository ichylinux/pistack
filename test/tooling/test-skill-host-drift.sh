#!/usr/bin/env bash
# SKILL.md / agents/*.md にホスト差分が戻っていないこと（drift）と、HOSTS.md を参照していることのテスト。
# 検査器は fixture に対しても実行し、違反を検出できること（テスト自体が動くこと）を確かめる。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-skill-host-drift: FAIL: $*" >&2
  exit 1
}

# 禁止語。FR-003 の列挙に加え、ホスト名・ホスト固有のツール/API/env/フィールド/呼び出し記法を広く拾う。
# /ichy- は `skills/ichy-...` のようなパスと誤認しないよう、行頭か空白・バッククォートの直後だけを見る。
FORBIDDEN='(\bpi\b|\bcursor\b|\bclaude\b|\bCursor\b|\bClaude\b|\bTask\b|dispatch\.sh|cursor_model|claude_model|/skill:|(^|[[:space:]`])/ichy-[a-z]|run_in_background|subagent_type|ICHY_MODE_CURSOR_MODEL|ICHY_MODE_CLAUDE_MODEL|--cursor-model|--claude-model|--host|\[cursor\]|\[claude\]|ICHY_SETUP_HOST|PI_CODING_AGENT|PI_SESSION_ID|PI_MODEL|CLAUDECODE|TERM_PROGRAM|CURSOR_TRACE_ID|CURSOR_AGENT|CURSOR_SESSION_ID)'

# 例外1: HOSTS.md を指す1行。参照の動詞より後に行が続く場合は例外にしない
#（`HOSTS.md` を見る。Cursor ... のような同一行バイパスを防ぐ）。
ALLOWED_REF='^[[:space:]]*(-[[:space:]]+)?.*HOSTS\.md[^。]*(先に読む|を見る|に従う|が正|参照)[[:space:]]*。?[[:space:]]*$'
# 例外2: コマンド例。ichy-models.sh のサブコマンド行だけを許可する。
ALLOWED_CMD='^[[:space:]]*(-[[:space:]]+)?bash[[:space:]].*ichy-models\.sh[[:space:]]+(show|path|get|set|unset|launch|validate)([[:space:]]|$)'
# 例外3: スクリプトのオプション表。先頭セルがバッククォートで始まる CLI 契約の行だけを許可する。
#（コマンドセルにはホスト固有のフラグが入るため、2列目以降の説明文だけを禁止語で検査する。）
allowed_cli_row() { # <line>
  local line="$1" rest marker='` |'
  printf '%s\n' "$line" | grep -qE '^[|][[:space:]]*`(show|path|get|set|unset|launch|validate)([[:space:]]|`)' || return 1
  rest="${line##*$marker}"
  printf '%s\n' "$rest" | grep -qE "$FORBIDDEN" && return 1
  return 0
}

check_file() { # <file>
  local file="$1" hits="" line n=0
  while IFS= read -r line; do
    n=$((n + 1))
    printf '%s\n' "$line" | grep -qE "$FORBIDDEN" || continue
    printf '%s\n' "$line" | grep -qE "$ALLOWED_REF" && continue
    printf '%s\n' "$line" | grep -qE "$ALLOWED_CMD" && continue
    allowed_cli_row "$line" && continue
    hits="${hits}${n}:${line}
"
  done <"$file"
  if [[ -n "$hits" ]]; then
    printf '%s' "$hits" >&2
    return 1
  fi
  return 0
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 検査器が違反を検出できる（fixture は FAIL する）
printf '## ホスト\n\n- Task の subagent_type は ichy-review\n' >"$tmp/drift.md"
if check_file "$tmp/drift.md" 2>/dev/null; then
  fail "checker did not reject a SKILL.md that reintroduced subagent_type"
fi
# 同一行に HOSTS.md と禁止トークンがあっても検出する（行単位の除外をしない）
printf '## ホスト\n\n- `HOSTS.md` を見る。subagent_type は ichy-review\n' >"$tmp/same-line.md"
if check_file "$tmp/same-line.md" 2>/dev/null; then
  fail "checker allowed a forbidden token on the same line as HOSTS.md"
fi
printf '## ホスト\n\n- 差分は `HOSTS.md` を見る\n' >"$tmp/clean.md"
check_file "$tmp/clean.md" || fail "checker rejected a clean SKILL.md"
# FR-003 の8トークン以外のホスト差分も検出する
printf '## ホスト\n\n- `--cursor-model` で slug を設定する\n' >"$tmp/outside-fr003.md"
if check_file "$tmp/outside-fr003.md" 2>/dev/null; then
  fail "checker did not reject a host-specific token outside FR-003"
fi
# CLI 契約の行だけは明示的に許可する
printf '   bash <skill-dir>/scripts/ichy-models.sh set <role> --cursor-model "<slug>"\n' >"$tmp/cli.md"
check_file "$tmp/cli.md" || fail "checker rejected the ichy-setup CLI contract"
# HOSTS.md 参照行にホスト散文を続ける同一行バイパスは FAIL する（R-002）
printf '## ホスト\n\n- `HOSTS.md` を見る。Cursor と Claude Code は次を実行する。Task から効く。\n' >"$tmp/ref-prose.md"
if check_file "$tmp/ref-prose.md" 2>/dev/null; then
  fail "checker allowed host prose after a HOSTS.md reference"
fi
# HOSTS.md を指さないホスト散文も FAIL する
printf '## ホスト\n\n- Cursor と Claude Code のモデル slug は次の Task から効く\n' >"$tmp/host-prose.md"
if check_file "$tmp/host-prose.md" 2>/dev/null; then
  fail "checker allowed host-specific prose without a forbidden token from the old list"
fi
# CLI 表でも説明文にホスト散文を戻したら FAIL する
printf '| `show [--host H]` | Cursor と Claude Code を表示 |\n' >"$tmp/row-prose.md"
if check_file "$tmp/row-prose.md" 2>/dev/null; then
  fail "checker allowed host prose in a CLI table description"
fi

count=0
for skill_md in "$ROOT"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || fail "no skills found"
  rel="${skill_md#"$ROOT"/}"
  check_file "$skill_md" || fail "$rel reintroduced host-specific tokens (move them to HOSTS.md)"
  grep -q 'HOSTS\.md' "$skill_md" || fail "$rel must reference HOSTS.md"
  count=$((count + 1))
done
[[ "$count" -eq 9 ]] || fail "expected 9 SKILL.md files, found $count"

# ワーカー定義も同じ検査にかける（ホスト固有の道具名を共有ファイルへ戻さない）
agent_count=0
for agent in "$ROOT"/agents/*.md; do
  [[ -e "$agent" ]] || fail "no worker agents found"
  rel="${agent#"$ROOT"/}"
  check_file "$agent" || fail "$rel reintroduced host-specific tokens (move them to HOSTS.md)"
  grep -q 'HOSTS\.md' "$agent" || fail "$rel must reference HOSTS.md"
  agent_count=$((agent_count + 1))
done
[[ "$agent_count" -gt 0 ]] || fail "no worker agents found"

# AC-007: 判定順は HOSTS.md にあり、ichy-mode がその節を参照する
grep -q '## ホスト判定' "$ROOT/shared/hosts.md" || fail "shared/hosts.md lacks the host detection section"
grep -q 'ホスト判定' "$ROOT/skills/ichy-mode/SKILL.md" || fail "ichy-mode/SKILL.md must reference the host detection rule"
grep -q 'HOSTS\.md' "$ROOT/skills/ichy-mode/SKILL.md" || fail "ichy-mode/SKILL.md must reference HOSTS.md"

echo "test-skill-host-drift: OK"
