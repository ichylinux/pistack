#!/usr/bin/env bash
# shared/hosts.md（ハーネス差分の正本）と、各スキルの HOSTS.md symlink の契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
DOC="$ROOT/shared/hosts.md"
MODELS="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"

fail() {
  echo "test-hosts-doc: FAIL: $*" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

[[ -f "$DOC" ]] || fail "missing shared/hosts.md"

need() { # <needle> <label>
  grep -qF -- "$1" "$DOC" || fail "shared/hosts.md is missing $2: $1"
}

need 'pi' 'the pi host'
need 'cursor' 'the cursor host'
need 'claude' 'the claude host'
need 'subagent_type' 'the Task subagent type'
need 'run_in_background' 'the background flag'
need '`model`' 'the per-task model'
need 'CLAUDECODE' 'the claude host env'
need 'ICHY_MODE_CURSOR_MODEL' 'the cursor model env'
need 'ICHY_MODE_CLAUDE_MODEL' 'the claude model env'
need 'cursor_pool' 'the cursor model list field'
need 'claude_pool' 'the claude model list field'
need '~/.claude/skills' 'the claude skills directory'
need '~/.claude/agents' 'the old claude agent links'
need '~/.cursor/agents' 'the old cursor agent links'
need '~/.agents/skills' 'the pi skills directory'
need '~/.cursor/skills' 'the cursor skills directory'
need '逐次' 'the sequential default'
need '/skill-' 'the claude invocation'
need 'dispatch.sh' 'the pi child spawn'
need '同じ skill と label と role を状態ファイルへ書く' 'the title state write includes role'
need '1行目が skill、2行目が label、3行目が期限（epoch 秒。`--timeout` + 60秒）、4行目が role' 'the four title state lines'
need '`bin/ichy-durable` は、4行目の role が `spec` なら skill が `ichy-execute` でも工程を `spec` にする' 'durable distinguishes the spec stage from role'
if grep -qF -- '3行目が期限（epoch 秒。`--timeout` + 60秒）。書けないときは' "$DOC"; then
  fail "shared/hosts.md must not stop the title state description at the third line"
fi
need 'Agent' 'the claude child tool'
need 'サブエージェントのツール集合' 'the child tool set row'
need '--tools' 'the pi child tool policy'
need '`ichy-mode`、`ichy-setup` の2つだけ' 'the limited skill distribution'
need '内部スキル8つ' 'the internal skills that are not distributed'
need 'スラッシュ候補に出ない' 'the slash candidate exclusion'
need 'would unlink <path>' 'the dry-run prediction for old links'
need 'リポジトリの `skills/<name>/SKILL.md` または `SKILL.en.md` の絶対パスを読む' 'children reading repository SKILL.md or SKILL.en.md by absolute path'
need '## 夜間実行' 'the unattended execution section'
need 'ICHY_USAGE_LIMIT_LOG' 'the usage-limit log env contract'
night="$(awk '/^## 夜間実行/ { f = 1; next } f && /^## / { exit } f { print }' "$DOC")"
for needle in 'ichy-durable-parked:' 'Keychain' '--payg-after' 'summary.txt'; do
  grep -qF -- "$needle" <<<"$night" || fail "the unattended execution section is missing: $needle"
done
for readme in README.md README.en.md; do
  for needle in '--on-question' '--payg-after' 'summary.txt' 'exit 8'; do
    grep -qF -- "$needle" "$ROOT/$readme" || fail "$readme is missing: $needle"
  done
done
# ネスト禁止の経緯は理由と出典を持ち、セッションのローカル ID（Q-### / R-###）を持たない
history="$(grep -F -- '- 経緯:' "$DOC" | grep -F 'disallowedTools: Agent' || true)"
[[ -n "$history" ]] || fail "shared/hosts.md is missing the nesting-guard history"
[[ "$history" == *'Cursor のパーサ都合'* ]] || fail "the nesting-guard history must keep its reason"
[[ "$history" == *'tmp/pistack/2026-12-02-q3-ネスト禁止のtools-001.md'* ]] || fail "the nesting-guard history must keep its citation"
if grep -qE '(^|[^A-Za-z])(Q|R)-[0-9]{3}' "$DOC"; then
  fail "shared/hosts.md must not hold a session-local question or finding id"
fi
need '.pistack/tmp/runs/<id>/queue' 'the new queue path'
need '.pistack/tmp/titles/' 'the title slug file path'
need '.pistack/tmp/runs/<id>/summary.txt' 'the new summary path'
need '.pistack/tmp/state/fallback-<slug>-<ステップ>.state' 'the new state path'
if grep -qF -- 'claims/fallback-' "$DOC"; then
  fail "shared/hosts.md must not keep claims/fallback-"
fi
need 'ICHY_SETUP_HOST' 'the host override env'
need 'TERM_PROGRAM' 'the Cursor terminal signal'
need 'CURSOR_TRACE_ID' 'the Cursor trace env'
need 'CURSOR_AGENT' 'the Cursor agent env'
need 'CURSOR_SESSION_ID' 'the Cursor session env'
need 'pi --list-models' 'the pi model list command'
need '| `fix` | `implementer` | `ichy-fix` |' 'the fix worker row'
need '| `retro` | `techlead` | `ichy-retrospective` |' 'the retro worker row'
need '| `cleanup` | `staff` | `ichy-cleanup` |' 'the cleanup worker row'
model_res="$(awk '/^## モデル解決の優先順/ { f = 1; next } f && /^## / { exit } f { print }' "$DOC")"
[[ -n "$model_res" ]] || fail "shared/hosts.md is missing the model-resolution section"
grep -qF '`cleanup` は `staff`' <<<"$model_res" ||
  fail "model resolution must map cleanup to staff"
# grep -q は一致した時点で終了する。pipefail だと書き手の SIGPIPE が失敗になる。
type_row="$(grep -F '| `subagent_type` | 使わない' "$DOC" || true)"
[[ "$type_row" == *'`generalPurpose`'*'`general-purpose`'* ]] ||
  fail "the subagent_type row must name the built-in general types of Cursor and Claude Code"
# 配布していた定義の名前を、起動の種別として渡さない
if grep -nE 'subagent_type`?: ?`?ichy-' "$DOC"; then
  fail "shared/hosts.md must not launch a distributed subagent definition"
fi
child_spawn="$(awk '/^## サブエージェントの起動方法/ { f = 1; next } f && /^## / { exit } f { print }' "$DOC")"
[[ -n "$child_spawn" ]] || fail "shared/hosts.md is missing the child-spawn section"
grep -qF 'ichy-retrospective' <<<"$child_spawn" ||
  fail "the child-spawn section must name ichy-retrospective"
# 定義が持っていた共通の規則は、プロンプトの最後に置くブロックで渡す
common_rules="$(awk '/^### 共通の規則/ { f = 1; next } f && /^```text$/ { b = 1; next } b && /^```$/ { exit } b { print }' "$DOC")"
for needle in 'SKILL.md を、他の作業より先に読む' '作業を始めず' 'ホームのスキルディレクトリは探さない' '足りない事実を作らない' \
  '質問で止めない' 'SKILL.md が定める要約だけ' 'サブエージェントを起動しない'; do
  grep -qF -- "$needle" <<<"$common_rules" || fail "the common rules block is missing: $needle"
done
grep -qF '「共通の規則」のブロックをそのまま置く' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must append the common rules block to the child prompt"
for step in C3 C4 C6 C7; do
  grep -F -- "- ${step}（" "$DOC" | grep -F '`subagent_type`: `generalPurpose`' >/dev/null ||
    fail "the Cursor arena ${step} must use generalPurpose"
done

# 一覧表: pi / Cursor / Claude Code の3列がヘッダにあり、必須項目の行がすべて埋まっている。
check_summary_table() { # <doc>
awk '
function trim(s) { sub(/^[[:space:]]+/, "", s); sub(/[[:space:]]+$/, "", s); return s }
BEGIN {
  nreq = split("呼び出し記法|サブエージェントの起動方法|subagent_type|run_in_background|Task 単位の|ネスト禁止の担保|サブエージェントがユーザに質問できるか|サブエージェントのツール集合|既定の実行", req, "|")
  for (i = 1; i <= nreq; i++) need[req[i]] = 1
}
/^## 一覧/ { in_table = 1; next }
in_table && /^## / { exit }
in_table && /^\|/ {
  line = $0
  if (line ~ /^[|][- |]+[|]$/) next
  n = split(line, c, "|")
  if (n < 6) { print "row has fewer than 3 host cells: " line > "/dev/stderr"; bad = 1; next }
  item = trim(c[2]); p = trim(c[3]); cu = trim(c[4]); cl = trim(c[5])
  if (!header) {
    header = 1
    if (p != "pi" || cu != "Cursor" || cl != "Claude Code") {
      print "unexpected header (want pi / Cursor / Claude Code): " line > "/dev/stderr"
      bad = 1
    }
    next
  }
  rows++
  if (item == "" || p == "" || cu == "" || cl == "") {
    print "empty cell in table row: " line > "/dev/stderr"
    bad = 1
  }
  for (k in need) if (index(item, k) > 0) found[k] = 1
}
END {
  if (!header) { print "missing 一覧 table header" > "/dev/stderr"; exit 1 }
  if (rows == 0) { print "no 一覧 table rows" > "/dev/stderr"; exit 1 }
  for (k in need) if (!(k in found)) { print "missing required 一覧 row: " k > "/dev/stderr"; bad = 1 }
  if (bad) exit 1
}
' "$1"
}

check_summary_table "$DOC" || fail "shared/hosts.md 一覧 table must have pi / Cursor / Claude Code columns and the required rows filled"

# 検査器が列の欠落を検出できる（Claude Code 列を空にした fixture は FAIL する）
sed 's/| `[^`]*` |$/|  |/' "$DOC" >"$tmp/table-broken.md"
if check_summary_table "$tmp/table-broken.md" 2>/dev/null; then
  fail "table checker did not reject an empty Claude Code cell"
fi

# ハーネス判定順: shared/hosts.md の判定節と detect_host の信号集合・順序が一致する。
# 節と関数の範囲を固定文字列の前方一致で切り出し、既知の信号が現れる順を比較する。
HOST_SIGNALS='ICHY_SETUP_HOST PI_CODING_AGENT PI_SESSION_ID PI_MODEL CLAUDECODE TERM_PROGRAM CURSOR_TRACE_ID CURSOR_AGENT CURSOR_SESSION_ID'
signal_order() { # <file> <start-prefix> <end-prefix>
  awk -v tokens="$HOST_SIGNALS" -v start="$2" -v end="$3" '
    BEGIN { n = split(tokens, t, " ") }
    index($0, start) == 1 { in_section = 1; next }
    in_section && index($0, end) == 1 { exit }
    in_section {
      for (i = 1; i <= n; i++) {
        if (index($0, t[i]) > 0 && !seen[t[i]]) { print t[i]; seen[t[i]] = 1 }
      }
    }
  ' "$1"
}
doc_order="$(signal_order "$DOC" '## ハーネス判定' '## ')"
[[ -n "$doc_order" ]] || fail "shared/hosts.md has no host detection signals"
[[ -f "$MODELS" ]] || fail "missing $MODELS"
impl_order="$(signal_order "$MODELS" 'detect_host() {' '}')"
[[ "$doc_order" == "$impl_order" ]] || fail "host detection order differs from detect_host: doc=[$(printf '%s' "$doc_order" | tr '\n' ' ')] impl=[$(printf '%s' "$impl_order" | tr '\n' ' ')]"

# 判定の正本はコマンド: HOSTS.md の判定節と ichy-mode のサブエージェントの起動が ichy-models.sh host を要求する。
host_section="$(awk 'index($0, "## ハーネス判定") == 1 { f = 1; next } f && /^## / { exit } f' "$DOC")"
[[ "$host_section" == *'bash <ichy-setup-dir>/scripts/ichy-models.sh host'* ]] ||
  fail "shared/hosts.md must make ichy-models.sh host the host detection"
[[ "$host_section" == *'env を自分で読んで表を手で評価しない'* ]] ||
  fail "shared/hosts.md must not let the table be evaluated by hand"
grep -qF 'ichy-models.sh host` を1回実行し' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must run ichy-models.sh host once before launching a child"

# 実装の挙動: 上書き、PI_* > CLAUDECODE、Cursor env、素の env のフォールバック。
host_of() { # <env assignments...>
  env -i PATH="$PATH" HOME="$HOME" "$@" bash "$MODELS" host
}
[[ "$(host_of ICHY_SETUP_HOST=claude)" == "claude" ]] || fail "ICHY_SETUP_HOST=claude must be honored"
[[ "$(host_of ICHY_SETUP_HOST=cursor PI_CODING_AGENT=1)" == "cursor" ]] || fail "ICHY_SETUP_HOST must win over PI_*"
[[ "$(host_of PI_CODING_AGENT=1 CLAUDECODE=1)" == "pi" ]] || fail "PI_* must win over CLAUDECODE"
[[ "$(host_of CLAUDECODE=1 TERM_PROGRAM=Cursor)" == "claude" ]] || fail "CLAUDECODE must win over Cursor env"
[[ "$(host_of CLAUDECODE=1 TERM_PROGRAM=cursor)" == "claude" ]] || fail "CLAUDECODE must win over a lower-case Cursor TERM_PROGRAM"
[[ "$(host_of TERM_PROGRAM=Cursor)" == "cursor" ]] || fail "TERM_PROGRAM=Cursor must be detected"
[[ "$(host_of TERM_PROGRAM=cursor)" == "cursor" ]] || fail "TERM_PROGRAM=cursor must be detected case-insensitively"
[[ "$(host_of CURSOR_TRACE_ID=trace)" == "cursor" ]] || fail "CURSOR_TRACE_ID must be detected"
[[ "$(host_of CURSOR_AGENT=1)" == "cursor" ]] || fail "CURSOR_AGENT must be detected"
[[ "$(host_of CURSOR_SESSION_ID=session)" == "cursor" ]] || fail "CURSOR_SESSION_ID must be detected"
[[ "$(host_of)" == "pi" ]] || fail "plain environment must fall back to pi"

# 9スキルすべてに HOSTS.md symlink があり、shared/hosts.md を指す
count=0
for skill_md in "$ROOT"/skills/*/SKILL.md; do
  [[ -e "$skill_md" ]] || fail "no skills found"
  skill_dir="$(dirname "$skill_md")"
  name="$(basename "$skill_dir")"
  link="$skill_dir/HOSTS.md"
  [[ -L "$link" ]] || fail "$name/HOSTS.md is not a symlink"
  target="$(readlink "$link")"
  [[ "$target" == "../../shared/hosts.md" ]] || fail "unexpected HOSTS.md target: $target"
  [[ -e "$link" ]] || fail "$name/HOSTS.md is a dangling symlink"
  resolved="$(cd "$skill_dir/$(dirname "$target")" && pwd -P)/$(basename "$target")"
  [[ "$resolved" == "$DOC" ]] || fail "$name/HOSTS.md resolves to $resolved, expected $DOC"
  count=$((count + 1))
done
[[ "$count" -eq 10 ]] || fail "expected 10 skills with HOSTS.md, found $count"

# 配布後の経路: 3スキルだけがユーザースキルディレクトリへリンクされ、
# リンク経由（HOSTS.md symlink の内側）で読めること。内部スキルはリンクされない。
export PISTACK_BIN_DIR="$tmp/bin"
export PI_SKILLS_DIR="$tmp/pi-skills"
export PI_EXTENSIONS_DIR="$tmp/pi-extensions"
export CURSOR_SKILLS_DIR="$tmp/cursor-skills"
export CURSOR_AGENTS_DIR="$tmp/cursor-agents"
export CLAUDE_SKILLS_DIR="$tmp/claude-skills"
export CLAUDE_AGENTS_DIR="$tmp/claude-agents"
# hook の登録先もホームの外へ向け、既定値が残っても実ホームに届かないよう HOME も差し替える
export CLAUDE_HOOKS_DIR="$tmp/claude-hooks"
export CLAUDE_SETTINGS_FILE="$tmp/claude-settings.json"
export CURSOR_HOOKS_DIR="$tmp/cursor-hooks"
export CURSOR_HOOKS_FILE="$tmp/cursor-hooks.json"
export HOME="$tmp/home"
mkdir -p "$HOME"

"$ROOT/scripts/link.sh" >/dev/null
distributed_skills=(ichy-mode ichy-setup)
internal_skills=(ichy-adr ichy-ask ichy-autonomous ichy-cleanup ichy-execute ichy-fix ichy-retrospective ichy-review)
for dir in "$PI_SKILLS_DIR" "$CURSOR_SKILLS_DIR" "$CLAUDE_SKILLS_DIR"; do
  for name in "${distributed_skills[@]}"; do
    [[ -L "$dir/$name" ]] || fail "$name is not linked in $dir"
    [[ "$(readlink "$dir/$name")" == "$ROOT/skills/$name" ]] || fail "unexpected $dir/$name target: $(readlink "$dir/$name")"
    [[ -r "$dir/$name/SKILL.md" ]] || fail "$name/SKILL.md is not readable through $dir"
    [[ -r "$dir/$name/HOSTS.md" ]] || fail "$name/HOSTS.md is not readable through $dir"
    first="$(head -n 1 "$dir/$name/HOSTS.md")"
    [[ "$first" == '# ハーネス差分（pi / Cursor / Claude Code）' ]] || fail "unexpected first line through $dir: $first"
  done
  for name in "${internal_skills[@]}"; do
    [[ ! -e "$dir/$name" && ! -L "$dir/$name" ]] || fail "internal skill $name must not be linked in $dir"
  done
done

# 内部スキルはリンクが無い状態でもリポジトリ内の絶対パスで SKILL.md / HOSTS.md が読める
for name in "${internal_skills[@]}"; do
  [[ -r "$ROOT/skills/$name/SKILL.md" ]] || fail "missing repository SKILL.md for $name"
  [[ -r "$ROOT/skills/$name/HOSTS.md" ]] || fail "missing repository HOSTS.md for $name"
done

# サブエージェントの起動はリポジトリ内の絶対パスを渡し、ユーザースキルディレクトリに依存しない
grep -qF 'パスはワーカー SKILL.md の絶対パス' "$ROOT/skills/ichy-mode/SKILL.md" ||
  fail "ichy-mode SKILL.md must pass the worker SKILL.md absolute path to children"
grep -qF 'Read <absolute SKILL.md path> before anything else.' <<<"$child_spawn" ||
  fail "shared/hosts.md must keep the absolute SKILL.md path instruction for children"
mkdir -p "$tmp/tmpdir"
dispatch_out="$(env -u ICHY_MODE_SUBAGENT -u ICHY_DISPATCH_SNAPSHOT -u ICHY_DISPATCH_SCRIPT_DIR -u ICHY_DISPATCH_SNAPSHOT_PATH \
  PI_SKILLS_DIR="$tmp/empty-pi-skills" CURSOR_SKILLS_DIR="$tmp/empty-cursor-skills" \
  CLAUDE_SKILLS_DIR="$tmp/empty-claude-skills" HOME="$tmp/home" TMPDIR="$tmp/tmpdir" \
  bash "$ROOT/skills/ichy-mode/scripts/dispatch.sh" execute --title t --task x --dry-run)"
expected_skill_dir="$(cd "$ROOT/skills/ichy-execute" && pwd)"
grep -qxF "skill_dir=$expected_skill_dir" <<<"$dispatch_out" ||
  fail "dispatch.sh must resolve the child SKILL.md inside the repository: $dispatch_out"
[[ ! -e "$tmp/empty-pi-skills" ]] || fail "dispatch --dry-run must not depend on the user skills directory"
"$ROOT/scripts/link.sh" --unlink >/dev/null

# 壊れた相対リンク（../shared/hosts.md）は読めない（テストが配布経路の破損を検出できる）
mkdir -p "$tmp/bad/ichy-bad"
ln -s ../shared/hosts.md "$tmp/bad/ichy-bad/HOSTS.md"
if [[ -e "$tmp/bad/ichy-bad/HOSTS.md" ]]; then
  fail "fixture with a wrong relative HOSTS.md target must not resolve"
fi

# PdM の起動先の段落が3ハーネスを分岐していること（pi を環境不足にしない）。
# 検査器自体が旧文面（Task の有無だけで Cursor に寄せる1段落）を拒否できることも確かめる。
spawn_section() { # <file>
  awk '/PdM がサブエージェントの起動先を決めるとき/ { f = 1 } f && /^## / { exit } f { print }' "$1"
}
check_spawn_section() { # <file>
  local s
  s="$(spawn_section "$1")"
  [[ -n "$s" ]] || { echo "missing the PdM spawn section" >&2; return 1; }
  grep -qF -- 'dispatch.sh' <<<"$s" || { echo "the spawn section must send pi to dispatch.sh" >&2; return 1; }
  grep -qE '^[[:space:]]*-[[:space:]]*`pi`' <<<"$s" || { echo "the spawn section needs a pi line" >&2; return 1; }
  grep -qE '^[[:space:]]*-[[:space:]]*`cursor`' <<<"$s" || { echo "the spawn section needs a cursor line" >&2; return 1; }
  grep -qE '^[[:space:]]*-[[:space:]]*`claude`' <<<"$s" || { echo "the spawn section needs a claude line" >&2; return 1; }
  grep -qF -- 'ICHY_MODE_CURSOR_MODEL' <<<"$s" || { echo "the spawn section must name ICHY_MODE_CURSOR_MODEL" >&2; return 1; }
  grep -qF -- 'ICHY_MODE_CLAUDE_MODEL' <<<"$s" || { echo "the spawn section must name ICHY_MODE_CLAUDE_MODEL" >&2; return 1; }
  grep -qF -- 'Agent' <<<"$s" || { echo "the spawn section must name the claude Agent tool" >&2; return 1; }
  grep -qF -- 'ichy-retrospective' <<<"$s" || { echo "the spawn section must name ichy-retrospective" >&2; return 1; }
  # pi の行は明示 env から書き、[pi] と親の PI_* を続ける（cursor / claude の行と揃える）。
  local pi_line
  pi_line="$(printf '%s\n' "$s" | grep -E '^[[:space:]]*-[[:space:]]*`pi`')"
  grep -qF -- 'ICHY_MODE_PROVIDER' <<<"$pi_line" || { echo "the pi line must list ICHY_MODE_PROVIDER" >&2; return 1; }
  grep -qF -- 'PI_' <<<"$pi_line" || { echo "the pi line must fall back to the parent PI_*" >&2; return 1; }
  # 環境不足の規則はツール欠如を含み、pi には掛からないと書く。
  local shortage
  shortage="$(printf '%s\n' "$s" | grep -F -- '環境不足')"
  [[ -n "$shortage" ]] || { echo "the spawn section must say when to report 環境不足" >&2; return 1; }
  grep -qF -- 'ツール' <<<"$shortage" || { echo "the 環境不足 rule must cover a missing tool (Task / Agent)" >&2; return 1; }
  grep -qF -- 'pi' <<<"$shortage" || { echo "the 環境不足 rule must say it does not apply to pi" >&2; return 1; }
  return 0
}

# 旧文面（Task の有無だけで Cursor に寄せる1段落）は FAIL する
printf 'PdM がサブエージェントの起動先を決めるときは、Task があり、subagent_type に4つ揃っているなら Cursor の Task で起動する。揃っていなければサブエージェントの作業を代行せず、環境不足として返す。\n' >"$tmp/old-spawn.md"
if check_spawn_section "$tmp/old-spawn.md" 2>/dev/null; then
  fail "checker accepted the old single-branch spawn section"
fi

# 環境不足の規則からツール欠如を消した fixture は FAIL する
sed 's/対応するツール（Task \/ `Agent`）が無い、または//' "$DOC" >"$tmp/no-missing-tool.md"
if check_spawn_section "$tmp/no-missing-tool.md" 2>/dev/null; then
  fail "checker accepted a 環境不足 rule that ignores a missing tool"
fi

# pi の行から明示 env を消した fixture は FAIL する
sed 's/モデルは `ICHY_MODE_PROVIDER` \/ `ICHY_MODE_MODEL` \/ `ICHY_MODE_THINKING`（PdM が/モデルは（PdM が/' "$DOC" >"$tmp/no-pi-env.md"
if check_spawn_section "$tmp/no-pi-env.md" 2>/dev/null; then
  fail "checker accepted a pi line without the explicit model env"
fi

check_spawn_section "$DOC" || fail "shared/hosts.md must branch the PdM spawn by host (pi / cursor / claude)"

echo "test-hosts-doc: OK"
