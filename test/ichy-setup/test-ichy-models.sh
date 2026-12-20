#!/usr/bin/env bash
# ichy-models.sh の契約テスト。設定ファイルの読み書き・検証・ロール解決を確認する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT
# 既定ホストは pi に固定する。検出は実行環境（Claude Code / Cursor）に依存するので、
# 検出の確認は env -i で行う。
export ICHY_SETUP_HOST=pi

fail() {
  echo "test-ichy-models: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg (missing: $needle)"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg (unexpected: $needle)"
}

assert_eq() { # <expected> <actual> <msg>
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() { # <expected> <actual> <msg>
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

expect_status() { # <expected> <msg> -- <args...>
  local expected="$1" msg="$2" ec
  shift 2
  set +e
  bash "$S" "$@" >"$tmpd/last.out" 2>"$tmpd/last.err"
  ec=$?
  set -e
  assert_status "$expected" "$ec" "$msg"
}

get_value() { # <role> <field>
  bash "$S" get "$1" "$2"
}

# --- config path resolution ------------------------------------------------
out="$(unset ICHY_SETUP_CONFIG; XDG_CONFIG_HOME="$tmpd/xdg" bash "$S" path)"
assert_eq "$tmpd/xdg/pistack/models.conf" "$out" "path uses XDG_CONFIG_HOME"

out="$(unset ICHY_SETUP_CONFIG XDG_CONFIG_HOME; HOME="$tmpd/home" bash "$S" path)"
assert_eq "$tmpd/home/.config/pistack/models.conf" "$out" "path defaults to ~/.config"

# pool には `pi --list-models` が出す ~ 始まりの実IDを書ける（candidate を保存できる）
ICHY_SETUP_CONFIG="$tmpd/tilde.conf" bash "$S" set implementer --pool 'openrouter/~z-ai/glm-flash-latest' >/dev/null \
  || fail "a pool entry with a leading ~ must be storable"
assert_eq 'openrouter/~z-ai/glm-flash-latest' \
  "$(ICHY_SETUP_CONFIG="$tmpd/tilde.conf" bash "$S" get implementer pool)" \
  "the ~ entry round-trips through the pool"


export ICHY_SETUP_CONFIG="$tmpd/models.conf"
assert_eq "$tmpd/models.conf" "$(bash "$S" path)" "path honors ICHY_SETUP_CONFIG"

# --- missing config: show/get behave, nothing is created -------------------
out="$(ICHY_SETUP_HOST=pi bash "$S" show)"
assert_contains "$out" "status: missing" "show reports a missing config"
assert_contains "$out" "implementer" "show lists implementer"
assert_contains "$out" "reviewer" "show lists reviewer"
assert_contains "$out" "techlead" "show lists techlead"
assert_contains "$out" "staff" "show lists staff"
[[ ! -e "$tmpd/models.conf" ]] || fail "show must not create the config"

expect_status 1 "get on a missing config exits 1" get reviewer model
[[ ! -s "$tmpd/last.err" ]] || fail "get must not be noisy when unset"

# --- set/get roundtrip -----------------------------------------------------
bash "$S" set reviewer --provider cmd --model deepseek/x --thinking high >/dev/null
assert_eq "cmd" "$(get_value reviewer provider)" "provider roundtrip"
assert_eq "deepseek/x" "$(get_value reviewer model)" "model roundtrip"
assert_eq "high" "$(get_value reviewer thinking)" "thinking roundtrip"
assert_eq "high" "$(get_value reviewer effort)" "effort is an alias for thinking"
body="$(cat "$tmpd/models.conf")"
assert_contains "$body" "[pi]" "config has a pi section"
assert_contains "$body" "[cursor]" "config has a cursor section"
assert_contains "$body" "reviewer_provider=cmd" "config stores provider"
assert_contains "$body" "reviewer_model=deepseek/x" "config stores model"
assert_contains "$body" "reviewer_thinking=high" "config stores thinking"
assert_not_contains "$body" "reviewer_effort=" "config does not store effort"

# --- techlead is a first-class role (retro uses it) -----------------------
bash "$S" set techlead --provider tl --model deepseek/tl --thinking low >/dev/null
assert_eq "tl" "$(get_value techlead provider)" "techlead provider roundtrip"
assert_eq "deepseek/tl" "$(get_value techlead model)" "techlead model roundtrip"
assert_eq "low" "$(get_value techlead thinking)" "techlead thinking roundtrip"
ICHY_SETUP_HOST=pi bash "$S" set techlead --inherit >/dev/null
assert_contains "$(cat "$tmpd/models.conf")" "techlead_model=inherit" "techlead records inherit"
expect_status 1 "inherited techlead is unset for get" get techlead model

# --- staff is the cleanup role (same fields as the other roles) ------------
bash "$S" set staff --provider st --model deepseek/st --thinking medium >/dev/null
assert_eq "st" "$(get_value staff provider)" "staff provider roundtrip"
assert_eq "deepseek/st" "$(get_value staff model)" "staff model roundtrip"
assert_eq "medium" "$(get_value staff thinking)" "staff thinking roundtrip"
assert_eq "pi --provider st --model deepseek/st --thinking medium" "$(bash "$S" launch staff --host pi)" "staff launch line"
bash "$S" set staff --cursor-model composer-test --host cursor >/dev/null
assert_eq "composer-test" "$(get_value staff cursor_model)" "staff cursor_model roundtrip"
assert_eq "cursor-model: composer-test" "$(bash "$S" launch staff --host cursor)" "staff cursor launch"
bash "$S" set staff --claude-model haiku-test --host claude >/dev/null
assert_eq "haiku-test" "$(get_value staff claude_model)" "staff claude_model roundtrip"
assert_eq "claude-model: haiku-test" "$(bash "$S" launch staff --host claude)" "staff claude launch"
bash "$S" set staff --fallback 'prov-a/model-b,inherit' >/dev/null
assert_eq "prov-a/model-b,inherit" "$(get_value staff fallback)" "staff fallback roundtrip"
assert_contains "$(bash "$S" validate)" "ok:" "staff settings validate"
setup_skill="$(cat "$ROOT/skills/ichy-setup/SKILL.md")"
assert_contains "$setup_skill" '判断がスクリプトに寄っていて、モデルが担うのは出力の読み取りと報告だけ' "staff admission line"
assert_contains "$setup_skill" 'cleanup は不可逆削除と削除コミットを行うため、軽い作業ではなく、判断がスクリプト側にあるので staff に載せる' "cleanup reason is on the staff row"
assert_contains "$setup_skill" 'implementer` → `reviewer` → `techlead` → `staff`' "question order ends with staff"
assert_not_contains "$setup_skill" 'pdm` → `implementer`' "question order has no pdm"
section="$(awk '
  /^\[pi\]/ { s = "pi" }
  /^\[cursor\]/ { s = "cursor" }
  $0 == "reviewer_model=deepseek/x" { print s }
' "$tmpd/models.conf")"
assert_eq "pi" "$section" "model is stored in the pi section"

# --- model-only role is valid; launch omits provider ----------------------
bash "$S" set techlead --model "anthropic/claude-sonnet-5" --effort low >/dev/null
expect_status 1 "model-only role has no provider" get techlead provider
assert_eq "pi --model anthropic/claude-sonnet-5 --thinking low" "$(bash "$S" launch techlead)" "launch line for model-only role"

# --- --field=value form and clearing a single field -----------------------
bash "$S" set implementer --provider=impl --model=impl-model --thinking=medium >/dev/null
assert_eq "impl-model" "$(get_value implementer model)" "equals form sets the model"
bash "$S" set implementer --thinking "" >/dev/null
expect_status 1 "empty thinking clears the field" get implementer thinking
assert_eq "impl-model" "$(get_value implementer model)" "clearing thinking keeps the model"

# --- show reflects the config --------------------------------------------
out="$(ICHY_SETUP_HOST=pi bash "$S" show)"
assert_contains "$out" "status: found" "show reports an existing config"
assert_contains "$out" "deepseek/x" "show lists the reviewer model"

# --- comments and other roles survive a write ----------------------------
printf '# hand-written comment\n' >>"$tmpd/models.conf"
bash "$S" set reviewer --thinking xhigh >/dev/null
assert_contains "$(cat "$tmpd/models.conf")" "# hand-written comment" "comments survive a write"
assert_eq "impl" "$(get_value implementer provider)" "other roles survive a write"

# --- a repeated key keeps the last value after a rewrite ------------------
printf '%s\n' 'reviewer_model=first' 'reviewer_model=second' >"$tmpd/dup.conf"
ICHY_SETUP_CONFIG="$tmpd/dup.conf" bash "$S" set reviewer --thinking low >/dev/null
assert_eq "second" "$(ICHY_SETUP_CONFIG="$tmpd/dup.conf" bash "$S" get reviewer model)" "rewrite keeps the last duplicate key"
assert_eq "1" "$(grep -c '^reviewer_model=' "$tmpd/dup.conf")" "rewrite drops the earlier duplicate"

# --- unset removes exactly one role -------------------------------------
bash "$S" unset implementer >/dev/null
expect_status 1 "unset clears provider" get implementer provider
expect_status 1 "unset clears model" get implementer model
assert_eq "xhigh" "$(get_value reviewer thinking)" "unset keeps other roles"
assert_contains "$(cat "$tmpd/models.conf")" "reviewer_provider=cmd" "unset keeps unrelated keys"

# --- validation errors ---------------------------------------------------
expect_status 2 "unknown role" set nope --model x
expect_status 2 "unknown get field" get reviewer nope
expect_status 2 "unknown unset role" unset nope
expect_status 2 "set without values" set reviewer
assert_contains "$(cat "$tmpd/last.err")" "nothing to set" "set without values message"

expect_status 2 "provider without model" set implementer --provider only-provider
assert_contains "$(cat "$tmpd/last.err")" "provider requires model" "provider/model pairing message"

expect_status 2 "invalid thinking level" set reviewer --thinking loud
assert_contains "$(cat "$tmpd/last.err")" "invalid effort" "thinking message"

for bad in 'has space' 'semi;colon' '$(id)' '`id`' 'quote"x' "single'x" '--offline' 'pipe|x' 'amp&x'; do
  expect_status 2 "unsafe value rejected: $bad" set reviewer --model "$bad"
done
assert_eq "deepseek/x" "$(get_value reviewer model)" "rejected values do not change the config"

# hand-edited invalid values are rejected on read (dispatch then falls back)
printf 'reviewer_model=--offline\n' >>"$tmpd/poison.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison.conf" bash "$S" get reviewer model >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "get rejects an invalid stored value"

# --- validate ------------------------------------------------------------
assert_eq "ok: $tmpd/models.conf" "$(bash "$S" validate)" "validate accepts a good config"

printf 'reviewer_thinking=loud\n' >"$tmpd/bad.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad.conf" bash "$S" validate >/dev/null 2>"$tmpd/val.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects a bad level"
assert_contains "$(cat "$tmpd/val.err")" "invalid reviewer_thinking" "validate explains the bad level"

printf 'reviewer_provider=only\n' >"$tmpd/bad2.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad2.conf" bash "$S" validate >/dev/null 2>"$tmpd/val2.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects provider without model"
assert_contains "$(cat "$tmpd/val2.err")" "provider without model" "validate explains the pairing"

set +e
ICHY_SETUP_CONFIG="$tmpd/missing.conf" bash "$S" validate >"$tmpd/val3.out" 2>&1
ec=$?
set -e
assert_status 0 "$ec" "validate on a missing config is fine"
assert_contains "$(cat "$tmpd/val3.out")" "no config:" "validate reports a missing config"

# --- --check against a fake pi -------------------------------------------
mkdir -p "$tmpd/bin"
cat >"$tmpd/bin/pi" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  printf 'alpha alpha-model 1M 1K yes no\n'
  printf 'beta beta-model 1M 1K yes no\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/bin/pi"

ICHY_PI="$tmpd/bin/pi" bash "$S" set implementer --provider alpha --model alpha-model --check >/dev/null ||
  fail "--check should accept a listed model"
assert_eq "alpha-model" "$(get_value implementer model)" "--check writes the verified model"

set +e
ICHY_PI="$tmpd/bin/pi" bash "$S" set implementer --provider alpha --model no-such --check >/dev/null 2>"$tmpd/chk.err"
ec=$?
set -e
assert_status 2 "$ec" "--check rejects an unknown model"
assert_contains "$(cat "$tmpd/chk.err")" "model not found" "--check explains the miss"

set +e
ICHY_PI="$tmpd/nope-pi" bash "$S" set implementer --provider alpha --model alpha-model --check >/dev/null 2>"$tmpd/chk2.err"
ec=$?
set -e
assert_status 3 "$ec" "--check without pi exits 3"
assert_contains "$(cat "$tmpd/chk2.err")" "pi not found" "--check explains the missing pi"

ICHY_PI="$tmpd/bin/pi" bash "$S" set techlead --model beta-model --check >/dev/null ||
  fail "--check without provider accepts any listed provider"
assert_eq "beta-model" "$(get_value techlead model)" "--check works for a model-only role"

# --- launch と show は壊れた保存値をコマンド行にしない ---
printf 'techlead_model=$(id)\n' >"$tmpd/poison-launch.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison-launch.conf" bash "$S" launch techlead >"$tmpd/launch.out" 2>"$tmpd/launch.err"
ec=$?
set -e
assert_status 2 "$ec" "launch rejects an invalid stored model"
assert_not_contains "$(cat "$tmpd/launch.out")" 'pi --model $(id)' "launch does not print a shell command"
assert_contains "$(cat "$tmpd/launch.err")" "invalid" "launch explains the bad value"
set +e
ICHY_SETUP_CONFIG="$tmpd/poison-launch.conf" ICHY_SETUP_HOST=pi bash "$S" show >"$tmpd/show.out" 2>"$tmpd/show.err"
ec=$?
set -e
assert_status 0 "$ec" "show still prints the table for an invalid value"
assert_not_contains "$(cat "$tmpd/show.out")" 'pi --model $(id)' "show does not print a shell command"

export ICHY_SETUP_CONFIG="$tmpd/cursor.conf"

out="$(bash "$S" launch implementer --host cursor)"
assert_eq "cursor-model: inherit" "$out" "unset cursor_model inherits the parent"
[[ ! -e "$tmpd/cursor.conf" ]] || fail "launch must not create the config"

out="$(ICHY_SETUP_HOST=pi bash "$S" show)"
assert_contains "$out" "ICHY_MODE_CURSOR_MODEL > cursor_model > inherit parent" "show states cursor precedence"
expect_status 2 "provider still requires a pi model" set techlead --provider only --cursor-model claude-opus-5-5-xhigh --host cursor
expect_status 1 "failed set does not write cursor_model" get techlead cursor_model
[[ ! -e "$tmpd/cursor.conf" ]] || fail "rejected set must not create the config"

expect_status 2 "--cursor-model needs a value" set implementer --cursor-model
expect_status 2 "--host needs a value" launch implementer --host
expect_status 2 "unknown host" launch implementer --host wind
assert_contains "$(cat "$tmpd/last.err")" "unknown host" "unknown host message"

bash "$S" set implementer --cursor-model claude-opus-5-5-xhigh --host cursor >/dev/null
assert_eq "claude-opus-5-5-xhigh" "$(get_value implementer cursor_model)" "cursor_model roundtrip"
expect_status 1 "cursor_model does not require a pi model" get implementer model
assert_eq "cursor-model: claude-opus-5-5-xhigh" "$(bash "$S" launch implementer --host cursor)" "launch --host cursor prints the slug"
assert_eq "pi" "$(bash "$S" launch implementer)" "launch without --host stays the pi command"
assert_eq "pi" "$(bash "$S" launch implementer --host pi)" "--host pi matches launch without --host"
assert_contains "$(cat "$tmpd/cursor.conf")" "implementer_cursor_model=claude-opus-5-5-xhigh" "config stores cursor_model"

bash "$S" set reviewer --cursor-model=claude-opus-5-5-xhigh --host cursor >/dev/null
assert_eq "claude-opus-5-5-xhigh" "$(get_value reviewer cursor_model)" "equals form sets cursor_model"

bash "$S" set implementer --cursor-model "" --host cursor >/dev/null
expect_status 1 "empty cursor_model deletes the key" get implementer cursor_model
assert_not_contains "$(cat "$tmpd/cursor.conf")" "implementer_cursor_model=" "empty value removes the key"
assert_eq "cursor-model: inherit" "$(bash "$S" launch implementer --host cursor)" "cleared cursor_model inherits"
assert_eq "claude-opus-5-5-xhigh" "$(get_value reviewer cursor_model)" "clearing one role keeps the other"

for bad in 'has space' 'semi;colon' '$(id)' '`id`' 'quote"x' "single'x" '--offline' 'pipe|x' 'amp&x' 'slug[xhigh]'; do
  expect_status 2 "unsafe cursor_model rejected: $bad" set reviewer --cursor-model "$bad" --host cursor
done
assert_eq "claude-opus-5-5-xhigh" "$(get_value reviewer cursor_model)" "rejected cursor_model values do not change the config"

printf 'implementer_cursor_model=--offline\n' >"$tmpd/bad-cursor.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad-cursor.conf" bash "$S" validate >/dev/null 2>"$tmpd/valc.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects an invalid cursor_model"
assert_contains "$(cat "$tmpd/valc.err")" "invalid implementer_cursor_model" "validate names the bad cursor_model"

set +e
ICHY_SETUP_CONFIG="$tmpd/bad-cursor.conf" bash "$S" get implementer cursor_model >/dev/null 2>"$tmpd/getc.err"
ec=$?
set -e
assert_status 2 "$ec" "get rejects an invalid cursor_model"
assert_contains "$(cat "$tmpd/getc.err")" "invalid implementer_cursor_model" "get names the bad cursor_model"

set +e
ICHY_SETUP_CONFIG="$tmpd/bad-cursor.conf" bash "$S" launch implementer --host cursor >"$tmpd/launchc.out" 2>"$tmpd/launchc.err"
ec=$?
set -e
assert_status 2 "$ec" "launch --host cursor rejects an invalid stored slug"
assert_not_contains "$(cat "$tmpd/launchc.out")" "cursor-model:" "launch does not print an invalid slug"
assert_contains "$(cat "$tmpd/launchc.err")" "invalid" "launch explains the bad cursor_model"

printf 'techlead_model=anthropic/claude-sonnet-5\ntechlead_cursor_model=has space\n' >"$tmpd/mix.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/mix.conf" bash "$S" launch techlead >"$tmpd/launchp.out" 2>"$tmpd/launchp.err"
ec=$?
set -e
assert_status 2 "$ec" "launch rejects an invalid stored cursor_model"
assert_not_contains "$(cat "$tmpd/launchp.out")" "pi --model" "pi launch line is not printed for a bad cursor_model"

set +e
ICHY_SETUP_CONFIG="$tmpd/mix.conf" ICHY_SETUP_HOST=pi bash "$S" show >"$tmpd/showc.out" 2>"$tmpd/showc.err"
ec=$?
set -e
assert_status 0 "$ec" "show still prints when cursor_model is invalid"
assert_not_contains "$(cat "$tmpd/showc.out")" "pi --model anthropic/claude-sonnet-5" "show does not print the pi command when cursor_model is invalid"
assert_contains "$(cat "$tmpd/showc.out")" "ICHY_MODE_CURSOR_MODEL > cursor_model > inherit parent" "show keeps the cursor precedence line"

printf 'implementer_model=$(id)\nimplementer_cursor_model=claude-opus-5-5-xhigh\n' >"$tmpd/mix-pi.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/mix-pi.conf" bash "$S" launch implementer --host cursor >"$tmpd/launchm.out" 2>"$tmpd/launchm.err"
ec=$?
set -e
assert_status 2 "$ec" "launch --host cursor rejects an invalid stored pi model"
assert_not_contains "$(cat "$tmpd/launchm.out")" "cursor-model:" "cursor launch does not print when a pi field is invalid"

export ICHY_SETUP_CONFIG="$tmpd/cursor.conf"
bash "$S" set reviewer --provider cmd --model deepseek/x --thinking high --cursor-model claude-opus-5-5-xhigh --host cursor >/dev/null
bash "$S" unset reviewer >/dev/null
expect_status 1 "unset clears cursor_model" get reviewer cursor_model
expect_status 1 "unset still clears model" get reviewer model
assert_not_contains "$(cat "$tmpd/cursor.conf")" "reviewer_cursor_model=" "unset removes the cursor_model key"

expect_status 2 "--check needs a pi model" set techlead --cursor-model claude-opus-5-5-xhigh --check --host cursor
expect_status 1 "--check does not write cursor_model when it fails" get techlead cursor_model

cat >"$tmpd/bin/agent" <<'FAKE'
#!/usr/bin/env bash
echo "agent invoked" >&2
exit 99
FAKE
chmod +x "$tmpd/bin/agent"
cat >"$tmpd/bin/cursor" <<'FAKE'
#!/usr/bin/env bash
echo "cursor invoked" >&2
exit 99
FAKE
chmod +x "$tmpd/bin/cursor"

PATH="$tmpd/bin:$PATH" bash "$S" set techlead --cursor-model claude-opus-5-5-xhigh --host cursor >/dev/null ||
  fail "set --cursor-model should not call agent or cursor"
assert_eq "claude-opus-5-5-xhigh" "$(get_value techlead cursor_model)" "cursor_model written without an agent CLI"

PATH="$tmpd/bin:$PATH" ICHY_PI="$tmpd/bin/pi" bash "$S" set implementer \
  --provider alpha --model alpha-model --cursor-model claude-opus-5-5-xhigh --check --host cursor >/dev/null ||
  fail "--check should accept a pi model and leave cursor_model unchecked"
assert_eq "alpha-model" "$(get_value implementer model)" "--check still writes the pi model"
assert_eq "claude-opus-5-5-xhigh" "$(get_value implementer cursor_model)" "--check still writes cursor_model"
assert_eq "pi --provider alpha --model alpha-model" "$(bash "$S" launch implementer)" "pi launch line ignores cursor_model"
assert_eq "cursor-model: claude-opus-5-5-xhigh" "$(bash "$S" launch implementer --host cursor)" "cursor launch prints only the slug"

out="$(ICHY_SETUP_HOST=pi bash "$S" show)"
assert_contains "$out" "implementer claude-opus-5-5-xhigh" "show lists the implementer cursor_model"
assert_contains "$out" "reviewer -" "show prints - after unset"
assert_contains "$out" "ICHY_MODE_CURSOR_MODEL > cursor_model > inherit parent" "show states cursor precedence after writes"
assert_eq "ok: $tmpd/cursor.conf" "$(bash "$S" validate)" "validate accepts cursor_model"

# --- one file, field sections, both hosts --------------------------------
ICHY_SETUP_CONFIG="$tmpd/sections.conf" ICHY_SETUP_HOST=pi \
  bash "$S" set implementer --provider cmd --model from-pi --thinking low >/dev/null
ICHY_SETUP_CONFIG="$tmpd/sections.conf" ICHY_SETUP_HOST=cursor \
  bash "$S" set implementer --cursor-model from-cursor >/dev/null
assert_eq "from-pi" "$(ICHY_SETUP_CONFIG="$tmpd/sections.conf" ICHY_SETUP_HOST=cursor bash "$S" get implementer model)" \
  "cursor host reads the pi section"
assert_eq "from-cursor" "$(ICHY_SETUP_CONFIG="$tmpd/sections.conf" ICHY_SETUP_HOST=pi bash "$S" get implementer cursor_model)" \
  "pi host reads the cursor section"
assert_eq "cmd" "$(ICHY_SETUP_CONFIG="$tmpd/sections.conf" ICHY_SETUP_HOST=cursor bash "$S" get implementer provider)" \
  "a cursor write leaves the pi provider in place"
section="$(awk '
  /^\[pi\]/ { s = "pi" }
  /^\[cursor\]/ { s = "cursor" }
  $0 == "implementer_cursor_model=from-cursor" { print s }
' "$tmpd/sections.conf")"
assert_eq "cursor" "$section" "cursor_model is stored in the cursor section"

# headerless files still resolve by field, which is what dispatch fixtures use
printf 'reviewer_model=flat-model\nreviewer_cursor_model=flat-slug\n' >"$tmpd/flat.conf"
assert_eq "flat-model" "$(ICHY_SETUP_CONFIG="$tmpd/flat.conf" ICHY_SETUP_HOST=cursor bash "$S" get reviewer model)" \
  "a headerless model is the pi section"
assert_eq "flat-slug" "$(ICHY_SETUP_CONFIG="$tmpd/flat.conf" ICHY_SETUP_HOST=pi bash "$S" get reviewer cursor_model)" \
  "a headerless cursor_model is the cursor section"

# --- split host files fold into the one file ------------------------------
mig="$tmpd/mig"
mkdir -p "$mig/pistack"
printf 'reviewer_model=mig-model\n' >"$mig/pistack/models-pi.conf"
printf 'reviewer_cursor_model=mig-slug\n' >"$mig/pistack/models-cursor.conf"
out="$(env -u ICHY_SETUP_CONFIG XDG_CONFIG_HOME="$mig" bash "$S" get reviewer model)"
assert_eq "mig-model" "$out" "split pi file migrates into the pi section"
out="$(env -u ICHY_SETUP_CONFIG XDG_CONFIG_HOME="$mig" bash "$S" get reviewer cursor_model)"
assert_eq "mig-slug" "$out" "split cursor file migrates into the cursor section"
[[ ! -e "$mig/pistack/models-pi.conf" ]] || fail "models-pi.conf is removed after migration"
[[ ! -e "$mig/pistack/models-cursor.conf" ]] || fail "models-cursor.conf is removed after migration"
assert_contains "$(cat "$mig/pistack/models.conf")" "[pi]" "migrated file has [pi]"
assert_contains "$(cat "$mig/pistack/models.conf")" "[cursor]" "migrated file has [cursor]"
out="$(env -u ICHY_SETUP_CONFIG XDG_CONFIG_HOME="$mig" bash "$S" get reviewer model)"
assert_eq "mig-model" "$out" "the migrated file stays readable"
out="$(env -u ICHY_SETUP_CONFIG XDG_CONFIG_HOME="$mig" bash "$S" path)"
assert_eq "$mig/pistack/models.conf" "$out" "path is the one models.conf after migration"

# --- inherit マーカー: 親継承を設定ファイルに残す --------------------------
export ICHY_SETUP_CONFIG="$tmpd/inherit.conf"
ICHY_SETUP_HOST=pi bash "$S" set implementer --provider cmd --model m1 --thinking high >/dev/null
ICHY_SETUP_HOST=pi bash "$S" set implementer --inherit >/dev/null
body="$(cat "$tmpd/inherit.conf")"
assert_contains "$body" "implementer_provider=inherit" "--inherit writes the provider"
assert_contains "$body" "implementer_model=inherit" "--inherit writes the model"
assert_contains "$body" "implementer_thinking=inherit" "--inherit writes the effort"
assert_not_contains "$body" "implementer_provider=cmd" "--inherit replaces the concrete values"
expect_status 1 "an inherited provider resolves to the parent" get implementer provider
expect_status 1 "an inherited model resolves to the parent" get implementer model
expect_status 1 "an inherited effort resolves to the parent" get implementer thinking
row="$(bash "$S" show | awk '$1 == "implementer" && $3 == "inherit" { print $2, $3, $4 }')"
assert_eq "inherit inherit inherit" "$row" "show marks the inherited cells"
assert_eq "pi" "$(bash "$S" launch implementer)" "launch omits inherited values"
assert_eq "cursor-model: inherit" "$(bash "$S" launch implementer --host cursor)" "inherited cursor_model is not a slug"

# cursor ホストでは cursor_model だけを記録し、pi のキーは触らない
ICHY_SETUP_HOST=pi bash "$S" set reviewer --provider cmd --model keep-me --thinking low >/dev/null
ICHY_SETUP_HOST=cursor bash "$S" set reviewer --inherit >/dev/null
body="$(cat "$tmpd/inherit.conf")"
assert_contains "$body" "reviewer_cursor_model=inherit" "cursor host records cursor_model=inherit"
assert_contains "$body" "reviewer_model=keep-me" "cursor --inherit leaves the pi keys alone"
assert_eq "keep-me" "$(get_value reviewer model)" "cursor --inherit keeps the pi model readable"
assert_contains "$body" "implementer_model=inherit" "cursor --inherit does not touch other roles"

# 項目指定の inherit は --inherit と同じ値を書く
ICHY_SETUP_HOST=pi bash "$S" set techlead --provider inherit --model inherit --thinking inherit >/dev/null
assert_contains "$(cat "$tmpd/inherit.conf")" "techlead_model=inherit" "flag form stores inherit"
assert_eq "pi" "$(bash "$S" launch techlead)" "flag form is omitted from the launch line"
ICHY_SETUP_HOST=cursor bash "$S" set techlead --cursor-model inherit >/dev/null
assert_contains "$(cat "$tmpd/inherit.conf")" "techlead_cursor_model=inherit" "flag form stores cursor inherit"

# 部分的な継承: model は具体値、effort だけ継承
ICHY_SETUP_HOST=pi bash "$S" set implementer --model solo/m --thinking inherit >/dev/null
assert_eq "pi --model solo/m" "$(bash "$S" launch implementer)" "inherited effort is omitted from the launch line"

# --inherit と他オプションの併用は拒否し、ファイルを書かない
before="$(cat "$tmpd/inherit.conf")"
expect_status 2 "--inherit rejects field options" set reviewer --inherit --model x
assert_contains "$(cat "$tmpd/last.err")" "cannot be combined" "--inherit explains the conflict"
expect_status 2 "--inherit rejects --check" set reviewer --inherit --check
assert_contains "$(cat "$tmpd/last.err")" "nothing to check" "--inherit explains the --check conflict"
assert_eq "$before" "$(cat "$tmpd/inherit.conf")" "rejected --inherit does not change the config"

# --check は inherit を検証しない（pi 不在でも exit 3 にしない）
sic="$(ICHY_PI="$tmpd/nope-pi" bash "$S" set implementer --provider inherit --model inherit --thinking inherit --check 2>&1)" ||
  fail "--check must skip an inherited model (got: $sic)"
assert_contains "$(cat "$tmpd/inherit.conf")" "implementer_model=inherit" "--check still writes the inherit marker"

# validate は inherit を正当値として扱う
printf 'techlead_provider=inherit\ntechlead_model=inherit\ntechlead_thinking=inherit\n' >"$tmpd/inh-ok.conf"
out="$(ICHY_SETUP_CONFIG="$tmpd/inh-ok.conf" bash "$S" validate)"
assert_eq "ok: $tmpd/inh-ok.conf" "$out" "validate accepts inherited values"
printf 'techlead_provider=inherit\n' >"$tmpd/inh-provider.conf"
out="$(ICHY_SETUP_CONFIG="$tmpd/inh-provider.conf" bash "$S" validate)"
assert_eq "ok: $tmpd/inh-provider.conf" "$out" "an inherited provider needs no model"
assert_eq "pi" "$(ICHY_SETUP_CONFIG="$tmpd/inh-provider.conf" bash "$S" launch techlead)" "an inherited provider alone launches pi"

# unset は inherit マーカーも消す（既存の意味を保つ）
ICHY_SETUP_HOST=pi bash "$S" set reviewer --inherit >/dev/null
bash "$S" unset reviewer >/dev/null
assert_not_contains "$(cat "$tmpd/inherit.conf")" "reviewer_provider=" "unset removes the inherit marker"
expect_status 1 "unset leaves no reviewer model" get reviewer model

# pi の --inherit は cursor のキーを変えない
ICHY_SETUP_HOST=cursor bash "$S" set reviewer --cursor-model slug-1 >/dev/null
ICHY_SETUP_HOST=pi bash "$S" set reviewer --inherit >/dev/null
body="$(cat "$tmpd/inherit.conf")"
assert_contains "$body" "reviewer_cursor_model=slug-1" "pi --inherit leaves cursor_model alone"
assert_eq "slug-1" "$(get_value reviewer cursor_model)" "pi --inherit keeps cursor_model readable"

# 保存した cursor_model=inherit は未設定と区別して表示する
ICHY_SETUP_HOST=cursor bash "$S" set techlead --cursor-model inherit >/dev/null
show="$(ICHY_SETUP_HOST=cursor bash "$S" show)"
assert_contains "$show" $'techlead inherit\n' "cursor show prints the stored inherit cell"
assert_eq "cursor-model: inherit" "$(bash "$S" launch techlead --host cursor)" "stored cursor inherit is the launch value"

# 具体 provider + model=inherit は拒否し、ファイルを変えない
rm -f "$tmpd/pair.conf"
ICHY_SETUP_CONFIG="$tmpd/pair.conf" expect_status 2 "concrete provider with inherited model" \
  set reviewer --provider cmd --model inherit
assert_contains "$(cat "$tmpd/last.err")" "provider requires a concrete model" "set names the concrete model requirement"
[[ ! -e "$tmpd/pair.conf" ]] || fail "rejected set must not create the config"
ICHY_SETUP_HOST=pi ICHY_SETUP_CONFIG="$tmpd/pair.conf" bash "$S" set reviewer --inherit >/dev/null
before="$(cat "$tmpd/pair.conf")"
ICHY_SETUP_CONFIG="$tmpd/pair.conf" expect_status 2 "concrete provider on an inherited model" \
  set reviewer --provider cmd2
assert_contains "$(cat "$tmpd/last.err")" "provider requires a concrete model" "stored inherit model blocks a concrete provider"
assert_eq "$before" "$(cat "$tmpd/pair.conf")" "rejected provider does not change the config"
printf 'reviewer_provider=cmd\nreviewer_model=inherit\nreviewer_thinking=high\n' >"$tmpd/hand.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/hand.conf" bash "$S" validate >/dev/null 2>"$tmpd/hand.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects provider with inherited model"
assert_contains "$(cat "$tmpd/hand.err")" "invalid reviewer: provider with inherited model" "validate names the inherited model"
set +e
ICHY_SETUP_CONFIG="$tmpd/hand.conf" bash "$S" launch reviewer >"$tmpd/hand.out" 2>"$tmpd/hand.launch.err"
ec=$?
set -e
assert_status 2 "$ec" "launch rejects provider with inherited model"
assert_eq "" "$(cat "$tmpd/hand.out")" "launch does not print a line that drops the provider"

# --- claude ホスト: CLAUDECODE 検出・セクション・CRUD ----------------------
# CLAUDECODE は pi より後、Cursor env より前に見る（判定順は shared/hosts.md）
out="$(env -i PATH="$PATH" HOME="$HOME" CLAUDECODE=1 bash "$S" host)"
assert_eq "claude" "$out" "CLAUDECODE detects the claude host"
out="$(env -i PATH="$PATH" HOME="$HOME" CLAUDECODE=1 TERM_PROGRAM=cursor bash "$S" host)"
assert_eq "claude" "$out" "CLAUDECODE wins over the Cursor env"
# ホスト環境が1つも無ければ pi。Cursor の env を残したまま pi を期待しない
out="$(env -i PATH="$PATH" HOME="$HOME" bash "$S" host)"
assert_eq "pi" "$out" "no host env falls back to pi"

export ICHY_SETUP_CONFIG="$tmpd/claude.conf"
expect_status 1 "claude_model is unset before writing" get implementer claude_model

bash "$S" set implementer --claude-model claude-sonnet-5 --host claude >/dev/null
assert_eq "claude-sonnet-5" "$(get_value implementer claude_model)" "claude_model roundtrip"
expect_status 1 "claude_model does not require a pi model" get implementer model
assert_contains "$(cat "$tmpd/claude.conf")" "implementer_claude_model=claude-sonnet-5" "config stores claude_model"
section="$(awk '
  /^\[pi\]/ { s = "pi" }
  /^\[cursor\]/ { s = "cursor" }
  /^\[claude\]/ { s = "claude" }
  $0 == "implementer_claude_model=claude-sonnet-5" { print s }
' "$tmpd/claude.conf")"
assert_eq "claude" "$section" "claude_model is stored in the claude section"
assert_eq "claude-model: claude-sonnet-5" "$(bash "$S" launch implementer --host claude)" "launch --host claude prints the slug"
assert_eq "claude-model: inherit" "$(bash "$S" launch reviewer --host claude)" "unset claude_model inherits the parent"
assert_contains "$(bash "$S" show)" "[claude] claude_model" "show lists the claude section"
assert_contains "$(bash "$S" show)" "ICHY_MODE_CLAUDE_MODEL > claude_model > inherit parent" "show states claude precedence"
assert_contains "$(bash "$S" show)" "implementer claude-sonnet-5" "show lists the claude slug"

# 検出ホストが claude のときは claude 節だけを「このホストで使う」にする
out="$(ICHY_SETUP_HOST=claude bash "$S" show)"
assert_contains "$out" "[claude] claude_model（Task の model、このホストで使う）" "claude show marks the claude section as used"
assert_contains "$out" "[pi] provider / model / effort（このホストでは使わない）" "claude show marks the pi section as unused"
assert_contains "$out" "[cursor] cursor_model（Task の model、このホストでは使わない）" "claude show marks the cursor section as unused"

# 別ホストのセクションを指す slug フィールドは書き込み先を明示しない限り拒否する（exit 2）
reject_case() { # <host> <expected> <args...>
  local host="$1" expected="$2" cfg ec
  shift 2
  cfg="$tmpd/reject-$host.conf"
  rm -f "$cfg"
  set +e
  ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST="$host" bash "$S" "$@" >"$cfg.out" 2>"$cfg.err"
  ec=$?
  set -e
  assert_status 2 "$ec" "reject on $host: $*"
  assert_contains "$(cat "$cfg.err")" "$expected" "reject on $host names $expected"
  [[ ! -e "$cfg" ]] || fail "rejected set on $host must not create the config"
}
reject_case pi "--host cursor" set implementer --cursor-model cursor-slug
reject_case pi "--host claude" set implementer --claude-model claude-sonnet-5
reject_case cursor "--host claude" set implementer --claude-model claude-sonnet-5
reject_case claude "--host cursor" set implementer --cursor-model cursor-slug

# 既存ファイルは拒否で不変。空文字の削除も拒否する。
keep="$tmpd/keep-reject.conf"
cat >"$keep" <<'EOF'
[pi]
implementer_model=keep-pi
[cursor]
implementer_cursor_model=keep-me
[claude]
EOF
cp "$keep" "$keep.before"
set +e
ICHY_SETUP_CONFIG="$keep" ICHY_SETUP_HOST=claude bash "$S" set implementer --cursor-model other >"$keep.out" 2>"$keep.err"
ec=$?
set -e
assert_status 2 "$ec" "reject leaves an existing config unchanged"
cmp -s "$keep" "$keep.before" || fail "rejected cursor slug changed the config"
assert_contains "$(cat "$keep.err")" "--host cursor" "reject of an existing config names --host cursor"

set +e
ICHY_SETUP_CONFIG="$keep" ICHY_SETUP_HOST=pi bash "$S" set implementer --cursor-model "" >"$keep.out" 2>"$keep.err"
ec=$?
set -e
assert_status 2 "$ec" "empty cursor slug is rejected on pi"
cmp -s "$keep" "$keep.before" || fail "rejected empty cursor slug changed the config"

# provider/model/thinking の note は従来どおり出す（slug の note は exit 2 に変わった）
note_case() { # <host> <expected> <args...>
  local host="$1" expected="$2" cfg
  shift 2
  cfg="$tmpd/note-$host.conf"
  ICHY_SETUP_CONFIG="$cfg" ICHY_SETUP_HOST="$host" bash "$S" "$@" >/dev/null 2>"$cfg.err"
  assert_contains "$(cat "$cfg.err")" "$expected" "note on $host: $expected"
}
note_case claude "provider/model/thinking are not used on the claude host (use --claude-model)" \
  set implementer --model some-model

# pi フィールドだけを書いても [claude] の見出しは作る（空の節でも読める）
printf '' >"$tmpd/pi-only.conf"
ICHY_SETUP_CONFIG="$tmpd/pi-only.conf" ICHY_SETUP_HOST=pi bash "$S" set techlead --model anthro/x >/dev/null
grep -q '^\[claude\]$' "$tmpd/pi-only.conf" || fail "pi-only set must keep the claude heading"

bash "$S" set reviewer --claude-model=claude-opus-5-5 --host claude >/dev/null
assert_eq "claude-opus-5-5" "$(get_value reviewer claude_model)" "equals form sets claude_model"
bash "$S" set implementer --claude-model "" --host claude >/dev/null
expect_status 1 "empty claude_model deletes the key" get implementer claude_model
assert_not_contains "$(cat "$tmpd/claude.conf")" "implementer_claude_model=" "empty value removes the claude key"
assert_eq "claude-opus-5-5" "$(get_value reviewer claude_model)" "clearing one role keeps the other"
bash "$S" unset reviewer >/dev/null
expect_status 1 "unset clears claude_model" get reviewer claude_model

for bad in 'has space' 'semi;colon' '$(id)' '--offline' 'slug[xhigh]'; do
  expect_status 2 "unsafe claude_model rejected: $bad" set reviewer --claude-model "$bad" --host claude
done

printf 'implementer_claude_model=--offline\n' >"$tmpd/bad-claude.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad-claude.conf" bash "$S" validate >/dev/null 2>"$tmpd/vald.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects an invalid claude_model"
assert_contains "$(cat "$tmpd/vald.err")" "invalid implementer_claude_model" "validate names the bad claude_model"

# claude ホストの --inherit は claude_model にだけ記録する
ICHY_SETUP_CONFIG="$tmpd/claude.conf" ICHY_SETUP_HOST=pi \
  bash "$S" set implementer --provider cmd --model keep-pi --thinking low >/dev/null
ICHY_SETUP_CONFIG="$tmpd/claude.conf" ICHY_SETUP_HOST=claude bash "$S" set implementer --inherit >/dev/null
body="$(cat "$tmpd/claude.conf")"
assert_contains "$body" "implementer_claude_model=inherit" "claude --inherit records claude_model"
assert_contains "$body" "implementer_model=keep-pi" "claude --inherit leaves the pi keys alone"
assert_eq "keep-pi" "$(ICHY_SETUP_CONFIG="$tmpd/claude.conf" bash "$S" get implementer model)" "claude --inherit keeps the pi model readable"
expect_status 1 "a recorded claude inherit reads as unset" get implementer claude_model
assert_eq "claude-model: inherit" \
  "$(ICHY_SETUP_CONFIG="$tmpd/claude.conf" ICHY_SETUP_HOST=claude bash "$S" launch implementer --host claude)" \
  "launch --host claude prints inherit for a recorded inherit"

# 見出しの無い旧ファイルの claude_model も claude セクションとして読む
printf 'reviewer_model=flat-pi\nreviewer_claude_model=flat-claude\n' >"$tmpd/flat-claude.conf"
assert_eq "flat-claude" "$(ICHY_SETUP_CONFIG="$tmpd/flat-claude.conf" bash "$S" get reviewer claude_model)" \
  "a headerless claude_model is the claude section"
assert_eq "flat-pi" "$(ICHY_SETUP_CONFIG="$tmpd/flat-claude.conf" ICHY_SETUP_HOST=claude bash "$S" get reviewer model)" \
  "a headerless model is still the pi section"
assert_eq "ok: $tmpd/flat-claude.conf" "$(ICHY_SETUP_CONFIG="$tmpd/flat-claude.conf" bash "$S" validate)" "validate accepts claude_model"

grep -qF -- '--inherit' "$ROOT/skills/ichy-setup/SKILL.md" || fail "SKILL.md should mention: --inherit"
grep -qF -- 'role_field=inherit' "$ROOT/skills/ichy-setup/SKILL.md" || fail "SKILL.md should mention: role_field=inherit"

for f in "$ROOT"/skills/*/SKILL.md; do
  awk '
    /^[[:space:]]*```/ { inblock = !inblock; c = 0; d = 0; next }
    inblock {
      if ($0 ~ /--cursor-model/) c = 1
      if ($0 ~ /--claude-model/) d = 1
      if (c && d) { print FILENAME ": a code block runs both host slug flags" > "/dev/stderr"; bad = 1 }
    }
    END { exit(bad ? 1 : 0) }
  ' "$f" || fail "${f##*/} must not run both host slug flags in one code block"
done

# --- fallback list ----------------------------------------------------------
fb="$tmpd/fb.conf"
ICHY_SETUP_CONFIG="$fb" bash "$S" set implementer --fallback 'prov-a/model-a, inherit' >/dev/null
assert_eq "prov-a/model-a,inherit" "$(ICHY_SETUP_CONFIG="$fb" bash "$S" get implementer fallback)" \
  "fallback roundtrip trims spaces"
assert_contains "$(cat "$fb")" "implementer_fallback=prov-a/model-a,inherit" "fallback is stored in the file"
assert_contains "$(cat "$fb")" "[pi]" "fallback lives in the pi section"
assert_eq "pi" "$(ICHY_SETUP_CONFIG="$fb" bash "$S" launch implementer)" \
  "launch argv omits an unset pi model even when fallback is set"

ICHY_SETUP_CONFIG="$fb" bash "$S" set implementer --provider alpha --model alpha-model --fallback 'prov-a/model-a,inherit' >/dev/null
assert_eq "pi --provider alpha --model alpha-model" "$(ICHY_SETUP_CONFIG="$fb" bash "$S" launch implementer)" \
  "launch argv does not include fallback"

ICHY_SETUP_CONFIG="$fb" bash "$S" set reviewer --model inherit --fallback inherit >/dev/null
assert_eq "inherit" "$(ICHY_SETUP_CONFIG="$fb" bash "$S" get reviewer fallback)" \
  "fallback inherit is returned"
set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" get reviewer model >/dev/null 2>"$tmpd/fb-model.err"
ec=$?
set -e
assert_status 1 "$ec" "a model inherit marker is still unset"

show_fb="$(ICHY_SETUP_CONFIG="$fb" bash "$S" show)"
assert_contains "$show_fb" "fallback（利用上限の代替。未設定は -）" "show names fallback"
printf '%s\n' "$show_fb" | grep -E '^reviewer[[:space:]]+inherit$' >/dev/null ||
  fail "show lists a fallback inherit"
printf '%s\n' "$show_fb" | grep -E '^implementer[[:space:]]+prov-a/model-a,inherit$' >/dev/null ||
  fail "show lists a concrete fallback"

set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" set techlead --fallback 'not-a-pair' >/dev/null 2>"$tmpd/fb-bad.err"
ec=$?
set -e
assert_status 2 "$ec" "fallback without a slash is rejected"
set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" set techlead --fallback 'a/b,,c/d' >/dev/null 2>"$tmpd/fb-bad.err"
ec=$?
set -e
assert_status 2 "$ec" "empty fallback piece is rejected"
set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" set techlead --fallback '--offline' >/dev/null 2>"$tmpd/fb-bad.err"
ec=$?
set -e
assert_status 2 "$ec" "fallback option injection is rejected"
assert_not_contains "$(cat "$fb")" "techlead_fallback=" "rejected fallback is not stored"

ICHY_SETUP_CONFIG="$fb" bash "$S" set implementer --fallback '' >/dev/null
set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" get implementer fallback >/dev/null 2>"$tmpd/fb-empty.err"
ec=$?
set -e
assert_status 1 "$ec" "empty fallback deletes the key"
assert_not_contains "$(cat "$fb")" "implementer_fallback=" "empty fallback removes the key"
assert_eq "inherit" "$(ICHY_SETUP_CONFIG="$fb" bash "$S" get reviewer fallback)" \
  "clearing one fallback keeps the other"

ICHY_SETUP_CONFIG="$fb" bash "$S" set implementer --fallback 'prov-a/model-a' >/dev/null
ICHY_SETUP_CONFIG="$fb" bash "$S" unset implementer >/dev/null
set +e
ICHY_SETUP_CONFIG="$fb" bash "$S" get implementer fallback >/dev/null
ec=$?
set -e
assert_status 1 "$ec" "unset clears fallback"

printf 'implementer_fallback=prov-a/model-a\n' >"$tmpd/flat-fb.conf"
assert_eq "prov-a/model-a" "$(ICHY_SETUP_CONFIG="$tmpd/flat-fb.conf" bash "$S" get implementer fallback)" \
  "a headerless fallback is the pi section"
assert_eq "ok: $tmpd/flat-fb.conf" "$(ICHY_SETUP_CONFIG="$tmpd/flat-fb.conf" bash "$S" validate)" \
  "validate accepts a fallback list"

printf 'implementer_fallback=bad value\n' >"$tmpd/bad-fb.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad-fb.conf" bash "$S" validate >/dev/null 2>"$tmpd/bad-fb.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects an invalid fallback"
assert_contains "$(cat "$tmpd/bad-fb.err")" "invalid implementer_fallback" "validate names the bad fallback"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad-fb.conf" bash "$S" get implementer fallback >/dev/null 2>"$tmpd/bad-fb-get.err"
ec=$?
set -e
assert_status 2 "$ec" "get rejects an invalid fallback"
printf 'implementer_model=alpha-model\nimplementer_fallback=--offline\n' >"$tmpd/bad-fb-launch.conf"
set +e
ICHY_SETUP_CONFIG="$tmpd/bad-fb-launch.conf" bash "$S" launch implementer >/dev/null 2>"$tmpd/bad-fb-launch.err"
ec=$?
set -e
assert_status 2 "$ec" "launch rejects an invalid fallback"

ICHY_PI="$tmpd/bin/pi" ICHY_SETUP_CONFIG="$tmpd/fb-check.conf" \
  bash "$S" set implementer --fallback 'alpha/alpha-model,inherit' --check >/dev/null ||
  fail "--check should accept a listed fallback entry"
assert_eq "alpha/alpha-model,inherit" \
  "$(ICHY_SETUP_CONFIG="$tmpd/fb-check.conf" bash "$S" get implementer fallback)" \
  "--check writes the fallback list"
set +e
ICHY_PI="$tmpd/bin/pi" ICHY_SETUP_CONFIG="$tmpd/fb-check.conf" \
  bash "$S" set reviewer --fallback 'alpha/no-such' --check >/dev/null 2>"$tmpd/fb-check.err"
ec=$?
set -e
assert_status 2 "$ec" "--check rejects an unknown fallback entry"
assert_contains "$(cat "$tmpd/fb-check.err")" "model not found" "--check names the missing fallback"
set +e
ICHY_SETUP_CONFIG="$tmpd/fb-check.conf" bash "$S" get reviewer fallback >/dev/null
ec=$?
set -e
assert_status 1 "$ec" "failed fallback --check does not write"
ICHY_PI="$tmpd/nope-pi" ICHY_SETUP_CONFIG="$tmpd/fb-inh.conf" \
  bash "$S" set techlead --fallback inherit --check >/dev/null ||
  fail "--check must skip an inherit-only fallback when pi is missing"
assert_eq "inherit" "$(ICHY_SETUP_CONFIG="$tmpd/fb-inh.conf" bash "$S" get techlead fallback)" \
  "inherit-only fallback is stored without --check calling pi"

ICHY_SETUP_CONFIG="$tmpd/fb-note.conf" ICHY_SETUP_HOST=claude \
  bash "$S" set reviewer --fallback 'prov-a/model-b' >/dev/null 2>"$tmpd/fb-note.err"
assert_contains "$(cat "$tmpd/fb-note.err")" "fallback is not used on the claude host" \
  "writing fallback on claude notes that it is unused"
assert_contains "$(cat "$tmpd/fb-note.conf")" "reviewer_fallback=prov-a/model-b" \
  "fallback is still stored from the claude host"

# --- pool: ordered candidates per role (pi); the first entry is the primary ---
# A pool entry is provider/model: an @ is part of the model id, never an effort.
# Without pi (ICHY_PI points nowhere) the stored pool is used as is.
pc="$tmpd/pool.conf"
nopi="$tmpd/nope-pi"
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" ICHY_SETUP_HOST=pi \
  bash "$S" set implementer --pool 'alpha/alpha-model@high, cursor/claude-opus-5.5@300k , beta/beta-model' >/dev/null
assert_eq "alpha/alpha-model@high,cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get implementer pool)" "pool roundtrip trims spaces and keeps @ in the model id"
assert_contains "$(cat "$pc")" "implementer_pool=alpha/alpha-model@high,cursor/claude-opus-5.5@300k,beta/beta-model" "pool is stored"
assert_contains "$(sed -n '/^\[pi\]/,/^\[cursor\]/p' "$pc")" "implementer_pool=" "pool lives in the pi section"

# AC-002: an @ is part of the model id, so these are valid lists
for good in 'alpha/m1@bogus' 'alpha/b@high@low' 'cursor/claude-opus-5.5@300k'; do
  ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$tmpd/pool-good.conf" bash "$S" set implementer --pool "$good" >/dev/null ||
    fail "a pool entry with @ in the model id is accepted: $good"
  assert_eq "$good" "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$tmpd/pool-good.conf" bash "$S" get implementer pool)" \
    "a pool entry with @ reads back as is: $good"
