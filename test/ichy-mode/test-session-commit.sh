#!/usr/bin/env bash
# session-commit.sh が、控えた session-scope.sh の in だけをコミットし、out と先にステージ済みの変更の index を変えないこと。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SC="$ROOT/skills/ichy-mode/scripts/session-commit.sh"
SS="$ROOT/skills/ichy-cleanup/scripts/session-scope.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-commit: FAIL: $*" >&2
  exit 1
}

OUT_FILE="$tmpd/out"
ERR_FILE="$tmpd/err"
CODE=0
run_sc() {
  local cwd="$1"
  shift
  set +e
  (cd "$cwd" && bash "$SC" "$@" >"$OUT_FILE" 2>"$ERR_FILE")
  CODE=$?
  set -e
}

has_line() {
  grep -qxF -- "$1" "$OUT_FILE" || fail "$2: missing line [$1] in [$(cat "$OUT_FILE")]"
}

lacks_line() {
  if grep -qxF -- "$1" "$OUT_FILE"; then
    fail "$2: unexpected line [$1]"
  fi
}

new_repo() {
  local w="$1"
  mkdir -p "$w/src" "$w/app/[id]" "$w/app/i" "$w/.pistack/sessions" "$w/.pistack/retrospecives"
  (
    cd "$w"
    git init -q
    git config user.email t@example.com
    git config user.name t
    git config commit.gpgsign false
    printf 'a\n' >src/a.ts
    printf 'b\n' >src/b.ts
    printf 'c\n' >src/c.ts
    printf 'id\n' >'app/[id]/page.tsx'
    printf 'i\n' >app/i/page.tsx
    printf 'o\n' >other.txt
    git add -A
    git commit -qm init
  )
}

head_files() {
  git -C "$1" show --name-only --format= HEAD | sort
}

# ichy-execute の書式の実装メモで引用したパスだけが in になり、glob の文字を含むパスも literal に扱う
w="$tmpd/main"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
---
status: implemented
---

## 9. 実装メモ

- 変更ファイル: `src/a.ts`、`app/[id]/page.tsx`（動的ルート）。
MD
printf 'a2\n' >>"$w/src/a.ts"
printf 'id2\n' >>"$w/app/[id]/page.tsx"
printf 'i2\n' >>"$w/app/i/page.tsx"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-main"
grep -qxF $'in\tapp/[id]/page.tsx' "$tmpd/scope-main" || fail "session-scope must put the cited app/[id]/page.tsx in"
grep -qxF $'out\tapp/i/page.tsx' "$tmpd/scope-main" || fail "session-scope must put app/i/page.tsx out"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-main" --subject 'feat(x): セッション' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
[[ "$CODE" -eq 0 ]] || fail "main commit exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(git -C "$w" rev-parse HEAD~1)" == "$head_before" ]] || fail "exactly one commit on top of HEAD"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'app/[id]/page.tsx' 'src/a.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "HEAD has only the targets: [$(head_files "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'feat(x): セッション' ]] || fail "commit subject"
has_line "commit=$(git -C "$w" rev-parse --short HEAD)"$'\tfeat(x): セッション' "main commit"
has_line $'out\tapp/i/page.tsx' "main commit"
has_line $'out\tother.txt' "main commit"
lacks_line $'out\t.pistack/retrospecives/2026-12-01-sess-RETRO.md' "main commit"
[[ "$(git -C "$w" diff --cached --name-only)" == "other.txt" ]] || fail "only the earlier staged other.txt stays staged"
[[ "$(git -C "$w" status --porcelain=v1 -- app/i/page.tsx)" == " M app/i/page.tsx" ]] ||
  fail "app/i/page.tsx stays unstaged"
[[ "$(git -C "$w" show HEAD:other.txt)" == "o" ]] || fail "other.txt is not committed"

# 対象に差分が無く、glob で一致する範囲外のパスにだけ差分があるときは、差分なしでコミットしない
printf 'in\tapp/[id]/page.tsx\nout\tapp/i/page.tsx\n' >"$tmpd/scope-nodiff"
head_before="$(git -C "$w" rev-parse HEAD)"
index_before="$(git -C "$w" ls-files -s)"
run_sc "$w" --scope "$tmpd/scope-nodiff" --subject 'feat(x): 空'
[[ "$CODE" -eq 0 ]] || fail "no-diff exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "no-diff"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "no-diff must not commit"
[[ "$(git -C "$w" ls-files -s)" == "$index_before" ]] || fail "no-diff must not change the index"

# in にセッションファイルしか無く、out に .pistack/ 以外があるときは、何もステージせずコミットしない
w="$tmpd/stop"
new_repo "$w"
printf 'b2\n' >>"$w/src/b.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\tsrc/b.ts\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-stop"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-stop" --subject 'feat(x): 止める' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
[[ "$CODE" -eq 0 ]] || fail "safety stop exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-implementation\tout=2' "safety stop"
has_line $'out\tsrc/b.ts' "safety stop"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "safety stop must not commit"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "safety stop must not stage"

