#!/usr/bin/env bash
# セッション配下のファイルが無くても scripts/verify.sh が green になること。
#
# cleanup は解決済みセッション（.pistack/sessions の SPEC / REVIEW / ASK）を
# 削除する。テストがその中のファイルを読むと、cleanup のあとに verify が赤に
# なる。恒久的な契約は README / docs/layout.md / SKILL.md に置き、テストはセッションに依存しない。
# verify 全体は再実行しない。verify がセッションディレクトリを読まないこと、
# テストがリポジトリのセッションディレクトリを読まないこと、恒久契約が
# README と docs/layout.md と SKILL.md にあることを直接検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-verify-session-free: FAIL: $*" >&2
  exit 1
}

# リポジトリの sessions を読むなら 0。一時ディレクトリ配下は読まない。
# 見るのは $ROOT / ${ROOT} の直書き、$ROOT から始まる値を持つ変数を経た参照、
# sessions を含む $ROOT/.pistack をディレクトリごと渡す参照、
# cd "$ROOT"（cd -- も同じ）のあとの相対 .pistack/sessions、
# cd "$ROOT/.pistack" のあとの相対 sessions。.pistack/claims のように
# sessions 以外を名指しする参照と、変数への代入と cd の行き先そのものは見ない。
# コメントと単一引用符の文字列は見ない。
cat >"$tmpd/repo-session.awk" <<'AWK'
function expand(s,   k) {
  gsub(/"/, "", s)
  gsub(/\$\{ROOT\}/, "$ROOT", s)
  for (k in alias) {
    gsub("\\$\\{" k "\\}", alias[k], s)
    gsub("\\$" k "/", alias[k] "/", s)
    gsub("\\$" k "$", alias[k], s)
  }
  return s
}
{
  line = $0
  if (line ~ /^[ \t]*#/) next
  gsub(/'[^']*'/, "", line)
  sub(/[ \t]+#.*$/, "", line)
  l = expand(line)
  rest = l
  while (match(rest, /(^|[;&|( \t])cd[ \t]+(--[ \t]+)?[^;&|) \t]+/)) {
    t = substr(rest, RSTART, RLENGTH)
    sub(/^.*cd[ \t]+(--[ \t]+)?/, "", t)
    in_root = (t == "$ROOT" || t == "$ROOT/")
    in_pistack = (t == "$ROOT" "/.pistack" || t == "$ROOT" "/.pistack/")
    rest = substr(rest, RSTART + RLENGTH)
  }
  if (index(l, "$ROOT" "/.pistack/sessions")) { found = 1; exit }
  if (in_root && l ~ /(^|[ \t=<(])(\.\/)?\.pistack\/sessions/) { found = 1; exit }
  if (in_pistack && l ~ /(^|[ \t=<(])(\.\/)?sessions($|[\/ \t;&|)])/) { found = 1; exit }
  d = l
  gsub(/(^|[;&|( \t])cd[ \t]+(--[ \t]+)?[^;&|) \t]+/, " ", d)
  sub(/^[ \t]*((local|export|readonly)[ \t]+)?[A-Za-z_][A-Za-z0-9_]*=[^ \t;]*/, "", d)
  if (d ~ /\$ROOT\/\.pistack\/?($|[ \t;&|)<>])/) { found = 1; exit }
  if (match(l, /^[ \t]*((local|export|readonly)[ \t]+)?[A-Za-z_][A-Za-z0-9_]*=[^ \t;]*/)) {
    a = substr(l, RSTART, RLENGTH)
    sub(/^[ \t]*((local|export|readonly)[ \t]+)?/, "", a)
    name = a; sub(/=.*/, "", name)
    val = a; sub(/^[^=]*=/, "", val)
    if (val ~ /^\$ROOT(\/|$)/) alias[name] = val
    else if (name in alias) delete alias[name]
  }
}
END { exit(found ? 0 : 1) }
AWK
repo_session_read() {
  awk -f "$tmpd/repo-session.awk" "$1"
}

# verify が sessions を読まず、再帰ガードも無ければ 0。
verify_session_free() {
  local file="$1"
  if grep -qF '.pistack/sessions' "$file"; then
    return 1
  fi
  if grep -qF -- 'ICHY_VERIFY_'"SESSION_FREE" "$file"; then
    return 1
  fi
  return 0
}

# 1 行に all の語をすべて含む行があれば 0。語順と前後の言い回しは問わない。
line_has_all() { # <file> <word>...
  local file="$1"
  shift
  awk -v words="$*" '
    BEGIN { n = split(words, w, " ") }
    { ok = 1; for (i = 1; i <= n; i++) if (index($0, w[i]) == 0) { ok = 0; break } }
    ok { found = 1; exit }
    END { exit(found ? 0 : 1) }
  ' "$file"
}

# README が cleanup の削除契約を持てば 0。
readme_has_contract() {
  local file="$1"
  line_has_all "$file" 解決済み セッション SPEC REVIEW ASK 削除する
}

# docs/layout.md がセッションのファイル名を持てば 0。
layout_has_session_files() {
  local file="$1"
  line_has_all "$file" sessions/ REVIEW SPEC ASK
}

# ichy-cleanup の SKILL.md が削除契約を持てば 0。
skill_has_contract() {
  local file="$1"
  line_has_all "$file" 解決済み セッション SPEC REVIEW ASK 削除する
}

verify_session_free "$ROOT/scripts/verify.sh" || fail "verify.sh must not read .pistack/sessions"

guard='ICHY_VERIFY_'"SESSION_FREE"
if grep -qF -- "$guard" "$ROOT/scripts/verify.sh" "$ROOT/test/tooling/test-verify-session-free.sh"; then
  fail "the session-free recursion guard should be gone"
fi

rerun='./scripts/verify'
rerun="${rerun}.sh"
if grep -qF -- "$rerun" "$ROOT/test/tooling/test-verify-session-free.sh"; then
  fail "this test must not re-run verify"
fi

readme_has_contract "$ROOT/README.md" || fail "README should keep the cleanup contract"
layout_has_session_files "$ROOT/docs/layout.md" || fail "docs/layout.md should keep the session file names"
skill_has_contract "$ROOT/skills/ichy-cleanup/SKILL.md" \
  || fail "ichy-cleanup SKILL should keep the deletion contract"

while IFS= read -r shfile; do
  [[ -z "$shfile" ]] && continue
  if repo_session_read "$shfile"; then
    fail "test reads the repository sessions tree: ${shfile#"$ROOT"/}"
  fi
done < <(find "$ROOT/test" -mindepth 2 -maxdepth 2 -type f -name 'test-*.sh' | sort)

m1='$ROOT'"/.pistack/sessions"
m2='${ROOT}'"/.pistack/sessions"
m3='"$ROOT"'"/.pistack/sessions"
m4='"$ROOT'"/.pistack/sessions"
printf '%s\n' "cat \"${m1}/gone.md\"" >"$tmpd/bad1.sh"
printf '%s\n' "cat \"${m2}/gone.md\"" >"$tmpd/bad2.sh"
printf '%s\n' "cat ${m3}/gone.md" >"$tmpd/bad3.sh"
printf '%s\n' "cat ${m4}/gone.md\"" >"$tmpd/bad4.sh"
printf '%s\n' 'mkdir -p "$d/.pistack/sessions"' >"$tmpd/ok-read.sh"
printf '%s\n' 'cd "$ROOT"' 'ls .pistack/sessions' >"$tmpd/bad-cd.sh"
printf '%s\n' 'SESS="$ROOT/.pistack"' 'cat "$SESS/sessions/x"' >"$tmpd/bad-var.sh"
printf '%s\n' "# reads nothing under ${m1}" "echo ok # not ${m1}" >"$tmpd/ok-comment.sh"
printf '%s\n' 'cd "$ROOT"' 'cd "$d"' 'ls .pistack/sessions' >"$tmpd/ok-cd-temp.sh"
printf '%s\n' 'find "$ROOT/.pistack" -name "*-REVIEW.md"' >"$tmpd/bad-find-pistack.sh"
printf '%s\n' 'cd "$ROOT/.pistack"' 'ls sessions' >"$tmpd/bad-cd-pistack.sh"
printf '%s\n' 'cd -- "$ROOT"' 'ls .pistack/sessions' >"$tmpd/bad-cd-dashdash.sh"
printf '%s\n' 'P="$ROOT/.pistack"' 'ls "$P/claims"' 'ls "$ROOT/.pistack/retrospecives"' \
  'cd "$ROOT/.pistack"' 'ls claims retrospecives' >"$tmpd/ok-pistack-other.sh"
if ! repo_session_read "$tmpd/bad1.sh"; then
  fail "a ROOT sessions read should be detected"
fi
if ! repo_session_read "$tmpd/bad2.sh"; then
  fail "a braced ROOT sessions read should be detected"
fi
if ! repo_session_read "$tmpd/bad3.sh"; then
  fail "a quoted ROOT sessions read should be detected"
fi
if ! repo_session_read "$tmpd/bad4.sh"; then
  fail "an opening-quote ROOT sessions read should be detected"
fi
if repo_session_read "$tmpd/ok-read.sh"; then
  fail "a temp sessions path should be allowed"
fi
if ! repo_session_read "$tmpd/bad-cd.sh"; then
  fail "a relative sessions read after cd ROOT should be detected"
fi
if ! repo_session_read "$tmpd/bad-var.sh"; then
  fail "a sessions read through a ROOT variable should be detected"
fi
if repo_session_read "$tmpd/ok-comment.sh"; then
  fail "a comment that names the ROOT sessions path should be allowed"
fi
if repo_session_read "$tmpd/ok-cd-temp.sh"; then
  fail "a relative sessions path after cd to a temp dir should be allowed"
fi
if ! repo_session_read "$tmpd/bad-find-pistack.sh"; then
  fail "a walk of the ROOT .pistack directory should be detected"
fi
if ! repo_session_read "$tmpd/bad-cd-pistack.sh"; then
  fail "a relative sessions read after cd ROOT/.pistack should be detected"
fi
if ! repo_session_read "$tmpd/bad-cd-dashdash.sh"; then
  fail "a relative sessions read after cd -- ROOT should be detected"
fi
if repo_session_read "$tmpd/ok-pistack-other.sh"; then
  fail "references to .pistack entries other than sessions should be allowed"
fi

cp "$ROOT/scripts/verify.sh" "$tmpd/verify-bad.sh"
printf '\n%s\n' 'cat .pistack/sessions/gone.md' >>"$tmpd/verify-bad.sh"
if verify_session_free "$tmpd/verify-bad.sh"; then
  fail "a verify copy that reads sessions must be detected"
fi
cp "$ROOT/scripts/verify.sh" "$tmpd/verify-guard.sh"
printf '\n%s\n' ': "${ICHY_VERIFY_'"SESSION_FREE"':-}"' >>"$tmpd/verify-guard.sh"
if verify_session_free "$tmpd/verify-guard.sh"; then
  fail "a verify copy with the recursion guard must be detected"
fi

sed 's/削除する//g' "$ROOT/README.md" >"$tmpd/readme-no-cleanup.md"
if readme_has_contract "$tmpd/readme-no-cleanup.md"; then
  fail "a README copy without the cleanup contract must be detected"
fi
sed 's/^\(.*sessions\/.*\)REVIEW \/ SPEC \/ ASK/\1/' "$ROOT/docs/layout.md" >"$tmpd/layout-no-session-files.md"
if layout_has_session_files "$tmpd/layout-no-session-files.md"; then
  fail "a layout copy without the session file names must be detected"
fi
sed 's/解決済みのセッションは、同じタイトルの SPEC、REVIEW、ASK をまとめて削除する。/SPEC、REVIEW、ASK は、セッションが解決済みになったらまとめて削除する。/' \
  "$ROOT/README.md" >"$tmpd/readme-reworded.md"
cmp -s "$ROOT/README.md" "$tmpd/readme-reworded.md" && fail "the README rewording fixture did not change the README"
readme_has_contract "$tmpd/readme-reworded.md" || fail "a reworded README cleanup contract should still pass"
sed 's/削除する//g' "$ROOT/skills/ichy-cleanup/SKILL.md" >"$tmpd/skill-no-contract.md"
if skill_has_contract "$tmpd/skill-no-contract.md"; then
  fail "a SKILL copy without the deletion contract must be detected"
fi

echo "test-verify-session-free: OK"
