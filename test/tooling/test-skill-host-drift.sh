#!/usr/bin/env bash
# SKILL.md / agents/*.md にホスト差分が戻っていないこと（drift）と、HOSTS.md を参照していることのテスト。
# 検査器は fixture に対しても実行し、違反を検出できること（テスト自体が動くこと）を確かめる。
set -euo pipefail

# 日本語に接する \b の判定はロケールで変わる。どの環境でも同じ結果にする。
export LC_ALL=C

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
# 「。」を含まないことは文字列の比較で調べる。正規表現の [^。] は C ロケールでバイト単位になる。
allowed_ref() { # <line>
  local line="$1" rest
  [[ "$line" == *HOSTS.md* ]] || return 1
  rest="${line##*HOSTS.md}"
  rest="${rest%"${rest##*[![:space:]]}"}"
  rest="${rest%。}"
  rest="${rest%"${rest##*[![:space:]]}"}"
  case "$rest" in
    *。*) return 1 ;;
    *先に読む | *を見る | *に従う | *が正 | *参照) return 0 ;;
  esac
  return 1
}
# 例外2: コマンド例。ichy-models.sh のサブコマンド行だけを許可する。
ALLOWED_CMD='^[[:space:]]*(-[[:space:]]+)?bash[[:space:]].*ichy-models\.sh[[:space:]]+(show|path|get|set|unset|launch|validate)([[:space:]]|$)'
# 例外3: スクリプトのオプション表。先頭セルがバッククォートで始まる CLI 契約の行だけを許可する。
#（コマンドセルにはホスト固有のフラグが入るため、2列目以降の説明文だけを禁止語で検査する。）
allowed_cli_row() { # <line>
  local line="$1" rest marker='` |'
  grep -qE '^[|][[:space:]]*`(show|path|get|set|unset|launch|validate)([[:space:]]|`)' <<<"$line" || return 1
  rest="${line##*$marker}"
  grep -qE "$FORBIDDEN" <<<"$rest" && return 1
  return 0
}

check_file() { # <file>
  local file="$1" hits="" line n=0
  while IFS= read -r line; do
    n=$((n + 1))
    grep -qE "$FORBIDDEN" <<<"$line" || continue
    allowed_ref "$line" && continue
    grep -qE "$ALLOWED_CMD" <<<"$line" && continue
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
# 禁止語のある HOSTS.md 参照行は、文末が参照の動詞なら許可する（「。」の有無と行末の空白は問わない）
printf '%s\n' \
  'ホスト差分（Task のパラメータ、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。' \
  '- Task の差分は `HOSTS.md` を見る' \
  '- Task の差分は `HOSTS.md` の「サブエージェントの起動方法」に従う。  ' >"$tmp/ref-ok.md"
check_file "$tmp/ref-ok.md" || fail "checker rejected a line that only points to HOSTS.md"
# 日本語が直後に続く禁止語も検出する
printf 'Cursorの設定を変える\n' >"$tmp/adjacent.md"
if check_file "$tmp/adjacent.md" 2>/dev/null; then
  fail "checker missed a host name followed by Japanese text"
fi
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
[[ "$count" -eq 10 ]] || fail "expected 10 SKILL.md files, found $count"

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