# out が .pistack/ だけなら、実装の in が無くても RETRO をコミットする
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-retro"
git -C "$w" checkout -q -- src/b.ts
run_sc "$w" --scope "$tmpd/scope-retro" --subject 'docs(x): 振り返り' \
  --add .pistack/retrospecives/2026-12-01-sess-RETRO.md
[[ "$CODE" -eq 0 ]] || fail "retro only exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == ".pistack/retrospecives/2026-12-01-sess-RETRO.md" ]] ||
  fail "retro only commit: [$(head_files "$w")]"

# 複数 slug の控えは in の和集合をコミットし、どの slug でも in にならなかった out だけを範囲外に出す
w="$tmpd/multi"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'c2\n' >>"$w/src/c.ts"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tsrc/c.ts\n' >"$tmpd/scope-a"
printf 'out\tsrc/a.ts\nin\tsrc/b.ts\nout\tsrc/c.ts\n' >"$tmpd/scope-b"
run_sc "$w" --scope "$tmpd/scope-a" --scope "$tmpd/scope-b" --subject 'feat(x): 二つ'
[[ "$CODE" -eq 0 ]] || fail "multi exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == "$(printf 'src/a.ts\nsrc/b.ts')" ]] || fail "multi commit: [$(head_files "$w")]"
[[ "$(grep -c $'^out\t' "$OUT_FILE")" -eq 1 ]] || fail "multi lists only one outside path"
has_line $'out\tsrc/c.ts' "multi"

# PdM がコンテキストからセッションに関係すると判断した out のパスは --add で対象に入り、範囲外に出ない
w="$tmpd/judged"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'o2\n' >>"$w/other.txt"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tother.txt\n' >"$tmpd/scope-judged"
run_sc "$w" --scope "$tmpd/scope-judged" --subject 'feat(x): 判断' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md" \
  --add src/b.ts
[[ "$CODE" -eq 0 ]] || fail "judged out commit exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'src/a.ts' 'src/b.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "judged out commit files: [$(head_files "$w")]"
lacks_line $'out\tsrc/b.ts' "judged out is not outside"
has_line $'out\tother.txt' "judged unrelated out stays outside"
[[ "$(git -C "$w" show HEAD:other.txt)" == "o" ]] || fail "unrelated out is not committed"

# セッションファイルしか in に無くても、関係すると判断した out の実装パスを --add すればコミットし、安全弁は止めない
w="$tmpd/judged-stop"
new_repo "$w"
printf 'b2\n' >>"$w/src/b.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
printf 'in\t.pistack/sessions/2026-12-01-sess-001-SPEC.md\nout\tsrc/b.ts\nout\t.pistack/tmp/task.md\n' >"$tmpd/scope-judged-stop"
run_sc "$w" --scope "$tmpd/scope-judged-stop" --subject 'feat(x): 判断' \
  --add "$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md" \
  --add src/b.ts
[[ "$CODE" -eq 0 ]] || fail "judged safety exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf '%s\n' '.pistack/retrospecives/2026-12-01-sess-RETRO.md' 'src/b.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "judged safety files: [$(head_files "$w")]"
has_line $'out\t.pistack/tmp/task.md' "judged safety lists uncommitted pistack out"

# ステージ済みの削除と改名元の削除も、対象のパスならコミットする。範囲外の削除は index に残す
head_status() {
  git -C "$1" -c core.quotePath=false show --no-renames --name-status --format= HEAD
}
w="$tmpd/removed"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
## 9. 実装メモ

- 変更ファイル: `src/a.ts`、`src/b.ts`、`src/b2.ts`、`src/c.ts`、`app/[id]/page.tsx`
MD
git -C "$w" rm -q -- src/a.ts
git -C "$w" mv src/b.ts src/b2.ts
rm -f "$w/src/c.ts"
git -C "$w" --literal-pathspecs rm -q -- 'app/[id]/page.tsx'
git -C "$w" rm -q -- app/i/page.tsx other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-removed"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
run_sc "$w" --scope "$tmpd/scope-removed" --subject 'fix(x): 削除'
[[ "$CODE" -eq 0 ]] || fail "removal exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf 'D\tapp/[id]/page.tsx\nD\tsrc/a.ts\nD\tsrc/b.ts\nA\tsrc/b2.ts\nD\tsrc/c.ts')"
[[ "$(head_status "$w")" == "$want" ]] || fail "removal commit: [$(head_status "$w")]"
has_line $'out\tapp/i/page.tsx' "removal"
has_line $'out\tother.txt' "removal"
[[ "$(git -C "$w" diff --cached --name-status)" == "$(printf 'D\tapp/i/page.tsx\nD\tother.txt')" ]] ||
  fail "the outside removals stay staged: [$(git -C "$w" diff --cached --name-status)]"

