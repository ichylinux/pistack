#!/usr/bin/env bash
# セッショントークの質問に添える「作業」の要約の文書契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-work-summary: FAIL: $*" >&2
  exit 1
}

section() { # <file> <heading>
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
    f { print }
  ' "$1"
}

has_line() { # <file-or-text> <line> <where> -- expects a file path here
  local f="$1" line="$2" where="$3"
  grep -qxF -- "$line" "$f" || fail "$where lacks line: $line"
}

MODE_SKILL="skills/ichy-mode/SKILL.md"
ASK_SKILL="skills/ichy-ask/SKILL.md"
AUTO_SKILL="skills/ichy-autonomous/SKILL.md"

A='   - ASK の `## 前提` に `- 作業:` の行があるときは、質問を出すたびに、質問文の直前へ `作業: <要約>` を1行で添える。要約は1〜2文で、何をするかと、書かれていれば終わったと言える状態と範囲外を含める。その行に無いことは足さず、全文も貼らない。範囲を変える回答を受けたあとの質問では、その回答を反映した要約にする。まとめて聞くときは、先頭に1回だけ添える。その行が無い ASK では添えず、作業を推測して書かない。'
B='   - ASK の `## 前提` に `- 作業:` の行があるときは、質問を出すたびに、質問文の直前へ `作業: <要約>` を1行で添える。要約は1〜2文で、その行に無いことは足さず、全文も貼らない。その行が無ければ添えない。'
C='   - 質問には、`../ichy-mode/SKILL.md` の `## セッショントーク` の手順5のとおり、そのタスクの ASK の前提にある「作業」の要約を毎回添える。'
CHOICE='   - 質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。選択肢の無い質問は、番号を振らずに聞く。'

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

check_all() { # <mode-skill> <ask-skill> <auto-skill> <label>
  local mode="$1" ask="$2" auto="$3" label="$4"
  local mode_sec ask_sec auto_sec
  mode_sec="$tmpd/mode.sec"
  ask_sec="$tmpd/ask.sec"
  auto_sec="$tmpd/auto.sec"
  section "$mode" '## セッショントーク' >"$mode_sec"
  has_line "$mode_sec" "$A" "$label mode セッショントーク"
  # AC-002: 文言 A の直後に選択肢の項目がある
  local a_line next
  a_line="$(grep -nxF -- "$A" "$mode" | head -1 | cut -d: -f1)"
  [[ -n "$a_line" ]] || fail "$label: 文言 A not found"
  next="$(sed -n "$((a_line + 1))p" "$mode")"
  [[ "$next" == *'質問に選択肢があるときは、「選択肢の提示」の番号付き箇条書きで出す。'* ]] ||
    fail "$label: 文言 A must be immediately before the 選択肢の提示 line"
  [[ "$next" == "$CHOICE" ]] || fail "$label: 選択肢の提示 line changed"

  section "$ask" '## 手順' >"$ask_sec"
  has_line "$ask_sec" "$B" "$label ask 手順"
  section "$auto" '## `ichy-mode` との差分' >"$auto_sec"
  has_line "$auto_sec" "$C" "$label autonomous 差分"
}

# --- AC-001, AC-002, AC-003, AC-004: 本体の検査 ----------------------------
check_all "$MODE_SKILL" "$ASK_SKILL" "$AUTO_SKILL" "repo"

# --- AC-005: 対象の行を消した写し・移動した写しでは失敗する ----------------
expect_fail() { # <label> <args...>
  local label="$1"; shift
  if ( check_all "$@" "copy" ) >/dev/null 2>&1; then
    fail "copy check should fail: $label"
  fi
}

# 文言 A を消した写し
grep -vxF -- "$A" "$MODE_SKILL" >"$tmpd/mode-no-A.md"
expect_fail "A removed" "$tmpd/mode-no-A.md" "$ASK_SKILL" "$AUTO_SKILL"

# 文言 B を消した写し
grep -vxF -- "$B" "$ASK_SKILL" >"$tmpd/ask-no-B.md"
expect_fail "B removed" "$MODE_SKILL" "$tmpd/ask-no-B.md" "$AUTO_SKILL"

# 文言 C を消した写し
grep -vxF -- "$C" "$AUTO_SKILL" >"$tmpd/auto-no-C.md"
expect_fail "C removed" "$MODE_SKILL" "$ASK_SKILL" "$tmpd/auto-no-C.md"

# 文言 A を選択肢の項目の後ろへ移した写し
cp "$MODE_SKILL" "$tmpd/mode-moved-A.md"
python3 - "$tmpd/mode-moved-A.md" "$A" "$CHOICE" <<'PY'
import os, sys, pathlib
p = pathlib.Path(sys.argv[1]); a = os.fsencode(sys.argv[2]) + b"\n"; c = os.fsencode(sys.argv[3]) + b"\n"
s = p.read_bytes()
assert a in s and c in s
s = s.replace(a, b"", 1)
s = s.replace(c, c + a, 1)
p.write_bytes(s)
PY
expect_fail "A moved after choices" "$tmpd/mode-moved-A.md" "$ASK_SKILL" "$AUTO_SKILL"

echo "test-work-summary: OK"
