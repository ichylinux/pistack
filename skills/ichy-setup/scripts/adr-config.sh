#!/usr/bin/env bash
# Read and write a project's ADR translation settings.
#
#   adr-config.sh path [--root DIR]
#   adr-config.sh show [--root DIR]
#   adr-config.sh get <field> [--root DIR]
#   adr-config.sh set --canonical-lang L --translation-lang L \
#     --translation-dir REL [--root DIR]
#   adr-config.sh unset [--root DIR]
#
# The file is <root>/.pistack/config. It is never sourced.
# Keys: adr_canonical_lang, adr_translation_lang, adr_translation_dir.
# All three together mean the project has a translation config.
# A missing file, or a file with none of the three keys, is absent.
# One or two of the three keys is an error.
# set replaces those three keys and keeps every other line.
# unset removes only those three keys.
# The two languages must differ.
# The translation directory is one path segment directly under .pistack/adr.
# New .pistack directories are mode 755. The config file is mode 644.
# An existing directory's mode is left alone. Symlinks are refused.
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Read and write ADR translation settings for one project.

  adr-config.sh path [--root DIR]
  adr-config.sh show [--root DIR]
  adr-config.sh get <canonical_lang|translation_lang|translation_dir> [--root DIR]
  adr-config.sh set --canonical-lang L --translation-lang L \
    --translation-dir REL [--root DIR]
  adr-config.sh unset [--root DIR]

The file is <root>/.pistack/config. Default root is the current directory.
show prints absent, or canonical_lang=, translation_lang=, translation_dir=.
get prints one value. A missing value exits 1.
EOF
}

die() {
  echo "adr-config: $*" >&2
  exit 2
}

refuse() {
  echo "adr-config: $*" >&2
  exit 1
}

root="$PWD"
cmd=""
field=""
canon_arg=""
trans_arg=""
dir_arg=""
have_canon=0
have_trans=0
have_dir=0

if [[ $# -lt 1 ]]; then
  usage
  exit 2
fi
cmd="$1"
shift
case "$cmd" in
  path | show | get | set | unset) ;;
  -h | --help)
    usage
    exit 0
    ;;
  *)
    die "unknown command: $cmd"
    ;;
esac

while [[ $# -gt 0 ]]; do
  case "$1" in
    --root)
      [[ $# -ge 2 ]] || die "--root needs a value"
      root="$2"
      shift 2
      ;;
    --canonical-lang)
      [[ $# -ge 2 ]] || die "--canonical-lang needs a value"
      canon_arg="$2"
      have_canon=1
      shift 2
      ;;
    --translation-lang)
      [[ $# -ge 2 ]] || die "--translation-lang needs a value"
      trans_arg="$2"
      have_trans=1
      shift 2
      ;;
    --translation-dir)
      [[ $# -ge 2 ]] || die "--translation-dir needs a value"
      dir_arg="$2"
      have_dir=1
      shift 2
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      if [[ "$cmd" == "get" && -z "$field" && "$1" != -* ]]; then
        field="$1"
        shift
      else
        die "unknown argument: $1"
      fi
      ;;
  esac
done

if [[ "$cmd" == "get" && -z "$field" ]]; then
  die "get needs a field"
fi
if [[ "$cmd" != "get" && -n "$field" ]]; then
  die "unexpected field"
fi
if [[ "$cmd" != "set" ]]; then
  if [[ "$have_canon" -eq 1 || "$have_trans" -eq 1 || "$have_dir" -eq 1 ]]; then
    die "language and directory flags belong to set"
  fi
fi

case "$field" in
  '' | canonical_lang | translation_lang | translation_dir) ;;
  *) die "unknown field: $field" ;;
esac

if [[ -L "$root" ]]; then
  refuse "refusing symlink: $root"
fi
if [[ ! -d "$root" ]]; then
  refuse "not a directory: $root"
fi
root="$(cd "$root" && pwd)"
ns="$root/.pistack"
cfg="$ns/config"

lang_ok() {
  [[ "$1" =~ ^[a-z]{2,8}(-[a-z0-9]{1,8})*$ ]]
}

normalize_dir() {
  local d="$1" rest part out=""
  case "$d" in
    '' | /* | *\\* | *[[:space:]]*)
      return 1
      ;;
  esac
  while [[ "$d" == ./* ]]; do
    d="${d#./}"
  done
  while [[ "$d" == */ ]]; do
    d="${d%/}"
  done
  [[ -n "$d" && "$d" != "." ]] || return 1
  rest="$d"
  while [[ -n "$rest" ]]; do
    part="${rest%%/*}"
    case "$rest" in
      */*) rest="${rest#*/}" ;;
      *) rest="" ;;
    esac
    case "$part" in
      '' | . | ..) return 1 ;;
    esac
    case "$part" in
      *[!A-Za-z0-9._-]*) return 1 ;;
    esac
    if [[ -z "$out" ]]; then
      out="$part"
    else
      out="$out/$part"
    fi
  done
  # .pistack/adr/<segment> only. Ancestors, outside paths, and a deeper segment are refused.
  case "$out" in
    .pistack/adr/*)
      case "${out#.pistack/adr/}" in
        */*) return 1 ;;
      esac
      ;;
    *)
      return 1
      ;;
  esac
  printf '%s\n' "$out"
}

