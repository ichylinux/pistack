# Create .pistack/.gitignore and migrate legacy .pistack/{runs,db} into .pistack/tmp/.
# Sourced only by fetch-origin.sh after claim.sh.

PISTACK_GITIGNORE_STAGING=0

# HEAD にあればその内容に、無ければ index から外す。コミット済みなら何も変わらない。
pistack_unstage_gitignore() {
  local gi="$PWD/.pistack/.gitignore"
  if git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
    git --literal-pathspecs reset -q HEAD -- "$gi" >/dev/null 2>&1 || true
  else
    git --literal-pathspecs rm -q --cached -- "$gi" >/dev/null 2>&1 || true
  fi
}

# ステージだけが残ると、次に先端が進んだときに未コミットの変更として止まる。
# 終了は claims_on_signal に任せ、EXIT の trap がある経路でも終了コードを保つ。
pistack_on_signal() {
  trap '' INT TERM
  if (( PISTACK_GITIGNORE_STAGING == 1 )); then
    PISTACK_GITIGNORE_STAGING=0
    pistack_unstage_gitignore
  fi
  claims_on_signal "$1"
}

pistack_ensure_gitignore() {
  local ns="$PWD/.pistack" gi="$PWD/.pistack/.gitignore"
  local prefix rel head_blob new_blob

  if [[ -e "$gi" || -L "$gi" ]]; then
    return 0
  fi

  if [[ -L "$ns" || ( -e "$ns" && ! -d "$ns" ) ]]; then
    printf 'fetch-origin: cannot create .pistack/.gitignore\n' >&2
    return 0
  fi
  if [[ ! -d "$ns" ]]; then
    if ! mkdir "$ns" 2>/dev/null; then
      if [[ ! -d "$ns" || -L "$ns" ]]; then
        printf 'fetch-origin: cannot create .pistack/.gitignore\n' >&2
        return 0
      fi
    elif ! chmod 700 "$ns" 2>/dev/null; then
      printf 'fetch-origin: cannot create .pistack/.gitignore\n' >&2
      return 0
    fi
  fi

  if ! ( umask 022; set -C; printf 'tmp/\n' >"$gi" ) 2>/dev/null; then
    printf 'fetch-origin: cannot create .pistack/.gitignore\n' >&2
    return 0
  fi

  if git check-ignore -q -- .pistack 2>/dev/null ||
    git check-ignore -q -- .pistack/.gitignore 2>/dev/null; then
    return 0
  fi

  prefix="$(git rev-parse --show-prefix 2>/dev/null || true)"
  rel="${prefix}.pistack/.gitignore"
  head_blob="$(git rev-parse --verify --quiet "HEAD:$rel" 2>/dev/null || true)"
  if [[ -n "$head_blob" ]]; then
    new_blob="$(git hash-object -- "$gi" 2>/dev/null || true)"
    if [[ -n "$new_blob" && "$head_blob" == "$new_blob" ]]; then
      return 0
    fi
  fi

  if ! git symbolic-ref --quiet HEAD >/dev/null 2>&1; then
    printf 'fetch-origin: .pistack/.gitignore was not committed: detached HEAD\n' >&2
    return 0
  fi

  # claim の復元後は INT / TERM が無視されているので、ここで受け直す。
  PISTACK_GITIGNORE_STAGING=1
  trap 'pistack_on_signal 130' INT
  trap 'pistack_on_signal 143' TERM

  if ! git --literal-pathspecs add -- "$gi" >/dev/null 2>&1; then
    PISTACK_GITIGNORE_STAGING=0
    printf 'fetch-origin: .pistack/.gitignore was not committed: commit failed\n' >&2
    return 0
  fi

  if git --literal-pathspecs commit -q -m "chore(pistack): .pistack/.gitignore を追加" -- "$gi" >/dev/null 2>&1; then
    PISTACK_GITIGNORE_STAGING=0
    printf 'fetch-origin: committed .pistack/.gitignore\n' >&2
    return 0
  fi

  pistack_unstage_gitignore
  PISTACK_GITIGNORE_STAGING=0
  printf 'fetch-origin: .pistack/.gitignore was not committed: commit failed\n' >&2
  return 0
}

pistack_migrate_old_dir() {
  local kind="$1"
  local ns="$PWD/.pistack" old="$PWD/.pistack/$1" dest="$PWD/.pistack/tmp/$1"
  local had_exists=0 had_fail=0 ng=0 dg=0 item name reason
  local items=()

  if [[ ! -e "$old" && ! -L "$old" ]]; then
    return 0
  fi

  if [[ -L "$old" || ! -d "$old" ]]; then
    printf 'fetch-origin: .pistack/%s was not moved: not a directory\n' "$kind" >&2
    return 0
  fi

  if [[ -n "$(git --literal-pathspecs ls-files -- "$old" 2>/dev/null)" ]]; then
    printf 'fetch-origin: .pistack/%s was not moved: tracked files\n' "$kind" >&2
    return 0
  fi

  if [[ "$kind" == "runs" && ( -e "$old/.acquire-runner.lock" || -L "$old/.acquire-runner.lock" ) ]]; then
    if claim_mutex_stale "$old/.acquire-runner.lock"; then
      claim_mutex_clear "$old/.acquire-runner.lock"
      rmdir "$old/.acquire-runner.lock.steal" 2>/dev/null || true
    fi
    if [[ -e "$old/.acquire-runner.lock" || -L "$old/.acquire-runner.lock" ]]; then
      printf 'fetch-origin: .pistack/runs was not moved: in use\n' >&2
      return 0
    fi
  fi

  if [[ "$kind" == "db" && ( -e "$old/locks.db-journal" || -L "$old/locks.db-journal" ) ]]; then
    printf 'fetch-origin: .pistack/db was not moved: in use\n' >&2
    return 0
  fi

  if ! claim_ensure_tmp_dir "$ns" "$kind" "fetch-origin" >/dev/null 2>&1; then
    printf 'fetch-origin: .pistack/%s was not moved: move failed\n' "$kind" >&2
    return 0
  fi

  shopt -q nullglob && ng=1
  shopt -q dotglob && dg=1
  shopt -s nullglob dotglob
  items=("$old"/*)
  (( ng == 1 )) || shopt -u nullglob
  (( dg == 1 )) || shopt -u dotglob

  for item in ${items[@]+"${items[@]}"}; do
    name="${item##*/}"
    [[ "$name" == "." || "$name" == ".." ]] && continue
    if [[ -e "$dest/$name" || -L "$dest/$name" ]]; then
      had_exists=1
      continue
    fi
    if ! mv -- "$item" "$dest/$name" 2>/dev/null; then
      had_fail=1
    fi
  done

  if (( had_exists == 0 && had_fail == 0 )) && rmdir "$old" 2>/dev/null; then
    printf 'fetch-origin: moved .pistack/%s to .pistack/tmp/%s\n' "$kind" "$kind" >&2
    return 0
  fi

  if (( had_fail == 1 )); then
    reason="move failed"
  elif (( had_exists == 1 )); then
    reason="name exists"
  else
    reason="move failed"
  fi
  printf 'fetch-origin: .pistack/%s was not moved: %s\n' "$kind" "$reason" >&2
  return 0
}

pistack_layout_apply() {
  pistack_ensure_gitignore
  pistack_migrate_old_dir "runs"
  pistack_migrate_old_dir "db"
}
