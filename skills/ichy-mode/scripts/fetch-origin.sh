#!/usr/bin/env bash
# クラウド環境（commit-mode が pr）では、origin を取得して作業ツリーを既定ブランチ origin/HEAD の先端に合わせる。
# 手元の開発環境（commit-mode が resolved / none、または commit-mode.sh が無い）では origin を取り込まない。
# git fetch、git remote set-head、merge、switch をせず、そのための停止条件も適用しない。origin が無くてもよい。
# 手元の取り込み（git pull など）はユーザが行う。PdM は手元でこのスクリプトを呼ばず、pistack-layout.sh を呼ぶ。
#
#   fetch-origin.sh
#
# プロジェクトルートで、引数なしで実行する。
# 成功時の stdout は次のどれか1行。
#   fetch-origin: skipped          手元の開発環境
#   fetch-origin: already-aligned  以下はクラウド環境
#   fetch-origin: session-cached
#   fetch-origin: fast-forward
#   fetch-origin: merge
# 既定ブランチ以外の作業ブランチでは、そのブランチに留まって先端を取り込む
# （fast-forward できれば fast-forward、できなければマージコミット）。既定ブランチの ref は動かさない。
# .pistack/claims/ の未コミット変更（競合を除く）は停止条件から外し、先端へ合わせる前後で退避・復元して手元の内容を保つ。
# 先端が HEAD の祖先であるときは、未コミットがあっても作業ツリーも index もローカルブランチの ref も動かさない。
# クラウド環境の成功時は、続けて .pistack/.gitignore（tmp/）の自動作成・1コミットと、
# 旧 .pistack/{runs,db} の .pistack/tmp/ への移動を行う（pistack-layout.sh と同じ処理）。
# 手元の開発環境では origin を取り込まず skip するだけで、レイアウトの後始末は行わない。
# クラウドでは、`git fetch origin` はセッション ID（`HOSTS.md` の「セッション ID」）ごとに、その ID で初めて動くときだけ行う。同じ ID の2回目以降は fetch せず、キャッシュの `origin/HEAD` だけで合わせる。ID が取れないとき、または `ICHY_ORIGIN_FORCE_FETCH=1` なら毎回 fetch する。省略時の stdout は `session-cached`。
# fetch 後（省略後も同じ）、作業ツリーを `origin/HEAD` 先端に合わせる。
# `refs/remotes/origin/HEAD` が無いときは、`git remote set-head origin -a` で設定してから続ける。設定できないときは `origin/HEAD is missing` で止め、作業ツリーは動かさない。
# 先端が HEAD の祖先でないときだけ合わせる。未コミットが無く、fast-forward かクリーンなマージで取り込めるときだけ。
# 未コミットにはステージ済みと未追跡を含む。未追跡の `.pistack` とその配下だけは未コミットにしない。
# `<cwd>/.pistack/claims/` の変更、削除、追加、未追跡、ステージ済みは、未解決の競合を除き未コミットに数えない。
# 合わせる経路では、HEAD と先端で異なる claim を `<cwd>/.pistack/tmp/locks/.acquire-<slug>.lock` 下で退避して合わせ、直後に復元し、手元（消したものは無いまま）を優先する。手元で変えていない claim は先端の内容になる。先端も同じ claim を変えていたとき stderr に `kept local`。INT / TERM でも戻し、ロックが取れなければ動かさず `claim is busy` で止める。
# 先端が HEAD の祖先であるとき（一致を含む）は、rebase / merge / cherry-pick の途中を除き、未コミット（ステージ済み、未ステージ、未追跡）があっても成功とし、作業ツリーも index もローカルブランチの ref も動かさない。
# stdout は `already-aligned` である。
# 先端が HEAD の祖先でないときに未コミットがあるときは止める。
# 先端が HEAD の祖先でなく、先端が追跡されていない無視ファイルと同じパスを持つときは止める。stderr は `ignored file would be overwritten`。衝突しない無視ファイルは止めない。
# rebase / merge / cherry-pick の途中は、先端が HEAD の祖先でも先に止める。stderr は `checkout blocked`。
# detached で先端が祖先でないときは止める。stderr は `detached HEAD`。先端が祖先であるときは `already-aligned` のまま。
# 現在ブランチが別の名前でも、先端と同じコミットなら動かさない。別ブランチのコミットは消さない。そのブランチに残す。既定ブランチへは checkout しない。
# 分岐して fast-forward できない現在ブランチは動かさない。
# 現在ブランチが既定ブランチで、先端の祖先であるとき fast-forward する。コミットが無い既定ブランチも同じ。
# 現在ブランチが既定ブランチで、そのコミットが先端の祖先であり、未追跡の `.pistack` またはその配下が先端の同じパスを持つときは、作業ツリーも ref も動かさず `untracked file would be overwritten` で止める。
# 現在ブランチが既定ブランチでなく、先端が HEAD の祖先でないとき、作業ブランチに留まり、先端をそのブランチへ取り込む。fast-forward できれば fast-forward し（stdout `fast-forward`）、できなければマージコミットを作る（stdout `merge`）。既定ブランチの ref は動かさない。
# 衝突したら取り込みを取り消し、`merge conflict` で止める。
# 中止の stderr は1行。中止のときは作業ツリーもローカルブランチの ref も動かさない。
# Exit: 0 成功 / 1 中止 / 2 引数誤り
set -euo pipefail