# Inspect the namespace before reading or writing. path does not call this.
guard_ns() {
  if [[ -L "$ns" ]]; then
    refuse "refusing symlink: $ns"
  fi
  if [[ -e "$ns" && ! -d "$ns" ]]; then
    refuse "not a directory: $ns"
  fi
  if [[ -L "$cfg" ]]; then
    refuse "refusing symlink: $cfg"
  fi
  if [[ -e "$cfg" && ! -f "$cfg" ]]; then
    refuse "not a file: $cfg"
  fi
}

# Print three shell variables' worth of state on stdout:
#   absent
# or
#   <lang>\n<lang>\n<dir>
# Exit 2 when the file is present but invalid. Does not create the file.
read_config() {
  local line key value
  local c_n=0 t_n=0 d_n=0
  local c_v="" t_v="" d_v=""
  guard_ns
  if [[ ! -f "$cfg" ]]; then
    printf 'absent\n'
    return 0
  fi
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      '' | '#'*) continue ;;
    esac
    case "$line" in
      adr_canonical_lang=* | adr_translation_lang=* | adr_translation_dir=*) ;;
      adr_canonical_lang* | adr_translation_lang* | adr_translation_dir*)
        echo "adr-config: malformed key: $line" >&2
        return 2
        ;;
      *) continue ;;
    esac
    key="${line%%=*}"
    value="${line#*=}"
    case "$key" in
      adr_canonical_lang)
        c_n=$((c_n + 1))
        c_v="$value"
        ;;
      adr_translation_lang)
        t_n=$((t_n + 1))
        t_v="$value"
        ;;
      adr_translation_dir)
        d_n=$((d_n + 1))
        d_v="$value"
        ;;
    esac
  done <"$cfg"
  if [[ "$c_n" -eq 0 && "$t_n" -eq 0 && "$d_n" -eq 0 ]]; then
    printf 'absent\n'
    return 0
  fi
  if [[ "$c_n" -ne 1 || "$t_n" -ne 1 || "$d_n" -ne 1 ]]; then
    echo "adr-config: translation settings must be all three keys, once each" >&2
    return 2
  fi
  if ! lang_ok "$c_v"; then
    echo "adr-config: invalid canonical language: $c_v" >&2
    return 2
  fi
  if ! lang_ok "$t_v"; then
    echo "adr-config: invalid translation language: $t_v" >&2
    return 2
  fi
  if [[ "$c_v" == "$t_v" ]]; then
    echo "adr-config: translation language matches canonical language" >&2
    return 2
  fi
  if ! d_v="$(normalize_dir "$d_v")"; then
    echo "adr-config: invalid translation directory" >&2
    return 2
  fi
  printf '%s\n%s\n%s\n' "$c_v" "$t_v" "$d_v"
}

