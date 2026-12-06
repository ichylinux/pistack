#!/usr/bin/env bash
# セッション配下のファイルが無くても scripts/verify.sh が green になること。
#
# cleanup は解決済みセッション（.pistack/sessions の SPEC / REVIEW / ASK）を
# 削除する。テストがその中のファイルを読むと、cleanup のあとに verify が赤に
# なる。恒久的な契約は README / SKILL.md に置き、テストはセッションに依存しない。
# verify 全体は再実行しない。verify がセッションディレクトリを読まないこと、
# テストがリポジトリのセッションディレクトリを読まないこと、恒久契約が
# README と SKILL.md にあることを直接検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-verify-session-free: FAIL: $*" >&2
  exit 1
}

# リポジトリの sessions を読む行なら 0。一時ディレクトリ配下は読まない。
repo_session_read() {
  local file="$1" line
  local m1 m2 m3 m4
  m1='$ROOT'"/.pistack/sessions"
  m2='${ROOT}'"/.pistack/sessions"
  m3='"$ROOT"'"/.pistack/sessions"
  m4='"$ROOT'"/.pistack/sessions"
  while IFS= read -r line || [[ -n "${line:-}" ]]; do
    case "$line" in
      *"$m1"*|*"$m2"*|*"$m3"*|*"$m4"*)
        return 0
        ;;
    esac
  done <"$file"
  return 1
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

# README が cleanup の削除契約とセッションのファイル名を持てば 0。
readme_has_contract() {
  local file="$1"
  grep -qF '解決済みのセッション（同じタイトルの SPEC、REVIEW、ASK）を削除する。' "$file" || return 1
  grep -qF 'REVIEW / SPEC / ASK' "$file" || return 1
}

# ichy-cleanup の SKILL.md が削除契約を持てば 0。
skill_has_contract() {
  local file="$1"
  grep -qF 'セッションの SPEC / REVIEW / ASK をすべて削除する' "$file"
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

grep -vF '解決済みのセッション（同じタイトルの SPEC、REVIEW、ASK）を削除する。' "$ROOT/README.md" \
  >"$tmpd/readme-no-cleanup.md" || true
if readme_has_contract "$tmpd/readme-no-cleanup.md"; then
  fail "a README copy without the cleanup contract must be detected"
fi
grep -vF 'REVIEW / SPEC / ASK' "$ROOT/README.md" >"$tmpd/readme-no-layout.md" || true
if readme_has_contract "$tmpd/readme-no-layout.md"; then
  fail "a README copy without the session file names must be detected"
fi
grep -vF 'セッションの SPEC / REVIEW / ASK をすべて削除する' "$ROOT/skills/ichy-cleanup/SKILL.md" \
  >"$tmpd/skill-no-contract.md" || true
if skill_has_contract "$tmpd/skill-no-contract.md"; then
  fail "a SKILL copy without the deletion contract must be detected"
fi

echo "test-verify-session-free: OK"