usage() {
  cat <<'EOF'
In a cloud environment, fetch origin and align the work tree to origin/HEAD.

  fetch-origin.sh

Run from the project root. No arguments.
When commit-mode is pr, stay on the current branch and merge the tip into it.
Otherwise (local environment) origin is not fetched, nothing is aligned, and layout is not applied.
Exit: 0 success / 1 stop / 2 usage
EOF
}

die() {
  printf '%s\n' "fetch-origin: $*" >&2
  exit 1
}

usage_error() {
  printf '%s\n' "fetch-origin: usage" >&2
  exit 2
}

# rebase / merge / cherry-pick の途中は、ref も作業ツリーも動かさない。
operation_in_progress() {
  local name path
  for name in rebase-merge rebase-apply; do
    path="$(git rev-parse --path-format=absolute --git-path "$name")"
    if [[ -d "$path" ]]; then
      return 0
    fi
  done
  for name in MERGE_HEAD CHERRY_PICK_HEAD; do
    path="$(git rev-parse --path-format=absolute --git-path "$name")"
    if [[ -f "$path" ]]; then
      return 0
    fi
  done
  return 1
}

# 先端のツリーが、追跡されていない無視ファイルと同じパスを持つか。
ignored_would_overwrite() {
  local path parent kind
  if ! git ls-files -z --others --ignored --exclude-standard >/dev/null 2>&1; then
    return 0
  fi
  while IFS= read -r -d '' path || [[ -n "${path:-}" ]]; do
    path="${path%/}"
    [[ -n "$path" ]] || continue
    if git cat-file -e "${tip}:${path}" >/dev/null 2>&1; then
      return 0
    fi
    parent="$path"
    while [[ "$parent" == */* ]]; do
      parent="${parent%/*}"
      kind="$(git cat-file -t "${tip}:${parent}" 2>/dev/null || true)"
      if [[ "$kind" == "blob" ]]; then
        return 0
      fi
    done
  done < <(git ls-files -z --others --ignored --exclude-standard)
  return 1
}

refuse_ignored_overwrite() {
  if ignored_would_overwrite; then
    die "ignored file would be overwritten"
  fi
}

# 未追跡の .pistack が先端の同じパスを持つと、fast-forward は上書きを拒む。
untracked_pistack_would_overwrite() {
  local path parent kind
  while IFS= read -r -d '' path || [[ -n "${path:-}" ]]; do
    path="${path%/}"
    [[ -n "$path" ]] || continue
    case "$path" in
      .pistack | .pistack/*) ;;
      *) continue ;;
    esac
    if git cat-file -e "${tip}:${path}" >/dev/null 2>&1; then
      return 0
    fi
    parent="$path"
    while [[ "$parent" == */* ]]; do
      parent="${parent%/*}"
      kind="$(git cat-file -t "${tip}:${parent}" 2>/dev/null || true)"
      if [[ "$kind" == "blob" ]]; then
        return 0
      fi
    done
  done < <(git ls-files -z --others --exclude-standard)
  return 1
}