# 対象がステージ済みの削除だけのときも、ほかの未コミットの変更をステージしない
w="$tmpd/removed-only"
new_repo "$w"
git -C "$w" rm -q -- src/a.ts
printf 'b2\n' >>"$w/src/b.ts"
printf 'new\n' >"$w/src/new.ts"
printf 'in\tsrc/a.ts\nout\tsrc/b.ts\nout\tsrc/new.ts\n' >"$tmpd/scope-removed-only"
run_sc "$w" --scope "$tmpd/scope-removed-only" --subject 'fix(x): 削除だけ'
[[ "$CODE" -eq 0 ]] || fail "removal only exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/a.ts' ]] || fail "removal only commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "removal only must not stage other changes"
[[ "$(git -C "$w" status --porcelain=v1)" == $' M src/b.ts\n?? src/new.ts' ]] ||
  fail "removal only leaves the other changes: [$(git -C "$w" status --porcelain=v1)]"

# HEAD にも無いパスは対象にしない
head_before="$(git -C "$w" rev-parse HEAD)"
printf 'in\tsrc/gone.ts\n' >"$tmpd/scope-gone"
run_sc "$w" --scope "$tmpd/scope-gone" --subject 'fix(x): 無い'
[[ "$CODE" -eq 0 ]] || fail "gone path exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "gone path"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "gone path must not commit"

# 改名元が範囲外なら、改名先だけをコミットし、改名元の削除は index に残す
w="$tmpd/rename-out"
new_repo "$w"
git -C "$w" mv src/b.ts src/b2.ts
printf 'in\tsrc/b2.ts\nout\tsrc/b.ts\n' >"$tmpd/scope-rename-out"
run_sc "$w" --scope "$tmpd/scope-rename-out" --subject 'fix(x): 改名先'
[[ "$CODE" -eq 0 ]] || fail "rename out exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'A\tsrc/b2.ts' ]] || fail "rename out commit: [$(head_status "$w")]"
has_line $'out\tsrc/b.ts' "rename out"
[[ "$(git -C "$w" diff --cached --name-status)" == $'D\tsrc/b.ts' ]] || fail "rename out stays staged"

# 改名先をステージ後に消しても、改名元の削除をコミットする。範囲外のステージ済みの変更は index に残す
w="$tmpd/rename-rm"
new_repo "$w"
cat >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md" <<'MD'
## 9. 実装メモ

- 変更ファイル: `src/b.ts`、`src/b2.ts`
MD
git -C "$w" mv src/b.ts src/b2.ts
rm -f "$w/src/b2.ts"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-rename-rm"
grep -qxF $'in\tsrc/b2.ts' "$tmpd/scope-rename-rm" || fail "session-scope must put the deleted src/b2.ts in"
rm -f "$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
run_sc "$w" --scope "$tmpd/scope-rename-rm" --subject 'fix(x): 改名後に削除' --issue 65
[[ "$CODE" -eq 0 ]] || fail "rename then rm exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/b.ts' ]] || fail "rename then rm commit: [$(head_status "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'fix(x): 改名後に削除 (refs #65)' ]] || fail "rename then rm subject"
[[ "$(git -C "$w" diff --cached --name-status)" == $'M\tother.txt' ]] ||
  fail "rename then rm keeps the outside change staged: [$(git -C "$w" diff --cached --name-status)]"

# git mv のあと別名へ mv したときは、改名元の削除と最後の名前の追加をコミットする
w="$tmpd/rename-mv"
new_repo "$w"
git -C "$w" mv src/b.ts src/b2.ts
mv "$w/src/b2.ts" "$w/src/b3.ts"
printf 'in\tsrc/b.ts\nin\tsrc/b2.ts\nin\tsrc/b3.ts\n' >"$tmpd/scope-rename-mv"
run_sc "$w" --scope "$tmpd/scope-rename-mv" --subject 'fix(x): 二度の改名'
[[ "$CODE" -eq 0 ]] || fail "rename then mv exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/b.ts\nA\tsrc/b3.ts' ]] || fail "rename then mv commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" status --porcelain=v1)" ]] || fail "rename then mv leaves nothing"

# 新規ファイルを git add してから消しても、ほかの対象の編集をコミットする
w="$tmpd/add-rm"
new_repo "$w"
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
printf 'a2\n' >>"$w/src/a.ts"
printf 'in\tsrc/new.ts\nin\tsrc/a.ts\n' >"$tmpd/scope-add-rm"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'fix(x): 編集だけ'
[[ "$CODE" -eq 0 ]] || fail "add then rm exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'M\tsrc/a.ts' ]] || fail "add then rm commit: [$(head_status "$w")]"
[[ -z "$(git -C "$w" status --porcelain=v1)" ]] || fail "add then rm leaves nothing"