write_filtered() { # <append 0|1> [canon trans dir]
  local append="$1"
  local created=0
  local tmp line
  guard_ns
  if [[ ! -d "$ns" ]]; then
    mkdir "$ns"
    created=1
  fi
  if [[ -L "$ns" || ! -d "$ns" ]]; then
    refuse "refusing symlink: $ns"
  fi
  if [[ "$created" -eq 1 ]]; then
    chmod 755 "$ns"
  fi
  if [[ -L "$cfg" ]]; then
    refuse "refusing symlink: $cfg"
  fi
  tmp="$(mktemp "$ns/.config.XXXXXX")"
  if [[ -f "$cfg" ]]; then
    while IFS= read -r line || [[ -n "$line" ]]; do
      case "$line" in
        adr_canonical_lang=* | adr_translation_lang=* | adr_translation_dir=*)
          continue
          ;;
      esac
      printf '%s\n' "$line" >>"$tmp"
    done <"$cfg"
  fi
  if [[ "$append" -eq 1 ]]; then
    printf 'adr_canonical_lang=%s\n' "$2" >>"$tmp"
    printf 'adr_translation_lang=%s\n' "$3" >>"$tmp"
    printf 'adr_translation_dir=%s\n' "$4" >>"$tmp"
  fi
  mv "$tmp" "$cfg"
  chmod 644 "$cfg"
}

case "$cmd" in
  path)
    printf '%s\n' "$cfg"
    ;;
  show)
    loaded="$(read_config)" || exit $?
    if [[ "$loaded" == "absent" ]]; then
      printf 'absent\n'
      exit 0
    fi
    canon_v="$(printf '%s\n' "$loaded" | sed -n '1p')"
    trans_v="$(printf '%s\n' "$loaded" | sed -n '2p')"
    dir_v="$(printf '%s\n' "$loaded" | sed -n '3p')"
    printf 'canonical_lang=%s\n' "$canon_v"
    printf 'translation_lang=%s\n' "$trans_v"
    printf 'translation_dir=%s\n' "$dir_v"
    ;;
  get)
    loaded="$(read_config)" || exit $?
    if [[ "$loaded" == "absent" ]]; then
      echo "adr-config: unset: $field" >&2
      exit 1
    fi
    canon_v="$(printf '%s\n' "$loaded" | sed -n '1p')"
    trans_v="$(printf '%s\n' "$loaded" | sed -n '2p')"
    dir_v="$(printf '%s\n' "$loaded" | sed -n '3p')"
    case "$field" in
      canonical_lang) printf '%s\n' "$canon_v" ;;
      translation_lang) printf '%s\n' "$trans_v" ;;
      translation_dir) printf '%s\n' "$dir_v" ;;
    esac
    ;;
  set)
    [[ "$have_canon" -eq 1 && "$have_trans" -eq 1 && "$have_dir" -eq 1 ]] || die "set needs --canonical-lang, --translation-lang, and --translation-dir"
    lang_ok "$canon_arg" || die "invalid canonical language: $canon_arg"
    lang_ok "$trans_arg" || die "invalid translation language: $trans_arg"
    [[ "$canon_arg" != "$trans_arg" ]] || die "translation language matches canonical language"
    if ! dir_norm="$(normalize_dir "$dir_arg")"; then
      die "invalid translation directory: $dir_arg"
    fi
    write_filtered 1 "$canon_arg" "$trans_arg" "$dir_norm"
    printf '%s\n' "$cfg"
    ;;
  unset)
    guard_ns
    if [[ ! -f "$cfg" ]]; then
      exit 0
    fi
    write_filtered 0
    printf '%s\n' "$cfg"
    ;;
esac