# commit-mode を、このスクリプトから見たリポジトリの scripts/commit-mode.sh で決める。
# 無いときは none とする。exit 0 以外は止める。
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
# shellcheck source=../../ichy-cleanup/scripts/claim.sh
source "$script_dir/../../ichy-cleanup/scripts/claim.sh"
PISTACK_LAYOUT_PREFIX="fetch-origin"
# shellcheck source=./pistack-layout-lib.sh
source "$script_dir/pistack-layout-lib.sh"

resolve_commit_mode() {
  local cm="$script_dir/../../../scripts/commit-mode.sh" out
  if [[ ! -f "$cm" ]]; then
    printf 'none'
    return 0
  fi
  out="$(bash "$cm" 2>/dev/null)" || return 1
  case "$out" in
    pr | resolved | none) printf '%s' "$out" ;;
    *) return 1 ;;
  esac
}

# エージェントセッションごとに fetch は初回だけ。マーカーは $TMPDIR に置く。
repo_root=""
agent_session_key=""
skip_fetch=0

origin_agent_session_key() {
  if [[ -n "${CURSOR_SESSION_ID:-}" ]]; then
    printf '%s' "$CURSOR_SESSION_ID"
    return 0
  fi
  if [[ -n "${PI_SESSION_ID:-}" ]]; then
    printf '%s' "$PI_SESSION_ID"
    return 0
  fi
  printf ''
}

origin_sync_marker_path() {
  local tmp_root key
  tmp_root="${TMPDIR:-/tmp}"
  while [[ "$tmp_root" == */ ]]; do
    tmp_root="${tmp_root%/}"
  done
  [[ -n "$tmp_root" ]] || tmp_root="/tmp"
  key="$(printf '%s/%s' "$repo_root" "$agent_session_key" | tr '/:' '_')"
  printf '%s/pistack-origin-sync-%s' "$tmp_root" "$key"
}

origin_sync_mark_success() {
  local dest tmp
  [[ -n "$agent_session_key" ]] || return 0
  dest="$(origin_sync_marker_path)"
  tmp="${dest}.tmp.$$"
  if ! ( set -C; printf '%s\n' "$agent_session_key" >"$tmp" ) 2>/dev/null; then
    rm -f "$tmp" 2>/dev/null || true
    return 0
  fi
  mv -f "$tmp" "$dest" 2>/dev/null || rm -f "$tmp" 2>/dev/null || true
}

succeed_aligned() {
  pistack_layout_apply
  origin_sync_mark_success
  if [[ "$skip_fetch" -eq 1 ]]; then
    printf '%s\n' "fetch-origin: session-cached"
  else
    printf '%s\n' "fetch-origin: already-aligned"
  fi
  exit 0
}

CLAIMS_RESTORED=0
CLAIMS_BACKUP_ACTIVE=0
CLAIMS_SIGNAL_STATUS=""
CLAIMS_SAVE_DIR=""
CLAIMS_GIT_PARENT=""
CLAIMS_DIR_EXISTED=0
CLAIMS_CREATED_NS=0
CLAIMS_CREATED_TMP=0
CLAIMS_CREATED_LOCKS=0
CLAIMS_SAVED_COUNT=0
CLAIMS_LOCK_SLUGS=()
CLAIMS_LOCKS=()
CLAIMS_PATHS=()
CLAIMS_RELS=()
CLAIMS_STATES=()
ALIGN_TRAPS_INSTALLED=0
ALIGN_MERGE_ACTIVE=0

