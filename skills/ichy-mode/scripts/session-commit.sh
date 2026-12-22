#!/usr/bin/env bash
# Make the one commit of a finished session from the saved session-scope.sh output.
#
#   session-commit.sh --scope <file> [--scope <file> ...] --subject <subject>
#                     [--add <path> ...]
#
# Each --scope file is the saved stdout of session-scope.sh --slug <slug> for
# one slug, run at the top of the work tree before cleanup --apply. The targets
# are the union of the in paths of every --scope file, minus the session files
# themselves (<YYYY-MM-DD>-<slug>-<NNN>-<REVIEW|SPEC|ASK>.md under a
# .pistack/sessions directory; cleanup deletes and commits them), plus every
# --add path (the RETRO, the .pistack/adr files ichy-adr changed, and the out
# paths the PdM judged from the session context to belong to the session;
# absolute, or relative to the current directory). The outside paths are the
# out paths that are in for no --scope file and are not an --add path.
#
# When no target outside .pistack/ is left after removing the session files and
# an outside path is not under .pistack/, nothing is staged or committed.
# Otherwise the targets are staged and committed with --literal-pathspecs, so a
# path with [ * ? is not a pattern; other staged changes stay staged and out of
# the commit.
#
# stdout, every field tab-separated:
#   out <path>                                one line per outside path, first
#   commit=<short hash> <subject>             committed
#   commit=none reason=no-diff                the targets have no change
#   commit=none reason=no-implementation out=<n>
#                                             the safety stop above; n is the
#                                             number of outside paths
# Exit 0 when a commit= line is printed, 1 when git fails (stderr has
# "session-commit: <one line>"), 2 on a usage error or a missing --scope file.
set -euo pipefail

session_path_re='(^|/)\.pistack/sessions/[0-9]{4}-[0-9]{2}-[0-9]{2}-[^/]+-[0-9]+-(REVIEW|SPEC|ASK)\.md$'
pistack_re='(^|/)\.pistack/'

usage() {
  cat >&2 <<'USAGE'
usage: session-commit.sh --scope <file> [--scope <file> ...] --subject <subject>
                         [--add <path> ...]
USAGE
}

scopes=()
adds=()
subject=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scope | --subject | --add)
      [[ $# -ge 2 && -n "$2" ]] || { usage; exit 2; }
      case "$1" in
        --scope) scopes+=("$2") ;;
        --subject) subject="$2" ;;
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
for p in "${impl[@]+"${impl[@]}"}" "${added[@]+"${added[@]}"}"; do
  contains "$p" "${targets[@]+"${targets[@]}"}" && continue
  if [[ -e "$top/$p" || -L "$top/$p" ]] ||
    [[ -n "$(git --literal-pathspecs -C "$top" ls-files -- "$p")" ]]; then
    targets+=("$p")
  fi
done
if ((${#targets[@]} == 0)); then
  printf 'commit=none\treason=no-diff\n'
  exit 0
fi

if ! msg="$(git --literal-pathspecs -C "$top" add -A -- "${targets[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
if git --literal-pathspecs -C "$top" diff --cached --quiet -- "${targets[@]}"; then
  printf 'commit=none\treason=no-diff\n'
  exit 0
fi
if ! msg="$(git --literal-pathspecs -C "$top" commit -q -m "$subject" -- "${targets[@]}" 2>&1)"; then
  echo "session-commit: $(one_line "$msg")" >&2
  exit 1
fi
printf 'commit=%s\t%s\n' "$(git -C "$top" rev-parse --short HEAD)" "$subject"
