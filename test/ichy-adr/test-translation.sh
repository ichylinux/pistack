#!/usr/bin/env bash
# 翻訳設定の対象判定、記録、索引リンク、英語索引の契約。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
CFG="$ROOT/skills/ichy-setup/scripts/adr-config.sh"
LIST="$ROOT/skills/ichy-adr/scripts/list-translation-targets.sh"
REC="$ROOT/skills/ichy-adr/scripts/record-translation.sh"
INDEX="$ROOT/skills/ichy-adr/scripts/render-index.sh"
ADR_SKILL="$ROOT/skills/ichy-adr/SKILL.md"
SETUP_SKILL="$ROOT/skills/ichy-setup/SKILL.md"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-translation: FAIL: $*" >&2
  exit 1
}

assert_eq() {
  [[ "$2" == "$1" ]] || fail "$3 (expected '$1', got '$2')"
}

assert_status() {
  [[ "$2" -eq "$1" ]] || fail "$3 (expected $1, got $2)"
}

sha() {
  sha256sum "$1" | awk '{print $1}'
}

repo="$tmp/repo"
docs="$repo/.pistack/adr"
mkdir -p "$docs"
printf '## ADR-001 alpha\n' >"$docs/alpha.md"
printf '## ADR-001 beta\n' >"$docs/beta.md"

list_out="$(bash "$LIST" --docs "$docs" --root "$repo")"
assert_eq "" "$list_out" "no config lists nothing"
bash "$LIST" --docs "$docs" --root "$repo" >/dev/null

bash "$CFG" set --root "$repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
mkdir -p "$docs/en"
printf 'alpha text\n' >"$docs/en/alpha.md"
printf 'beta text\n' >"$docs/en/beta.md"
bash "$REC" --docs "$docs" --root "$repo" --file alpha.md
bash "$REC" --docs "$docs" --root "$repo" --file beta.md
list_out="$(bash "$LIST" --docs "$docs" --root "$repo")"
assert_eq "" "$list_out" "recorded files are not targets"
if grep -qxF 'alpha.md' <<<"$list_out"; then
  fail "unchanged alpha was listed"
fi

printf '## ADR-001 beta changed\n' >"$docs/beta.md"
list_out="$(bash "$LIST" --docs "$docs" --root "$repo")"
assert_eq "beta.md" "$list_out" "only the changed file is listed"

printf 'hand index\n' >"$docs/README.md"
mkdir -p "$docs/store" "$docs/en/store"
printf '## ADR-001 hot\n' >"$docs/store/hot.md"
printf '## ADR-002 cold\n' >"$docs/store/cold.md"
printf 'hot text\n' >"$docs/en/store/hot.md"
printf 'cold text\n' >"$docs/en/store/cold.md"
printf '## ADR-001 nested\n' >"$docs/en/nested.md"
bash "$REC" --docs "$docs" --root "$repo" --file store/cold.md
bash "$REC" --docs "$docs" --root "$repo" --file store/hot.md
printf '## ADR-001 hot changed\n' >"$docs/store/hot.md"
list_out="$(bash "$LIST" --docs "$docs" --root "$repo")"
printf '%s\n' "$list_out" | grep -qxF 'store/hot.md' || fail "changed part was not listed"
if printf '%s\n' "$list_out" | grep -qxF 'store/cold.md'; then
  fail "unchanged part was listed"
fi
if printf '%s\n' "$list_out" | grep -qxF 'README.md'; then
  fail "README was listed"
fi
if printf '%s\n' "$list_out" | grep -F 'en/' >/dev/null; then
  fail "a translation file was listed"
fi
# beta.md is still changed from the earlier edit and remains a target.
printf '%s\n' "$list_out" | grep -qxF 'beta.md' || fail "earlier change disappeared"

bare="$tmp/bare"
bare_docs="$bare/.pistack/adr"
mkdir -p "$bare_docs/en"
printf '## ADR-003 only\n' >"$bare_docs/only.md"
bash "$CFG" set --root "$bare" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
set +e
bash "$REC" --docs "$bare_docs" --root "$bare" --file only.md >"$tmp/rec.out" 2>"$tmp/rec.err"
rec_rc=$?
set -e
[[ "$rec_rc" -ne 0 ]] || fail "record succeeded without a translation file"
state="$bare/.pistack/adr-translation.state"
if [[ -e "$state" ]] && grep -q 'only.md' "$state"; then
  fail "record wrote a hash without a translation file"
