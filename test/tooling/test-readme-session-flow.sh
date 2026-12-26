#!/usr/bin/env bash
# README のセッションの流れ（mermaid stateDiagram-v2 1つ）を機械判定する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
readme="${README_FLOW_UNDER_TEST:-$ROOT/README.md}"
self_abs="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
self_rel="${self_abs#"$ROOT"/}"

fail() {
  echo "test-readme-session-flow: FAIL: $*" >&2
  exit 1
}

[[ -f "$readme" ]] || fail "README.md not found"

case "$self_rel" in
  test/tooling/test-*.sh) ;;
  *) fail "path is not test/tooling/test-*.sh: ${self_rel}" ;;
esac
[[ -x "$self_abs" ]] || fail "not executable: ${self_rel}"

open_n="$(grep -c '^```mermaid$' "$readme" || true)"
[[ "$open_n" -eq 1 ]] || fail "expected one mermaid fence, got ${open_n}"

block="$(awk '
  /^```mermaid$/ { in_block = 1; next }
  in_block && /^```$/ { exit }
  in_block { print }
' "$readme")"
[[ -n "$block" ]] || fail "mermaid block is empty"

first="$(awk 'NF { print; exit }' <<<"$block")"
[[ "$first" == "stateDiagram-v2" ]] || fail "first non-empty line is [$first]"

set +e
awk '
  /^## / {
    section = $0
    in_skills = (section == "## スキル一覧")
    in_flow = (section == "## セッションの流れ")
  }
  /^```mermaid$/ {
    if (in_skills) exit 2
    if (!in_flow) exit 3
    found = 1
  }
  END { if (found) exit 0; exit 4 }
' "$readme"
place=$?
set -e
case "$place" in
  0) ;;
  2) fail "mermaid is inside ## スキル一覧" ;;
  3) fail "mermaid is outside ## セッションの流れ" ;;
  *) fail "mermaid section was not found" ;;
esac

expected_h='## 由来
## レイアウト
## セットアップ
## pistack スキルの表示
## スキル一覧
## セッションの流れ
## ライセンス'
got_h="$(grep '^## ' "$readme")"
[[ "$got_h" == "$expected_h" ]] || fail "section headings differ"

expected_s='ichy-mode
ichy-setup'
got_s="$(awk '
  /^## スキル一覧$/ { f = 1; next }
  /^## / && f { exit }
  f && /^### / { sub(/^### /, ""); print }
' "$readme")"
[[ "$got_s" == "$expected_s" ]] || fail "skill headings differ"

expected_lead='入口は `ichy-mode` で、図中のワーカーは `ichy-mode` が1段だけ起動するサブエージェントであり、セッショントークの ASK だけは `ichy-mode` が書く。例外は [skills/ichy-mode/SKILL.md](skills/ichy-mode/SKILL.md) にある。RETRO は cleanup のあとも残り、`ADRにまとめる` と依頼すると、横断的な決定だけが `.pistack/adr` にまとまる。'

lead_of() {
  awk '
    /^## セッションの流れ$/ { f = 1; next }
    f && /^```mermaid$/ { exit }
    f && /^## / { exit }
    f { print }
  ' "$1"
}

lead_is_one_paragraph() {
  local file="$1" lead count body
  lead="$(lead_of "$file")"
  count="$(awk 'NF { c++ } END { print c + 0 }' <<<"$lead")"
  [[ "$count" -eq 1 ]] || return 1
  body="$(awk '
    { lines[NR] = $0; n = NR }
    END {
      s = 1
      e = n
      while (s <= e && lines[s] ~ /^[[:space:]]*$/) s++
      while (e >= s && lines[e] ~ /^[[:space:]]*$/) e--
      for (i = s; i <= e; i++) print lines[i]
    }
  ' <<<"$lead")"
  [[ "$body" == "$expected_lead" ]] || return 1
}

