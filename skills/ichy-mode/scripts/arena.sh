#!/usr/bin/env bash
# arena: run up to three implementer candidates in parallel for one change,
# judge them once, and graft the good parts into the main work tree once.
#
#   arena.sh candidates --pick <list>      check and print the candidates, one per line
#   arena.sh pick-judge [--parent <slug>] --judge <entry>   check and print provider= model= thinking= of the judge
#   arena.sh prepare [--cwd <dir>] [--parent <slug>] --pick <list> --judge <entry>
#                                           make worktrees and branches; prints run=<dir>
#                                           (checks the list and the judge first; exit 1 / 3 create nothing)
#   arena.sh frame   --run <dir> --arena <file> --title <t> [--review <file>]
#   arena.sh task    frame|judge|graft --run <dir> --arena <file> ...   print the task text (Task / Agent harnesses)
#   arena.sh tasks   --run <dir> --arena <file> --spec <file> [--judgement <...>]   write c<n>.task, list them
#   arena.sh fanout  --run <dir> --arena <file> --spec <file> [--judgement <abs ASK | なし>]
#                    [--efforts "<level>,<level>[,<level>]"]
#   arena.sh show-judge --run <dir>         print the judge prepare recorded (provider= model= thinking=)
#   arena.sh mark-failed --run <dir> --candidate <n|c<n>> [--reason <text>]
#                                           record a failed candidate (Task / Agent harnesses; fanout does it itself)
#   arena.sh collect --run <dir>            write c<n>.patch for each candidate; prints one
#                                           c<n> files=<n> result=<ok|failed|empty> line each,
#                                           then usable=<n> and next=<judge|finish>
#   arena.sh judge   --run <dir> --arena <file> --title <t>
#   arena.sh graft   --run <dir> --arena <file> --spec <file> --title <t> [--judgement <...>]
#   arena.sh finish  --run <dir> --arena <file>   record diffs in the ARENA file, delete worktrees and branches
#   arena.sh snapshot    --run <dir>        record the main work tree state in <run>/main.snapshot
#   arena.sh verify-main --run <dir>        compare it again: exit 0 main=unchanged, exit 1 main=changed
#
# snapshot / verify-main: the state is git status --porcelain=v1 -uall, the hash of
# git diff HEAD, and the hash of the untracked files' contents, of the main work
# tree. verify-main prints main=changed and one changed=<porcelain|diff|untracked>
# line per item that differs; a missing snapshot is an error (exit 1).
#
# Failed candidates: a candidate that exits non-zero, does not finish in time, or does not
# start is recorded in <run>/c<n>.failed, whatever the reason, and is not started again. When fanout
# itself ended early, collect records the candidates it started whose status is not 0 or missing. fanout
# exits 0 when two or more candidates succeeded. judge and graft get only the usable
# candidates: not failed, and with a non-empty patch (a candidate that changed nothing gives
# the judge nothing to score). With fewer than two usable ones, or before collect, judge, graft,
# task judge, and task graft exit 1 and start nothing. finish writes each result in the ARENA file.
#
# List: the ichy-setup model list of the harness (pi: `ichy-models.sh get pool`, provider/model,
# an @ is part of the model id, entries pi does not list are already dropped; cursor:
# `get cursor_pool`, slugs). The list is stored in LC_ALL=C order, which is not a priority.
# At least two entries are needed. --pick "<entry>,<entry>[,<entry>]" is required: the PdM
# picks the candidates from the implementer strength range (never from the list order, and
# never filled up from outside the range), in that order: every entry must be in the list,
# none repeated, and the count must be 2 to min(3, list size). Omitting --pick exits 1. An explicit empty --pick "" means fewer than two entries were in the
# range. Otherwise exit 1 (prepare creates nothing). Judge: --judge <entry> is required, one
# entry of the list that the PdM picked from the reviewer strength range, from a provider other
# than the parent (pi: PI_PROVIDER). It is checked, never replaced: an omitted --judge exits 1,
# an empty one exits 3 (no entry in the reviewer range), a value that is not exactly one list
# entry exits 1, and the parent's own provider exits 3. prepare records the judge in <run>/judge;
# judge and show-judge use it, and judge exits 1 when it is missing (nothing is started).
# Effort (pi): fanout takes one level per candidate from --efforts (in candidate order; an
# empty piece means the default). frame / judge / graft take ICHY_MODE_THINKING from the
# caller's prefix. Without a level, the start effort of the snapshot (`ichy-models.sh range`
# baseline_effort) is used; a level above max_effort is lowered to that cap, off and none
# pass nothing. max_effort is `ichy-models.sh get max_effort`; missing, non-zero, empty, or
# not one of the eight levels means high. Without a
# start effort no level is passed. frame / graft take ICHY_MODE_PROVIDER / ICHY_MODE_MODEL
# from the caller's prefix (the entry the PdM picked for that launch).
# Each step is one dispatch.sh call. frame / judge / graft run in the foreground; fanout
# starts candidates with `dispatch.sh --async` and waits for all of them.
#
# Exit: 0 ok / 1 not runnable (pool, git, arguments) / 3 no cross-provider judge /
#       124 fewer than two candidates succeeded and one did not finish in time /
#       otherwise the failing child status (fanout: fewer than two succeeded).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISPATCH="$SCRIPT_DIR/dispatch.sh"
AWAIT="$SCRIPT_DIR/dispatch-await.sh"
MODELS="$SCRIPT_DIR/../../ichy-setup/scripts/ichy-models.sh"
MAX_CANDIDATES=3
MIN_USABLE=2

# Prompt language: en only when ichy-models.sh get language prints en.
prompt_language() {
  local out=""
  if [[ -x "$MODELS" ]]; then
    out="$("$MODELS" get language 2>/dev/null || true)"
  fi
  if [[ "$out" == en ]]; then
    printf 'en\n'
  else
    printf 'ja\n'
  fi
}
PROMPT_LANG="$(prompt_language)"

