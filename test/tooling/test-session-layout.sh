#!/usr/bin/env bash
# セッションファイルの置き場所。
# .pistack は名前空間の根。SPEC / REVIEW / ASK は .pistack/sessions に置く。
# 読み取り側はディレクトリを作らない。--dir と SPEC_DIR はそのパスのまま使う。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
NF="$ROOT/skills/ichy-review/scripts/new-review-file.sh"
NS="$ROOT/skills/ichy-execute/scripts/new-spec-file.sh"
LF="$ROOT/skills/ichy-fix/scripts/list-findings.sh"
LS="$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh"
CU="$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-layout: FAIL: $*" >&2
  exit 1
}

today="$(date +%Y-%m-%d)"

write_review() { # <path> <status>
  cat >"$1" <<EOF
---
status: $2
---
### R-001 [high] sample

- 状態: $2
EOF
}

# --- 既定の作成先は .pistack/sessions。直下には md を置かない ---
d="$tmpd/create"
mkdir -p "$d"
out="$(cd "$d" && "$NF" 'Layout')"
[[ "$out" == "$d/.pistack/sessions/$today-layout-001-REVIEW.md" ]] ||
  fail "default review path should be .pistack/sessions (got $out)"
[[ -f "$out" ]] || fail "review file missing"
[[ -z "$(find "$d/.pistack" -maxdepth 1 -name '*.md' -print)" ]] ||
  fail "session file must not sit directly in .pistack"
[[ "$(stat -c '%a' "$d/.pistack")" == "700" ]] || fail "new .pistack should be mode 700"
[[ "$(stat -c '%a' "$d/.pistack/sessions")" == "700" ]] ||
  fail "new .pistack/sessions should be mode 700"
[[ "$(stat -c '%a' "$out")" == "600" ]] || fail "new report should be mode 600"

# --- 読み取りは sessions が無いときディレクトリを作らない ---
d="$tmpd/missing"
mkdir -p "$d"
set +e
(cd "$d" && "$LF" >/dev/null 2>"$tmpd/missing-lf.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "list-findings without sessions should exit 1 (got $ec)"
[[ "$(cat "$tmpd/missing-lf.err")" == *"not found"* ]] || fail "list-findings should say not found"
[[ ! -e "$d/.pistack" ]] || fail "list-findings must not create .pistack"

set +e
out="$(cd "$d" && "$LS" 2>"$tmpd/missing-ls.err")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "list-open-sessions without sessions should exit 0 (got $ec)"
[[ "$out" == "no open session" ]] || fail "missing sessions should be no open session (got $out)"
[[ ! -e "$d/.pistack" ]] || fail "list-open-sessions must not create .pistack"

set +e
(cd "$d" && "$CU" >/dev/null 2>"$tmpd/missing-cu.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "cleanup without sessions should exit 1 (got $ec)"
[[ "$(cat "$tmpd/missing-cu.err")" == *"not found"* ]] || fail "cleanup should say not found"
[[ ! -e "$d/.pistack" ]] || fail "cleanup must not create .pistack"

# --- .pistack 直下のファイルはセッションではない ---
d="$tmpd/sibling"
mkdir -p "$d/.pistack"
write_review "$d/.pistack/$today-sibling-001-REVIEW.md" open
set +e
out="$(cd "$d" && "$LS")"
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "sibling list should exit 0 (got $ec)"
[[ "$out" == "no open session" ]] || fail "file directly in .pistack must be invisible (got $out)"
[[ ! -e "$d/.pistack/sessions" ]] || fail "listing must not create sessions for a sibling file"

mkdir -p "$d/.pistack/sessions"
set +e
(cd "$d" && "$CU" --apply >/dev/null)
ec=$?
set -e
[[ "$ec" -eq 0 ]] || fail "cleanup of empty sessions should exit 0 (got $ec)"
[[ -f "$d/.pistack/$today-sibling-001-REVIEW.md" ]] ||
  fail "cleanup must not delete a file directly in .pistack"

# --- 別名 .pistack は sessions を指す ---
d="$tmpd/alias"
mkdir -p "$d/.pistack/sessions"
write_review "$d/.pistack/sessions/$today-alias-001-REVIEW.md" open
out="$(cd "$d" && "$LS" .pistack)"
[[ "$out" == *"review-open"* ]] || fail "alias .pistack should see sessions (got $out)"
[[ "$out" == *"$d/.pistack/sessions/$today-alias-001-REVIEW.md"* ]] ||
  fail "alias .pistack should name the sessions file (got $out)"

# --- --dir に /sessions を足さない ---
d="$tmpd/explicit"
mkdir -p "$d"
out="$(cd "$d" && "$NS" 'Custom' --dir "$d/custom")"
[[ "$out" == "$d/custom/$today-custom-001-SPEC.md" ]] ||
  fail "--dir should be used as given (got $out)"
[[ ! -e "$d/custom/sessions" ]] || fail "--dir must not grow a sessions child"
[[ ! -e "$d/.pistack" ]] || fail "--dir must not create the default namespace"

# --- .pistack がシンボリックリンクなら書かない ---
d="$tmpd/sym-root"
mkdir -p "$d" "$tmpd/secret-root"
ln -s "$tmpd/secret-root" "$d/.pistack"
set +e
(cd "$d" && "$NF" 'Leak' >/dev/null 2>"$tmpd/sym-root.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "symlink .pistack should be refused (got $ec)"
[[ "$(cat "$tmpd/sym-root.err")" == *"refusing symlink"* ]] || fail "symlink .pistack message"
[[ -z "$(find "$tmpd/secret-root" -name '*REVIEW.md' -print)" ]] ||
  fail "symlink .pistack target must not receive a report"

# --- sessions がシンボリックリンクなら書かない ---
d="$tmpd/sym-sessions"
mkdir -p "$d/.pistack" "$tmpd/secret-sessions"
ln -s "$tmpd/secret-sessions" "$d/.pistack/sessions"
set +e
(cd "$d" && "$NF" 'Leak' >/dev/null 2>"$tmpd/sym-sessions.err")
ec=$?
set -e
[[ "$ec" -eq 1 ]] || fail "symlink sessions should be refused (got $ec)"
[[ "$(cat "$tmpd/sym-sessions.err")" == *"refusing symlink"* ]] || fail "symlink sessions message"
[[ -z "$(find "$tmpd/secret-sessions" -name '*REVIEW.md' -print)" ]] ||
  fail "symlink sessions target must not receive a report"

echo "test-session-layout: OK"