done
# AC-002: invalid lists are refused and leave the file unchanged
before="$(cksum <"$pc")"
for bad in 'm1' 'alpha/m1,' ',alpha/m1' 'alpha/m1,,beta/m2' 'inherit' '/m1' 'alpha/' 'alpha/m 1'; do
  set +e
  ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" set implementer --pool "$bad" >/dev/null 2>&1
  ec=$?
  set -e
  assert_status 2 "$ec" "invalid pool is refused: $bad"
done
assert_eq "$before" "$(cksum <"$pc")" "refused pools do not change the file"

# AC-003: provider / model come from the first entry; a pool has no thinking
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" set reviewer --provider old --model old-model --thinking low >/dev/null
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" set reviewer --provider old --model old-model \
  --pool 'cursor/claude-opus-5.5@300k, beta/beta-model' >/dev/null 2>"$tmpd/pool-note.err"
assert_contains "$(cat "$tmpd/pool-note.err")" "reviewer has a pool" "setting single fields beside a pool notes that the pool wins"
assert_eq "cursor" "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get reviewer provider)" "primary provider is the first entry"
assert_eq "claude-opus-5.5@300k" "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get reviewer model)" \
  "primary model keeps the @ part"
set +e
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get reviewer thinking >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "a pool carries no thinking"
assert_eq "pi --provider cursor --model claude-opus-5.5@300k" \
  "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" launch reviewer)" "launch uses the primary entry"
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" set staff --pool 'alpha/alpha-model@high' >/dev/null
assert_eq "pi --provider alpha --model alpha-model@high" \
  "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" launch staff)" "an old @effort entry is read as a model id"