# Effort cap from models.conf. Missing script, non-zero, empty, or a word
# outside the eight levels means high. Resolved once per process.
max_effort() {
  local out=""
  if [[ -x "$MODELS" ]]; then
    out="$("$MODELS" get max_effort 2>/dev/null || true)"
  fi
  case "$out" in
    off | none | minimal | low | medium | high | xhigh | max) printf '%s\n' "$out" ;;
    *) printf 'high\n' ;;
  esac
}
MAX_EFFORT="$(max_effort)"

effort_rank() { # <level>; off/none=0 .. max=6; unknown fails
  case "$1" in
    off | none) printf '0' ;;
    minimal) printf '1' ;;
    low) printf '2' ;;
    medium) printf '3' ;;
    high) printf '4' ;;
    xhigh) printf '5' ;;
    max) printf '6' ;;
    *) return 1 ;;
  esac
}

die() {
  echo "arena: $*" >&2
  exit 1
}

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

# pool_entries: prints the host's model list, one entry per line (none when unset)
pool_entries() {
  local pool field=pool
  if [[ "$(arena_host)" == "cursor" ]]; then
    field=cursor_pool
  fi
  pool="$("$MODELS" get "$field" 2>/dev/null || true)"
  [[ -n "$pool" ]] || return 0
  printf '%s\n' "$pool" | tr ',' '\n'
}

# cap_effort <level>: the level a child gets. The level is lowered to
# MAX_EFFORT; off, none, and an empty value give nothing. A cap of off or
# none also gives nothing. Any other word fails.
cap_effort() {
  local level="$1" rank_level rank_cap
  case "$level" in
    "" | off | none) printf ''; return 0 ;;
  esac
  rank_level="$(effort_rank "$level")" || return 1
  case "$MAX_EFFORT" in
    off | none) printf ''; return 0 ;;
  esac
  rank_cap="$(effort_rank "$MAX_EFFORT")" || rank_cap=4
  if [[ "$rank_level" -gt "$rank_cap" ]]; then
    printf '%s' "$MAX_EFFORT"
  else
    printf '%s' "$level"
  fi
}

# start_effort: the snapshot start effort, capped (empty when there is none).
start_effort() {
  local e
  e="$("$MODELS" range implementer 2>/dev/null | sed -n 's/^baseline_effort=//p' | head -n1 || true)"
  cap_effort "$e" 2>/dev/null || true
}

# no_current <effort>: prints "-u PI_REASONING_LEVEL" when no level is passed
# on purpose (the start effort, or the caller's ICHY_MODE_THINKING, is off or
# none, or max_effort is off or none). An unknown start effort (empty) leaves
# dispatch's own order alone, unless the cap itself passes no level.
no_current() {
  local e
  [[ -z "$1" ]] || return 0
  case "$MAX_EFFORT" in
    off | none) printf '%s' "-u PI_REASONING_LEVEL"; return 0 ;;
  esac
  e="${ICHY_MODE_THINKING:-}"
  if [[ -z "$e" ]]; then
    e="$("$MODELS" range implementer 2>/dev/null | sed -n 's/^baseline_effort=//p' | head -n1 || true)"
  fi
  case "$e" in
    off | none) printf '%s' "-u PI_REASONING_LEVEL" ;;
  esac
}

# launch_effort: the caller's ICHY_MODE_THINKING (capped), else the start effort.
launch_effort() {
  local e
  if [[ -n "${ICHY_MODE_THINKING:-}" ]]; then
    e="$(cap_effort "$ICHY_MODE_THINKING")" || die "invalid ICHY_MODE_THINKING: $ICHY_MODE_THINKING"
    printf '%s' "$e"
    return 0
  fi
  start_effort
}

# entry_parts <entry>: prints provider, model, thinking on three lines.
# Same split as ichy-models.sh: the model is everything after the first /
# (an @ is part of the model id), and a pool entry carries no thinking.
entry_parts() {
  printf '%s\n%s\n\n' "${1%%/*}" "${1#*/}"
}

# arena_host: the host that decides where the pool comes from and how the judge
# is chosen. pi and cursor run arena; claude does not (every Claude Code model is
# Anthropic, so no judge from another vendor exists).
arena_host() {
  "$MODELS" host 2>/dev/null || printf 'pi'
}

require_arena_host() {
  local host
  host="$(arena_host)"
  case "$host" in
    pi | cursor) ;;
    *)
      echo "arena: this harness ($host) has no judge from another vendor; arena does not start" >&2
      exit 3
      ;;
  esac
}

# require_pi_only <command>: frame / fanout / judge / graft start children with
# dispatch.sh (pi). On cursor the PdM starts the same texts with Task (see tasks / task).
require_pi_only() {
  local host
  host="$(arena_host)"
  if [[ "$host" != "pi" ]]; then
    echo "arena: $1 starts children with dispatch.sh (pi); on $host use tasks / task and Task" >&2
    exit 1
  fi
}

# slug_vendor <model slug>: the vendor of a Cursor slug (the provider for that host)
slug_vendor() {
  local s="$1"
  case "$s" in
    claude*) printf 'anthropic\n' ;;
    gpt* | o1* | o3* | o4* | codex*) printf 'openai\n' ;;
    gemini*) printf 'google\n' ;;
    grok*) printf 'xai\n' ;;
    *) printf '%s\n' "${s%%[-._/:]*}" ;;
  esac
}

# parts_of_entry <entry>: provider, model, thinking on three lines, for the host.
# On cursor an entry is a slug: its provider is the vendor, the model is the slug.
parts_of_entry() {
  if [[ "$(arena_host)" == "cursor" ]]; then
    slug_vendor "$1"
    printf '%s\n\n' "$1"
    return 0
  fi
  entry_parts "$1"
}

