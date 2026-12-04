#!/usr/bin/env bash
# origin を取得し、作業ツリーを既定ブランチ origin/HEAD の先端に合わせる。
#
#   fetch-origin.sh
#
# プロジェクトルートで、引数なしで実行する。
# 成功時の stdout は次のどれか1行。
#   fetch-origin: already-aligned
#   fetch-origin: fast-forward
#   fetch-origin: checkout
# 先端が HEAD の祖先であるときは、未コミットがあっても作業ツリーも index もローカルブランチの ref も動かさない。
# 中止の stderr は1行。中止のときは作業ツリーもローカルブランチの ref も動かさない。
# Exit: 0 成功 / 1 中止 / 2 引数誤り
set -euo pipefail

usage() {
  cat <<'EOF'
Fetch origin and align the work tree to origin/HEAD.

  fetch-origin.sh

Run from the project root. No arguments.
Exit: 0 aligned / 1 stop / 2 usage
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

# 他の worktree が既定ブランチを checkout している。
other_worktree_has_default() {
  local current line path want
  current="$(git rev-parse --show-toplevel)"
  want="refs/heads/$def"
  path=""
  while IFS= read -r line || [[ -n "$line" ]]; do
    case "$line" in
      worktree\ *)
        path="${line#worktree }"
        ;;
      branch\ *)
        if [[ "${line#branch }" == "$want" && "$path" != "$current" ]]; then
          return 0
        fi
        ;;
    esac
  done < <(git worktree list --porcelain 2>/dev/null)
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

if ! git remote get-url origin >/dev/null 2>&1; then
  die "origin is missing"
fi

if ! GIT_TERMINAL_PROMPT=0 git fetch origin >/dev/null 2>&1; then
  die "fetch failed"
fi

sym="$(git symbolic-ref --quiet refs/remotes/origin/HEAD 2>/dev/null || true)"
case "$sym" in
  refs/remotes/origin/*) ;;
  *) die "origin/HEAD is missing" ;;
esac
def="${sym#refs/remotes/origin/}"
[[ -n "$def" ]] || die "origin/HEAD is missing"
tip="$(git rev-parse --verify --quiet "${sym}^{commit}" 2>/dev/null || true)"
[[ -n "$tip" ]] || die "origin/HEAD is missing"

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
  printf '%s\n' "fetch-origin: already-aligned"
  exit 0
fi

if ! git -c color.ui=false status --porcelain=v1 --untracked-files=normal >/dev/null 2>&1; then
  die "uncommitted changes"
fi
# 未追跡の .pistack はセッションファイルなので未コミットに数えない。
# ステージ済み、追跡ファイルの変更、それ以外の未追跡は止める。
dirty=0
expect_new=0
while IFS= read -r -d '' entry || [[ -n "${entry:-}" ]]; do
  if [[ "$expect_new" -eq 1 ]]; then
    expect_new=0
    continue
  fi
  if [[ ${#entry} -lt 4 ]]; then
    dirty=1
    break
  fi
  xy="${entry:0:2}"
  path="${entry:3}"
  case "$xy" in
    *R*|*C*) expect_new=1 ;;
  esac
  if [[ "$xy" == "??" ]]; then
    case "$path" in
      .pistack | .pistack/ | .pistack/*) continue ;;
    esac
  fi
  dirty=1
  break
done < <(git -c color.ui=false status --porcelain=v1 -z --untracked-files=normal 2>/dev/null)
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
  printf '%s\n' "fetch-origin: $label"
  exit 0
}

if [[ -n "$branch" && "$branch" == "$def" ]]; then
  if [[ -z "$head" ]] || git merge-base --is-ancestor "$head" "$tip" >/dev/null 2>&1; then
    refuse_ignored_overwrite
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

# 他の worktree が既定ブランチを持っているときは、ref も作業ツリーも動かさない。
if ! git worktree list --porcelain >/dev/null 2>&1 || other_worktree_has_default; then
  die "checkout blocked"
fi

refuse_ignored_overwrite

# 今いるブランチの ref は動かさない。コミットはそのブランチに残す。
prev_oid=""
if [[ -n "$branch" ]]; then
  prev_oid="$(git rev-parse --verify --quiet "refs/heads/$branch" || true)"
fi

keep_prev() {
  local now_oid
  [[ -n "$prev_oid" ]] || return 0
  now_oid="$(git rev-parse --verify --quiet "refs/heads/$branch" || true)"
  [[ "$now_oid" == "$prev_oid" ]] || die "checkout failed"
}

if git show-ref --verify --quiet "refs/heads/$def"; then
  def_oid="$(git rev-parse --verify "refs/heads/$def")"
  if [[ "$def_oid" == "$tip" ]]; then
    git switch --quiet --no-overwrite-ignore -- "$def" >/dev/null 2>&1 || die "checkout failed"
    keep_prev
    finish "checkout"
  fi
  if git merge-base --is-ancestor "$def_oid" "$tip" >/dev/null 2>&1; then
    # 作業ツリーが先端へ動いたあとの失敗では、既定ブランチを先端のままにする。
    # HEAD が動いていないときだけ、実行前の oid に戻す。
    git update-ref "refs/heads/$def" "$tip" "$def_oid" >/dev/null 2>&1 || die "cannot fast-forward"
    if ! git switch --quiet --no-overwrite-ignore -- "$def" >/dev/null 2>&1; then
      now="$(git rev-parse --verify HEAD 2>/dev/null || true)"
      if [[ "$now" == "$tip" ]]; then
        keep_prev
        finish "checkout"
      fi
      if [[ "$now" == "$head" ]]; then
        git update-ref "refs/heads/$def" "$def_oid" "$tip" >/dev/null 2>&1 || die "checkout failed"
      fi
      die "checkout failed"
    fi
    keep_prev
    finish "checkout"
  fi
  git switch --quiet --no-overwrite-ignore --detach "$tip" >/dev/null 2>&1 || die "checkout failed"
  keep_prev
  finish "checkout"
fi

git switch --quiet --no-overwrite-ignore -c "$def" -- "$tip" >/dev/null 2>&1 || die "checkout failed"
keep_prev
finish "checkout"