set +e
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get staff thinking >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "an old @effort entry gives no thinking"

# AC-004: entries pi does not list are dropped when the pool is read
cat >"$tmpd/bin/pi-list" <<'FAKE'
#!/usr/bin/env bash
[[ -n "${PI_LIST_CALLS:-}" ]] && printf 'x\n' >>"$PI_LIST_CALLS"
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  printf 'cursor claude-opus-5.5@300k 300K 64K yes yes\n'
  printf 'beta beta-model 1M 1K yes no\n'
  printf 'solo solo-model 1M 1K yes no\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/bin/pi-list"
pf="$tmpd/pool-filter.conf"
printf '[pi]\nimplementer_pool=alpha/alpha-model@high,cursor/claude-opus-5.5@300k,beta/beta-model\nimplementer_provider=single\nimplementer_model=single-model\n' >"$pf"
assert_eq "cursor/claude-opus-5.5@300k,beta/beta-model" \
  "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer pool)" \
  "get pool drops entries pi does not list and keeps the order"
assert_eq "cursor" "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer provider)" \
  "the primary provider is the first listed entry"
assert_eq "claude-opus-5.5@300k" "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer model)" \
  "the primary model is the first listed entry"
: >"$tmpd/pi-list.calls"
assert_eq "pi --provider cursor --model claude-opus-5.5@300k" \
  "$(PI_LIST_CALLS="$tmpd/pi-list.calls" ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" launch implementer)" \
  "launch uses the first listed entry"