# candidate_entries [pick] [pick-set]: the entries named in pick (comma-separated, checked
# against the list, two to MAX_CANDIDATES of them, in the order given). pick is required
# (pick-set 1): without it exit 1, and the list order is never used. An explicit empty pick
# means no entry was in the implementer range: exit 1.
candidate_entries() {
  local pick="${1:-}" pick_set="${2:-0}" list total=0 n=0 e want seen p
  if [[ "$pick_set" != 1 ]]; then
    die "--pick is required (the PdM picks 2 to $MAX_CANDIDATES entries from the implementer range; the list order is not used)"
  fi
  list="$(pool_entries)"
  [[ -n "$list" ]] || die "the model list has no entries (arena needs two or more)"
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    total=$((total + 1))
  done <<<"$list"
  [[ "$total" -ge 2 ]] || die "the model list has $total entry (arena needs two or more)"
  if [[ -z "${pick//[[:space:]]/}" ]]; then
    die "--pick is empty (fewer than two entries in the implementer range); arena does not run"
  fi
  want="$total"
  [[ "$want" -le "$MAX_CANDIDATES" ]] || want="$MAX_CANDIDATES"
  seen=$'\n'
  while IFS= read -r p; do
    p="$(printf '%s' "$p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    [[ -n "$p" ]] || die "--pick has an empty entry"
    grep -qxF -- "$p" <<<"$list" || die "--pick entry is not in the model list: $p"
    [[ "$seen" != *$'\n'"$p"$'\n'* ]] || die "--pick repeats an entry: $p"
    seen="$seen$p"$'\n'
    n=$((n + 1))
  done < <(printf '%s\n' "$pick" | tr ',' '\n')
  [[ "$n" -ge 2 && "$n" -le "$want" ]] || die "--pick has $n entries (expected 2 to $want)"
  printf '%s' "${seen#$'\n'}"
}

# pick_judge <parent> <judge> <judge-set>: prints provider= model= thinking= for --judge,
# one entry the PdM picked from the reviewer range. Checks, in this order: an omitted judge
# exits 1; an empty one exits 3; a value that is not exactly one list entry (a comma-separated
# pair included) exits 1; a parent that is unknown exits 3 (cursor: the vendor of the parent
# slug, given as <parent> or the start snapshot baseline; pi: PI_PROVIDER); the parent's own
# provider exits 3. Nothing else is searched: another entry is never picked in its place.
pick_judge() {
  local parent_arg="${1:-}" judge="${2:-}" judge_set="${3:-0}" parent prov model thinking all j
  if [[ "$judge_set" != 1 ]]; then
    echo "arena: --judge is required (the PdM picks one entry from the reviewer range, from another provider)" >&2
    return 1
  fi
  j="$(printf '%s' "$judge" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
  if [[ -z "$j" ]]; then
    echo "arena: --judge is empty (no entry in the reviewer range); no judge" >&2
    return 3
  fi
  if [[ "$j" == *$'\n'* ]]; then
    echo "arena: --judge must be one list entry, not several lines" >&2
    return 1
  fi
  all="$(pool_entries)"
  grep -qxF -- "$j" <<<"$all" ||
    { echo "arena: --judge is not one entry of the model list: $j" >&2; return 1; }
  if [[ "$(arena_host)" == "cursor" ]]; then
    parent="$parent_arg"
    if [[ -z "$parent" ]]; then
      parent="$("$MODELS" range implementer 2>/dev/null | sed -n 's/^baseline=//p' | head -n1 || true)"
      [[ "$parent" != none ]] || parent=""
    fi
    if [[ -z "$parent" || "$parent" == inherit ]]; then
      echo "arena: the parent slug is unknown (pass --parent <slug>; no start snapshot baseline)" >&2
      return 3
    fi
    parent="$(slug_vendor "$parent")"
  else
    parent="${PI_PROVIDER:-}"
    [[ -n "$parent" ]] || { echo "arena: PI_PROVIDER is unset; cannot choose a cross-provider judge" >&2; return 3; }
  fi
  { read -r prov; read -r model; read -r thinking; } < <(parts_of_entry "$j")
  if [[ "$prov" == "$parent" ]]; then
    echo "arena: --judge is from the parent's provider ($parent); no judge" >&2
    return 3
  fi
  printf 'provider=%s\nmodel=%s\nthinking=%s\n' "$prov" "$model" "$thinking"
}

# run_dir_get <run> <file>: a state value written by prepare
state_read() {
  local run="$1" name="$2"
  [[ -f "$run/$name" ]] || die "missing $name in run dir: $run"
  cat "$run/$name"
}

# candidate_rows <run>: lines n|entry|provider|model|thinking|worktree|branch (| keeps empty fields)
candidate_rows() {
  local run="$1"
  [[ -f "$run/candidates.tsv" ]] || die "run dir has no candidates: $run"
  cat "$run/candidates.tsv"
}

need_arg() { # <name> <value>
  [[ -n "$2" ]] || { echo "arena: $1 is required" >&2; usage; exit 1; }
}

