#!/usr/bin/env bash
# Move the uncommitted changes of one queued task into a git stash entry, and put them back.
#
#   park-worktree.sh baseline
#   park-worktree.sh save --key <run_id>/<nn> --slug <slug> --base-head <sha> --base-ref <ref|->
#   park-worktree.sh restore --key <run_id>/<nn>
#   park-worktree.sh find --key <run_id>/<nn>
#
# Run it in the directory that holds .pistack (a subdirectory of the repository
# is fine). The scope is the whole repository except .pistack/sessions,
# .pistack/claims, .pistack/tmp, .pistack/runs and .pistack/db of that directory. Ignored files are left
# alone. The stash message is "ichy-durable-parked:<key> <slug>", and the entry
# is the only record: there is no other state file.
#
# stdout has <key>=<value> lines only (find: <sha> TAB <n>, n of stash@{n}).
#   baseline  head=<sha>, ref=<refs/heads/...|- when detached>, clean=<1|0>
#   save      stash=<sha>, stash=none (nothing to move), or blocked=<reason>
#   restore   restored=<sha>, restored=none (no entry), or blocked=<reason>
#
# Exit: 0 ok
#       1 blocked and nothing changed. save: head-moved, branch-changed,
#         git-in-progress, staged-session-files, stash-failed.
#         restore: dirty, multiple
#       2 usage error
#       3 not a git work tree, or HEAD is not a commit
#       4 blocked after a change. save: unclean-after-stash (stash=<sha> too).
#         restore: undo-failed, drop-failed
#       5 restore: conflict. Nothing changed
# restore applies the entry only after a trial in a temporary directory went through
# and nothing but tracked files is in the way: git could overwrite an ignored file or
# a nested repository without a word. Otherwise it is a conflict. When the apply fails
# after all, something else got in between. restore cannot tell whose changes are there
# then, so it removes nothing: the result is undo-failed when the work tree is not clean.
# An entry is dropped only after restore applied it. The user's own entries are
# never touched.
set -euo pipefail

usage() {
  awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "${BASH_SOURCE[0]}" >&2
}

die_usage() {
  printf 'park-worktree: %s\n' "$*" >&2
  exit 2
}

blocked() { # <exit code> <reason>
  printf 'blocked=%s\n' "$2"
  exit "$1"
}

require_git() { # sets head, current_ref, prefix, spec, session_spec
  local d glob
  if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null || true)" != "true" ]] ||
    ! head="$(git rev-parse --verify --quiet 'HEAD^{commit}')"; then
    blocked 3 not-git
  fi
  current_ref="$(git symbolic-ref -q HEAD || true)"
  [[ -n "$current_ref" ]] || current_ref="-"
  prefix="$(git rev-parse --show-prefix)"
  # git stash push gives the pathspec to git add, which fails when one names an ignored path, even to
  # exclude it. It compares the text before the first glob character, so start with an escaped one.
  glob="$(printf '%s.pistack' "$prefix" | LC_ALL=C sed -e 's/[][*?\\]/\\&/g' -e 's/^[^\\]/\\&/')"
  spec=(":(top)")
  session_spec=()
  for d in sessions claims tmp runs db; do
    spec+=(":(top,exclude,glob)$glob/$d" ":(top,exclude,glob)$glob/$d/**")
    session_spec+=(":(top,literal)${prefix}.pistack/$d")
  done
}

# --untracked-files=all: status.showUntrackedFiles=no must not hide a file.
is_clean() {
  local out
  out="$(git status --porcelain=v1 --untracked-files=all -- "${spec[@]}")" || return 1
  [[ -z "$out" ]]
}

find_entries() { # <key> ; prints <sha> TAB <n>
  local sha subject n=0 lines
  lines="$(git stash list --format='%H%x09%gs')" || return 1
  [[ -n "$lines" ]] || return 0
  while IFS=$'\t' read -r sha subject; do
    if [[ "$subject" == *"ichy-durable-parked:$1 "* ]]; then
      printf '%s\t%s\n' "$sha" "$n"
    fi
    n=$((n + 1))
  done <<<"$lines"
}

