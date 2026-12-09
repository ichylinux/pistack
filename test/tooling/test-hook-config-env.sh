#!/usr/bin/env bash
# scripts/hook-config.mjs: claude の install は settings.json の env に
# CLAUDE_CODE_DISABLE_TERMINAL_TITLE=1 を入れ、uninstall は値が "1" のときだけ外す。cursor は env を触らない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CFG="$ROOT/scripts/hook-config.mjs"

fail() {
  echo "test-hook-config-env: FAIL: $*" >&2
  exit 1
}

command -v node >/dev/null 2>&1 || fail "node is required"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

run() { node "$CFG" "$@" >/dev/null; }
get() { # <file> <js expression on d>
  node -e 'const d=JSON.parse(require("fs").readFileSync(process.argv[1],"utf8"));const v=eval(process.argv[2]);console.log(JSON.stringify(v===undefined?null:v))' "$1" "$2"
}

# env に他のキーがある
f="$tmp/other.json"
printf '%s' '{"model":"opus","env":{"FOO":"bar"}}' >"$f"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'd.env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == '"1"' ]] || fail "env not set"
[[ "$(get "$f" 'd.env.FOO')" == '"bar"' ]] || fail "other env key lost"
[[ "$(get "$f" 'd.model')" == '"opus"' ]] || fail "other setting lost"

# 2回目は変化しない
before="$(cat "$f")"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(cat "$f")" == "$before" ]] || fail "second install changed the file"

# uninstall: 値が "1" なら外し、他のキーは残す
run uninstall --host claude --file "$f"
[[ "$(get "$f" '(d.env||{}).CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == 'null' ]] || fail "env not removed"
[[ "$(get "$f" 'd.env.FOO')" == '"bar"' ]] || fail "uninstall lost other env key"
[[ "$(get "$f" 'd.hooks')" == 'null' ]] || fail "hooks not removed"

# env が無い。uninstall のあと env も空なら消える
f="$tmp/noenv.json"
printf '%s' '{}' >"$f"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'd.env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == '"1"' ]] || fail "env not created"
run uninstall --host claude --file "$f"
[[ "$(get "$f" 'd.env')" == 'null' ]] || fail "empty env left behind"

# ファイルが無い
f="$tmp/new/settings.json"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'd.env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == '"1"' ]] || fail "env not set in a new file"

# 既に "1" がある
f="$tmp/already.json"
printf '%s' '{"env":{"CLAUDE_CODE_DISABLE_TERMINAL_TITLE":"1","FOO":"bar"}}' >"$f"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'Object.keys(d.env).length')" == '2' ]] || fail "duplicate or lost env keys"

# "1" 以外の値は uninstall で外さない
f="$tmp/zero.json"
printf '%s' '{"env":{"CLAUDE_CODE_DISABLE_TERMINAL_TITLE":"0"}}' >"$f"
run uninstall --host claude --file "$f"
[[ "$(get "$f" 'd.env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == '"0"' ]] || fail "uninstall removed a non-1 value"

# install は既存の "0" を "1" で上書きし、uninstall は外す（元の値には戻らない）
printf '%s' '{"env":{"CLAUDE_CODE_DISABLE_TERMINAL_TITLE":"0"}}' >"$f"
run install --host claude --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'd.env.CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == '"1"' ]] || fail "install did not overwrite 0"
run uninstall --host claude --file "$f"
[[ "$(get "$f" '(d.env||{}).CLAUDE_CODE_DISABLE_TERMINAL_TITLE')" == 'null' ]] || fail "uninstall did not remove the overwritten value"

# cursor は env を書かない
f="$tmp/cursor.json"
run install --host cursor --file "$f" --command "node '/x/pistack-title.mjs'"
[[ "$(get "$f" 'd.env')" == 'null' ]] || fail "cursor config got env"
grep -q CLAUDE_CODE_DISABLE_TERMINAL_TITLE "$f" && fail "cursor config mentions the env var"

echo "test-hook-config-env: OK"