parse_opts() { # <allowed names...> -- "$@"; sets OPT_<NAME> variables
  local allowed=() name val
  while [[ $# -gt 0 && "$1" != "--" ]]; do allowed+=("$1"); shift; done
  [[ $# -gt 0 ]] && shift
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --*)
        name="${1#--}"
        local ok=0 a
        for a in "${allowed[@]}"; do [[ "$a" == "$name" ]] && ok=1; done
        [[ "$ok" -eq 1 ]] || { echo "arena: unknown option: $1" >&2; exit 1; }
        [[ $# -ge 2 ]] || { echo "arena: $1 needs a value" >&2; exit 1; }
        val="$2"
        printf -v "OPT_${name//-/_}" '%s' "$val"
        shift 2
        ;;
      *)
        echo "arena: unexpected argument: $1" >&2
        exit 1
        ;;
    esac
  done
}

cmd_candidates() {
  require_arena_host
  parse_opts pick -- "$@"
  candidate_entries "${OPT_pick:-}" "${OPT_pick+1}"
}

cmd_pick_judge() {
  require_arena_host
  parse_opts parent judge -- "$@"
  pick_judge "${OPT_parent:-}" "${OPT_judge:-}" "${OPT_judge+1}"
}

cmd_prepare() {
  require_arena_host
  parse_opts cwd parent pick judge -- "$@"
  local cwd="${OPT_cwd:-$PWD}" repo run runid n e prov model thinking branch wt base picked judge jec
  local -a entries
  [[ -d "$cwd" ]] || die "not a directory: $cwd"
  repo="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || die "not a git work tree: $cwd"
  git -C "$repo" rev-parse --verify -q HEAD >/dev/null || die "no HEAD commit in $repo"
  # Check the pool and the cross-provider judge before creating anything.
  entries=()
  # A rejected --pick must stop prepare, so the list is read in this shell, not a process substitution.
  picked="$(candidate_entries "${OPT_pick:-}" "${OPT_pick+1}")" || exit 1
  while IFS= read -r e; do
    [[ -n "$e" ]] && entries+=("$e")
  done <<<"$picked"
  [[ ${#entries[@]} -ge 2 ]] || exit 1
  set +e
  judge="$(pick_judge "${OPT_parent:-}" "${OPT_judge:-}" "${OPT_judge+1}")"
  jec=$?
  set -e
  [[ "$jec" -eq 0 ]] || exit "$jec"
  base="$(git -C "$repo" rev-parse --verify HEAD)"
  run="$(mktemp -d "${TMPDIR:-/tmp}/ichy-arena.XXXXXX")"
  runid="$(basename "$run")"
  runid="${runid//[^A-Za-z0-9._-]/_}"
  mkdir "$run/wt"
  printf '%s\n' "$repo" >"$run/repo"
  # Candidates may commit on their branch, so diffs are taken from this base, not from HEAD.
  printf '%s\n' "$base" >"$run/base"
  printf '%s\n' "$judge" >"$run/judge"
  : >"$run/candidates.tsv"
  n=0
  for e in "${entries[@]}"; do
    n=$((n + 1))
    { read -r prov; read -r model; read -r thinking; } < <(parts_of_entry "$e")
    branch="arena/$runid/$n"
    wt="$run/wt/$n"
    if ! git -C "$repo" worktree add -q -b "$branch" "$wt" HEAD >/dev/null 2>&1; then
      echo "arena: cannot create worktree for candidate $n" >&2
      cleanup_worktrees "$repo" "$run"
      rm -rf "$run"
      exit 1
    fi
    printf '%s|%s|%s|%s|%s|%s|%s\n' "$n" "$e" "$prov" "$model" "$thinking" "$wt" "$branch" \
      >>"$run/candidates.tsv"
  done
  printf 'run=%s\n' "$run"
  printf 'candidates=%s\n' "$n"
}

# cleanup_worktrees <repo> <run>: removes the candidate worktrees and branches named in the run
cleanup_worktrees() {
  local repo="$1" run="$2" n e prov model thinking wt branch
  [[ -f "$run/candidates.tsv" ]] || return 0
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    if [[ -d "$wt" ]]; then
      git -C "$repo" worktree remove --force "$wt" >/dev/null 2>&1 || rm -rf "$wt"
    fi
    git -C "$repo" branch -D "$branch" >/dev/null 2>&1 || true
  done <"$run/candidates.tsv"
  git -C "$repo" worktree prune >/dev/null 2>&1 || true
}

# task_frame: the techlead task text (stdout). Needs --arena, --review (optional), --run.
# The run slug of an ARENA step: the ARENA file name without the date and -NNN-ARENA.md.
arena_run_slug() { # <arena file>
  local b
  b="$(basename "$1")"
  if [[ "$b" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}-(.+)-[0-9]{3}-ARENA\.md$ ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
  else
    printf 'arena'
  fi
}

task_frame() {
  local review_line=""
  if [[ "$PROMPT_LANG" == en ]]; then
    [[ -n "${OPT_review:-}" ]] && review_line="- REVIEW that reported the regression: \`$OPT_review\` (read the regression lines)"
    cat <<TASK
## Task

As techlead, write only the \`## Frame（ルーブリック）\` section of the ARENA file \`$OPT_arena\`.
${review_line}
- The rubric has 3 to 6 items. Each item is an observable criterion that can be judged by reading the candidate diffs.
- Shared instructions (passed to the candidates) may also be written as one paragraph in the same section.
- Do not create a new RETRO. Do not rewrite the SPEC or the REVIEW. Do not rewrite any section of the ARENA file other than the one named above.
- Do not start a subagent.
TASK
    return
  fi
  [[ -n "${OPT_review:-}" ]] && review_line="- 回帰を出した REVIEW: \`$OPT_review\`（regression の行を読む）"
  cat <<TASK
## Task

techlead として、ARENA ファイル \`$OPT_arena\` の \`## Frame（ルーブリック）\` 節だけを書く。
${review_line}
- ルーブリックは 3〜6 項目。各項目は、候補の差分を読んで判定できる観測可能な基準にする。
- 共通の指示（候補へ渡す）も同じ節に1段落で書いてよい。
- RETRO を新規に作らない。SPEC と REVIEW を書き換えない。ARENA ファイルの上記節以外を書き換えない。
- サブエージェントを起動しない。
TASK
}

cmd_frame() {
  require_pi_only frame
  parse_opts run arena title review -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --title "${OPT_title:-}"
  local repo effort
  repo="$(state_read "$OPT_run" repo)"
  effort="$(launch_effort)"
  # shellcheck disable=SC2046
  env -u ICHY_MODE_THINKING $(no_current "$effort") ${effort:+"ICHY_MODE_THINKING=$effort"} \
    "ICHY_RUN_STEP=arena-frame" "ICHY_RUN_SLUG=$(arena_run_slug "$OPT_arena")" \
    "$DISPATCH" retro --title "$OPT_title" --cwd "$repo" --task "$(task_frame)"
}

# write_candidate_tasks <run> <arena> <spec> <judgement>: c<n>.task per candidate
write_candidate_tasks() {
  local run="$1" arena="$2" spec="$3" judgement="$4" n e prov model thinking wt branch
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    if [[ "$PROMPT_LANG" == en ]]; then
      cat >"$run/c$n.task" <<TASK
## Task

- SPEC: \`$spec\` (read the existing SPEC. Do not create a new SPEC and do not revise it. Implement Phase 2 only).
- Rubric: \`## Frame（ルーブリック）\` in \`$arena\`.
- The working directory is the candidate worktree. Do not touch the main work tree.
- Do not commit, create or switch branches, or push. Leave the changes uncommitted in the work tree.
- Run the tests and verification, and write the results in the final summary.
- Do not create a new SPEC / REVIEW / ASK under .pistack.
- 判断: $judgement
- Do not start a subagent.
TASK
    else
      cat >"$run/c$n.task" <<TASK
## Task

- SPEC: \`$spec\`（既存の SPEC を読む。新規 SPEC は作らず、改訂もしない。Phase 2 の実装だけを行う）。
- ルーブリック: \`$arena\` の \`## Frame（ルーブリック）\`。
- 作業ディレクトリは候補用の worktree。主作業ツリーには触らない。
- コミット、ブランチの作成・切替、プッシュをしない。変更は作業ツリーに未コミットのまま残す。
- テストと検証を回し、結果を最終要約に書く。
- .pistack 配下に新規の SPEC / REVIEW / ASK を作らない。
- 判断: $judgement
- サブエージェントを起動しない。
TASK
    fi
  done < <(candidate_rows "$run")
}

# tasks: writes the candidate task files and lists them, for hosts that start
# candidates with Task / Agent (run_in_background true). Format per line:
# c<n>|<pool entry>|<worktree>|<task file>
cmd_tasks() {
  parse_opts run arena spec judgement -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"
  local run="$OPT_run" n e prov model thinking wt branch
  local judgement="${OPT_judgement:-}"
  if [[ -z "$judgement" ]]; then
    judgement="なし"
  fi
  write_candidate_tasks "$run" "$OPT_arena" "$OPT_spec" "$judgement"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    printf 'c%s|%s|%s|%s\n' "$n" "$e" "$wt" "$run/c$n.task"
  done < <(candidate_rows "$run")
}

cmd_fanout() {
  require_pi_only fanout
  parse_opts run arena spec judgement efforts -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"
  local run="$OPT_run" judgement="${OPT_judgement:-}" n e prov model thinking wt branch
  if [[ -z "$judgement" ]]; then
    judgement="なし"
  fi
  local outs=() ids=() out label default_effort one rows total=0 first_bad="" launch_ec
  local -a efforts=()
  rows="$(candidate_rows "$run")"
  if [[ -n "${OPT_efforts:-}" ]]; then
    while IFS= read -r one; do
      one="$(printf '%s' "$one" | tr -d '[:space:]')"
      one="$(cap_effort "$one")" || die "--efforts has an invalid level: $one"
      efforts+=("$one")
    done < <(printf '%s\n' "$OPT_efforts" | tr ',' '\n')
    [[ ${#efforts[@]} -eq "$(printf '%s\n' "$rows" | grep -c .)" ]] ||
      die "--efforts has ${#efforts[@]} levels (one per candidate expected)"
  fi
  default_effort="$(start_effort)"
  write_candidate_tasks "$run" "$OPT_arena" "$OPT_spec" "$judgement"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    out="$run/c$n.out"
    label="pool #$n"
    if [[ ${#efforts[@]} -gt 0 && -n "${efforts[$((n - 1))]}" ]]; then
      thinking="${efforts[$((n - 1))]}"
    elif [[ -z "$thinking" ]]; then
      thinking="$default_effort"
    fi
    local -a env_pre=("ICHY_MODE_PROVIDER=$prov" "ICHY_MODE_MODEL=$model")
    if [[ -n "$thinking" ]]; then
      env_pre+=("ICHY_MODE_THINKING=$thinking")
    fi
    total=$((total + 1))
    launch_ec=0
    # shellcheck disable=SC2046
    env -u ICHY_MODE_THINKING $(no_current "$thinking") "${env_pre[@]}" "ICHY_RUN_STEP=arena-candidate" "ICHY_RUN_SLUG=$(arena_run_slug "$OPT_arena")" \
      "$DISPATCH" execute --async --out-dir "$out" --cwd "$wt" \
      --label "$label" --task-file "$run/c$n.task" >/dev/null || launch_ec=$?
    if [[ "$launch_ec" -ne 0 ]]; then
      record_failed "$run" "$n" "not started, status $launch_ec"
      [[ -n "$first_bad" ]] || first_bad="$launch_ec"
      continue
    fi
    outs+=("$out")
    ids+=("$n")
  done < <(candidate_rows "$run")
  [[ "$total" -gt 0 ]] || die "no candidates in run: $run"
  local rc=0 i s succeeded=0 timed_out=0
  if [[ ${#outs[@]} -gt 0 ]]; then
    "$AWAIT" "${outs[@]}" || rc=$?
    [[ "$rc" -eq 0 || "$rc" -eq 124 ]] || return "$rc"
  fi
  for ((i = 0; i < ${#outs[@]}; i++)); do
    out="${outs[$i]}"
    n="${ids[$i]}"
    s=timeout
    [[ ! -f "$out/status" ]] || s="$(cat "$out/status")"
    # On a timeout dispatch-await.sh lists no status.
    [[ "$rc" -eq 0 ]] || printf '%s status=%s\n' "$out" "$s"
    case "$s" in
      0) succeeded=$((succeeded + 1)) ;;
      timeout)
        timed_out=1
        record_failed "$run" "$n" "did not finish in time"
        ;;
      *)
        record_failed "$run" "$n" "status $s"
        [[ -n "$first_bad" ]] || first_bad="$s"
        ;;
    esac
  done
  if [[ "$succeeded" -ge "$MIN_USABLE" ]]; then
    return 0
  fi
  echo "arena: $succeeded of $total candidates succeeded (judge and graft need $MIN_USABLE)" >&2
  [[ "$timed_out" -eq 0 ]] || return 124
  return "${first_bad:-1}"
}

# record_failed <run> <n> <reason>: keep a candidate away from judge and graft. The record is a
# file of its own: a candidate that did not finish in time may still write its status later.
record_failed() {
  printf '%s\n' "$3" >"$1/c$2.failed"
  echo "arena: candidate c$2 did not succeed ($3); judge and graft do not get it" >&2
}

cmd_mark_failed() {
  parse_opts run candidate reason -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --candidate "${OPT_candidate:-}"
  local want="${OPT_candidate#c}" reason n rest
  reason="$(printf '%s' "${OPT_reason:-}" | tr '[:cntrl:]' ' ')"
  while IFS='|' read -r n rest; do
    [[ -n "$n" && "$n" == "$want" ]] || continue
    record_failed "$OPT_run" "$n" "${reason:-failed}"
    return 0
  done < <(candidate_rows "$OPT_run")
  die "no candidate $OPT_candidate in run dir: $OPT_run"
}

# record_unfinished <run> <n>: fanout records the failures only after the wait. When it ended before
# that, a candidate it started (c<n>.out) counts as succeeded only with status 0. Without c<n>.out
# (a Task / Agent harness) nothing is checked. An existing record is kept as it is.
record_unfinished() {
  local s
  [[ -e "$1/c$2.out" && ! -f "$1/c$2.failed" ]] || return 0
  if [[ ! -f "$1/c$2.out/status" ]]; then
    record_failed "$1" "$2" "did not finish before collect"
    return 0
  fi
  s="$(cat "$1/c$2.out/status")"
  [[ "$s" == 0 ]] || record_failed "$1" "$2" "status $s"
}

# candidate_result <run> <n>: failed, empty, ok, or uncollected (no patch yet)
candidate_result() {
  if [[ -f "$1/c$2.failed" ]]; then
    printf 'failed\n'
  elif [[ ! -f "$1/c$2.patch" ]]; then
    printf 'uncollected\n'
  elif [[ -s "$1/c$2.patch" ]]; then
    printf 'ok\n'
  else
    printf 'empty\n'
  fi
}

cmd_collect() {
  parse_opts run -- "$@"
  need_arg --run "${OPT_run:-}"
  local run="$OPT_run" repo base n e prov model thinking wt branch files result usable=0
  repo="$(state_read "$run" repo)"
  base="$(state_read "$run" base)"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    # Before the diff is taken: a candidate that ends after this point may have left a partial patch.
    record_unfinished "$run" "$n"
    # What a failed candidate left is only a record (it may even still be running), so a git error
    # there must not stop the others.
    if ! { git -C "$wt" add -A -- . ':(exclude).pistack' &&
      git -C "$wt" diff --cached --binary "$base" -- . ':(exclude).pistack' >"$run/c$n.patch"; }; then
      [[ -f "$run/c$n.failed" ]] || die "cannot collect candidate c$n: $wt"
      echo "arena: cannot collect the changes of the failed candidate c$n" >&2
    fi
    files="$({ git -C "$wt" diff --cached --name-only "$base" -- . ':(exclude).pistack' || true; } | wc -l | tr -d ' ')"
    result="$(candidate_result "$run" "$n")"
    case "$result" in
      ok) usable=$((usable + 1)) ;;
      empty) echo "arena: candidate c$n changed nothing; judge and graft do not get it" >&2 ;;
    esac
    printf 'c%s files=%s result=%s\n' "$n" "$files" "$result"
  done < <(candidate_rows "$run")
  printf 'usable=%s\n' "$usable"
  if [[ "$usable" -ge "$MIN_USABLE" ]]; then
    printf 'next=judge\n'
  else
    printf 'next=finish\n'
  fi
}

# usable_patches <run>: the candidate lines of the judge and graft tasks (the usable candidates, then
# the ones left out). Exit 1 when fewer than MIN_USABLE are usable or one is not collected yet.
usable_patches() {
  local run="$1" rows n e rest usable=0 left=""
  rows="$(candidate_rows "$run")" || exit 1
  while IFS='|' read -r n e rest; do
    [[ -n "$n" ]] || continue
    case "$(candidate_result "$run" "$n")" in
      uncollected) die "candidate c$n has no patch (run arena.sh collect first)" ;;
      ok)
        usable=$((usable + 1))
        if [[ "$PROMPT_LANG" == en ]]; then
          printf -- '- c%s (%s): `%s`\n' "$n" "$e" "$run/c$n.patch"
        else
          printf -- '- c%s（%s）: `%s`\n' "$n" "$e" "$run/c$n.patch"
        fi
        ;;
      *) left="${left:+$left, }c$n" ;;
    esac
  done <<<"$rows"
  [[ "$usable" -ge "$MIN_USABLE" ]] ||
    die "$usable usable candidates (judge and graft need $MIN_USABLE); nothing started"
  [[ -n "$left" ]] || return 0
  if [[ "$PROMPT_LANG" == en ]]; then
    printf -- '- Left out because they failed or changed nothing (do not use them): %s\n' "$left"
  else
    printf -- '- 失敗したか変更が無いので除いた候補（使わない）: %s\n' "$left"
  fi
}

# task_judge: the cross-provider reviewer task text (stdout). Needs --run, --arena.
task_judge() {
  local patches
  patches="$(usable_patches "$OPT_run")" || exit 1
  if [[ "$PROMPT_LANG" == en ]]; then
    cat <<TASK
## Task

Act as a read-only judge. Do not change code. Do not create a REVIEW file.
- ARENA file: \`$OPT_arena\` (score the candidates on each item of \`## Frame（ルーブリック）\`).
- Candidate diffs (patches from HEAD):
${patches}
- Write only the \`## ジャッジ\` section of the ARENA file. Write the score table and the base recommendation (which candidate to start from, and why).
- Do not start a subagent.
TASK
    return
  fi
  cat <<TASK
## Task

読み取り専用のジャッジとして動く。コードを変えない。REVIEW ファイルを作らない。
- ARENA ファイル: \`$OPT_arena\`（\`## Frame（ルーブリック）\` の各項目で候補を採点する）。
- 候補の差分（HEAD からのパッチ）:
${patches}
- 書くのは ARENA ファイルの \`## ジャッジ\` 節だけ。採点の表と、base の推薦（どの候補を基にするか、理由）を書く。
- サブエージェントを起動しない。
TASK
}

cmd_judge() {
  require_pi_only judge
  parse_opts run arena title -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --title "${OPT_title:-}"
  local repo judge prov model thinking task
  repo="$(state_read "$OPT_run" repo)"
  # The judge is the one prepare recorded; a missing one is never picked here.
  if [[ ! -s "$OPT_run/judge" ]]; then
    echo "arena: no judge recorded in $OPT_run (prepare with --judge); nothing started" >&2
    exit 1
  fi
  task="$(task_judge)" || exit 1
  judge="$(cat "$OPT_run/judge")"
  prov="$(printf '%s\n' "$judge" | sed -n 's/^provider=//p')"
  model="$(printf '%s\n' "$judge" | sed -n 's/^model=//p')"
  thinking="$(printf '%s\n' "$judge" | sed -n 's/^thinking=//p')"
  [[ -n "$thinking" ]] || thinking="$(launch_effort)"
  # shellcheck disable=SC2046
  env -u ICHY_MODE_THINKING $(no_current "$thinking") "ICHY_MODE_PROVIDER=$prov" "ICHY_MODE_MODEL=$model" \
    ${thinking:+"ICHY_MODE_THINKING=$thinking"} \
    "ICHY_RUN_STEP=arena-judge" "ICHY_RUN_SLUG=$(arena_run_slug "$OPT_arena")" \
    "$DISPATCH" review --title "$OPT_title" --cwd "$repo" --task "$task"
}

# task_graft: the integrator task text (stdout). Needs --run, --arena, --spec, --judgement (optional).
task_graft() {
  local patches
  patches="$(usable_patches "$OPT_run")" || exit 1
  local judgement="${OPT_judgement:-}"
  if [[ -z "$judgement" ]]; then
    judgement="なし"
  fi
  if [[ "$PROMPT_LANG" == en ]]; then
    cat <<TASK
## Task

Act as the integrator. Take the candidate diffs as input and combine the good parts into one change.
- SPEC: \`$OPT_spec\` (implement the existing SPEC. Do not create a new SPEC).
- Candidate diffs (patches from HEAD; each is material that has not been applied):
${patches}
- Judge recommendation and scores: \`## ジャッジ\` in \`$OPT_arena\`. Choose the base with that as a reference.
- The working directory is this repository's main work tree. Leave the changes uncommitted. Do not commit or push.
- Write the integration notes in the \`## 統合\` section of \`$OPT_arena\` (why this base, where each graft came from, what was rejected and why).
- Run the tests and verification, and write the results in the \`## 検証と残回帰\` section.
- 判断: $judgement
- Do not start a subagent.
TASK
    return
  fi
  cat <<TASK
## Task

統合役として動く。候補の差分を入力に、良い部分を寄せ集めて1本の変更にする。
- SPEC: \`$OPT_spec\`（既存の SPEC を実装する。新規 SPEC は作らない）。
- 候補の差分（HEAD からのパッチ。どれも適用前の素材）:
${patches}
- ジャッジの推薦と採点: \`$OPT_arena\` の \`## ジャッジ\`。base はそれを参考に選ぶ。
- 作業ディレクトリはこのリポジトリの主作業ツリー。変更は未コミットのまま残す。コミットとプッシュはしない。
- 統合ノートを \`$OPT_arena\` の \`## 統合\` 節に書く（base の理由、各 graft の出所、却下した部分と理由）。
- テストと検証を回し、結果を \`## 検証と残回帰\` 節に書く。
- 判断: ${OPT_judgement:-なし}
- サブエージェントを起動しない。
TASK
}

cmd_graft() {
  require_pi_only graft
  parse_opts run arena spec title judgement -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"; need_arg --title "${OPT_title:-}"
  local repo effort task
  repo="$(state_read "$OPT_run" repo)"
  task="$(task_graft)" || exit 1
  effort="$(launch_effort)"
  # shellcheck disable=SC2046
  env -u ICHY_MODE_THINKING $(no_current "$effort") ${effort:+"ICHY_MODE_THINKING=$effort"} \
    "ICHY_RUN_STEP=arena-graft" "ICHY_RUN_SLUG=$(arena_run_slug "$OPT_arena")" \
    "$DISPATCH" execute --cwd "$repo" --title "$OPT_title" --task "$task"
}

# show-judge: the judge prepare recorded, as provider= model= thinking= lines.
# Cursor starts the judge Task with this model=, not with an earlier pick-judge.
cmd_show_judge() {
  parse_opts run -- "$@"
  need_arg --run "${OPT_run:-}"
  [[ -s "$OPT_run/judge" ]] || die "no judge recorded in run dir: $OPT_run"
  cat "$OPT_run/judge"
}

# task <frame|judge|graft> --run <dir> --arena <file> [--spec <file>] [--title <t>] [--review <file>] [--judgement <...>]
# Prints the task text for Task / Agent hosts (the pi path uses the same text).
cmd_task() {
  local kind="${1:-}"
  shift || true
  case "$kind" in
    frame)
      parse_opts run arena title review -- "$@"
      need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"
      task_frame ;;
    judge)
      parse_opts run arena title -- "$@"
      need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"
      task_judge ;;
    graft)
      parse_opts run arena spec title judgement -- "$@"
      need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"
      task_graft ;;
    *) die "task: expected frame, judge, or graft" ;;
  esac
}

# replace the body of the `## 候補差分` section with the file at <1>
replace_diff_section() { # <arena> <body file>
  local arena="$1" body="$2" tmp
  tmp="$(mktemp "${TMPDIR:-/tmp}/ichy-arena-edit.XXXXXX")"
  awk -v body="$body" '
    /^## 候補差分[[:space:]]*$/ {
      print
      while ((getline line < body) > 0) print line
      skip = 1
      next
    }
    skip && /^## / { skip = 0 }
    !skip { print }
  ' "$arena" >"$tmp"
  cat "$tmp" >"$arena"
  rm -f "$tmp"
}

# result_line <run> <n>: the result of a candidate, for the ARENA file
result_line() {
  local result reason=""
  result="$(candidate_result "$1" "$2")"
  [[ "$result" != failed ]] || reason="$(cat "$1/c$2.failed")"
  if [[ "$PROMPT_LANG" == en ]]; then
    case "$result" in
      ok) printf 'Result: succeeded' ;;
      failed) printf 'Result: failed (%s); not given to the judge and the integration' "$reason" ;;
      empty) printf 'Result: changed nothing; not given to the judge and the integration' ;;
      *) printf 'Result: ended before the changes were collected' ;;
    esac
    return 0
  fi
  case "$result" in
    ok) printf '結果: 成功' ;;
    failed) printf '結果: 失敗（%s）。ジャッジと統合に渡していない' "$reason" ;;
    empty) printf '結果: 変更なし。ジャッジと統合に渡していない' ;;
    *) printf '結果: 変更を集める前に終了' ;;
  esac
}