count_lines() { # <text>
  local n=0 line
  while IFS= read -r line; do
    [[ -z "$line" ]] || n=$((n + 1))
  done <<<"$1"
  printf '%s\n' "$n"
}

upstream_contains() { # <commit>
  git rev-parse --verify --quiet refs/remotes/origin/HEAD >/dev/null &&
    git merge-base --is-ancestor "$1" refs/remotes/origin/HEAD
}

# The start of ichy-mode commits <cwd>/.pistack/.gitignore when there is none (pistack-layout-lib.sh),
# inside a task and so after its baseline. True when HEAD is a commit that does only that.
is_gitignore_commit() {
  local path="${prefix}.pistack/.gitignore" changed
  ! git rev-parse --verify --quiet 'HEAD^2' >/dev/null || return 1
  changed="$(git diff-tree -r -z --name-status --no-renames 'HEAD^' HEAD 2>/dev/null | tr '\0' '\n')" || return 1
  [[ "$changed" == "A"$'\n'"$path" ]] || return 1
  [[ "$(git rev-parse "HEAD:$path")" == "$(printf 'tmp/\n' | git hash-object --stdin)" ]]
}

# HEAD is where the task started, is on the default branch of origin, or is one such commit on either.
head_is_expected() {
  [[ "$head" != "$base_head" ]] || return 0
  ! upstream_contains HEAD || return 0
  is_gitignore_commit || return 1
  [[ "$(git rev-parse 'HEAD^')" == "$base_head" ]] || upstream_contains 'HEAD^'
}

git_in_progress() {
  local name path
  for name in rebase-merge rebase-apply MERGE_HEAD CHERRY_PICK_HEAD; do
    path="$(git rev-parse --git-path "$name")" || return 0
    [[ ! -e "$path" ]] || return 0
  done
  return 1
}

cmd_baseline() {
  local clean=0
  require_git
  ! is_clean || clean=1
  printf 'head=%s\nref=%s\nclean=%s\n' "$head" "$current_ref" "$clean"
}

cmd_save() {
  local default_ref staged entries sha
  require_git

  head_is_expected || blocked 1 head-moved
  if [[ "$current_ref" != "$base_ref" && "$current_ref" != "-" ]]; then
    default_ref="$(git symbolic-ref -q refs/remotes/origin/HEAD || true)"
    [[ "$default_ref" == refs/remotes/origin/* &&
      "$current_ref" == "refs/heads/${default_ref#refs/remotes/origin/}" ]] || blocked 1 branch-changed
  fi
  ! git_in_progress || blocked 1 git-in-progress
  staged="$(git diff --cached --name-only -- "${session_spec[@]}")" || blocked 1 stash-failed
  [[ -z "$staged" ]] || blocked 1 staged-session-files

  if is_clean; then
    printf 'stash=none\n'
    return 0
  fi
  # An entry that is still there was never restored; a second one would make the key ambiguous.
  entries="$(find_entries "$key")" || blocked 1 stash-failed
  [[ -z "$entries" ]] || blocked 1 stash-failed

  # The exit code alone is not proof: "No local changes to save" is 0, and a failure can come after
  # the entry was made. The new entry decides.
  git stash push --quiet --include-untracked -m "ichy-durable-parked:$key $slug" -- "${spec[@]}" >&2 || true
  entries="$(find_entries "$key")" || blocked 1 stash-failed
  [[ -n "$entries" ]] || blocked 1 stash-failed
  sha="${entries%%$'\t'*}"
  printf 'stash=%s\n' "$sha"
  is_clean || blocked 4 unclean-after-stash
}

# Print what is in the work tree at <path>: the file, every file below the directory, or a parent that
# is no directory. For a parent that is a repository of its own, print its .git.
print_files_at() { # <path>
  local rest="$1" at=""
  while [[ "$rest" == */* ]]; do
    at+="${rest%%/*}"
    rest="${rest#*/}"
    if [[ -L "$at" || ( -e "$at" && ! -d "$at" ) ]]; then
      printf '%s\0' "$at"
      return 0
    fi
    at+="/"
    [[ ! -e "$at.git" ]] || printf '%s\0' "$at.git"
  done
  if [[ -d "$1" && ! -L "$1" ]]; then
    find "./$1" ! -type d -print0
  elif [[ -L "$1" || -e "$1" ]]; then
    printf '%s\0' "$1"
  fi
}

