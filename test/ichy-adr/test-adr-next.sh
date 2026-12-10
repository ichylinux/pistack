#!/usr/bin/env bash
# apply-adr.sh --adr next が全 part をまたいだ最大 + 1 を採番し、
# --replace の無い既存 id の書き込みが exit 1 でファイルを変えないこと。list-genres.sh --ids の出力。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APPLY="$ROOT/skills/ichy-adr/scripts/apply-adr.sh"
SPLIT="$ROOT/skills/ichy-adr/scripts/split-genre.sh"
GENRES="$ROOT/skills/ichy-adr/scripts/list-genres.sh"
SKILL="$ROOT/skills/ichy-adr/SKILL.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-adr-next: FAIL: $*" >&2
  exit 1
}

body=(--background b --decision d --reason r --impact i)
docs="$tmp/adr"

# 新しいジャンルの next は ADR-001
out="$(bash "$APPLY" --docs "$docs" --genre flat --new-genre --title Flat --adr next --heading one "${body[@]}")"
[[ "$out" == $'adr=ADR-001\t'"$docs/flat.md" ]] || fail "next on a new genre ($out)"
# 末尾の ADR-037 / ADR-038 を含めて最大 + 1
bash "$APPLY" --docs "$docs" --genre flat --adr ADR-037 --heading 'thirty-seven' "${body[@]}" >/dev/null
bash "$APPLY" --docs "$docs" --genre flat --adr ADR-038 --heading 'thirty-eight' "${body[@]}" >/dev/null
out="$(bash "$APPLY" --docs "$docs" --genre flat --adr next --heading 'thirty-nine' "${body[@]}")"
[[ "$out" == adr=ADR-039$'\t'* ]] || fail "next is max + 1 ($out)"

# --replace の無い既存 id は exit 1、ファイルも索引も変わらない
cp "$docs/flat.md" "$tmp/flat.before"
cp "$docs/README.md" "$tmp/index.before"
set +e
bash "$APPLY" --docs "$docs" --genre flat --adr ADR-037 --heading 'overwrite' --background b --decision NEW --reason r --impact i >/dev/null 2>"$tmp/err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "an existing id without --replace exits 1 (got $rc)"
grep -q 'adr already exists: ADR-037' "$tmp/err" || fail "already exists message"
cmp -s "$docs/flat.md" "$tmp/flat.before" || fail "the genre file changed"
cmp -s "$docs/README.md" "$tmp/index.before" || fail "the index changed"

# --replace なら書き換える
bash "$APPLY" --docs "$docs" --genre flat --adr ADR-037 --heading 'thirty-seven b' --replace "${body[@]}" >/dev/null
grep -qF '## ADR-037 thirty-seven b' "$docs/flat.md" || fail "--replace rewrites in place"
# 無い id に --replace は exit 1
set +e
bash "$APPLY" --docs "$docs" --genre flat --adr ADR-050 --heading x --replace "${body[@]}" >/dev/null 2>"$tmp/err"
rc=$?
bash "$APPLY" --docs "$docs" --genre flat --adr next --heading x --replace "${body[@]}" >/dev/null 2>&1
rc2=$?
set -e
[[ "$rc" -eq 1 ]] || fail "--replace on a missing id exits 1 (got $rc)"
grep -q 'adr not found: ADR-050' "$tmp/err" || fail "not found message"
[[ "$rc2" -eq 2 ]] || fail "--replace with next exits 2 (got $rc2)"

# 分割したジャンル: part-a は ADR-001..002、part-b は ADR-020 → next は ADR-021
bash "$APPLY" --docs "$docs" --genre split --new-genre --title Split --adr ADR-001 --heading a1 "${body[@]}" >/dev/null
bash "$APPLY" --docs "$docs" --genre split --adr ADR-002 --heading a2 "${body[@]}" >/dev/null
bash "$APPLY" --docs "$docs" --genre split --adr ADR-020 --heading b20 "${body[@]}" >/dev/null
printf '%s\n' 'part-a ADR-001 ADR-002' 'part-b ADR-020' >"$tmp/map"
bash "$SPLIT" --docs "$docs" --genre split --map "$tmp/map" >/dev/null
out="$(bash "$APPLY" --docs "$docs" --genre split --part part-a --adr next --heading 'a-new' "${body[@]}")"
[[ "$out" == $'adr=ADR-021\t'"$docs/split/part-a.md" ]] || fail "next spans every part ($out)"

# list-genres.sh --ids
ids="$(bash "$GENRES" --docs "$docs" --ids split)"
want="$(printf '%s\n' $'ADR-001\ta1\tpart-a' $'ADR-002\ta2\tpart-a' $'ADR-020\tb20\tpart-b' $'ADR-021\ta-new\tpart-a')"
[[ "$ids" == "$want" ]] || fail "--ids on a split genre: [$ids]"
ids="$(bash "$GENRES" --docs "$docs" --ids flat | tail -1)"
[[ "$ids" == $'ADR-039\tthirty-nine\t-' ]] || fail "--ids on a flat genre: [$ids]"
set +e
bash "$GENRES" --docs "$docs" --ids nope >/dev/null 2>&1
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "--ids on a missing genre exits 1 (got $rc)"

grep -qF -- '--adr next' "$SKILL" || fail "ichy-adr SKILL.md must number new ADRs with --adr next"
grep -qF -- '--replace' "$SKILL" || fail "ichy-adr SKILL.md must require --replace for an in-place rewrite"
grep -qF -- '--ids <slug>' "$SKILL" || fail "ichy-adr SKILL.md must name list-genres.sh --ids"

echo "test-adr-next: OK"