cmd_finish() {
  parse_opts run arena -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"
  local run="$OPT_run" repo base body n e p m t wt branch
  repo="$(state_read "$run" repo)"
  base="$(state_read "$run" base)"
  [[ -f "$OPT_arena" ]] || die "missing ARENA file: $OPT_arena"
  body="$run/diff-section.md"
  : >"$body"
  while IFS='|' read -r n e p m t wt branch; do
    [[ -n "$n" ]] || continue
    {
      printf '### c%s（%s）\n\n' "$n" "$e"
      printf -- '- %s\n\n' "$(result_line "$run" "$n")"
      printf '```text\n'
      if [[ -d "$wt" ]]; then
        git -C "$wt" diff --cached --stat "$base" -- . ':(exclude).pistack' || true
      fi
      printf '```\n\n'
      printf '```diff\n'
      cat "$run/c$n.patch" 2>/dev/null || true
      printf '```\n\n'
    } >>"$body"
  done < <(candidate_rows "$run")
  replace_diff_section "$OPT_arena" "$body"
  # status: running -> finished in the front matter (first occurrence only)
  awk 'BEGIN { done = 0 } !done && /^status: running$/ { print "status: finished"; done = 1; next } { print }' \
    "$OPT_arena" >"$OPT_arena.tmp" && mv -f "$OPT_arena.tmp" "$OPT_arena"
  cleanup_worktrees "$repo" "$run"
  rm -rf "$run"
  echo "arena: finished"
}