# 消した新規ファイルのほかに .pistack/ の変更しか無ければ、refs を付けない
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
printf 'retro\n' >"$w/.pistack/retrospecives/2026-12-01-sess-RETRO.md"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'docs(x): 振り返り' --issue 65 \
  --add .pistack/retrospecives/2026-12-01-sess-RETRO.md
[[ "$CODE" -eq 0 ]] || fail "add then rm with retro exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == ".pistack/retrospecives/2026-12-01-sess-RETRO.md" ]] ||
  fail "add then rm with retro commit: [$(head_files "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'docs(x): 振り返り' ]] || fail "a commit of only .pistack/ has no refs"

# 消した新規ファイルだけなら、差分なしでコミットしない
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-add-rm" --subject 'fix(x): 無い'
[[ "$CODE" -eq 0 ]] || fail "add then rm only exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "add then rm only"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "add then rm only must not commit"

# --add した別タイトルの ASK は実装と同じコミットに入り、渡さない ASK は範囲外に残る
w="$tmpd/memo"
new_repo "$w"
memo='.pistack/sessions/2026-12-01-申し送りの作業-001-ASK.md'
other='.pistack/sessions/2026-12-01-別件-001-ASK.md'
printf 'a2\n' >>"$w/src/a.ts"
printf 'memo\n' >"$w/$memo"
printf 'other\n' >"$w/$other"
printf 'in\tsrc/a.ts\nout\t%s\n' "$other" >"$tmpd/scope-memo"
run_sc "$w" --scope "$tmpd/scope-memo" --subject 'fix(x): 直す' --add "$w/$memo"
[[ "$CODE" -eq 0 ]] || fail "memo exit $CODE ($(cat "$ERR_FILE"))"
files="$(git -C "$w" -c core.quotePath=false show --name-only --format= HEAD | sort)"
[[ "$files" == "$(printf '%s\n' "$memo" src/a.ts | sort)" ]] || fail "memo commit: [$files]"
has_line $'out\t'"$other" "memo"
lacks_line $'out\t'"$memo" "memo"

# ASK だけでは実装の変更とみなさず、範囲外に実装があれば安全弁で止まる
printf 'more\n' >>"$w/$memo"
printf 'b2\n' >>"$w/src/b.ts"
printf 'out\tsrc/b.ts\n' >"$tmpd/scope-memo-only"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-memo-only" --subject 'fix(x): 無い' --add "$w/$memo"
[[ "$CODE" -eq 0 ]] || fail "memo only exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-implementation\tout=1' "memo only"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "memo only must not commit"

# コミットの失敗（フック）は exit 1 で、成功の行を出さない
w="$tmpd/hook"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf '#!/bin/sh\necho hook says no >&2\nexit 1\n' >"$w/.git/hooks/pre-commit"
chmod +x "$w/.git/hooks/pre-commit"
printf 'in\tsrc/a.ts\n' >"$tmpd/scope-hook"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-hook" --subject 'feat(x): フック'
[[ "$CODE" -eq 1 ]] || fail "hook failure exits 1 (got $CODE)"
grep -q '^session-commit: .*hook says no' "$ERR_FILE" || fail "hook failure stderr: $(cat "$ERR_FILE")"
if grep -q '^commit=' "$OUT_FILE"; then
  fail "hook failure must not print commit="
fi
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "hook failure must not commit"

# 消した対象と同じ名前のディレクトリがあっても、対象の削除だけをコミットし、中の範囲外のファイルをステージしない
printf 'in\tsrc/a.ts\nout\tsrc/a.ts/other\nout\tother.txt\n' >"$tmpd/scope-dir"
for how in staged unstaged; do
  w="$tmpd/dir-$how"
  new_repo "$w"
  rm -f "$w/src/a.ts"
  [[ "$how" == unstaged ]] || git -C "$w" add -A -- src/a.ts
  mkdir "$w/src/a.ts"
  printf 'x\n' >"$w/src/a.ts/other"
  run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): 同名のディレクトリ'
  [[ "$CODE" -eq 0 ]] || fail "dir $how exit $CODE ($(cat "$ERR_FILE"))"
  has_line "commit=$(git -C "$w" rev-parse --short HEAD)"$'\tfix(x): 同名のディレクトリ' "dir $how"
  [[ "$(head_status "$w")" == $'D\tsrc/a.ts' ]] || fail "dir $how commit: [$(head_status "$w")]"
  [[ "$(git -C "$w" status --porcelain=v1 -uall)" == '?? src/a.ts/other' ]] ||
    fail "dir $how leaves the outside file untracked: [$(git -C "$w" status --porcelain=v1 -uall)]"
done

