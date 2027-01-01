#!/usr/bin/env bash
# Make the one commit of a finished session from the saved session-scope.sh output.
#
#   session-commit.sh --scope <file> [--scope <file> ...] --subject <subject>
#                     [--issue <n> ...] [--add <path> ...]
#
# Each --scope file is the saved stdout of session-scope.sh --slug <slug> for
# one slug, run at the top of the work tree before cleanup --apply. The targets
# are the union of the in paths of every --scope file, minus the session files
# themselves (<YYYY-MM-DD>-<slug>-<NNN>-<REVIEW|SPEC|ASK>.md under a
# .pistack/sessions directory; cleanup deletes and commits them), plus every
# --add path (the RETRO, the .pistack/adr files ichy-adr changed, the ASK files
# that hand work over to a later session, and the out paths the PdM judged from
# the session context to belong to the session; absolute, or relative to the
# current directory; one written as an in or out path is that path, even when a
# symlink took the place of its parent). An in path at .pistack/claims/<slug>.claim
# is included only as a removal (absent from the work tree and present in HEAD
# or the index); a claim still in the work tree is skipped. The outside paths
# are the out paths that are in for no --scope file and are not an --add path.
#
# When no target outside .pistack/ is left after removing the session files and
# an outside path is not under .pistack/, nothing is staged or committed.
# Otherwise the targets are staged and committed with --literal-pathspecs, so a
# path with [ * ? is not a pattern; other staged changes stay staged and out of
# the commit. A target whose removal is already staged (git rm, the old side of
# git mv) is committed as a removal; a target that differs from HEAD in nothing
# after staging is skipped, such as a new file staged and then deleted.
# When a directory or a symlink took the place of a removed target, only the
# removal of that exact path is staged and committed, never what is there now.
# A target that itself became a symlink, or a directory that is a submodule or
# has its own .git, is not a replacement and is staged as it is. A commit with a
# replaced target is made from a temporary index, because a pathspec cannot name
# it; it fails while a merge or a cherry-pick is in progress.
#
# --issue names a GitHub issue (65 or #65; issue-refs.sh show gives the recorded
# ones). When the commit changes a path outside .pistack/, the subject gets
# " (refs #65)" at the end (issue-refs.sh subject). A commit of only .pistack/
# paths, such as the RETRO alone, keeps the subject as it is.
#
# stdout, every field tab-separated:
#   out <path>                                one line per outside path, first
#   commit=<short hash> <subject>             committed
#   commit=none reason=no-diff                the targets have no change
#   commit=none reason=no-implementation out=<n>
#                                             the safety stop above; n is the
#                                             number of outside paths
# Exit 0 when a commit= line is printed, 1 when git fails (stderr has
# "session-commit: <one line>"), 2 on a usage error, a missing --scope file, or a
# value of --issue that is not an issue number (nothing is staged).
set -euo pipefail

session_path_re='(^|/)\.pistack/sessions/[0-9]{4}-[0-9]{2}-[0-9]{2}-[^/]+-[0-9]+-(REVIEW|SPEC|ASK)\.md$'
claim_path_re='(^|/)\.pistack/claims/[^/]+\.claim$'
pistack_re='(^|/)\.pistack/'

usage() {
  cat >&2 <<'USAGE'
usage: session-commit.sh --scope <file> [--scope <file> ...] --subject <subject>
                         [--issue <n> ...] [--add <path> ...]
USAGE
}

scopes=()
adds=()
issues=()
subject=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scope | --subject | --issue | --add)
      [[ $# -ge 2 && -n "$2" ]] || { usage; exit 2; }
      case "$1" in
        --scope) scopes+=("$2") ;;
        --subject) subject="$2" ;;
        --issue) issues+=("$2") ;;
        --add) adds+=("$2") ;;
      esac
      shift 2
      ;;
    *)
      usage
      exit 2
      ;;
  esac