# hash_stdin: sha256 of stdin, hex only
hash_stdin() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum | awk '{ print $1 }'
  else
    shasum -a 256 | awk '{ print $1 }'
  fi
}

# main_state <repo>: three lines, porcelain=<hash> diff=<hash> untracked=<hash>
# .pistack/ is excluded from all three, as in the candidate patches: the claim
# heartbeat and the fallback state files change there while candidates run.
main_state() {
  local repo="$1" f
  printf 'porcelain=%s\n' "$(git -C "$repo" status --porcelain=v1 -uall -- . ':(exclude).pistack' | hash_stdin)"
  printf 'diff=%s\n' "$(git -C "$repo" diff HEAD -- . ':(exclude).pistack' | hash_stdin)"
  printf 'untracked=%s\n' "$(
    git -C "$repo" ls-files -o --exclude-standard -z -- . ':(exclude).pistack' | while IFS= read -r -d '' f; do
      printf '%s\n' "$f"
      if [[ -f "$repo/$f" && ! -L "$repo/$f" ]]; then
        hash_stdin <"$repo/$f"
      fi
    done | hash_stdin
  )"
}

cmd_snapshot() {
  parse_opts run -- "$@"
  need_arg --run "${OPT_run:-}"
  local repo
  repo="$(state_read "$OPT_run" repo)"
  main_state "$repo" >"$OPT_run/main.snapshot"
  echo "main=recorded"
}