# ディレクトリの中の範囲外のファイルがステージ済みなら、コミットに入れず index に残す。作業ツリーから消えていても同じ
for how in present gone; do
  w="$tmpd/dir-index-$how"
  new_repo "$w"
  git -C "$w" rm -q -- src/a.ts
  mkdir "$w/src/a.ts"
  printf 'x\n' >"$w/src/a.ts/other"
  printf 'o2\n' >>"$w/other.txt"
  git -C "$w" add -- src/a.ts/other other.txt
  [[ "$how" == present ]] || rm -r "$w/src/a.ts"
  run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): ステージ済み'
  [[ "$CODE" -eq 0 ]] || fail "dir index $how exit $CODE ($(cat "$ERR_FILE"))"
  [[ "$(head_status "$w")" == $'D\tsrc/a.ts' ]] || fail "dir index $how commit: [$(head_status "$w")]"
  [[ "$(git -C "$w" diff --cached --name-status)" == $'M\tother.txt\nA\tsrc/a.ts/other' ]] ||
    fail "dir index $how keeps the outside changes staged: [$(git -C "$w" diff --cached --name-status)]"
done

# 消したディレクトリの位置に symlink があっても、対象の削除だけをコミットし、symlink をステージしない
printf 'in\tapp/i/page.tsx\nout\tapp/i\n' >"$tmpd/scope-link"
for how in staged unstaged; do
  w="$tmpd/link-$how"
  new_repo "$w"
  rm -r "$w/app/i"
  [[ "$how" == unstaged ]] || git -C "$w" add -A -- app/i
  ln -s '[id]' "$w/app/i"
  run_sc "$w" --scope "$tmpd/scope-link" --subject 'fix(x): symlink'
  [[ "$CODE" -eq 0 ]] || fail "link $how exit $CODE ($(cat "$ERR_FILE"))"
  [[ "$(head_status "$w")" == $'D\tapp/i/page.tsx' ]] || fail "link $how commit: [$(head_status "$w")]"
  [[ "$(git -C "$w" status --porcelain=v1)" == '?? app/i' ]] ||
    fail "link $how leaves the symlink untracked: [$(git -C "$w" status --porcelain=v1)]"
done

# 編集、新規、削除、glob の文字を含むパス、同名のディレクトリの中の対象が混ざっても、対象だけをコミットする
w="$tmpd/dir-mixed"
new_repo "$w"
rm -f "$w/src/a.ts" "$w/src/c.ts"
mkdir "$w/src/a.ts"
printf 'x\n' >"$w/src/a.ts/other"
printf 'n\n' >"$w/src/a.ts/new"
printf 'b2\n' >>"$w/src/b.ts"
printf 'id2\n' >>"$w/app/[id]/page.tsx"
printf 'i2\n' >>"$w/app/i/page.tsx"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
printf '%s\n' $'in\tsrc/a.ts' $'in\tsrc/a.ts/new' $'in\tsrc/b.ts' $'in\tsrc/c.ts' $'in\tapp/[id]/page.tsx' \
  $'out\tsrc/a.ts/other' $'out\tapp/i/page.tsx' $'out\tother.txt' >"$tmpd/scope-dir-mixed"
run_sc "$w" --scope "$tmpd/scope-dir-mixed" --subject 'fix(x): 混在' --issue 65
[[ "$CODE" -eq 0 ]] || fail "dir mixed exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf 'M\tapp/[id]/page.tsx\nD\tsrc/a.ts\nA\tsrc/a.ts/new\nM\tsrc/b.ts\nD\tsrc/c.ts')"
[[ "$(head_status "$w")" == "$want" ]] || fail "dir mixed commit: [$(head_status "$w")]"
[[ "$(git -C "$w" log -1 --format=%s)" == 'fix(x): 混在 (refs #65)' ]] || fail "dir mixed subject"
want="$(printf ' M app/i/page.tsx\nM  other.txt\n?? src/a.ts/other')"
[[ "$(git -C "$w" status --porcelain=v1 -uall)" == "$want" ]] ||
  fail "dir mixed leaves the outside changes: [$(git -C "$w" status --porcelain=v1 -uall)]"

# 同名のディレクトリがあるときもフックを通し、フックは対象だけの index を見る。フックの失敗は exit 1
w="$tmpd/dir-hook"
new_repo "$w"
rm -f "$w/src/a.ts"
mkdir "$w/src/a.ts"
printf 'x\n' >"$w/src/a.ts/other"
printf 'o2\n' >>"$w/other.txt"
git -C "$w" add -- other.txt
printf '#!/bin/sh\ngit diff --cached --name-status >"%s"\necho hook says no >&2\nexit 1\n' "$tmpd/hook-saw" \
  >"$w/.git/hooks/pre-commit"
chmod +x "$w/.git/hooks/pre-commit"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): フック'
[[ "$CODE" -eq 1 ]] || fail "dir hook failure exits 1 (got $CODE)"
grep -q '^session-commit: .*hook says no' "$ERR_FILE" || fail "dir hook failure stderr: $(cat "$ERR_FILE")"
[[ "$(cat "$tmpd/hook-saw")" == $'D\tsrc/a.ts' ]] || fail "the hook sees only the targets: [$(cat "$tmpd/hook-saw")]"
if grep -q '^commit=' "$OUT_FILE"; then
  fail "dir hook failure must not print commit="