# Apply entry <sha> in a temporary work tree, and print the paths that this writes, as far as the entry
# does not have them: a file can move along with a renamed directory. Like the real apply, start from
# the index: HEAD plus the staged session files, which can move as well. Fails when the apply does,
# because of a conflict or of anything else. A missing file counts as unchanged for the merge, so the
# work tree needs only what matters outside of the merge: what is at the place of an untracked file of
# the entry, as git does not overwrite it, and the session files, to see them change.
print_applied_paths() { # <sha>
  local tmp path tree ec=0
  tmp="$(mktemp -d)" || return 1
  (
    mkdir "$tmp/tree" && tree="$(git write-tree)" &&
      git ls-files -z -- "${session_spec[@]}" >"$tmp/files" || exit 1
    if git rev-parse --verify --quiet "$1^3" >/dev/null; then
      git ls-tree -r -z --name-only "$1^3" >"$tmp/untracked" || exit 1
      while IFS= read -r -d '' path; do
        print_files_at "$path" || exit 1
        # git status does not show empty directories, but they are in the way as well.
        [[ -L "$path" || ! -d "$path" ]] ||
          find "./$path" -type d -print0 | (cd "$tmp/tree" && xargs -0 mkdir -p --) || exit 1
      done <"$tmp/untracked" >>"$tmp/files"
    fi
    GIT_DIR="$(git rev-parse --absolute-git-dir)" && cd "$tmp/tree" || exit 1
    GIT_WORK_TREE="$(pwd -P)"
    GIT_INDEX_FILE="$GIT_WORK_TREE/../index"
    export GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
    git read-tree "$tree" && git checkout-index -q -u -z --stdin <../files || exit 1
    git -c core.fsmonitor=false -c rerere.enabled=false stash apply --quiet "$1" >&2 || exit 1
    git diff-index -z --cached --name-only --no-renames "$tree" &&
      git diff -z --name-only --no-renames -- "${session_spec[@]}"
  ) || ec=1
  rm -rf -- "$tmp"
  return "$ec"
}