assert_eq "1" "$(wc -l <"$tmpd/pi-list.calls" | tr -d ' ')" "launch reads the model list once"
assert_contains "$(cat "$pf")" "implementer_pool=alpha/alpha-model@high,cursor/claude-opus-5.5@300k,beta/beta-model" \
  "reading the pool does not rewrite the stored value"
# NFR-001: get and show also read the model list at most once per process
for field in pool provider model; do
  : >"$tmpd/pi-list.calls"
  PI_LIST_CALLS="$tmpd/pi-list.calls" ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" \
    bash "$S" get implementer "$field" >/dev/null
  assert_eq "1" "$(wc -l <"$tmpd/pi-list.calls" | tr -d ' ')" "get implementer $field reads the model list once"
done
: >"$tmpd/pi-list.calls"
PI_LIST_CALLS="$tmpd/pi-list.calls" ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" \
  bash "$S" show >"$tmpd/pool-show.out"
assert_eq "1" "$(wc -l <"$tmpd/pi-list.calls" | tr -d ' ')" "show reads the model list once"
# show: the pi table uses the first listed entry; the pool row keeps the stored value
assert_eq "cursor claude-opus-5.5@300k -" \
  "$(awk '$1 == "implementer" { print $2, $3, $4; exit }' "$tmpd/pool-show.out")" \
  "show prints the first listed entry as the primary"
