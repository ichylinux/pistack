#!/usr/bin/env bash
# arena: run up to three implementer candidates in parallel for one change,
# judge them once, and graft the good parts into the main work tree once.
#
#   arena.sh candidates [--pick <list>]     list the implementer pool (first 3), one per line
#   arena.sh pick-judge [--parent <slug>]   print provider= model= thinking= of the cross-provider reviewer
#   arena.sh prepare [--cwd <dir>] [--parent <slug>] [--pick <list>]   make worktrees and branches; prints run=<dir>
#                                           (checks the pool and the judge first; exit 1 / 3 create nothing)
#   arena.sh frame   --run <dir> --arena <file> --title <t> [--review <file>]
#   arena.sh task    frame|judge|graft --run <dir> --arena <file> ...   print the task text (Task / Agent hosts)
#   arena.sh tasks   --run <dir> --arena <file> --spec <file> [--judgement <...>]   write c<n>.task, list them
#   arena.sh fanout  --run <dir> --arena <file> --spec <file> [--judgement <abs ASK | なし>]
#   arena.sh collect --run <dir>            write c<n>.patch for each candidate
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
# Pool: `ichy-models.sh get implementer pool` gives the candidates (provider/model, an @ is
# part of the model id; entries pi does not list are already dropped; first 3). At least two entries are needed.
# --pick "<entry>,<entry>[,<entry>]" replaces the first 3 with the caller's choice, in that
# order: every entry must be in the pool, none repeated, and the count must be min(3, pool size).
# Otherwise exit 1 (prepare creates nothing). Judge: the first `reviewer` pool entry whose
# provider differs from PI_PROVIDER. None means exit 3 (arena does not run).
# Each step is one dispatch.sh call. frame / judge / graft run in the foreground; fanout
# starts candidates with `dispatch.sh --async` and waits for all of them.
#
# Exit: 0 ok / 1 not runnable (pool, git, arguments) / 3 no cross-provider judge /
#       124 candidates did not finish in time / otherwise the failing child status.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DISPATCH="$SCRIPT_DIR/dispatch.sh"
AWAIT="$SCRIPT_DIR/dispatch-await.sh"
MODELS="$SCRIPT_DIR/../../ichy-setup/scripts/ichy-models.sh"
MAX_CANDIDATES=3
POOL_NAME="implementer_pool"

die() {
  echo "arena: $*" >&2
  exit 1
}

usage() {
  sed -n '2,30p' "${BASH_SOURCE[0]}" | sed -e 's/^# \{0,1\}//' >&2
}