# Succeed only when it is certain that applying entry <sha> goes through and loses nothing: the trial
# went through, no session file is written, and everything at the paths is a file that git tracks (the
# scope is clean, so it is in HEAD). Look at the work tree after the trial, which can take a while.
can_apply() { # <sha>
  local path paths=()
  while IFS= read -r -d '' path; do
    case "$path" in
      "$prefix.pistack/sessions/"* | "$prefix.pistack/claims/"* | "$prefix.pistack/tmp/"* | "$prefix.pistack/runs/"* | "$prefix.pistack/db/"*)
        printf 'park-worktree: the stash entry would change a session file: %s\n' "$path" >&2
        return 1
        ;;
    esac
    paths+=("$path")
  done < <(
    git diff-tree -r -z --name-only --no-renames "$1^1" "$1" &&
      { ! git rev-parse --verify --quiet "$1^3" >/dev/null || git ls-tree -r -z --name-only "$1^3"; } &&
      print_applied_paths "$1" &&
      printf '/\0' # the end mark; git never prints an absolute path
  )
  if (( ${#paths[@]} == 0 )) || [[ "${paths[${#paths[@]} - 1]}" != "/" ]]; then
    echo "park-worktree: stash entry $1 cannot be applied to HEAD" >&2
    return 1
  fi
  unset "paths[${#paths[@]} - 1]"
  for path in ${paths[@]+"${paths[@]}"}; do
    print_files_at "$path" || exit 1
  done | GIT_LITERAL_PATHSPECS=1 xargs -0 git ls-files --error-unmatch -- >/dev/null || {
    echo "park-worktree: a file that git does not track is in the way of stash entry $1" >&2
    return 1
  }
}

cmd_restore() {
  local entries sha n conflict=""
  require_git
  cd "$(git rev-parse --show-toplevel)"
  entries="$(find_entries "$key")"
  case "$(count_lines "$entries")" in
    0)
      printf 'restored=none\n'
      return 0
      ;;
    1) ;;
    *) blocked 1 multiple ;;
  esac
  sha="${entries%%$'\t'*}"
  is_clean || blocked 1 dirty

  can_apply "$sha" || conflict=1
  # Other writers share this work tree. Look again, because the trial can take a while.
  is_clean || blocked 1 dirty
  [[ -z "$conflict" && "$(git rev-parse --verify --quiet HEAD)" == "$head" ]] || blocked 5 conflict
  if ! git stash apply --quiet "$sha" >&2; then
    # Another writer was faster, or git could not write. git may have kept a change of that writer, so
    # do not put anything back.
    is_clean || blocked 4 undo-failed
    blocked 5 conflict
  fi

  # Numbers shift when another entry is added, so look the number up again and check it.
  entries="$(find_entries "$key")" || blocked 4 drop-failed
  n="${entries##*$'\t'}"
  [[ "$entries" == "$sha"$'\t'"$n" && "$(git rev-parse --verify --quiet "stash@{$n}")" == "$sha" ]] ||
    blocked 4 drop-failed
  git stash drop --quiet "stash@{$n}" >&2 || blocked 4 drop-failed
  printf 'restored=%s\n' "$sha"
}

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi
subcmd="$1"
shift
case "$subcmd" in
  -h | --help)
    usage
    exit 0
    ;;
  baseline | save | restore | find) ;;
  *) die_usage "unknown subcommand: $subcmd" ;;
esac

key=""
slug=""
base_head=""
base_ref=""
head=""
current_ref=""
prefix=""
spec=()
session_spec=()
while [[ $# -gt 0 ]]; do
  case "$subcmd:$1" in
    save:--key | restore:--key | find:--key | save:--slug | save:--base-head | save:--base-ref)
      [[ $# -ge 2 ]] || die_usage "$1 requires a value"
      case "$1" in
        --key) key="$2" ;;
        --slug) slug="$2" ;;
        --base-head) base_head="$2" ;;
        --base-ref) base_ref="$2" ;;
      esac
      shift 2
      ;;
    *) die_usage "unknown argument for $subcmd: $1" ;;
  esac
done

if [[ "$subcmd" != "baseline" && ! "$key" =~ ^[0-9]{8}-[0-9]{6}-[0-9]+/[0-9]{2,}$ ]]; then
  die_usage "invalid --key: $key"
fi
if [[ "$subcmd" == "save" ]]; then
  [[ -n "$slug" && ! "$slug" =~ [[:space:][:cntrl:]] ]] || die_usage "invalid --slug: $slug"
  [[ "$base_head" =~ ^[0-9a-f]{40,64}$ ]] || die_usage "invalid --base-head: $base_head"
  [[ "$base_ref" == "-" || "$base_ref" == refs/* ]] || die_usage "invalid --base-ref: $base_ref"
fi

case "$subcmd" in
  baseline) cmd_baseline ;;
  save) cmd_save ;;
  restore) cmd_restore ;;
  find)
    require_git
    find_entries "$key"
    ;;
esac