fi
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "dir hook failure must not commit"
[[ -z "$(git -C "$w" ls-files -- src/a.ts/other)" ]] || fail "dir hook failure must not stage the outside file"

# マージ中は、同名のディレクトリがあってもマージを完了させず、exit 1 で止まる
w="$tmpd/dir-merge"
new_repo "$w"
git -C "$w" checkout -q -b side
printf 'o2\n' >>"$w/other.txt"
git -C "$w" commit -q -am side
git -C "$w" checkout -q -
printf 'b2\n' >>"$w/src/b.ts"
git -C "$w" commit -q -am ours
git -C "$w" merge -q --no-commit side >/dev/null 2>&1
rm -f "$w/src/a.ts"
mkdir "$w/src/a.ts"
printf 'x\n' >"$w/src/a.ts/other"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): マージ中'
[[ "$CODE" -eq 1 ]] || fail "dir merge exits 1 (got $CODE)"
grep -q '^session-commit: .*partial commit' "$ERR_FILE" || fail "dir merge stderr: $(cat "$ERR_FILE")"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "dir merge must not commit"
git -C "$w" rev-parse -q --verify MERGE_HEAD >/dev/null || fail "dir merge must stay in progress"
[[ -z "$(git -C "$w" ls-files -- src/a.ts/other)" ]] || fail "dir merge must not stage the outside file"

# チェリーピック中も、同名のディレクトリがあってもチェリーピックを完了させず、exit 1 で止まる
w="$tmpd/dir-pick"
new_repo "$w"
git -C "$w" checkout -q -b side
printf 'side\n' >"$w/other.txt"
git -C "$w" commit -q -am side
git -C "$w" checkout -q -
printf 'ours\n' >"$w/other.txt"
git -C "$w" commit -q -am ours
if git -C "$w" cherry-pick side >/dev/null 2>&1; then
  fail "dir pick must conflict"
fi
printf 'both\n' >"$w/other.txt"
git -C "$w" add -- other.txt
rm -f "$w/src/a.ts"
mkdir "$w/src/a.ts"
printf 'x\n' >"$w/src/a.ts/other"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): チェリーピック中'
[[ "$CODE" -eq 1 ]] || fail "dir pick exits 1 (got $CODE)"
grep -q '^session-commit: .*partial commit' "$ERR_FILE" || fail "dir pick stderr: $(cat "$ERR_FILE")"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "dir pick must not commit"
git -C "$w" rev-parse -q --verify CHERRY_PICK_HEAD >/dev/null || fail "dir pick must stay in progress"
[[ -z "$(git -C "$w" ls-files -- src/a.ts/other)" ]] || fail "dir pick must not stage the outside file"

# 自動 gc が走る状態でも、範囲外のステージ済みの内容（index だけが参照する古い blob）を消さない
w="$tmpd/dir-gc"
new_repo "$w"
printf 'staged\n' >"$w/other.txt"
git -C "$w" add -- other.txt
printf 'edited\n' >"$w/other.txt"
blob="$(git -C "$w" rev-parse :other.txt)"
# gc は objects/17 の数で loose object の総数を見積もる。この3つの内容の blob はどれもそこに入る
for n in 263 410 523; do
  printf '%s\n' "$n" | git -C "$w" hash-object -w --stdin >/dev/null
done
git -C "$w" config gc.auto 1
git -C "$w" config gc.autoDetach false
git -C "$w" config maintenance.autoDetach false
find "$w/.git/objects" -type f -exec touch -t 202001010000 {} +
rm -f "$w/src/a.ts"
mkdir "$w/src/a.ts"
printf 'x\n' >"$w/src/a.ts/other"
run_sc "$w" --scope "$tmpd/scope-dir" --subject 'fix(x): 自動 gc'
[[ "$CODE" -eq 0 ]] || fail "dir gc exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tsrc/a.ts' ]] || fail "dir gc commit: [$(head_status "$w")]"
git -C "$w" cat-file -e "$blob" 2>/dev/null || fail "dir gc must keep the staged content of the outside file"
git -C "$w" commit -q -m 'outside' || fail "dir gc must leave the outside change committable"