assert_contains "$(cat "$tmpd/pool-show.out")" \
  "implementer  alpha/alpha-model@high,cursor/claude-opus-5.5@300k,beta/beta-model" \
  "show prints the stored pool as is"

# a model list that is only a header drops every entry: the pool reads as unset
cat >"$tmpd/bin/pi-header" <<'FAKE'
#!/usr/bin/env bash
if [[ "${1:-}" == "--list-models" ]]; then
  printf 'provider model context max-out thinking images\n'
  exit 0
fi
exit 1
FAKE
chmod +x "$tmpd/bin/pi-header"
set +e
ICHY_PI="$tmpd/bin/pi-header" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer pool >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "a header-only model list leaves no usable pool"
assert_eq "single" "$(ICHY_PI="$tmpd/bin/pi-header" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer provider)" \
  "a header-only model list falls back to the single provider"
assert_eq "single-model" "$(ICHY_PI="$tmpd/bin/pi-header" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer model)" \
  "a header-only model list falls back to the single model"

# AC-005: a pool with no listed entry counts as no pool
printf '[pi]\nimplementer_pool=alpha/gone,gamma/gone@300k\nimplementer_provider=solo\nimplementer_model=solo-model\nimplementer_thinking=low\n' >"$pf"
set +e
ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer pool >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "a pool with no listed entry reads as unset"
assert_eq "solo" "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer provider)" \
  "an empty usable pool falls back to the single provider"
