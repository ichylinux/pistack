#!/usr/bin/env bash
# List canonical genre files that need a translation.
#
#   list-translation-targets.sh --docs <dir> [--root <dir>]
#
# Prints paths relative to <dir>, one per line, in byte order.
# A file is listed when its translation is missing or its canonical
# sha256 differs from <root>/.pistack/adr-translation.state.
# README.md and the translation directory are not genres.
# When the project has no translation config, prints nothing and exits 0.
# <dir> must be <root>/.pistack/adr when a config is present.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"
# shellcheck disable=SC1090
. "$script_dir/translation-lib.sh"

usage() {
  cat >&2 <<'EOF'
List canonical genre files that need a translation.

  list-translation-targets.sh --docs <dir> [--root <dir>]

Prints relative paths. No config prints nothing and exits 0.
EOF
}

docs=""
root_arg=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "list-translation-targets: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --root)
      [[ $# -ge 2 ]] || { echo "list-translation-targets: --root needs a value" >&2; exit 2; }
      root_arg="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "list-translation-targets: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" ]] || { usage; exit 2; }
docs="$(adr_require_path list-translation-targets "$docs")" || exit 1
if [[ ! -d "$docs" ]]; then
  echo "list-translation-targets: not a directory: $docs" >&2
  exit 1
fi

set +e
translation_load list-translation-targets "$docs" "$root_arg"
load_rc=$?
set -e
if [[ "$load_rc" -ne 0 ]]; then
  exit "$load_rc"
fi
if [[ "$tr_state" != "ready" ]]; then
  exit 0
fi
if [[ "$tr_is_canon" -ne 1 ]]; then
  echo "list-translation-targets: docs is not the canonical directory" >&2
  exit 2
fi

state="$tr_root/.pistack/adr-translation.state"
if [[ -L "$state" ]]; then
  echo "list-translation-targets: refusing symlink: $state" >&2
  exit 1
fi
if [[ -e "$state" && ! -f "$state" ]]; then
  echo "list-translation-targets: not a file: $state" >&2
  exit 1
fi
if [[ -f "$state" ]]; then
  if ! awk -F '\t' '
    NF == 0 { next }
    NF != 2 || $1 == "" || $2 !~ /^[0-9a-f]{64}$/ { exit 2 }
    $1 in seen { exit 2 }
    { seen[$1] = 1 }
  ' "$state"; then
    echo "list-translation-targets: invalid state: $state" >&2
    exit 2
  fi
fi

set +e
rels="$(translation_genre_rels list-translation-targets "$docs" "$tr_skip")"
gen_rc=$?
set -e
if [[ "$gen_rc" -ne 0 ]]; then
  exit "$gen_rc"
fi

targets=""
while IFS= read -r rel || [[ -n "$rel" ]]; do
  [[ -n "$rel" ]] || continue
  hash="$(translation_sha256 "$docs/$rel")"
  recorded=""
  if [[ -f "$state" ]]; then
    recorded="$(awk -F '\t' -v rel="$rel" '$1 == rel { print $2; exit }' "$state")"
  fi
  tfile="$tr_trans/$rel"
  if [[ -f "$tfile" && ! -L "$tfile" && -n "$recorded" && "$recorded" == "$hash" ]]; then
    continue
  fi
  if [[ -n "$targets" ]]; then
    targets="$targets"$'\n'"$rel"
  else
    targets="$rel"
  fi
done <<<"$rels"

if [[ -n "$targets" ]]; then
  printf '%s\n' "$targets" | LC_ALL=C sort
fi
