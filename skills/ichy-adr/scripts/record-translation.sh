#!/usr/bin/env bash
# Record the canonical sha256 of one genre file after its translation exists.
#
#   record-translation.sh --docs <dir> --file <rel> [--root <dir>]
#
# Does not modify the translation file. Refuses to record when that file
# is missing. The state file is <root>/.pistack/adr-translation.state.
# <dir> must be <root>/.pistack/adr. A missing translation config is an error.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
# shellcheck disable=SC1090
. "$script_dir/common.sh"
# shellcheck disable=SC1090
. "$script_dir/translation-lib.sh"

usage() {
  cat >&2 <<'EOF'
Record the canonical sha256 for one translated genre file.

  record-translation.sh --docs <dir> --file <rel> [--root <dir>]

The translation file must already exist. Its bytes are not changed.
EOF
}

docs=""
root_arg=""
rel=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --docs)
      [[ $# -ge 2 ]] || { echo "record-translation: --docs needs a value" >&2; exit 2; }
      docs="$2"
      shift 2
      ;;
    --root)
      [[ $# -ge 2 ]] || { echo "record-translation: --root needs a value" >&2; exit 2; }
      root_arg="$2"
      shift 2
      ;;
    --file)
      [[ $# -ge 2 ]] || { echo "record-translation: --file needs a value" >&2; exit 2; }
      rel="$2"
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "record-translation: unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

[[ -n "$docs" && -n "$rel" ]] || { usage; exit 2; }
case "$rel" in
  '' | /* | .. | ../* | */.. | */../* | . | ./* | */./* | *\\* | *$'\n'* | *$'\r'* | *$'\t'*)
    echo "record-translation: invalid file: $rel" >&2
    exit 2
    ;;
esac

docs="$(adr_require_path record-translation "$docs")" || exit 1
if [[ ! -d "$docs" ]]; then
  echo "record-translation: not a directory: $docs" >&2
  exit 1
fi
base="$(basename "$rel")"
if is_index_basename "$base"; then
  echo "record-translation: not a genre file: $rel" >&2
  exit 1
fi

set +e
translation_load record-translation "$docs" "$root_arg"
load_rc=$?
set -e
if [[ "$load_rc" -ne 0 ]]; then
  exit "$load_rc"
fi
if [[ "$tr_state" != "ready" ]]; then
  echo "record-translation: no translation config" >&2
  exit 1
fi
if [[ "$tr_is_canon" -ne 1 ]]; then
  echo "record-translation: docs is not the canonical directory" >&2
  exit 2
fi

canon="$docs/$rel"
if ! adr_require_regular_file record-translation "$canon"; then
  exit 1
fi
if [[ ! -f "$canon" ]]; then
  echo "record-translation: not a file: $rel" >&2
  exit 1
fi
file_dir="$(cd "$(dirname "$canon")" && pwd)"
file_pwd="$file_dir/$(basename "$canon")"
docs_pwd="$(cd "$docs" && pwd)"
case "$file_pwd" in
  "$docs_pwd"/*) ;;
  *)
    echo "record-translation: file escapes docs: $rel" >&2
    exit 1
    ;;
esac
case "$file_pwd" in
  "$tr_trans"/*)
    echo "record-translation: file is in the translation directory: $rel" >&2
    exit 1
    ;;
esac

dest="$tr_trans/$rel"
if [[ -L "$dest" ]]; then
  echo "record-translation: refusing symlink: $dest" >&2
  exit 1
fi
if [[ ! -f "$dest" ]]; then
  echo "record-translation: translation file is missing: $rel" >&2
  exit 1
fi

ns="$tr_root/.pistack"
state="$ns/adr-translation.state"
if [[ -L "$ns" ]]; then
  echo "record-translation: refusing symlink: $ns" >&2
  exit 1
fi
if [[ -L "$state" ]]; then
  echo "record-translation: refusing symlink: $state" >&2
  exit 1
fi
if [[ -e "$state" && ! -f "$state" ]]; then
  echo "record-translation: not a file: $state" >&2
  exit 1
fi

hash="$(translation_sha256 "$file_pwd")"
[[ "$hash" =~ ^[0-9a-f]{64}$ ]] || {
  echo "record-translation: bad digest" >&2
  exit 1
}

tmp="$(mktemp "$ns/.adr-translation.XXXXXX")"
sorted=""
cleanup_record() {
  [[ -n "$tmp" ]] && rm -f "$tmp"
  [[ -n "$sorted" ]] && rm -f "$sorted"
}
trap cleanup_record EXIT
if [[ -f "$state" ]]; then
  set +e
  awk -F '\t' -v rel="$rel" '
    NF == 0 { next }
    NF != 2 || $1 == "" || $2 !~ /^[0-9a-f]{64}$/ { exit 2 }
    $1 == rel { next }
    $1 in seen { exit 2 }
    { seen[$1] = 1; print }
  ' "$state" >"$tmp"
  rc=$?
  set -e
  if [[ "$rc" -ne 0 ]]; then
    echo "record-translation: invalid state: $state" >&2
    exit 2
  fi
else
  : >"$tmp"
fi
printf '%s\t%s\n' "$rel" "$hash" >>"$tmp"
sorted="$(mktemp "$ns/.adr-translation.XXXXXX")"
LC_ALL=C sort "$tmp" >"$sorted"
mv "$sorted" "$state"
sorted=""
rm -f "$tmp"
tmp=""
chmod 644 "$state"
trap - EXIT