assert_eq "solo-model" "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer model)" \
  "an empty usable pool falls back to the single model"
assert_eq "low" "$(ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer thinking)" \
  "an empty usable pool falls back to the single thinking"

# AC-006: a failing pi --list-models keeps the stored pool
cat >"$tmpd/bin/pi-fail" <<'FAKE'
#!/usr/bin/env bash
exit 1
FAKE
chmod +x "$tmpd/bin/pi-fail"
assert_eq "alpha/gone,gamma/gone@300k" \
  "$(ICHY_PI="$tmpd/bin/pi-fail" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer pool)" \
  "a failing model list returns the stored pool"
assert_eq "alpha/gone,gamma/gone@300k" \
  "$(ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pf" bash "$S" get implementer pool)" \
  "a missing pi returns the stored pool"

# AC-005: a hand-written invalid pool line is reported by validate
sed -i.bak '/^\[pi\]/a techlead_pool=bad' "$pc"
set +e
ICHY_SETUP_CONFIG="$pc" bash "$S" validate >"$tmpd/pool-val.out" 2>"$tmpd/pool-val.err"
ec=$?
set -e
assert_status 2 "$ec" "validate rejects a hand-written invalid pool"
assert_contains "$(cat "$tmpd/pool-val.err")" "invalid techlead_pool: bad" "validate names the bad pool"
set +e
ICHY_PI="$tmpd/bin/pi-list" ICHY_SETUP_CONFIG="$pc" bash "$S" get techlead pool >/dev/null 2>"$tmpd/pool-get-bad.err"
ec=$?
set -e
assert_status 2 "$ec" "get rejects a hand-written invalid pool"
sed -i.bak '/^techlead_pool=bad$/d' "$pc"