# --add で渡した消えた対象の親が symlink に置き換わっても、対象の削除だけをコミットし、リンク先の範囲外のファイルに触らない
printf 'out\tsrc/d/f\nout\tsrc/d\nout\treal/f\n' >"$tmpd/scope-add-link"
for how in relative absolute subdir top-link; do
  w="$tmpd/add-link-$how"
  new_repo "$w"
  mkdir "$w/src/d" "$w/real"
  printf 'f\n' >"$w/src/d/f"
  printf 'real\n' >"$w/real/f"
  git -C "$w" add -A
  git -C "$w" commit -q -m files
  rm -r "$w/src/d"
  ln -s ../real "$w/src/d"
  printf 'real2\n' >>"$w/real/f"
  cwd="$w"
  case "$how" in
    relative) add=src/d/f ;;
    absolute) add="$w/src/d/f" ;;
    subdir) cwd="$w/app" add=../src/d/f ;;
    top-link)
      ln -s "$w" "$tmpd/top-link"
      cwd="$tmpd/top-link" add="$tmpd/top-link/src/d/f"
      ;;
  esac
  run_sc "$cwd" --scope "$tmpd/scope-add-link" --subject 'fix(x): add' --add "$add"
  [[ "$CODE" -eq 0 ]] || fail "add link $how exit $CODE ($(cat "$ERR_FILE"))"
  [[ "$(head_status "$w")" == $'D\tsrc/d/f' ]] || fail "add link $how commit: [$(head_status "$w")]"
  lacks_line $'out\tsrc/d/f' "add link $how"
  has_line $'out\treal/f' "add link $how"
  [[ "$(git -C "$w" status --porcelain=v1)" == $' M real/f\n?? src/d' ]] ||
    fail "add link $how leaves the outside changes: [$(git -C "$w" status --porcelain=v1)]"
done

# --add で渡した対象が親ディレクトリごと消えていても、控えにあれば削除をコミットし、控えに無ければ exit 2 で止まる
w="$tmpd/add-gone"
new_repo "$w"
rm -r "$w/app/i"
printf 'o2\n' >>"$w/other.txt"
printf 'out\tother.txt\n' >"$tmpd/scope-add-unlisted"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-add-unlisted" --subject 'fix(x): gone' --add app/i/page.tsx
[[ "$CODE" -eq 2 ]] || fail "add gone unlisted exits 2 (got $CODE)"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "add gone unlisted must not commit"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "add gone unlisted must not stage"
printf 'out\tapp/i/page.tsx\nout\tother.txt\n' >"$tmpd/scope-add-gone"
run_sc "$w" --scope "$tmpd/scope-add-gone" --subject 'fix(x): gone' --add app/i/page.tsx
[[ "$CODE" -eq 0 ]] || fail "add gone exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'D\tapp/i/page.tsx' ]] || fail "add gone commit: [$(head_status "$w")]"
lacks_line $'out\tapp/i/page.tsx' "add gone"
has_line $'out\tother.txt' "add gone"
[[ "$(git -C "$w" status --porcelain=v1)" == ' M other.txt' ]] ||
  fail "add gone leaves the outside change: [$(git -C "$w" status --porcelain=v1)]"

# リポジトリを symlink 経由で開いても、控えに無い --add のパスを対象にする
w="$tmpd/add-top"
new_repo "$w"
ln -s "$w" "$tmpd/add-top-link"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'c2\n' >>"$w/src/c.ts"
printf 'out\tsrc/a.ts\n' >"$tmpd/scope-add-top"
run_sc "$tmpd/add-top-link" --scope "$tmpd/scope-add-top" --subject 'fix(x): top' \
  --add src/a.ts --add src/b.ts --add "$tmpd/add-top-link/src/c.ts"
[[ "$CODE" -eq 0 ]] || fail "add top exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_status "$w")" == $'M\tsrc/a.ts\nM\tsrc/b.ts\nM\tsrc/c.ts' ]] || fail "add top commit: [$(head_status "$w")]"

# HEAD に無い対象がディレクトリに置き換わったら、差分なしで、中のファイルもステージしない
w="$tmpd/dir-new"
new_repo "$w"
printf 'new\n' >"$w/src/new.ts"
git -C "$w" add -- src/new.ts
rm -f "$w/src/new.ts"
mkdir "$w/src/new.ts"
printf 'x\n' >"$w/src/new.ts/other"
printf 'in\tsrc/new.ts\nout\tsrc/new.ts/other\n' >"$tmpd/scope-dir-new"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-dir-new" --subject 'fix(x): 無い'
[[ "$CODE" -eq 0 ]] || fail "dir new exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-diff' "dir new"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "dir new must not commit"
[[ -z "$(git -C "$w" diff --cached --name-only)" ]] || fail "dir new must not stage the outside file"

# 使い方の誤り
run_sc "$w" --subject x
[[ "$CODE" -eq 2 ]] || fail "missing --scope exits 2 (got $CODE)"
run_sc "$w" --scope "$tmpd/scope-hook"
[[ "$CODE" -eq 2 ]] || fail "missing --subject exits 2 (got $CODE)"
run_sc "$w" --scope "$tmpd/no-such" --subject x
[[ "$CODE" -eq 2 ]] || fail "missing scope file exits 2 (got $CODE)"

# --- AC-040, AC-041: 完了したセッションの claim の削除だけを完了コミットに入れる ---