claims_add_unique_sorted() {
  local target="$1" i j n="${#CLAIMS_LOCK_SLUGS[@]}" LC_ALL=C
  for (( i = 0; i < n; i++ )); do
    if [[ "${CLAIMS_LOCK_SLUGS[$i]}" == "$target" ]]; then
      return 0
    fi
    if [[ "$target" < "${CLAIMS_LOCK_SLUGS[$i]}" ]]; then
      for (( j = n; j > i; j-- )); do
        CLAIMS_LOCK_SLUGS[$j]="${CLAIMS_LOCK_SLUGS[$((j - 1))]}"
      done
      CLAIMS_LOCK_SLUGS[$i]="$target"
      return 0
    fi
  done
  CLAIMS_LOCK_SLUGS[$n]="$target"
}

claims_cleanup_created_lock_dirs() {
  local ns="$PWD/.pistack"
  if (( CLAIMS_CREATED_LOCKS == 1 )); then
    rmdir "$ns/tmp/locks" 2>/dev/null || true
    CLAIMS_CREATED_LOCKS=0
  fi
  if (( CLAIMS_CREATED_TMP == 1 )); then
    rmdir "$ns/tmp" 2>/dev/null || true
    CLAIMS_CREATED_TMP=0
  fi
  if (( CLAIMS_CREATED_NS == 1 )); then
    rmdir "$ns" 2>/dev/null || true
    CLAIMS_CREATED_NS=0
  fi
}

claims_release_locks() {
  local lock
  for lock in ${CLAIMS_LOCKS[@]+"${CLAIMS_LOCKS[@]}"}; do
    CLAIM_MUTEX="$lock"
    claim_mutex_release || true
  done
  CLAIMS_LOCKS=()
}

claims_restore_and_unlock() {
  local notify="${1:-0}" i wt_path wt_dir rel restore_failed=0
  (( CLAIMS_RESTORED == 0 )) || return 0
  CLAIMS_RESTORED=1
  trap '' INT TERM

  for (( i = 0; i < CLAIMS_SAVED_COUNT; i++ )); do
    wt_path="$repo_root/${CLAIMS_PATHS[$i]}"
    rel="${CLAIMS_RELS[$i]}"
    if [[ "${CLAIMS_STATES[$i]}" == "present" ]]; then
      if [[ ! -e "$CLAIMS_SAVE_DIR/files/$rel" && ! -L "$CLAIMS_SAVE_DIR/files/$rel" ]]; then
        [[ -e "$wt_path" || -L "$wt_path" ]] || restore_failed=1
        continue
      fi
      wt_dir="$(dirname "$wt_path")"
      if ! claim_ensure_dir "$PWD/.pistack/claims" "fetch-origin" >/dev/null 2>&1; then
        restore_failed=1
        continue
      fi
      if [[ ! -d "$wt_dir" ]] && ! mkdir -p -- "$wt_dir" 2>/dev/null; then
        restore_failed=1
        continue
      fi
      if [[ -d "$wt_path" && ! -L "$wt_path" ]]; then
        restore_failed=1
        continue
      fi
      if ! mv -f -- "$CLAIMS_SAVE_DIR/files/$rel" "$wt_path" 2>/dev/null; then
        restore_failed=1
      fi
    else
      if [[ -d "$wt_path" && ! -L "$wt_path" ]]; then
        restore_failed=1
      elif ! rm -f -- "$wt_path" 2>/dev/null; then
        restore_failed=1
      fi
    fi
  done

  if (( CLAIMS_DIR_EXISTED == 0 )) && [[ -d "$PWD/.pistack/claims" ]]; then
    rmdir "$PWD/.pistack/claims" 2>/dev/null || true
  fi

  claims_release_locks
  if (( notify == 0 )); then
    claims_cleanup_created_lock_dirs
  fi

  if (( restore_failed == 0 )); then
    if [[ -n "$CLAIMS_SAVE_DIR" ]]; then
      rm -rf -- "$CLAIMS_SAVE_DIR" 2>/dev/null || true
      CLAIMS_SAVE_DIR=""
    fi
    if [[ -n "$CLAIMS_GIT_PARENT" ]]; then
      rmdir "$CLAIMS_GIT_PARENT" 2>/dev/null || true
      CLAIMS_GIT_PARENT=""
    fi
    if (( notify == 1 )); then
      for (( i = 0; i < CLAIMS_SAVED_COUNT; i++ )); do
        printf 'fetch-origin: kept local .pistack/claims/%s (origin changed it)\n' "${CLAIMS_RELS[$i]}" >&2
      done
    fi
    return 0
  fi

  printf 'fetch-origin: cannot restore claims; saved in %s\n' "$CLAIMS_SAVE_DIR" >&2
  return 1
}