# AC-006: unset clears the pool
ICHY_SETUP_CONFIG="$pc" bash "$S" unset implementer >/dev/null
set +e
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$pc" bash "$S" get implementer pool >/dev/null 2>&1
ec=$?
set -e
assert_status 1 "$ec" "unset clears the pool"

# AC-007: a pool written on a non-pi host is noted (it is not used there)
ICHY_SETUP_CONFIG="$tmpd/pool-note.conf" ICHY_SETUP_HOST=cursor \
  bash "$S" set reviewer --pool 'alpha/alpha-model@low' >/dev/null 2>"$tmpd/pool-cursor.err"
assert_contains "$(cat "$tmpd/pool-cursor.err")" "pool is not used on the cursor host" \
  "writing a pool on cursor notes that it is unused"
assert_contains "$(cat "$tmpd/pool-note.conf")" "reviewer_pool=alpha/alpha-model@low" \
  "pool is still stored from the cursor host"

# --check does not refuse pool entries pi does not list (they are dropped on read)
ICHY_PI="$tmpd/bin/pi" ICHY_SETUP_CONFIG="$tmpd/pool-check.conf" \
  bash "$S" set implementer --pool 'alpha/alpha-model, alpha/no-such@300k' --check >/dev/null ||
  fail "--check accepts a pool with an unlisted entry"