states_before_transitions() {
  awk '
    /^```mermaid$/ { inb = 1; next }
    inb && /^```$/ { exit }
    inb && NF {
      line = $0
      gsub(/^[ \t]+|[ \t]+$/, "", line)
      if (line == "stateDiagram-v2") next
      if (line ~ /^state /) {
        last_state = NR
        saw_state = 1
        next
      }
      if (line ~ /-->/ && !saw_trans) {
        first_trans = NR
        saw_trans = 1
      }
    }
    END {
      if (!saw_state || !saw_trans) exit 1
      if (last_state >= first_trans) exit 1
    }
  ' "$1"
}

lead_is_one_paragraph "$readme" || fail "lead differs"

got_lines="$(awk 'NF { gsub(/^[ \t]+|[ \t]+$/, ""); print }' <<<"$block" | sort)"
expected_lines="$(sort <<'EOF'
stateDiagram-v2
state "ichy-mode（PdM）" as mode
state "セッショントーク（PdM）" as gate
state "ichy-execute" as execute
state "ichy-review" as review1
state "ichy-fix" as fix
state "ichy-review" as review2
state "ichy-retrospective" as retro
state "ichy-cleanup" as cleanup
[*] --> mode
mode --> gate
gate --> execute
execute --> review1
review1 --> fix
fix --> review2
review2 --> retro
retro --> cleanup
cleanup --> [*]
EOF
)"
if [[ "$got_lines" != "$expected_lines" ]]; then
  diff -u <(printf '%s\n' "$expected_lines") <(printf '%s\n' "$got_lines") >&2 || true
  fail "mermaid block lines differ"
fi

states_before_transitions "$readme" || fail "state declarations follow a transition"

label_width_ok() {
  python3 - "$1" <<'PY2'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
m = re.search(r"^```mermaid\n(.*?)^```", text, re.S | re.M)
if not m:
    sys.exit(1)
labels = re.findall(r'^[ \t]*state "([^"]*)" as ', m.group(1), re.M)
if not labels:
    sys.exit(1)
for label in labels:
    width = sum(14 if ord(ch) > 127 else 7 for ch in label) + 8
    if width > 190:
        sys.exit(1)
PY2
}
label_width_ok "$readme" || fail "state label exceeds width budget"

if [[ -z "${README_FLOW_UNDER_TEST:-}" ]]; then
  work="$(mktemp -d)"
  trap 'rm -rf "$work"' EXIT
  write_lead_copy() {
    local mode="$1" dest="$2"
    awk -v lead="$expected_lead" -v mode="$mode" '
      $0 == lead {
        n = index($0, "。")
        head = substr($0, 1, n)
        rest = substr($0, n + 1)
        sub(/^[[:space:]]+/, "", rest)
        if (mode == "split") {
          print head
          print rest
        } else if (mode == "blank") {
          print head
          print ""
          print rest
        } else if (mode == "extra") {
          print $0 "追記。"
        }
        next
      }
      { print }
    ' "$ROOT/README.md" >"$dest"
  }
  write_lead_copy split "$work/split.md"
  write_lead_copy blank "$work/blank.md"
  write_lead_copy extra "$work/extra.md"
  lead_is_one_paragraph "$work/split.md" && fail "split lead was accepted"
  lead_is_one_paragraph "$work/blank.md" && fail "blank lead was accepted"
  lead_is_one_paragraph "$work/extra.md" && fail "extra lead was accepted"
  awk '
    /^```mermaid$/ { print; inb = 1; next }
    inb && /^```$/ {
      for (i = 1; i <= n; i++) if (lines[i] ~ /-->/) print lines[i]
      for (i = 1; i <= n; i++) if (lines[i] ~ /^[[:space:]]*state /) print lines[i]
      inb = 0
      n = 0
      print
      next
    }
    inb && $0 ~ /^stateDiagram-v2$/ { print; next }
    inb { lines[++n] = $0; next }
    { print }
  ' "$ROOT/README.md" >"$work/reordered.md"
  states_before_transitions "$work/reordered.md" && fail "reordered states were accepted"
  sed 's/state "セッショントーク（PdM）" as gate/state "セッショントーク（PdM が ASK を書く）" as gate/' "$ROOT/README.md" >"$work/wide.md"
  label_width_ok "$work/wide.md" && fail "over-budget state label was accepted"
  trap - EXIT
  rm -rf "$work"
fi

echo "test-readme-session-flow: OK"