cmd_verify_main() {
  parse_opts run -- "$@"
  need_arg --run "${OPT_run:-}"
  local repo now key old cur changed=0
  repo="$(state_read "$OPT_run" repo)"
  [[ -f "$OPT_run/main.snapshot" ]] || die "no snapshot in $OPT_run (run arena.sh snapshot first)"
  now="$(main_state "$repo")"
  for key in porcelain diff untracked; do
    old="$(sed -n "s/^$key=//p" "$OPT_run/main.snapshot")"
    cur="$(printf '%s\n' "$now" | sed -n "s/^$key=//p")"
    if [[ "$old" != "$cur" ]]; then
      [[ "$changed" -eq 1 ]] || echo "main=changed"
      changed=1
      echo "changed=$key"
    fi
  done
  if [[ "$changed" -eq 1 ]]; then
    exit 1
  fi
  echo "main=unchanged"
}

main() {
  [[ $# -ge 1 ]] || { usage; exit 1; }
  local cmd="$1"
  shift
  case "$cmd" in
    candidates) cmd_candidates "$@" ;;
    pick-judge) cmd_pick_judge "$@" ;;
    prepare) cmd_prepare "$@" ;;
    frame) cmd_frame "$@" ;;
    tasks) cmd_tasks "$@" ;;
    task) cmd_task "$@" ;;
    fanout) cmd_fanout "$@" ;;
    mark-failed) cmd_mark_failed "$@" ;;
    collect) cmd_collect "$@" ;;
    judge) cmd_judge "$@" ;;
    show-judge) cmd_show_judge "$@" ;;
    graft) cmd_graft "$@" ;;
    finish) cmd_finish "$@" ;;
    snapshot) cmd_snapshot "$@" ;;
    verify-main) cmd_verify_main "$@" ;;
    -h | --help) usage; exit 0 ;;
    *) echo "arena: unknown command: $cmd" >&2; usage; exit 1 ;;
  esac
}

main "$@"