# pool_entries <role>: prints the pool entries, one per line (none when unset)
pool_entries() {
  local pool field=pool
  if [[ "$(arena_host)" == "cursor" ]]; then
    field=cursor_pool
  fi
  pool="$("$MODELS" get "$1" "$field" 2>/dev/null || true)"
  [[ -n "$pool" ]] || return 0
  printf '%s\n' "$pool" | tr ',' '\n'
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
      echo "arena: this host ($host) has no judge from another vendor; arena does not start" >&2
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

# candidate_entries [pick]: the first MAX_CANDIDATES implementer entries, or the
# entries named in pick (comma-separated, checked against the pool); needs two or more
candidate_entries() {
  local pick="${1:-}" list total=0 n=0 e want seen p
  list="$(pool_entries implementer)"
  [[ -n "$list" ]] || die "implementer_pool has no entries (arena needs two or more)"
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    total=$((total + 1))
  done <<<"$list"
  [[ "$total" -ge 2 ]] || die "implementer_pool has $total entry (arena needs two or more)"
  if [[ -n "$pick" ]]; then
    want="$total"
    [[ "$want" -le "$MAX_CANDIDATES" ]] || want="$MAX_CANDIDATES"
    seen=$'\n'
    while IFS= read -r p; do
      p="$(printf '%s' "$p" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
      [[ -n "$p" ]] || die "--pick has an empty entry"
      printf '%s\n' "$list" | grep -qxF -- "$p" || die "--pick entry is not in implementer_pool: $p"
      [[ "$seen" != *$'\n'"$p"$'\n'* ]] || die "--pick repeats an entry: $p"
      seen="$seen$p"$'\n'
      n=$((n + 1))
    done < <(printf '%s\n' "$pick" | tr ',' '\n')
    [[ "$n" -eq "$want" ]] || die "--pick has $n entries (expected $want)"
    printf '%s' "${seen#$'\n'}"
    return 0
  fi
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    n=$((n + 1))
    [[ "$n" -le "$MAX_CANDIDATES" ]] || break
    printf '%s\n' "$e"
  done <<<"$list"
}

# pick_judge [parent]: prints provider= model= thinking= for the first reviewer
# entry from another provider (pi: PI_PROVIDER; cursor: the vendor of the parent
# slug, given as <parent> or the start snapshot baseline). Exit 3 when none is found or
# the parent is unknown.
pick_judge() {
  local parent_arg="${1:-}" parent e prov model thinking list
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
  list="$(pool_entries reviewer)"
  if [[ -z "$list" && "$(arena_host)" == "pi" ]]; then
    prov="$("$MODELS" get reviewer provider 2>/dev/null || true)"
    model="$("$MODELS" get reviewer model 2>/dev/null || true)"
    thinking="$("$MODELS" get reviewer thinking 2>/dev/null || true)"
    if [[ -n "$prov" && -n "$model" && "$prov" != "$parent" ]]; then
      printf 'provider=%s\nmodel=%s\nthinking=%s\n' "$prov" "$model" "$thinking"
      return 0
    fi
    echo "arena: no reviewer from a provider other than $parent" >&2
    return 3
  fi
  while IFS= read -r e; do
    [[ -n "$e" ]] || continue
    { read -r prov; read -r model; read -r thinking; } < <(parts_of_entry "$e")
    if [[ "$prov" != "$parent" && -n "$prov" && -n "$model" ]]; then
      printf 'provider=%s\nmodel=%s\nthinking=%s\n' "$prov" "$model" "$thinking"
      return 0
    fi
  done <<<"$list"
  echo "arena: no reviewer pool entry from a provider other than $parent" >&2
  return 3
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
  candidate_entries "${OPT_pick:-}"
}

cmd_pick_judge() {
  require_arena_host
  parse_opts parent -- "$@"
  pick_judge "${OPT_parent:-}"
}

cmd_prepare() {
  require_arena_host
  parse_opts cwd parent pick -- "$@"
  local cwd="${OPT_cwd:-$PWD}" repo run runid n e prov model thinking branch wt base picked
  local -a entries
  [[ -d "$cwd" ]] || die "not a directory: $cwd"
  repo="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" || die "not a git work tree: $cwd"
  git -C "$repo" rev-parse --verify -q HEAD >/dev/null || die "no HEAD commit in $repo"
  # Check the pool and the cross-provider judge before creating anything.
  entries=()
  # A rejected --pick must stop prepare, so the list is read in this shell, not a process substitution.
  picked="$(candidate_entries "${OPT_pick:-}")" || exit 1
  while IFS= read -r e; do
    [[ -n "$e" ]] && entries+=("$e")
  done <<<"$picked"
  [[ ${#entries[@]} -ge 2 ]] || exit 1
  pick_judge "${OPT_parent:-}" >/dev/null || exit 3
  base="$(git -C "$repo" rev-parse --verify HEAD)"
  run="$(mktemp -d "${TMPDIR:-/tmp}/ichy-arena.XXXXXX")"
  runid="$(basename "$run")"
  runid="${runid//[^A-Za-z0-9._-]/_}"
  mkdir "$run/wt"
  printf '%s\n' "$repo" >"$run/repo"
  # Candidates may commit on their branch, so diffs are taken from this base, not from HEAD.
  printf '%s\n' "$base" >"$run/base"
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
task_frame() {
  local review_line=""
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
  local repo
  repo="$(state_read "$OPT_run" repo)"
  "$DISPATCH" retro --title "$OPT_title" --cwd "$repo" --task "$(task_frame)"
}

# write_candidate_tasks <run> <arena> <spec> <judgement>: c<n>.task per candidate
write_candidate_tasks() {
  local run="$1" arena="$2" spec="$3" judgement="$4" n e prov model thinking wt branch
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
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
  done < <(candidate_rows "$run")
}

# tasks: writes the candidate task files and lists them, for hosts that start
# candidates with Task / Agent (run_in_background true). Format per line:
# c<n>|<pool entry>|<worktree>|<task file>
cmd_tasks() {
  parse_opts run arena spec judgement -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"
  local run="$OPT_run" n e prov model thinking wt branch
  write_candidate_tasks "$run" "$OPT_arena" "$OPT_spec" "${OPT_judgement:-なし}"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    printf 'c%s|%s|%s|%s\n' "$n" "$e" "$wt" "$run/c$n.task"
  done < <(candidate_rows "$run")
}

cmd_fanout() {
  require_pi_only fanout
  parse_opts run arena spec judgement -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --spec "${OPT_spec:-}"
  local run="$OPT_run" judgement="${OPT_judgement:-なし}" n e prov model thinking wt branch
  local outs=() out label
  write_candidate_tasks "$run" "$OPT_arena" "$OPT_spec" "$judgement"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    out="$run/c$n.out"
    label="$POOL_NAME #$n"
    local -a env_pre=("ICHY_MODE_PROVIDER=$prov" "ICHY_MODE_MODEL=$model")
    if [[ -n "$thinking" ]]; then
      env_pre+=("ICHY_MODE_THINKING=$thinking")
    fi
    env "${env_pre[@]}" "$DISPATCH" execute --async --out-dir "$out" --cwd "$wt" \
      --label "$label" --task-file "$run/c$n.task" >/dev/null
    outs+=("$out")
  done < <(candidate_rows "$run")
  [[ ${#outs[@]} -gt 0 ]] || die "no candidates in run: $run"
  local rc=0 first_bad="" s
  "$AWAIT" "${outs[@]}" || rc=$?
  [[ "$rc" -eq 0 ]] || return "$rc"
  # A candidate that did not exit 0 means the candidates are incomplete (FR-015): report and fail.
  for out in "${outs[@]}"; do
    s="$(cat "$out/status")"
    if [[ "$s" != 0 ]]; then
      echo "arena: candidate ${out##*/} did not succeed (status $s): $out" >&2
      [[ -n "$first_bad" ]] || first_bad="$s"
    fi
  done
  [[ -z "$first_bad" ]] || return "$first_bad"
}

cmd_collect() {
  parse_opts run -- "$@"
  need_arg --run "${OPT_run:-}"
  local run="$OPT_run" repo base n e prov model thinking wt branch files
  repo="$(state_read "$run" repo)"
  base="$(state_read "$run" base)"
  while IFS='|' read -r n e prov model thinking wt branch; do
    [[ -n "$n" ]] || continue
    git -C "$wt" add -A -- . ':(exclude).pistack'
    git -C "$wt" diff --cached --binary "$base" -- . ':(exclude).pistack' >"$run/c$n.patch"
    files="$(git -C "$wt" diff --cached --name-only "$base" -- . ':(exclude).pistack' | wc -l | tr -d ' ')"
    printf 'c%s files=%s\n' "$n" "$files"
  done < <(candidate_rows "$run")
}

# task_judge: the cross-provider reviewer task text (stdout). Needs --run, --arena.
task_judge() {
  local run="$OPT_run" patches="" n e p m t wt branch
  while IFS='|' read -r n e p m t wt branch; do
    [[ -n "$n" ]] || continue
    patches="${patches}- c$n（$e）: \`$run/c$n.patch\`"$'\n'
  done < <(candidate_rows "$run")
  cat <<TASK
## Task

読み取り専用のジャッジとして動く。コードを変えない。REVIEW ファイルを作らない。
- ARENA ファイル: \`$OPT_arena\`（\`## Frame（ルーブリック）\` の各項目で候補を採点する）。
- 候補の差分（HEAD からのパッチ）:
${patches}- 書くのは ARENA ファイルの \`## ジャッジ\` 節だけ。採点の表と、base の推薦（どの候補を基にするか、理由）を書く。
- サブエージェントを起動しない。
TASK
}

cmd_judge() {
  require_pi_only judge
  parse_opts run arena title -- "$@"
  need_arg --run "${OPT_run:-}"; need_arg --arena "${OPT_arena:-}"; need_arg --title "${OPT_title:-}"
  local repo judge prov model thinking
  repo="$(state_read "$OPT_run" repo)"
  judge="$(pick_judge)" || return 3
  prov="$(printf '%s\n' "$judge" | sed -n 's/^provider=//p')"
  model="$(printf '%s\n' "$judge" | sed -n 's/^model=//p')"
  thinking="$(printf '%s\n' "$judge" | sed -n 's/^thinking=//p')"
  env "ICHY_MODE_PROVIDER=$prov" "ICHY_MODE_MODEL=$model" \
    ${thinking:+"ICHY_MODE_THINKING=$thinking"} \
    "$DISPATCH" review --title "$OPT_title" --cwd "$repo" --task "$(task_judge)"
}

# task_graft: the integrator task text (stdout). Needs --run, --arena, --spec, --judgement (optional).
task_graft() {
  local run="$OPT_run" patches="" n e p m t wt branch
  while IFS='|' read -r n e p m t wt branch; do
    [[ -n "$n" ]] || continue
    patches="${patches}- c$n（$e）: \`$run/c$n.patch\`"$'\n'
  done < <(candidate_rows "$run")
  cat <<TASK
## Task

統合役として動く。候補の差分を入力に、良い部分を寄せ集めて1本の変更にする。
- SPEC: \`$OPT_spec\`（既存の SPEC を実装する。新規 SPEC は作らない）。
- 候補の差分（HEAD からのパッチ。どれも適用前の素材）:
${patches}- ジャッジの推薦と採点: \`$OPT_arena\` の \`## ジャッジ\`。base はそれを参考に選ぶ。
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
  local repo
  repo="$(state_read "$OPT_run" repo)"
  "$DISPATCH" execute --cwd "$repo" --title "$OPT_title" --task "$(task_graft)"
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
    collect) cmd_collect "$@" ;;
    judge) cmd_judge "$@" ;;
    graft) cmd_graft "$@" ;;
    finish) cmd_finish "$@" ;;
    snapshot) cmd_snapshot "$@" ;;
    verify-main) cmd_verify_main "$@" ;;
    -h | --help) usage; exit 0 ;;
    *) echo "arena: unknown command: $cmd" >&2; usage; exit 1 ;;
  esac
}

main "$@"
