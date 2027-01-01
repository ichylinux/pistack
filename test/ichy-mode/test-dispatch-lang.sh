#!/usr/bin/env bash
# dispatch.sh が models.conf の言語で SKILL 本文と spec の範囲行を切り替えることのテスト。
# 偽のスキルツリーと ICHY_SETUP_CONFIG を使い、実 pi は起動しない。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
D="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
MODELS="$ROOT/skills/ichy-setup/scripts/ichy-models.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-dispatch-lang: FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" == *"$needle"* ]] || fail "$msg (missing: $needle)"
}

assert_not_contains() {
  local haystack="$1" needle="$2" msg="$3"
  [[ "$haystack" != *"$needle"* ]] || fail "$msg (unexpected: $needle)"
}

# Fake skills tree: script_dir is ichy-mode/scripts, so ../.. is the skills root.
mkdir -p "$tmpd/ichy-mode/scripts" "$tmpd/ichy-execute" "$tmpd/ichy-setup/scripts" "$tmpd/ichy-review"
cp "$ROOT/skills/ichy-setup/scripts/"*.sh "$tmpd/ichy-setup/scripts/"
chmod +x "$tmpd/ichy-setup/scripts/ichy-models.sh"
printf '%s\n' '# Japanese execute skill' 'HOSTS.md を先に読む。' >"$tmpd/ichy-execute/SKILL.md"
printf '%s\n' '# English execute skill' 'Read HOSTS.en.md first.' >"$tmpd/ichy-execute/SKILL.en.md"
printf '%s\n' '# Japanese review skill only' 'HOSTS.md を先に読む。' >"$tmpd/ichy-review/SKILL.md"

export ICHY_SETUP_HOST=pi
export ICHY_SETUP_CONFIG="$tmpd/models.conf"
export ICHY_DISPATCH_SNAPSHOT=1
export ICHY_DISPATCH_SCRIPT_DIR="$tmpd/ichy-mode/scripts"
unset ICHY_MODE_SUBAGENT || true

keep_instructions() { # <role> [title]
  local role="$1" title="${2:-Lang}" out dir
  if [[ "$role" == spec || "$role" == review ]]; then
    out="$(bash "$D" "$role" --task "t" --title "$title" --cwd "$tmpd" --dry-run --keep-tmp 2>/dev/null)"
  else
    out="$(bash "$D" "$role" --task "t" --cwd "$tmpd" --dry-run --keep-tmp 2>/dev/null)"
  fi
  dir="$(printf '%s\n' "$out" | sed -n 's/^tmp_dir=//p')"
  [[ -f "$dir/instructions.md" ]] || fail "keep-tmp instructions missing for $role"
  cat "$dir/instructions.md"
}

# Unset language: Japanese SKILL.md and Japanese spec scope line
bash "$MODELS" set --pool 'p/m' >/dev/null
ja_spec="$(keep_instructions spec)"
assert_contains "$ja_spec" "# Japanese execute skill" "unset language cats SKILL.md"
assert_not_contains "$ja_spec" "# English execute skill" "unset language does not cat SKILL.en.md"
assert_contains "$ja_spec" "- 今回の範囲: 仕様のみ (" "unset language keeps the Japanese spec scope line"
assert_not_contains "$ja_spec" "Scope this time: SPEC only" "unset language does not use the English spec scope line"

# AC-008: language en uses SKILL.en.md and the English spec scope line
bash "$MODELS" set --language en >/dev/null
en_spec="$(keep_instructions spec)"
assert_contains "$en_spec" "# English execute skill" "AC-008: en cats SKILL.en.md"
assert_not_contains "$en_spec" "# Japanese execute skill" "AC-008: en does not cat the Japanese SKILL.md body"
assert_contains "$en_spec" "Scope this time: SPEC only" "AC-008: en spec scope line is English"
assert_not_contains "$en_spec" "- 今回の範囲: 仕様のみ (" "AC-008: en spec scope line is not Japanese"

# AC-009: language en without SKILL.en.md falls back to SKILL.md
en_review="$(keep_instructions review)"
assert_contains "$en_review" "# Japanese review skill only" "AC-009: missing SKILL.en.md falls back to SKILL.md"

echo "test-dispatch-lang: OK"
