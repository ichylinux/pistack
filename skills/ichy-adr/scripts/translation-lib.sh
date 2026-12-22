# Shared helpers for ADR translation sync. Sourced, not executed.
# Bash 3.2. Requires common.sh to be sourced first.

translation_lib_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

translation_config_script() {
  local p="$translation_lib_dir/../../ichy-setup/scripts/adr-config.sh"
  if [[ ! -f "$p" ]]; then
    echo "translation: missing adr-config.sh" >&2
    return 1
  fi
  printf '%s\n' "$p"
}

translation_sha256() {
  local file="$1" line
  if command -v sha256sum >/dev/null 2>&1; then
    line="$(sha256sum "$file")"
  elif command -v shasum >/dev/null 2>&1; then
    line="$(shasum -a 256 "$file")"
  else
    echo "translation: sha256 unavailable" >&2
    return 1
  fi
  printf '%s\n' "${line%% *}"
}

# Relative path from an absolute directory to an absolute file path.
translation_relpath() {
  local from="${1%/}" to="$2" up="" rest
  while [[ "$to" != "$from"/* && "$from" != "/" ]]; do
    from="$(dirname "$from")"
    if [[ -z "$up" ]]; then
      up=".."
    else
      up="$up/.."
    fi
  done
  if [[ "$from" == "/" ]]; then
    rest="${to#/}"
  else
    rest="${to#"$from"/}"
  fi
  if [[ -n "$up" ]]; then
    printf '%s/%s\n' "$up" "$rest"
  else
    printf '%s\n' "$rest"
  fi
}

# Resolve the project root. An explicit root wins. Otherwise use the git
# work tree that contains docs, ignoring GIT_DIR from the parent environment.
# Prints an empty line when there is no root. Returns 1 on a bad explicit root.
translation_find_root() {
  local caller="$1" docs="$2" explicit="$3" top resolved
  if [[ -n "$explicit" ]]; then
    if ! resolved="$(adr_require_path "$caller" "$explicit")"; then
      return 1
    fi
    if [[ ! -d "$resolved" ]]; then
      echo "$caller: not a directory: $explicit" >&2
      return 1
    fi
    (cd "$resolved" && pwd)
    return 0
  fi
  if top="$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$docs" rev-parse --show-toplevel 2>/dev/null)"; then
    if [[ -L "$top" ]]; then
      echo "$caller: refusing symlink: $top" >&2
      return 1
    fi
    if [[ -d "$top" ]]; then
      (cd "$top" && pwd)
      return 0
    fi
  fi
  printf '\n'
  return 0
}

# Load translation settings for a docs directory.
# Sets tr_state (absent|ready), tr_root, tr_canon_lang, tr_lang, tr_dir_rel,
# tr_trans, tr_skip, tr_link, tr_is_canon, tr_is_trans, tr_auto_en.
# tr_skip is the absolute translation directory when it exists and docs is
# the canonical directory. tr_link is the Markdown link for that index.
# Returns 2 when the config file is invalid, 1 on symlink or path errors.
translation_load() {
  local caller="$1" docs="$2" explicit="$3"
  local root cfg out rc canon_pwd="" trans_lex="" trans_pwd="" docs_pwd
  local canon_v="" trans_v="" dir_v=""
  tr_state="absent"
  tr_root=""
  tr_canon_lang=""
  tr_lang=""
  tr_dir_rel=""
  tr_trans=""
  tr_skip=""
  tr_link=""
  tr_is_canon=0
  tr_is_trans=0
  tr_auto_en=0

  root="$(translation_find_root "$caller" "$docs" "$explicit")" || return 1
  if [[ -z "$root" ]]; then
    return 0
  fi
  tr_root="$root"
  cfg="$(translation_config_script)" || return 1
  set +e
  out="$(bash "$cfg" show --root "$root" 2>&1)"
  rc=$?
  set -e
  if [[ "$rc" -eq 2 ]]; then
    printf '%s\n' "$out" >&2
    return 2
  fi
  if [[ "$rc" -ne 0 ]]; then
    printf '%s\n' "$out" >&2
    return 1
  fi
  if [[ "$out" == "absent" ]]; then
    return 0
  fi
  canon_v="$(printf '%s\n' "$out" | sed -n 's/^canonical_lang=//p')"
  trans_v="$(printf '%s\n' "$out" | sed -n 's/^translation_lang=//p')"
  dir_v="$(printf '%s\n' "$out" | sed -n 's/^translation_dir=//p')"
  if [[ -z "$canon_v" || -z "$trans_v" || -z "$dir_v" ]]; then
    echo "$caller: unexpected config output" >&2
    return 2
  fi
  tr_state="ready"
  tr_canon_lang="$canon_v"
  tr_lang="$trans_v"
  tr_dir_rel="$dir_v"

  docs_pwd="$(cd "$docs" && pwd)"
  if [[ -L "$root/.pistack/adr" ]]; then
    echo "$caller: refusing symlink: $root/.pistack/adr" >&2
    return 1
  fi
  if [[ -d "$root/.pistack/adr" ]]; then
    canon_pwd="$(cd "$root/.pistack/adr" && pwd)"
    if [[ "$docs_pwd" == "$canon_pwd" ]]; then
      tr_is_canon=1
    fi
  fi
  if ! trans_lex="$(adr_safe_path "$root/$dir_v")"; then
    echo "$caller: refusing symlink: $root/$dir_v" >&2
    return 1
  fi
  tr_trans="$trans_lex"
  if [[ -d "$trans_lex" ]]; then
    if [[ -L "$trans_lex" ]]; then
      echo "$caller: refusing symlink: $trans_lex" >&2
      return 1
    fi
    trans_pwd="$(cd "$trans_lex" && pwd)"
    tr_trans="$trans_pwd"
    if [[ "$docs_pwd" == "$trans_pwd" ]]; then
      tr_is_trans=1
      tr_auto_en=1
    fi
  fi
  if [[ "$tr_is_canon" -eq 1 ]]; then
    local label href target
    if [[ -n "$trans_pwd" ]]; then
      tr_skip="$trans_pwd"
      target="$trans_pwd/README.md"
    else
      target="$trans_lex/README.md"
    fi
    if [[ "$trans_v" == "en" ]]; then
      label="English"
    else
      label="$trans_v"
    fi
    href="$(translation_relpath "$docs_pwd" "$target")"
    tr_link="[$label]($href)"
  fi
  return 0
}

# Print canonical genre paths relative to docs, one per line.
# skip_abs is the translation directory to ignore, or empty.
translation_genre_rels() {
  local caller="$1" docs="$2" skip="$3"
  local f d base slug rel dp nullglob_was=0
  shopt -q nullglob && nullglob_was=1
  shopt -s nullglob
  for f in "$docs"/*.md; do
    if ! adr_require_regular_file "$caller" "$f"; then
      [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
      return 1
    fi
    base="$(basename "$f")"
    is_index_basename "$base" && continue
    slug="${base%.md}"
    if [[ -e "$docs/$slug" ]]; then
      echo "$caller: ambiguous genre path: $slug" >&2
      [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
      return 1
    fi
    printf '%s\n' "$base"
  done
  for d in "$docs"/*/; do
    [[ -d "$d" ]] || continue
    slug="$(basename "$d")"
    if [[ -L "${d%/}" ]]; then
      echo "$caller: refusing symlink: ${d%/}" >&2
      [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
      return 1
    fi
    dp="$(cd "${d%/}" && pwd)"
    if [[ -n "$skip" && "$dp" == "$skip" ]]; then
      continue
    fi
    if [[ -e "$docs/$slug.md" ]]; then
      echo "$caller: ambiguous genre path: $slug" >&2
      [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
      return 1
    fi
    for f in "$d"*.md; do
      if ! adr_require_regular_file "$caller" "$f"; then
        [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
        return 1
      fi
      base="$(basename "$f")"
      is_index_basename "$base" && continue
      printf '%s\n' "$slug/$base"
    done
  done
  [[ "$nullglob_was" -eq 0 ]] && shopt -u nullglob
  return 0
}
