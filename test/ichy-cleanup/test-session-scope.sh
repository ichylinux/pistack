#!/usr/bin/env bash
# session-scope.sh が、引用されたパスとセッションファイル自身を in、引用されないパスを out に分けること。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SS="$ROOT/skills/ichy-cleanup/scripts/session-scope.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-session-scope: FAIL: $*" >&2
  exit 1
}

w="$tmpd/repo"
mkdir -p "$w/src/lib" "$w/.pistack/sessions"
(
  cd "$w"
  git init -q
  git config user.email t@example.com
  git config user.name t
  printf 'a\n' >src/a.ts
  printf 'b\n' >src/b.ts
  printf 'c\n' >src/lib/c.ts
  git add -A
  git commit -qm init
)
cat >"$w/.pistack/sessions/2026-12-01-sess-a-002-REVIEW.md" <<'MD'
---
status: partial
---

### R-001 [high] x
- 場所: src/a.ts:10
- 状態: open
MD
cat >"$w/.pistack/sessions/2026-12-01-sess-a-001-SPEC.md" <<'MD'
---
status: implemented
---

## 実装メモ

- 触ったファイル: src/lib/
MD
printf -- '---\nstatus: open\n---\n' >"$w/.pistack/sessions/2026-12-02-other-001-REVIEW.md"
printf 'a2\n' >>"$w/src/a.ts"
printf 'b2\n' >>"$w/src/b.ts"
printf 'c2\n' >>"$w/src/lib/c.ts"
printf 'new\n' >"$w/src/new.ts"

out="$(cd "$w" && bash "$SS" --slug sess-a | sort)"
want="$(printf '%s\n' \
  $'in\t.pistack/sessions/2026-12-01-sess-a-001-SPEC.md' \
  $'in\t.pistack/sessions/2026-12-01-sess-a-002-REVIEW.md' \
  $'in\tsrc/a.ts' \
  $'in\tsrc/lib/c.ts' \
  $'out\t.pistack/sessions/2026-12-02-other-001-REVIEW.md' \
  $'out\tsrc/b.ts' \
  $'out\tsrc/new.ts' | sort)"
[[ "$out" == "$want" ]] || fail "in/out split: [$out]"

# 別のセッションから見ると逆になる
out="$(cd "$w" && bash "$SS" --slug other)"
printf '%s\n' "$out" | grep -qxF $'in\t.pistack/sessions/2026-12-02-other-001-REVIEW.md' || fail "other session file is in for other"
printf '%s\n' "$out" | grep -qxF $'out\tsrc/a.ts' || fail "a.ts is out for other"

# 作業ツリーの外は何も出さない
mkdir -p "$tmpd/plain/.pistack/sessions"
out="$(cd "$tmpd/plain" && bash "$SS" --slug x)"
[[ -z "$out" ]] || fail "outside a work tree prints nothing ($out)"

set +e
bash "$SS" >/dev/null 2>&1
ec1=$?
(cd "$tmpd" && bash "$SS" --slug x >/dev/null 2>&1)
ec2=$?
set -e
[[ "$ec1" -eq 2 ]] || fail "missing --slug exits 2"
[[ "$ec2" -eq 1 ]] || fail "missing dir exits 1"

grep -qF 'session-scope.sh --slug <slug>' "$ROOT/skills/ichy-mode/SKILL.md" || fail "ichy-mode SKILL.md must name session-scope.sh"
grep -qF 'session-scope.sh --slug <slug>' "$ROOT/skills/ichy-review/SKILL.md" || fail "ichy-review SKILL.md must name session-scope.sh"

echo "test-session-scope: OK"