fi
before="$(mktemp)"
printf 'translated body\n' >"$bare_docs/en/only.md"
cp "$bare_docs/en/only.md" "$before"
bash "$REC" --docs "$bare_docs" --root "$bare" --file only.md
cmp -s "$before" "$bare_docs/en/only.md" || fail "record changed the translation file"
grep -qxF "$(printf 'only.md\t%s' "$(sha "$bare_docs/only.md")")" "$state" || fail "state hash"

index_repo="$tmp/index"
index_docs="$index_repo/.pistack/adr"
mkdir -p "$index_docs/en"
printf '## ADR-001 shared\n' >"$index_docs/alpha.md"
printf '## ADR-001 only-english\n' >"$index_docs/en/foo.md"
bash "$CFG" set --root "$index_repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
bash "$INDEX" --docs "$index_docs" --root "$index_repo" --check
bash "$INDEX" --docs "$index_docs" --root "$index_repo" >/dev/null
bash "$INDEX" --docs "$index_docs" --root "$index_repo" >/dev/null
readme="$index_docs/README.md"
links="$(grep -c '\[English\](en/README.md)' "$readme" || true)"
assert_eq "1" "$links" "English link count"
if grep -q 'en/foo.md' "$readme"; then
  fail "translation file was indexed as a genre"
fi
if grep -q 'only-english' "$readme"; then
  fail "translation heading leaked into the canonical index"
fi

bash "$INDEX" --docs "$index_docs/en" --root "$index_repo" --labels en >/dev/null
en_readme="$index_docs/en/README.md"
grep -qF '# ADR index' "$en_readme" || fail "english title"
grep -qF '| Genre | ADR | Heading | Status | Location |' "$en_readme" || fail "english header"
grep -qF 'only-english' "$en_readme" || fail "english index missed the translation heading"
if grep -qE '正典|原本' "$en_readme"; then
  fail "english index contains 正典 or 原本"
fi
if grep -i -q 'canonical' "$en_readme"; then
  fail "english index contains canonical"
fi

plain="$tmp/plain"
mkdir -p "$plain/.pistack/adr"
printf '## ADR-001 h\n' >"$plain/.pistack/adr/a.md"
bash "$INDEX" --docs "$plain/.pistack/adr" --root "$plain" >/dev/null
if grep -q 'English' "$plain/.pistack/adr/README.md"; then
  fail "index linked English without config"
fi

git_repo="$tmp/gitrepo"
git_docs="$git_repo/.pistack/adr"
mkdir -p "$git_docs/en"
printf '## ADR-004 git\n' >"$git_docs/git.md"
printf '## ADR-004 side\n' >"$git_docs/en/git.md"
git init -q "$git_repo"
bash "$CFG" set --root "$git_repo" \
  --canonical-lang ja --translation-lang en --translation-dir .pistack/adr/en >/dev/null
bash "$INDEX" --docs "$git_docs" >/dev/null
grep -qF '[English](en/README.md)' "$git_docs/README.md" || fail "git toplevel did not add the link"
if grep -q 'en/git.md' "$git_docs/README.md"; then
  fail "git discovery indexed the translation directory"
fi

need() {
  grep -qF -- "$1" "$2" || fail "$2 is missing: $1"
}
need 'list-translation-targets.sh' "$ADR_SKILL"
need 'record-translation.sh' "$ADR_SKILL"
need '--labels en' "$ADR_SKILL"
need '設定が無いときは' "$ADR_SKILL"
need '対象一覧にあるファイルだけを訳す' "$ADR_SKILL"
need '原本の注記は付けない' "$ADR_SKILL"
need 'adr-config.sh' "$SETUP_SKILL"
need '.pistack/config' "$SETUP_SKILL"
if grep -E 'Q-[0-9]+|(^|[^A-Za-z])R-[0-9]+' \
  "$ADR_SKILL" "$ROOT"/skills/ichy-adr/scripts/*.sh \
  "$ROOT"/skills/ichy-setup/scripts/adr-config.sh >/dev/null; then
  fail "session id in skill sources"
fi

# AC-012 のリポジトリ索引一致は test-render-index.sh が判定する。
work="$tmp/canon"
mkdir -p "$work"
cp -a "$ROOT/.pistack/adr/." "$work/"
bash "$INDEX" --docs "$work" >/dev/null
diff -q "$ROOT/.pistack/adr/README.md" "$work/README.md" >/dev/null || fail "repo index drifted"

echo "test-translation: OK"