done
((${#scopes[@]} > 0)) && [[ -n "$subject" ]] || { usage; exit 2; }
for f in "${scopes[@]}"; do
  [[ -f "$f" ]] || { echo "session-commit: scope file not found: $f" >&2; exit 2; }
done

# Built here so that a bad number stops before anything is staged.
refs_subject="$subject"
if ((${#issues[@]} > 0)); then
  refs_subject="$(bash "${BASH_SOURCE[0]%/*}/issue-refs.sh" subject \
    --subject "$subject" "${issues[@]}")" || exit 2
fi

one_line() {
  printf '%s' "$1" | tr '\n' ' ' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//'
}

if ! top="$(git rev-parse --show-toplevel 2>&1)"; then
  echo "session-commit: $(one_line "$top")" >&2
  exit 1
fi
top="$(cd "$top" && pwd -P)"

# contains <needle> <list...>
contains() {
  local want="$1" p
  shift
  for p in "$@"; do
    [[ "$p" == "$want" ]] && return 0
  done
  return 1
}

ins=()
outs=()
for f in "${scopes[@]}"; do
  while IFS=$'\t' read -r where path; do
    [[ -n "$path" ]] || continue
    case "$where" in
      in) contains "$path" "${ins[@]+"${ins[@]}"}" || ins+=("$path") ;;
      out) contains "$path" "${outs[@]+"${outs[@]}"}" || outs+=("$path") ;;
    esac
  done <"$f"
done

# scope_path <absolute path>: when the path below the top of the work tree is
# written exactly as an in or out path, prints that path. The top may itself be
# reached through a symlink, so it is compared as a directory, not as a string.
scope_path() {
  local rest="${1#/}" base=""
  while [[ "$rest" == */* ]]; do
    base="$base/${rest%%/*}"
    rest="${rest#*/}"
    [[ "$base" -ef "$top" ]] || continue
    if contains "$rest" "${ins[@]+"${ins[@]}"}" "${outs[@]+"${outs[@]}"}"; then
      printf '%s\n' "$rest"
      return 0
    fi
  done
  return 1
}

added=()
for a in "${adds[@]+"${adds[@]}"}"; do
  [[ "$a" == /* ]] || a="$PWD/$a"
  # Resolving the parent of a removed target would follow a symlink that took the
  # place of the parent, and name a file that is not the target.
  if p="$(scope_path "$a")"; then
    added+=("$p")
    continue
  fi
  if ! adir="$(cd "${a%/*}" 2>/dev/null && pwd -P)"; then
    echo "session-commit: no such directory for --add: $a" >&2
    exit 2
  fi
  a="$adir/${a##*/}"
  if [[ "$a" != "$top"/* ]]; then
    echo "session-commit: --add is outside the work tree: $a" >&2
    exit 2
  fi
  added+=("${a#"$top"/}")
done

impl=()
for p in "${ins[@]+"${ins[@]}"}" "${added[@]+"${added[@]}"}"; do
  [[ "$p" =~ $session_path_re ]] && continue
  [[ "$p" =~ $pistack_re ]] && continue
  contains "$p" "${impl[@]+"${impl[@]}"}" || impl+=("$p")
done

outside=()
foreign=0
for p in "${outs[@]+"${outs[@]}"}"; do
  contains "$p" "${ins[@]+"${ins[@]}"}" && continue
  contains "$p" "${added[@]+"${added[@]}"}" && continue
  outside+=("$p")
  [[ "$p" =~ $pistack_re ]] || foreign=1
done
for p in "${outside[@]+"${outside[@]}"}"; do
  printf 'out\t%s\n' "$p"
done

if ((${#impl[@]} == 0 && foreign == 1)); then
  printf 'commit=none\treason=no-implementation\tout=%s\n' "${#outside[@]}"
  exit 0
fi

# in_index <path>: the index has an entry at exactly this path; prints its mode
in_index() {
  local meta path
  while IFS=$'\t' read -r -d '' meta path; do
    [[ "$path" == "$1" ]] || continue
    printf '%s\n' "${meta%% *}"
    return 0
  done < <(git --literal-pathspecs -C "$top" ls-files -s -z -- "$1")
  return 1
}

# in_head <path>: HEAD has a file, a symlink or a submodule at exactly this path
in_head() {
  git -C "$top" rev-parse -q --verify "HEAD:$1" >/dev/null 2>&1 || return 1
  [[ "$(git -C "$top" cat-file -t "HEAD:$1" 2>/dev/null)" != tree ]]
}

# is_replaced <path>: the path is gone, and something else is in its place: a
# directory, a symlink at a parent, or index entries below it. A pathspec of the
# path would then match files that are not the target, or fail.
is_replaced() {
  local p="$1" parent="$1" mode="" found=0
  while [[ "$parent" == */* ]]; do
    parent="${parent%/*}"
    [[ -L "$top/$parent" ]] && found=1
  done
  mode="$(in_index "$p")" || mode=""
  if ((found == 0)); then
    if [[ -L "$top/$p" ]]; then
      return 1
    elif [[ -d "$top/$p" ]]; then
      # A submodule or a nested repository is itself the target.
      [[ "$mode" != 160000 && ! -e "$top/$p/.git" ]] || return 1
    elif [[ -e "$top/$p" || -z "$(git --literal-pathspecs -C "$top" ls-files -- "$p/")" ]]; then
      return 1
    fi
  fi
  [[ -n "$mode" ]] || in_head "$p"
}

claim_removals=()
for p in "${ins[@]+"${ins[@]}"}"; do
  [[ "$p" =~ $claim_path_re ]] || continue
  [[ ! -e "$top/$p" && ! -L "$top/$p" ]] || continue
  if in_head "$p" || in_index "$p" >/dev/null; then
    contains "$p" "${claim_removals[@]+"${claim_removals[@]}"}" || claim_removals+=("$p")
  fi
done

targets=()
replaced=() # the targets that are gone and have something else in their place
present=() # the targets git add can match; a staged removal is in HEAD only
for p in "${impl[@]+"${impl[@]}"}" "${added[@]+"${added[@]}"}" "${claim_removals[@]+"${claim_removals[@]}"}"; do
  contains "$p" "${targets[@]+"${targets[@]}"}" && continue
  if is_replaced "$p"; then
    replaced+=("$p")
  elif [[ -e "$top/$p" || -L "$top/$p" ]] ||
    [[ -n "$(git --literal-pathspecs -C "$top" ls-files -- "$p")" ]]; then
    present+=("$p")
  elif [[ -z "$(git --literal-pathspecs -C "$top" diff --cached --name-only -- "$p")" ]]; then
    continue
  fi
  targets+=("$p")
done
if ((${#targets[@]} == 0)); then
  printf 'commit=none\treason=no-diff\n'
  exit 0
fi

# Unlike a pathspec, --force-remove takes only the exact path out of the index.
if ((${#replaced[@]} > 0)) &&
  ! msg="$(git -C "$top" update-index --force-remove -- "${replaced[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
# Without a pathspec, git add -A would stage the whole work tree.
if ((${#present[@]} > 0)) &&
  ! msg="$(git --literal-pathspecs -C "$top" add -A -- "${present[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
# git add drops a new path that is gone from the work tree out of the index, and
# git commit fails on a pathspec that is in neither the index nor HEAD.
staged=()
matched=() # the staged targets that are safe to give to git as a pathspec
for p in "${targets[@]}"; do
  if contains "$p" "${replaced[@]+"${replaced[@]}"}"; then
    in_head "$p" || continue
  else
    git --literal-pathspecs -C "$top" diff --cached --quiet -- "$p" && continue
    matched+=("$p")
  fi
  staged+=("$p")
  [[ "$p" =~ $pistack_re ]] || subject="$refs_subject"
done
if ((${#staged[@]} == 0)); then
  printf 'commit=none\treason=no-diff\n'
  exit 0
fi

# commit_exact: what git commit -- <pathspec> does, for replaced targets that a
# pathspec cannot name: commit from a temporary index of HEAD plus the staged
# targets. The other staged changes stay in the real index, and hooks run on the
# temporary one. Every step returns on failure: set -e is off in a || caller.
commit_exact() {
  local ref real=(git --literal-pathspecs -C "$top")
  local temp=(env GIT_INDEX_FILE="$tmp_dir/index" "${real[@]}")
  # Without a pathspec, git commit would conclude the merge or the cherry-pick.
  for ref in MERGE_HEAD CHERRY_PICK_HEAD; do
    if "${real[@]}" rev-parse -q --verify "$ref" >/dev/null; then
      echo "cannot do a partial commit while $ref exists"
      return 1
    fi
  done
  "${temp[@]}" read-tree HEAD || return 1
  if ((${#matched[@]} > 0)); then
    "${temp[@]}" rm -r -f -q --cached --ignore-unmatch -- "${matched[@]}" || return 1
  fi
  "${temp[@]}" update-index --force-remove -- "${replaced[@]}" || return 1
  if ((${#matched[@]} > 0)); then
    "${real[@]}" ls-files -s -z -- "${matched[@]}" |
      "${temp[@]}" update-index -z --add --replace --index-info || return 1
  fi
  # An automatic gc would see the temporary index in place of the real one, and
  # prune old blobs that only the real index has. An older git does not know
  # maintenance.auto and looks only at gc.auto.
  "${temp[@]}" -c maintenance.auto=false -c gc.auto=0 commit -q -m "$subject"
}

committed=1
if ((${#staged[@]} > ${#matched[@]})); then
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  msg="$(commit_exact 2>&1)" || committed=0
else
  msg="$(git --literal-pathspecs -C "$top" commit -q -m "$subject" -- "${staged[@]}" 2>&1)" || committed=0
fi
if ((committed == 0)); then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
printf 'commit=%s\t%s\n' "$(git -C "$top" rev-parse --short HEAD)" "$subject"