align_install_traps() {
  (( ALIGN_TRAPS_INSTALLED == 0 )) || return 0
  ALIGN_TRAPS_INSTALLED=1
  trap 'claims_on_exit' EXIT
  trap 'claims_on_signal 130' INT
  trap 'claims_on_signal 143' TERM
}

align_rollback() {
  local merge_head
  if (( ALIGN_MERGE_ACTIVE == 1 )); then
    ALIGN_MERGE_ACTIVE=0
    merge_head="$(git rev-parse --path-format=absolute --git-path MERGE_HEAD 2>/dev/null || true)"
    if [[ -n "$merge_head" && -f "$merge_head" ]]; then
      git merge --abort >/dev/null 2>&1 || true
    fi
  fi
}

claims_on_exit() {
  local ec=$?
  trap - EXIT
  trap '' INT TERM
  align_rollback
  if (( CLAIMS_BACKUP_ACTIVE == 1 )); then
    if ! claims_restore_and_unlock 0; then
      ec=1
    fi
  fi
  exit "${CLAIMS_SIGNAL_STATUS:-$ec}"
}

claims_on_signal() {
  CLAIMS_SIGNAL_STATUS="$1"
  exit "$1"
}

claims_prepare_for_align() {
  local claims_top_prefix="${work_prefix}.pistack/claims"
  local all_xys=() all_paths=() staged_paths=() save_head_oids=()
  local entry xy path i j dup head_oid tip_oid rel slug timeout ns locks_dir lock_path wt_path save_file

  while IFS= read -r -d '' entry || [[ -n "${entry:-}" ]]; do
    [[ ${#entry} -ge 4 ]] || continue
    xy="${entry:0:2}"
    path="${entry:3}"
    all_xys+=("$xy")
    all_paths+=("$path")
  done < <(git -c color.ui=false -c status.renames=false status --porcelain=v1 -z --untracked-files=all -- ":(top,literal)$claims_top_prefix" 2>/dev/null)

  (( ${#all_paths[@]} > 0 )) || return 0

  CLAIMS_LOCK_SLUGS=()
  CLAIMS_PATHS=()
  CLAIMS_RELS=()
  for (( i = 0; i < ${#all_paths[@]}; i++ )); do
    xy="${all_xys[$i]}"
    path="${all_paths[$i]}"
    case "${xy:0:1}" in
      " " | "?") ;;
      *) staged_paths+=("$path") ;;
    esac
    head_oid=""
    if [[ -n "$head" ]]; then
      head_oid="$(git rev-parse --verify --quiet "${head}:${path}" 2>/dev/null || true)"
    fi
    tip_oid="$(git rev-parse --verify --quiet "${tip}:${path}" 2>/dev/null || true)"
    if [[ "$head_oid" != "$tip_oid" ]]; then
      dup=0
      for (( j = 0; j < ${#CLAIMS_PATHS[@]}; j++ )); do
        if [[ "${CLAIMS_PATHS[$j]}" == "$path" ]]; then
          dup=1
          break
        fi
      done
      if (( dup == 1 )); then
        continue
      fi
      rel="${path#"${claims_top_prefix}/"}"
      CLAIMS_PATHS+=("$path")
      CLAIMS_RELS+=("$rel")
      save_head_oids+=("$head_oid")
      slug="$rel"
      if [[ "$slug" == */* ]]; then
        slug="${slug%%/*}"
      fi
      slug="${slug%.claim}"
      [[ -n "$slug" ]] || slug="claim"
      claims_add_unique_sorted "$slug"
    fi
  done

  if (( ${#CLAIMS_PATHS[@]} > 0 )); then
    timeout="$(claim_lock_timeout "${ICHY_CLAIM_LOCK_TIMEOUT:-}" 10 2>/dev/null)" || die "claim is busy"
    # The lock below hides its stderr, so the reason is printed here.
    claim_resolve_host || die "cannot resolve the machine name"
    ns="$PWD/.pistack"
    [[ -e "$ns" || -L "$ns" ]] || CLAIMS_CREATED_NS=1
    [[ -e "$ns/tmp" || -L "$ns/tmp" ]] || CLAIMS_CREATED_TMP=1
    [[ -e "$ns/tmp/locks" || -L "$ns/tmp/locks" ]] || CLAIMS_CREATED_LOCKS=1
    if ! claim_ensure_tmp_dir "$ns" "locks" "fetch-origin"; then
      claims_cleanup_created_lock_dirs
      exit 1
    fi
    locks_dir="$(cd "$ns/tmp/locks" && pwd -P)"
    for slug in "${CLAIMS_LOCK_SLUGS[@]}"; do
      lock_path="$locks_dir/.acquire-${slug}.lock"
      if ! claim_mutex_acquire "$lock_path" "$timeout" "" 2>/dev/null; then
        claims_release_locks
        claims_cleanup_created_lock_dirs
        die "claim is busy"
      fi
      CLAIMS_LOCKS+=("$lock_path")
    done

    [[ -d "$PWD/.pistack/claims" ]] && CLAIMS_DIR_EXISTED=1
    CLAIMS_GIT_PARENT="$(git rev-parse --path-format=absolute --git-path pistack-claims)"
    if ! mkdir -p -- "$CLAIMS_GIT_PARENT" 2>/dev/null ||
      ! chmod 700 "$CLAIMS_GIT_PARENT" 2>/dev/null ||
      ! CLAIMS_SAVE_DIR="$(mktemp -d "$CLAIMS_GIT_PARENT/save.XXXXXX" 2>/dev/null)"; then
      claims_release_locks
      claims_cleanup_created_lock_dirs
      die "checkout failed"
    fi

    CLAIMS_BACKUP_ACTIVE=1
    align_install_traps
  fi

  if (( ${#staged_paths[@]} > 0 )); then
    if [[ -n "$head" ]]; then
      git --literal-pathspecs -C "$repo_root" reset -q "$head" -- "${staged_paths[@]}" >/dev/null 2>&1 || die "checkout failed"
    else
      git --literal-pathspecs -C "$repo_root" rm -q --cached --ignore-unmatch -- "${staged_paths[@]}" >/dev/null 2>&1 || die "checkout failed"
    fi
  fi

  for (( i = 0; i < ${#CLAIMS_PATHS[@]}; i++ )); do
    wt_path="$repo_root/${CLAIMS_PATHS[$i]}"
    rel="${CLAIMS_RELS[$i]}"
    if [[ -e "$wt_path" || -L "$wt_path" ]]; then
      save_file="$CLAIMS_SAVE_DIR/files/$rel"
      CLAIMS_STATES[$i]="present"
      CLAIMS_SAVED_COUNT=$((i + 1))
      mkdir -p -- "$(dirname "$save_file")" || die "checkout failed"
      mv -f -- "$wt_path" "$save_file" || die "checkout failed"
    else
      CLAIMS_STATES[$i]="absent"
      CLAIMS_SAVED_COUNT=$((i + 1))
    fi
    if [[ -n "${save_head_oids[$i]}" ]]; then
      git --literal-pathspecs -C "$repo_root" checkout -q "$head" -- "${CLAIMS_PATHS[$i]}" >/dev/null 2>&1 || die "checkout failed"
    else
      rm -f -- "$wt_path" 2>/dev/null || die "checkout failed"
    fi
  done
}

if [[ "${ICHY_MODE_SUBAGENT:-}" == "1" ]]; then
  die "refusing nested fetch"
fi

if [[ $# -gt 0 ]]; then
  case "$1" in
    -h | --help)
      [[ $# -eq 1 ]] || usage_error
      usage
      exit 0
      ;;
    *)
      usage_error
      ;;
  esac
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  die "not a git repository"
fi
if [[ "$(git rev-parse --is-inside-work-tree 2>/dev/null || true)" != "true" ]]; then
  die "not a git repository"
fi

commit_mode="$(resolve_commit_mode)" || die "commit-mode failed"

# 手元の開発環境では origin を取り込まない。レイアウトの後始末は pistack-layout.sh が行う。
if [[ "$commit_mode" != "pr" ]]; then
  printf '%s\n' "fetch-origin: skipped"
  exit 0
fi

if ! git remote get-url origin >/dev/null 2>&1; then
  die "origin is missing"
fi

repo_root="$(git rev-parse --show-toplevel)"
repo_root="$(cd "$repo_root" && pwd -P)"
work_prefix="$(git rev-parse --show-prefix)"

agent_session_key="$(origin_agent_session_key)"
if [[ -n "$agent_session_key" && "${ICHY_ORIGIN_FORCE_FETCH:-}" != "1" ]]; then
  marker_path="$(origin_sync_marker_path)"
  if [[ -f "$marker_path" ]]; then
    marker_key=""
    IFS= read -r marker_key <"$marker_path" || true
    if [[ "$marker_key" == "$agent_session_key" ]]; then
      skip_fetch=1
    fi
  fi
fi

if [[ "$skip_fetch" -eq 0 ]]; then
  if ! GIT_TERMINAL_PROMPT=0 git fetch origin >/dev/null 2>&1; then
    die "fetch failed"
  fi
fi

# origin/HEAD を解決し、sym / def / tip を設定する。解決できなければ非0。
resolve_origin_head() {
  sym="$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)"
  case "$sym" in
    refs/remotes/origin/*) ;;
    *) return 1 ;;
  esac
  def="${sym#refs/remotes/origin/}"
  [[ -n "$def" ]] || return 1
  tip="$(git rev-parse --verify --quiet "${sym}^{commit}" 2>/dev/null || true)"
  [[ -n "$tip" ]] || return 1
  return 0
}

# origin/HEAD が無いとき（clone で作られない環境がある）だけ、origin に問い合わせて設定する。
# fetch を省略した経路でも試す。既にあるときは触らない。
sym=""
def=""
tip=""
if ! resolve_origin_head; then
  if ! git symbolic-ref --quiet refs/remotes/origin/HEAD >/dev/null 2>&1 \
    && ! git show-ref --verify --quiet refs/remotes/origin/HEAD >/dev/null 2>&1; then
    GIT_TERMINAL_PROMPT=0 git remote set-head origin -a >/dev/null 2>&1 || true
  fi
  resolve_origin_head || die "origin/HEAD is missing"
fi

# 先端が HEAD の祖先でも、sequencer の途中なら先に止める。
# 祖先なら作業ツリーに触らないので、未コミットより先に成功とする。
head=""
if git rev-parse --verify --quiet HEAD >/dev/null 2>&1; then
  head="$(git rev-parse --verify HEAD)"
fi
if operation_in_progress; then
  die "checkout blocked"
fi
if [[ -n "$head" ]] && git merge-base --is-ancestor "$tip" "$head" >/dev/null 2>&1; then
  succeed_aligned
fi

if ! git -c color.ui=false status --porcelain=v1 --untracked-files=normal >/dev/null 2>&1; then
  die "uncommitted changes"
fi
# 未追跡の .pistack はセッションファイルなので未コミットに数えない。
# <cwd>/.pistack/claims/ 配下の変更も、未解決の競合を除き commit-mode に関係なく数えない。
# ステージ済み、ほかの追跡ファイルの変更、それ以外の未追跡は止める。
dirty=0
while IFS= read -r -d '' entry || [[ -n "${entry:-}" ]]; do
  if [[ ${#entry} -lt 4 ]]; then
    dirty=1
    break
  fi
  xy="${entry:0:2}"
  path="${entry:3}"
  case "$xy" in
    *U* | AA | DD)
      dirty=1
      break
      ;;
  esac
  case "$path" in
    "${work_prefix}.pistack/claims" | "${work_prefix}.pistack/claims/"*)
      continue
      ;;
  esac
  if [[ "$xy" == "??" ]]; then
    case "$path" in
      .pistack | .pistack/ | .pistack/*) continue ;;
    esac
  fi
  dirty=1
  break
done < <(git -c color.ui=false -c status.renames=false status --porcelain=v1 -z --untracked-files=normal 2>/dev/null)
if [[ "$dirty" -ne 0 ]]; then
  die "uncommitted changes"
fi

branch=""
if git symbolic-ref --quiet HEAD >/dev/null 2>&1; then
  branch="$(git symbolic-ref --quiet --short HEAD)"
fi

finish() {
  local label="$1" now
  now="$(git rev-parse --verify HEAD 2>/dev/null || true)"
  [[ "$now" == "$tip" ]] || die "checkout failed"
  claims_restore_and_unlock 1 || exit 1
  pistack_layout_apply
  origin_sync_mark_success
  printf '%s\n' "fetch-origin: $label"
  exit 0
}

if [[ -n "$branch" && "$branch" == "$def" ]]; then
  if [[ -z "$head" ]] || git merge-base --is-ancestor "$head" "$tip" >/dev/null 2>&1; then
    refuse_ignored_overwrite
    claims_prepare_for_align
    align_install_traps
    if ! git merge --ff-only "$tip" >/dev/null 2>&1; then
      if untracked_pistack_would_overwrite; then
        die "untracked file would be overwritten"
      fi
      die "checkout failed"
    fi
    finish "fast-forward"
  fi
  die "cannot fast-forward"
fi

# ブランチに載っていないコミットは、checkout するとどのブランチからも辿れなくなる。
if [[ -z "$branch" ]]; then
  die "detached HEAD"
fi

# 作業ブランチに留まって先端を取り込む。既定ブランチの ref は動かさない。衝突したら取り込みを取り消して止める。
refuse_ignored_overwrite
claims_prepare_for_align
align_install_traps
if [[ -z "$head" ]] || git merge-base --is-ancestor "$head" "$tip" >/dev/null 2>&1; then
  if ! git merge --quiet --ff-only "$tip" >/dev/null 2>&1; then
    if untracked_pistack_would_overwrite; then
      die "untracked file would be overwritten"
    fi
    die "merge failed"
  fi
  finish "fast-forward"
fi
ALIGN_MERGE_ACTIVE=1
if ! git merge --quiet --no-ff --no-edit \
  -m "Merge origin/$def into $branch" "$tip" >/dev/null 2>&1; then
  conflicted=0
  if [[ -f "$(git rev-parse --path-format=absolute --git-path MERGE_HEAD)" ]]; then
    conflicted=1
    git merge --abort >/dev/null 2>&1 || true
  fi
  now="$(git rev-parse --verify HEAD 2>/dev/null || true)"
  [[ "$now" == "$head" ]] || die "merge failed"
  if [[ "$conflicted" -eq 1 ]]; then
    die "merge conflict"
  fi
  if untracked_pistack_would_overwrite; then
    die "untracked file would be overwritten"
  fi
  die "merge failed"
fi
ALIGN_MERGE_ACTIVE=0
now="$(git rev-parse --verify HEAD 2>/dev/null || true)"
now_branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
[[ "$now_branch" == "$branch" ]] || die "merge failed"
git merge-base --is-ancestor "$tip" "$now" >/dev/null 2>&1 || die "merge failed"
git merge-base --is-ancestor "$head" "$now" >/dev/null 2>&1 || die "merge failed"
claims_restore_and_unlock 1 || exit 1
pistack_layout_apply
origin_sync_mark_success
printf '%s\n' "fetch-origin: merge"
exit 0
