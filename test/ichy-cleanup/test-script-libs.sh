#!/usr/bin/env bash
# スクリプトが共有する *-lib.sh: 定義が1か所だけにあること、source したときの状態、
# front matter の読み書き、ライブラリだけを置いたツリーでの動作、SKILL.md から移した契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CLEANUP="$ROOT/skills/ichy-cleanup/scripts"
SETUP="$ROOT/skills/ichy-setup/scripts"
MODE="$ROOT/skills/ichy-mode"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-script-libs: FAIL: $*" >&2
  exit 1
}

eq() { # <got> <want> <label>
  [[ "$1" == "$2" ]] || fail "$3: got [$1], want [$2]"
}

has() { # <file> <text>
  grep -qF -- "$2" "$1" || fail "missing in ${1#"$ROOT"/}: $2"
}

lacks() { # <file> <text>
  ! grep -qF -- "$2" "$1" || fail "unexpected in ${1#"$ROOT"/}: $2"
}

# --- 定義は1か所だけ ---------------------------------------------------------

definitions() { # <function>; prints the files that define it, one per definition
  { grep -rE "^[[:space:]]*(function[[:space:]]+)?$1[[:space:]]*\(\)" "$ROOT/bin" "$ROOT"/skills/*/scripts || true; } |
    sed -e 's/:.*//' -e 's#.*/##'
}

eq "$(definitions truncate_slug_chars)" "" "truncate_slug_chars"
eq "$(definitions yaml_escape)" "frontmatter-lib.sh" "yaml_escape"
eq "$(definitions fm_read)" "frontmatter-lib.sh" "fm_read"

host_functions="claim_os_host claim_config_path claim_machine_name_ok claim_list_has
  claim_parse_machine_name claim_warn_host_config claim_load_host_config claim_refresh_host
  claim_resolve_host claim_self_host claim_host_relation"
slug_functions="claim_slug_ok claim_truncate_slug claim_slug_from_title"
mutex_functions="claim_require_ttl claim_ensure_dir claim_ensure_tmp_dir claim_lock_timeout
  claim_dir_age claim_mutex_read claim_mutex_basename_ok claim_mutex_remove claim_mutex_stale
  claim_mutex_create_meta claim_mutex_clear claim_mutex_clear_empty claim_now_ms claim_mutex_wait
  claim_mutex_steal claim_mutex_acquire claim_mutex_release"
claim_functions="claim_self_harness claim_known_harness claim_holder claim_self_owner claim_proc_comm
  claim_proc_ppid claim_agent_pid claim_reset_fields claim_load claim_is_ours claim_apply_heartbeat
  claim_classify claim_file_for_sessions claim_write"

check_owner() { # <file> <function>...
  local file="$1" name
  shift
  for name in "$@"; do
    eq "$(definitions "$name")" "$file" "definition of $name"
  done
}
# 関数名の一覧は空白で分ける。
check_owner claim-host-lib.sh $host_functions
check_owner slug-lib.sh $slug_functions
check_owner claim-mutex-lib.sh $mutex_functions
check_owner claim.sh $claim_functions

[[ "$(wc -l <"$CLEANUP/claim.sh")" -le 350 ]] || fail "claim.sh is over 350 lines"
[[ "$(wc -l <"$SETUP/ichy-models.sh")" -le 1000 ]] || fail "ichy-models.sh is over 1000 lines"

# --- claim.sh だけを source したとき ------------------------------------------

out="$(bash -euc '
  source "$1"
  shift
  for name in "$@"; do declare -F "$name" >/dev/null || printf "undefined: %s\n" "$name"; done
' _ "$CLEANUP/claim.sh" $host_functions $slug_functions $mutex_functions $claim_functions 2>&1)" ||
  fail "source claim.sh: $out"
eq "$out" "" "source claim.sh alone"

out="$(env CLAIM_HOST_STATE=ok CLAIM_HOST_NAME=evil CLAIM_HARNESS=evil CLAIM_MUTEX_POLL=evil \
  bash -euc 'source "$1"; printf "[%s][%s][%s][%s]\n" "$CLAIM_HOST_STATE" "$CLAIM_HOST_NAME" "$CLAIM_HARNESS" "$CLAIM_MUTEX_POLL"' \
  _ "$CLEANUP/claim.sh")"
eq "$out" "[][][][]" "values from the environment"

# --- slug --------------------------------------------------------------------

slug_is() { # <title> <slug>
  eq "$(bash "$CLEANUP/session-slug.sh" "$1")" "$2" "slug of [$1]"
}
slug_is 'Login   Upper  CASE' 'login-upper-case'
slug_is 'a/b\c:d*e?f"g<h>i|j' 'a-b-c-d-e-f-g-h-i-j'
slug_is '  -lead and trail-  ' 'lead-and-trail'
slug_is 'あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん' \
  'あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらり'
slug_is ':::' 'untitled'

# slug だけを使うスクリプトは、claim.sh が無いツリーで動く。
tree="$tmpd/slug-only"
mkdir -p "$tree/ichy-cleanup/scripts" "$tree/ichy-ask/scripts" "$tree/sessions"
cp "$CLEANUP/session-slug.sh" "$CLEANUP/slug-lib.sh" "$tree/ichy-cleanup/scripts/"
cp "$ROOT/skills/ichy-ask/scripts/find-ask.sh" "$tree/ichy-ask/scripts/"
printf -- '---\nstatus: ready\n---\n' >"$tree/sessions/2026-01-02-my-task-001-ASK.md"
eq "$(bash "$tree/ichy-cleanup/scripts/session-slug.sh" 'My Task')" "my-task" "session-slug.sh without claim.sh"
out="$(bash "$tree/ichy-ask/scripts/find-ask.sh" --title 'My Task' --status ready "$tree/sessions")" ||
  fail "find-ask.sh without claim.sh"
[[ "$out" == $'ready\t001\t'*/2026-01-02-my-task-001-ASK.md ]] || fail "find-ask.sh without claim.sh: [$out]"

# --- front matter ------------------------------------------------------------

escape() {
  bash -euc 'source "$1"; yaml_escape "$2"' _ "$CLEANUP/frontmatter-lib.sh" "$1"
}
eq "$(escape 'a"b\c')" 'a\"b\\c' "yaml_escape quotes and backslashes"
eq "$(escape $'a\nb\rc\td')" 'a b c d' "yaml_escape white space"

# 元のスクリプトは本体を実行するので、関数の定義だけを取り出す。
function_of() { # <file> <function>
  awk -v head="$2() {" 'index($0, head) == 1 { on = 1 } on { print } on && $0 == "}" { exit }' "$1"
}
{
  cat "$CLEANUP/frontmatter-lib.sh"
  function_of "$CLEANUP/cleanup-reviews.sh" retro_fm_field
  function_of "$CLEANUP/cleanup-reviews.sh" retro_fm_list
  function_of "$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh" retro_frontmatter_field
  function_of "$ROOT/skills/ichy-retrospective/scripts/new-retro-file.sh" frontmatter_title
  printf '"$@"\n'
} >"$tmpd/readers.sh"

doc="$tmpd/doc.md"
reads() { # <want> <function> [key]; reads $doc
  local want="$1" fn="$2"
  shift 2
  eq "$(bash -eu "$tmpd/readers.sh" "$fn" "$doc" "$@")" "$want" "$fn $* of $(head -n 2 "$doc" | tail -n 1)"
}

printf -- '---\nslug: "s" \ntitle: "s" \nsessions:\n  - "x" \n---\n' >"$doc"
reads 's' retro_fm_field slug
reads 'x' retro_fm_list sessions
reads 's" ' retro_frontmatter_field slug
reads 's" ' frontmatter_title

printf -- '---\nsessions: x\n---\n' >"$doc"
reads '' retro_fm_list sessions
reads 'x' retro_frontmatter_field sessions

printf -- '---\ntitle: "a\\\\b"\n---\n' >"$doc"
reads 'a\b' retro_fm_field title
reads 'a\b' retro_frontmatter_field title
reads 'a\\b' frontmatter_title

printf -- '---\r\nslug: "s"\r\ntitle: "s"\r\nsessions:\r\n  - "x"\r\n  - "y"\r\n---\r\n' >"$doc"
reads 's' retro_fm_field slug
reads $'x\ny' retro_fm_list sessions
reads 's' retro_frontmatter_field slug
reads $'x\ny' retro_frontmatter_field sessions
reads 's' frontmatter_title

for text in 'slug: "s"\ntitle: "s"\nsessions:\n  - "x"\n' '---\nother: 1\n---\nslug: "s"\ntitle: "s"\nsessions:\n  - "x"\n'; do
  printf -- "$text" >"$doc"
  reads '' retro_fm_field slug
  reads '' retro_fm_list sessions
  reads '' retro_frontmatter_field slug
  reads '' retro_frontmatter_field sessions
  reads '' frontmatter_title
done

# --- ichy-models.sh -----------------------------------------------------------

rc=0
bash "$SETUP/ichy-models.sh" --help >"$tmpd/help.out" 2>"$tmpd/help.err" || rc=$?
eq "$rc" 0 "ichy-models.sh --help"
[[ ! -s "$tmpd/help.out" ]] || fail "ichy-models.sh --help wrote stdout"
awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$SETUP/ichy-models.sh" >"$tmpd/help.want"
cmp -s "$tmpd/help.err" "$tmpd/help.want" || fail "ichy-models.sh --help is not its leading comment"
has "$tmpd/help.err" 'ichy-models.sh'

# パスに / が無い呼び方。
eq "$(cd "$SETUP" && ICHY_SETUP_HOST=claude bash ichy-models.sh host)" "claude" "ichy-models.sh without a slash"
(cd "$ROOT/skills/ichy-retrospective/scripts" && bash new-retro-file.sh --help) >/dev/null 2>"$tmpd/retro.err" ||
  fail "new-retro-file.sh without a slash: $(cat "$tmpd/retro.err")"

# --- SKILL.md から移した契約 ---------------------------------------------------

has "$CLEANUP/claim.sh" '# own: the session ID equals a non-empty owner, or the pid is ours under the'
has "$CLEANUP/claim.sh" '# On this host, a live pid is held and a dead pid is stale, whatever'
has "$CLEANUP/claim.sh" '# that it is stale when child_running is 0 and held when it is 1.'
has "$CLEANUP/claim.sh" '# Under an old name of this host, a live pid is held; a dead pid proves nothing,'
has "$MODE/scripts/resource-lock.sh" '# A row with a live pid is held. A dead pid under the current name or the OS name'
has "$MODE/scripts/resource-lock.sh" '# and ICHY_CLAIM_TTL_SECONDS decide. Rows of another host do not conflict.'
has "$MODE/scripts/pistack-layout-lib.sh" '# A missing .pistack/.gitignore is created with the one line `tmp/`. Unless it is'
has "$MODE/scripts/pistack-layout-lib.sh" '# not pushed. An existing one is never rewritten, a symlink included. On a'
has "$MODE/scripts/pistack-layout-lib.sh" '# The entries directly under .pistack/runs and .pistack/db move to .pistack/tmp/runs'

en="$MODE/SKILL.en.md"
has "$en" '- This script decides the targets, `範囲外`, and the safety valve from the records, and stages and commits.'
has "$en" '- If no target has a diff, it does not commit. Out-of-scope items already staged stay in the index and do not enter the commit.'
has "$en" 'This script decides whether to run `git fetch origin` and whether to align the work tree to the tip of `origin/HEAD`.'
has "$en" 'On success, stdout is one line: `fetch-origin: ` followed by `already-aligned`, `session-cached`, `fast-forward`, or `merge`.'
has "$en" '`pistack-layout.sh` creates `.pistack/.gitignore` if it is missing, and moves old `.pistack/{runs,db}` into `.pistack/tmp/`; stdout is empty.'
has "$en" 'A created `.pistack/.gitignore`, unless it is ignored, becomes one commit of only that file'
has "$en" 'The scripts decide whether it is yours, held, or expired. The PdM does not read the contents to judge.'
has "$en" 'A claim whose `child_running` is `1` is not taken automatically even past the limit'
for text in '--literal-pathspecs' 'ignored file would be overwritten' 'This command runs' \
  'The script decides targets, ' 'On conflict, undo the take-in' 'creates and one-commits' \
  'Then, if old `<cwd>/.pistack/runs`' 'A dead pid expires it;' 'If pid is empty or cannot be taken'; do
  lacks "$en" "$text"
done

ja="$MODE/SKILL.md"
has "$ja" '`pistack-layout.sh` は、無ければ `.pistack/.gitignore` を作り、旧 `.pistack/{runs,db}` を `.pistack/tmp/` へ移す。'
has "$ja" '自分の claim か、保持中か、失効かは、スクリプトが判定する。PdM は中身を読んで判定しない。'
has "$ja" '期限を過ぎても `child_running` が `1` の claim は、自動では奪わない'
for text in '既存の `.pistack/.gitignore` は symlink' 'このコマンドが `pick-resume-session.sh`' 'pid が死ねば失効し、' \
  'pid が空なら heartbeat で判定する。'; do
  lacks "$ja" "$text"
done

echo "test-script-libs: OK"