w="$tmpd/claim-removal"
new_repo "$w"
mkdir -p "$w/.pistack/claims"
printf 'mine\n' >"$w/.pistack/claims/sess.claim"
printf 'other\n' >"$w/.pistack/claims/other.claim"
printf '## 9. 実装メモ\n\n- 変更ファイル: `src/a.ts`\n' >"$w/.pistack/sessions/2026-12-01-sess-001-SPEC.md"
git -C "$w" add -- .pistack/claims .pistack/sessions/2026-12-01-sess-001-SPEC.md
git -C "$w" commit -qm claims
rm -f "$w/.pistack/claims/sess.claim"
printf 'other2\n' >"$w/.pistack/claims/other.claim"
printf 'a2\n' >>"$w/src/a.ts"
(cd "$w" && bash "$SS" --slug sess) >"$tmpd/scope-claim"
grep -qxF $'in\t.pistack/claims/sess.claim' "$tmpd/scope-claim" ||
  fail "session-scope should put the released claim in: $(cat "$tmpd/scope-claim")"
grep -qxF $'out\t.pistack/claims/other.claim' "$tmpd/scope-claim" ||
  fail "session-scope should put the other claim out: $(cat "$tmpd/scope-claim")"
run_sc "$w" --scope "$tmpd/scope-claim" --subject 'feat(x): claim'
[[ "$CODE" -eq 0 ]] || fail "claim removal exit $CODE ($(cat "$ERR_FILE"))"
want="$(printf '%s\n' '.pistack/claims/sess.claim' 'src/a.ts' | sort)"
[[ "$(head_files "$w")" == "$want" ]] || fail "claim removal commit files: [$(head_files "$w")]"
[[ "$(git -C "$w" show HEAD:.pistack/claims/other.claim)" == "other" ]] ||
  fail "claim removal must not include the other claim"
[[ "$(git -C "$w" status --porcelain=v1)" == ' M .pistack/claims/other.claim' ]] ||
  fail "claim removal leaves the other claim: [$(git -C "$w" status --porcelain=v1)]"

w="$tmpd/claim-present"
new_repo "$w"
mkdir -p "$w/.pistack/claims"
printf 'mine\n' >"$w/.pistack/claims/sess.claim"
printf 'other\n' >"$w/.pistack/claims/other.claim"
git -C "$w" add -- .pistack/claims
git -C "$w" commit -qm claims
printf 'mine2\n' >"$w/.pistack/claims/sess.claim"
printf 'a2\n' >>"$w/src/a.ts"
printf 'in\tsrc/a.ts\nin\t.pistack/claims/sess.claim\nout\t.pistack/claims/other.claim\n' >"$tmpd/scope-claim-present"
run_sc "$w" --scope "$tmpd/scope-claim-present" --subject 'feat(x): claim present'
[[ "$CODE" -eq 0 ]] || fail "claim present exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == "src/a.ts" ]] || fail "claim present commit files: [$(head_files "$w")]"
[[ "$(git -C "$w" show HEAD:.pistack/claims/sess.claim)" == "mine" ]] ||
  fail "claim present must not change the claim in HEAD"
[[ "$(git -C "$w" status --porcelain=v1)" == ' M .pistack/claims/sess.claim' ]] ||
  fail "claim present leaves the claim modified: [$(git -C "$w" status --porcelain=v1)]"

w="$tmpd/claim-never-tracked"
new_repo "$w"
printf 'a2\n' >>"$w/src/a.ts"
printf 'in\tsrc/a.ts\nin\t.pistack/claims/never.claim\n' >"$tmpd/scope-claim-never"
run_sc "$w" --scope "$tmpd/scope-claim-never" --subject 'feat(x): no claim'
[[ "$CODE" -eq 0 ]] || fail "never tracked claim exit $CODE ($(cat "$ERR_FILE"))"
[[ "$(head_files "$w")" == "src/a.ts" ]] || fail "never tracked claim commit files: [$(head_files "$w")]"

w="$tmpd/claim-no-implementation"
new_repo "$w"
mkdir -p "$w/.pistack/claims"
printf 'mine\n' >"$w/.pistack/claims/sess.claim"
printf 'other\n' >"$w/.pistack/claims/other.claim"
git -C "$w" add -- .pistack/claims
git -C "$w" commit -qm claims
rm -f "$w/.pistack/claims/sess.claim"
printf 'b2\n' >>"$w/src/b.ts"
printf 'in\t.pistack/claims/sess.claim\nout\tsrc/b.ts\n' >"$tmpd/scope-claim-noimpl"
head_before="$(git -C "$w" rev-parse HEAD)"
run_sc "$w" --scope "$tmpd/scope-claim-noimpl" --subject 'feat(x): no impl'
[[ "$CODE" -eq 0 ]] || fail "claim no implementation exit $CODE ($(cat "$ERR_FILE"))"
has_line $'commit=none\treason=no-implementation\tout=1' "claim no implementation"
[[ "$(git -C "$w" rev-parse HEAD)" == "$head_before" ]] || fail "claim no implementation must not commit"

echo "test-session-commit: OK"
