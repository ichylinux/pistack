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
# current directory). The outside paths are the
# out paths that are in for no --scope file and are not an --add path.
#
# When no target outside .pistack/ is left after removing the session files and
# an outside path is not under .pistack/, nothing is staged or committed.
# Otherwise the targets are staged and committed with --literal-pathspecs, so a
# path with [ * ? is not a pattern; other staged changes stay staged and out of
# the commit. A target whose removal is already staged (git rm, the old side of
# git mv) is committed as a removal; a target that differs from HEAD in nothing
# after staging is skipped, such as a new file staged and then deleted.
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

added=()
for a in "${adds[@]+"${adds[@]}"}"; do
  [[ "$a" == /* ]] || a="$PWD/$a"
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

targets=()
present=() # the targets git add can match; a staged removal is in HEAD only
for p in "${impl[@]+"${impl[@]}"}" "${added[@]+"${added[@]}"}"; do
  contains "$p" "${targets[@]+"${targets[@]}"}" && continue
  if [[ -e "$top/$p" || -L "$top/$p" ]] ||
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

# Without a pathspec, git add -A would stage the whole work tree.
if ((${#present[@]} > 0)) &&
  ! msg="$(git --literal-pathspecs -C "$top" add -A -- "${present[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
# git add drops a new path that is gone from the work tree out of the index, and
# git commit fails on a pathspec that is in neither the index nor HEAD.
staged=()
for p in "${targets[@]}"; do
  git --literal-pathspecs -C "$top" diff --cached --quiet -- "$p" && continue
  staged+=("$p")
  [[ "$p" =~ $pistack_re ]] || subject="$refs_subject"
done
if ((${#staged[@]} == 0)); then
  printf 'commit=none\treason=no-diff\n'
  exit 0
fi
if ! msg="$(git --literal-pathspecs -C "$top" commit -q -m "$subject" -- "${staged[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
printf 'commit=%s\t%s\n' "$(git -C "$top" rev-parse --short HEAD)" "$subject"