assert_contains "$(cat "$tmpd/pool-check.conf")" "implementer_pool=alpha/alpha-model,alpha/no-such@300k" \
  "--check stores the pool as given"
ICHY_PI="$nopi" ICHY_SETUP_CONFIG="$tmpd/pool-check2.conf" \
  bash "$S" set implementer --pool 'alpha/no-such' --check >/dev/null ||
  fail "--check with only a pool needs no pi"
set +e
ICHY_PI="$tmpd/bin/pi" ICHY_SETUP_CONFIG="$tmpd/pool-check.conf" \
  bash "$S" set implementer --provider alpha --model no-such --check >/dev/null 2>&1
ec=$?
set -e
assert_status 2 "$ec" "--check still rejects an unlisted single model beside a pool"

# --- pdm はロールではない: 既存の pdm_* は読み込み時に消え、書き戻されない ---
mig="$tmpd/pdm-mig.conf"
printf '# keep\n[pi]\npdm_provider=pp\npdm_model=pm\nreviewer_model=rm\n[cursor]\npdm_cursor_model=slug\nreviewer_cursor_model=rs\n[claude]\npdm_claude_model=cl\n' >"$mig"
ICHY_SETUP_CONFIG="$mig" bash "$S" validate >/dev/null 2>&1
assert_not_contains "$(cat "$mig")" "pdm_" "migration removes every pdm_* key"
assert_contains "$(cat "$mig")" "reviewer_model=rm" "migration keeps other keys"
assert_contains "$(cat "$mig")" "reviewer_cursor_model=rs" "migration keeps the cursor keys"
assert_contains "$(cat "$mig")" "# keep" "migration keeps comments"
sum1="$(cksum <"$mig")"
touch -d '2001-01-01' "$mig"
ICHY_SETUP_CONFIG="$mig" bash "$S" show >/dev/null 2>&1
assert_eq "$sum1" "$(cksum <"$mig")" "migration is idempotent"
assert_eq "2001-01-01" "$(date -r "$mig" +%F)" "no pdm key means no rewrite"
ICHY_SETUP_CONFIG="$mig" bash "$S" set reviewer --model rm2 >/dev/null
assert_not_contains "$(cat "$mig")" "pdm_" "set does not regenerate pdm keys"
show="$(ICHY_SETUP_CONFIG="$mig" ICHY_SETUP_HOST=pi bash "$S" show)"
assert_not_contains "$show" "PdM 起動コマンド" "show has no PdM launch line"
assert_not_contains "$show" "PdM:" "show has no PdM guidance"
assert_not_contains "$show" "pdm " "show has no pdm row"
for h in cursor claude; do
  assert_not_contains "$(ICHY_SETUP_CONFIG="$mig" ICHY_SETUP_HOST=$h bash "$S" show)" "PdM:" "$h show has no PdM line"
done
for cmd in "set pdm --model x" "unset pdm" "launch pdm" "get pdm model" "range pdm"; do
  set +e
  ICHY_SETUP_CONFIG="$mig" bash "$S" $cmd >/dev/null 2>"$tmpd/pdm.err"
  ec=$?
  set -e
  assert_status 2 "$ec" "$cmd is refused"
  assert_contains "$(cat "$tmpd/pdm.err")" "unknown role: pdm" "$cmd names the unknown role"
done
assert_not_contains "$(cat "$mig")" "pdm_" "refused pdm commands write nothing"
# split file 移行（ICHY_SETUP_CONFIG なし）でも pdm_* は消える
mdir="$tmpd/mig-dir"
mkdir -p "$mdir"
printf 'pdm_model=x\nreviewer_model=y\n' >"$mdir/models.conf"
assert_contains "$(env -u ICHY_SETUP_CONFIG ICHY_SETUP_CONFIG_DIR="$mdir" bash "$S" show 2>&1)" "removed pdm_*" "config dir migration reports the removal"
assert_not_contains "$(cat "$mdir/models.conf")" "pdm_" "config dir migration removes pdm keys"
assert_contains "$(cat "$mdir/models.conf")" "reviewer_model=y" "config dir migration keeps other keys"

echo "test-ichy-models: OK"
