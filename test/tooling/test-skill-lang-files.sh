#!/usr/bin/env bash
# 全スキルの SKILL.en.md と HOSTS.en.md、shared/hosts.en.md の存在と定型文を検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

fail() {
  echo "test-skill-lang-files: FAIL: $*" >&2
  exit 1
}

heading_levels() { # <file>
  awk '
    /^```/ { fence = !fence; next }
    fence { next }
    /^#{1,6} / {
      n = 0
      while (substr($0, n + 1, 1) == "#") n++
      print n
    }
  ' "$1"
}

fence_count() { # <file>
  grep -c '^```' "$1" || true
}

table_row_count() { # <file>
  awk '
    /^```/ { fence = !fence; next }
    fence { next }
    /^\|/ { n++ }
    END { print n + 0 }
  ' "$1"
}

check_pair() { # <ja> <en> <label>
  local ja="$1" en="$2" label="$3"
  local ja_h en_h ja_f en_f ja_t en_t
  ja_h="$(heading_levels "$ja")"
  en_h="$(heading_levels "$en")"
  [[ "$ja_h" == "$en_h" ]] || fail "NFR-004: $label heading order differs"
  ja_f="$(fence_count "$ja")"
  en_f="$(fence_count "$en")"
  [[ "$ja_f" -eq "$en_f" ]] || fail "NFR-004: $label code fence count differs: ja=$ja_f en=$en_f"
  ja_t="$(table_row_count "$ja")"
  en_t="$(table_row_count "$en")"
  [[ "$ja_t" -eq "$en_t" ]] || fail "NFR-004: $label table row count differs: ja=$ja_t en=$en_t"
}

common_rules_block() { # <hosts.en.md>
  awk '
    /^```text$/ { b = 1; next }
    b && /^```$/ { exit }
    b { print }
  ' "$1"
}

check_common_rules() { # <hosts.en.md>
  local block bullets
  block="$(common_rules_block "$1")"
  grep -qF 'Common rules:' <<<"$block" || fail "hosts.en.md lacks the English common rules heading"
  bullets="$(printf '%s\n' "$block" | grep -c '^- ' || true)"
  [[ "$bullets" -eq 5 ]] || fail "AC-011: Common rules must have 5 bullets, found $bullets"
  local needle
  for needle in \
    'Read the SKILL.md on the first line before any other work.' \
    'The parent conversation is not visible.' \
    'When there is a `判断:` line, do not stop on a question.' \
    'Return only the summary that SKILL.md defines.' \
    'Do not start a subagent.'; do
    grep -qF -- "$needle" <<<"$block" || fail "AC-011: Common rules missing: $needle"
  done
}

check_tree() { # <root>
  local root="$1" skill_md skill_dir name en link target resolved count=0
  [[ -f "$root/shared/hosts.en.md" ]] || fail "missing shared/hosts.en.md"

  grep -qF 'get language' "$root/shared/hosts.en.md" || fail "hosts.en.md lacks the language resolution command"
  grep -qE '^## Prompt language|^## Language' "$root/shared/hosts.en.md" ||
    fail "hosts.en.md lacks the language resolution section"
  check_common_rules "$root/shared/hosts.en.md"
  check_pair "$root/shared/hosts.md" "$root/shared/hosts.en.md" "hosts"

  for skill_md in "$root"/skills/*/SKILL.md; do
    [[ -e "$skill_md" ]] || fail "no skills found"
    skill_dir="$(dirname "$skill_md")"
    name="$(basename "$skill_dir")"
    en="$skill_dir/SKILL.en.md"
    [[ -f "$en" ]] || fail "AC-010: missing $name/SKILL.en.md"
    link="$skill_dir/HOSTS.en.md"
    [[ -L "$link" ]] || fail "AC-010: $name/HOSTS.en.md is not a symlink"
    target="$(readlink "$link")"
    [[ "$target" == "../../shared/hosts.en.md" ]] || fail "AC-010: unexpected HOSTS.en.md target: $target"
    [[ -e "$link" ]] || fail "AC-010: $name/HOSTS.en.md is a dangling symlink"
    resolved="$(cd "$skill_dir/$(dirname "$target")" && pwd -P)/$(basename "$target")"
    [[ "$resolved" == "$root/shared/hosts.en.md" ]] ||
      fail "AC-010: $name/HOSTS.en.md resolves to $resolved"
    grep -qF 'HOSTS.en.md' "$en" || fail "AC-013: $name/SKILL.en.md must reference HOSTS.en.md"
    grep -qF 'Write reports, summaries, and ASK files in English.' "$en" ||
      fail "AC-013: $name/SKILL.en.md must say to write reports, summaries, and ASK files in English"
    check_pair "$skill_md" "$en" "$name"
    count=$((count + 1))
  done
  [[ "$count" -eq 10 ]] || fail "expected 10 skills, found $count"
}

expect_fail() { # <root> <msg>
  local root="$1" msg="$2"
  if (check_tree "$root") >/dev/null 2>&1; then
    fail "$msg"
  fi
}

check_tree "$ROOT"

# Fixtures: heading reorder, dropped code fence, and a missing Common rules bullet must fail.
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/skills" "$tmp/shared"
cp -a "$ROOT/skills/." "$tmp/skills/"
cp -a "$ROOT/shared/hosts.md" "$ROOT/shared/hosts.en.md" "$tmp/shared/"

python3 - "$tmp/skills/ichy-mode/SKILL.en.md" <<'PY'
import sys
path = sys.argv[1]
lines = open(path, encoding="utf-8").read().splitlines(True)
heads = [i for i, line in enumerate(lines) if line.startswith("#")]
if len(heads) < 2:
    raise SystemExit("need two headings to swap")
i, j = heads[0], heads[1]
lines[i], lines[j] = lines[j], lines[i]
open(path, "w", encoding="utf-8").write("".join(lines))
PY
expect_fail "$tmp" "heading reorder fixture should fail"
cp -a "$ROOT/skills/ichy-mode/SKILL.en.md" "$tmp/skills/ichy-mode/SKILL.en.md"

python3 - "$tmp/skills/ichy-mode/SKILL.en.md" <<'PY'
import sys
path = sys.argv[1]
lines = open(path, encoding="utf-8").read().splitlines(True)
out = []
dropped = False
skip = False
for line in lines:
    if not dropped and line.startswith("```"):
        skip = True
        dropped = True
        continue
    if skip:
        if line.startswith("```"):
            skip = False
        continue
    out.append(line)
if not dropped:
    raise SystemExit("no code fence to drop")
open(path, "w", encoding="utf-8").write("".join(out))
PY
expect_fail "$tmp" "dropped code fence fixture should fail"
cp -a "$ROOT/skills/ichy-mode/SKILL.en.md" "$tmp/skills/ichy-mode/SKILL.en.md"

python3 - "$tmp/shared/hosts.en.md" <<'PY'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
needle = "- Do not start a subagent.\n"
if needle not in text:
    raise SystemExit("common rules bullet missing in fixture source")
open(path, "w", encoding="utf-8").write(text.replace(needle, "", 1))
PY
expect_fail "$tmp" "Common rules bullet deletion fixture should fail"

echo "test-skill-lang-files: OK"
