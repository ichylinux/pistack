#!/usr/bin/env bash
# apply-adr.sh / split-genre.sh / render-index.sh / list-genres.sh の契約テスト。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
APPLY="$ROOT/skills/ichy-adr/scripts/apply-adr.sh"
SPLIT="$ROOT/skills/ichy-adr/scripts/split-genre.sh"
INDEX="$ROOT/skills/ichy-adr/scripts/render-index.sh"
GENRES="$ROOT/skills/ichy-adr/scripts/list-genres.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

fail() {
  echo "test-apply-adr: FAIL: $*" >&2
  exit 1
}

repo_docs=0
[[ -e "$ROOT/docs" ]] && repo_docs=1

index_rows() {
  awk -F'|' '
    function unwrap(s) {
      if (s ~ /^\[[^]]*\]\(/) {
        sub(/^\[/, "", s)
        sub(/\].*/, "", s)
      }
      return s
    }
    NF >= 7 && $3 ~ /ADR-/ {
      gsub(/^[ \t]+|[ \t]+$/, "", $2)
      gsub(/^[ \t]+|[ \t]+$/, "", $3)
      gsub(/^[ \t]+|[ \t]+$/, "", $4)
      gsub(/^[ \t]+|[ \t]+$/, "", $5)
      gsub(/^[ \t]+|[ \t]+$/, "", $6)
      print $2 "\t" unwrap($3) "\t" $4 "\t" $5 "\t" $6
    }
  ' "$1"
}

apply_ok() {
  bash "$APPLY" "$@"
}

# 新規ジャンルのフラグが無いときは、ディレクトリも作らない
nope="$tmp/nope"
set +e
bash "$APPLY" --docs "$nope/adr" --genre alpha --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/new.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "missing --new-genre should exit 1"
grep -q 'refusing new genre:' "$tmp/new.err" || fail "refusing new genre message"
[[ ! -e "$nope" ]] || fail "refusing new genre created a directory"

docs="$tmp/canon"
mkdir -m 700 "$docs"
umask 077
out="$(apply_ok --docs "$docs" --genre alpha --new-genre --title 'Alpha' \
  --adr ADR-001 --heading 'first heading' \
  --background 'bg-1' --decision 'OLDDEC' --reason 'why-1' --impact 'impact-1' \
  --source 'retro-one D-001')"
[[ "$out" == "$docs/alpha.md" ]] || fail "stdout path: $out"
[[ -f "$docs/alpha.md" ]] || fail "genre file missing"
[[ "$(stat -c '%a' "$docs")" == "700" ]] || fail "existing docs dir mode changed"
[[ "$(stat -c '%a' "$docs/alpha.md")" == "644" ]] || fail "genre file mode"
[[ "$(stat -c '%a' "$docs/README.md")" == "644" ]] || fail "index mode"
grep -qF 'OLDDEC' "$docs/alpha.md" || fail "decision text missing"
grep -qF '### 経緯' "$docs/alpha.md" && fail "history was added by default" || true
if grep -qF 'superseded' "$docs/alpha.md" "$docs/README.md"; then
  fail "superseded appeared without being asked"
fi
rows="$(index_rows "$docs/README.md")"
[[ "$rows" == $'Alpha\tADR-001\tfirst heading\taccepted\talpha.md' ]] || fail "index row: [$rows]"
grep -qF '手で編集しない。' "$docs/README.md" || fail "index lead"

# 同じジャンルへの2件目は --new-genre 無し。別ジャンルはフラグが要る
out="$(apply_ok --docs "$docs" --genre alpha --adr ADR-010 --heading 'later heading' \
  --background 'bg-10' --decision 'ten' --reason 'why-10' --impact 'impact-10' \
  --source 'retro-two D-003')"
[[ "$out" == "$docs/alpha.md" ]] || fail "append path"
out="$(apply_ok --docs "$docs" --genre alpha --adr ADR-002 --heading 'second heading' \
  --background 'bg-2' --decision 'two' --reason 'why-2' --impact 'impact-2')"
set +e
bash "$APPLY" --docs "$docs" --genre beta --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/beta.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "second new genre without flag should exit 1"
apply_ok --docs "$docs" --genre beta --new-genre --title 'Beta' \
  --adr ADR-001 --heading 'beta heading' \
  --background 'bg-b' --decision 'from-one-retro' --reason 'why-b' --impact 'impact-b' \
  --source 'retro-one D-002' >/dev/null
set +e
bash "$APPLY" --docs "$docs" --genre alpha --new-genre --adr ADR-003 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/exists.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "--new-genre on an existing genre should exit 1"
grep -q 'genre already exists:' "$tmp/exists.err" || fail "genre already exists message"

rows="$(index_rows "$docs/README.md")"
expected="$(
  printf '%s\n' \
    $'Alpha\tADR-001\tfirst heading\taccepted\talpha.md' \
    $'Alpha\tADR-002\tsecond heading\taccepted\talpha.md' \
    $'Alpha\tADR-010\tlater heading\taccepted\talpha.md' \
    $'Beta\tADR-001\tbeta heading\taccepted\tbeta.md'
)"
[[ "$rows" == "$expected" ]] || fail "index order: [$rows]"

genres="$(bash "$GENRES" --docs "$docs")"
expected_genres="$(
  printf '%s\n' \
    $'alpha\tAlpha\tfile' \
    $'beta\tBeta\tfile'
)"
[[ "$genres" == "$expected_genres" ]] || fail "list-genres: [$genres]"

# インプレース。経緯は省くと残り、--clear-history で消える
apply_ok --replace --docs "$docs" --genre alpha --adr ADR-001 --heading 'first heading' \
  --background 'bg-1' --decision 'OLDDEC' --reason 'why-1' --impact 'impact-1' \
  --history "$(printf '%s\n' '昔は物理削除だった。' 'その後に論理削除へ変えた。')" >/dev/null
grep -qF '### 経緯' "$docs/alpha.md" || fail "history section missing"
grep -qF '昔は物理削除だった。' "$docs/alpha.md" || fail "history body missing"
apply_ok --replace --docs "$docs" --genre alpha --adr ADR-001 --heading 'rewritten heading' \
  --background 'bg-1b' --decision 'NEWDEC' --reason 'why-1b' --impact 'impact-1b' \
  --status revised >/dev/null
count="$(grep -c '^## ADR-001 ' "$docs/alpha.md")"
[[ "$count" -eq 1 ]] || fail "rewrite duplicated ADR-001 ($count)"
grep -qF 'NEWDEC' "$docs/alpha.md" || fail "new decision missing"
if grep -qF 'OLDDEC' "$docs/alpha.md"; then
  fail "old decision remained"
fi
grep -qF '昔は物理削除だった。' "$docs/alpha.md" || fail "history was dropped on rewrite"
grep -qF 'retro-one D-001' "$docs/alpha.md" || fail "source was dropped on rewrite"
if grep -qF 'superseded' "$docs/alpha.md" "$docs/README.md"; then
  fail "rewrite introduced superseded"
fi
rows="$(index_rows "$docs/README.md")"
grep -qF $'Alpha\tADR-001\trewritten heading\trevised\talpha.md' <<<"$rows" || fail "status was not updated: [$rows]"
apply_ok --replace --docs "$docs" --genre alpha --adr ADR-001 --heading 'rewritten heading' \
  --background 'bg-1b' --decision 'NEWDEC' --reason 'why-1b' --impact 'impact-1b' \
  --clear-history >/dev/null
if grep -qF '### 経緯' "$docs/alpha.md"; then
  fail "clear-history left the narrative"
fi
grep -qF 'NEWDEC' "$docs/alpha.md" || fail "clear-history dropped the decision"
rows="$(index_rows "$docs/README.md")"
grep -qF $'Alpha\tADR-001\trewritten heading\trevised\talpha.md' <<<"$rows" || fail "omitted --status dropped revised: [$rows]"
set +e
bash "$APPLY" --docs "$docs" --genre alpha --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i \
  --history '物語' --clear-history >/dev/null 2>"$tmp/conflict.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "history flags should exit 2"
grep -q 'history flags conflict' "$tmp/conflict.err" || fail "conflict message"

# --history は全文置換。省いたときだけ既存の経緯が残る
apply_ok --replace --docs "$docs" --genre alpha --adr ADR-002 --heading 'second heading' \
  --background 'bg-2' --decision 'two' --reason 'why-2' --impact 'impact-2' \
  --history '第一の経緯' >/dev/null
grep -qF '第一の経緯' "$docs/alpha.md" || fail "first history missing"
apply_ok --replace --docs "$docs" --genre alpha --adr ADR-002 --heading 'second heading' \
  --background 'bg-2' --decision 'two' --reason 'why-2' --impact 'impact-2' \
  --history '第二の経緯' >/dev/null
grep -qF '第二の経緯' "$docs/alpha.md" || fail "replacement history missing"
if grep -qF '第一の経緯' "$docs/alpha.md"; then
  fail "history replace kept the previous narrative"
fi

# パスの source は書かない
set +e
bash "$APPLY" --docs "$docs" --genre gamma --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i \
  --source '.pistack/adr/gamma.md' >/dev/null 2>"$tmp/path.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "path source should exit 1"
grep -q 'source must not be a path' "$tmp/path.err" || fail "path source message"
[[ ! -e "$docs/gamma.md" ]] || fail "path source created a genre"

# 日本語のジャンル名
apply_ok --docs "$docs" --genre '論理削除' --new-genre --title '論理削除' \
  --adr ADR-001 --heading '既定は論理削除' \
  --background '物理削除は戻せない' --decision '論理削除を既定にする' \
  --reason '復旧できる' --impact '一覧は削除済みを隠す' \
  --source 'sample-retro D-001' >/dev/null
[[ -f "$docs/論理削除.md" ]] || fail "japanese genre file missing"
grep -qF '論理削除.md' "$docs/README.md" || fail "japanese path missing from index"

# ファイルのまま --part は拒否。分割は全 id を一度に割り当てる
apply_ok --docs "$docs" --genre store --new-genre --title 'Store' \
  --adr ADR-001 --heading 'hot one' \
  --background b --decision 'keep-1' --reason r --impact i >/dev/null
apply_ok --docs "$docs" --genre store \
  --adr ADR-002 --heading 'cold one' \
  --background b --decision 'keep-2' --reason r --impact i >/dev/null
apply_ok --docs "$docs" --genre store \
  --adr ADR-003 --heading 'hot two' \
  --background b --decision 'keep-3' --reason r --impact i >/dev/null
set +e
bash "$APPLY" --docs "$docs" --genre store --part hot --adr ADR-004 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/file-part.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "--part on a flat genre should exit 1"
grep -q 'genre is a file:' "$tmp/file-part.err" || fail "genre is a file message"
[[ -f "$docs/store.md" ]] || fail "flat file was removed by the rejected --part"

printf '%s\n' 'hot ADR-001' >"$tmp/one-part.map"
set +e
bash "$SPLIT" --docs "$docs" --genre store --map "$tmp/one-part.map" >/dev/null 2>"$tmp/one-part.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "one part should exit 1"
grep -q 'need two parts' "$tmp/one-part.err" || fail "need two parts message"
[[ -f "$docs/store.md" ]] || fail "failed split removed the flat file"

printf '%s\n' 'hot ADR-001' 'cold ADR-002' >"$tmp/omit.map"
set +e
bash "$SPLIT" --docs "$docs" --genre store --map "$tmp/omit.map" >/dev/null 2>"$tmp/omit.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "omitted adr should exit 1"
grep -q 'unassigned adr:' "$tmp/omit.err" || fail "unassigned message"
[[ -f "$docs/store.md" ]] || fail "unassigned split removed the flat file"
[[ ! -d "$docs/store" ]] || fail "unassigned split created a directory"

printf '%s\n' 'hot ADR-001 ADR-003' 'cold ADR-002' >"$tmp/ok.map"
split_out="$(bash "$SPLIT" --docs "$docs" --genre store --map "$tmp/ok.map")"
[[ "$split_out" == "$docs/store" ]] || fail "split stdout: $split_out"
[[ ! -f "$docs/store.md" ]] || fail "flat file remained"
[[ -f "$docs/store/hot.md" ]] || fail "hot part missing"
[[ -f "$docs/store/cold.md" ]] || fail "cold part missing"
grep -qF 'keep-1' "$docs/store/hot.md" || fail "ADR-001 not in hot"
grep -qF 'keep-3' "$docs/store/hot.md" || fail "ADR-003 not in hot"
grep -qF 'keep-2' "$docs/store/cold.md" || fail "ADR-002 not in cold"
if grep -qF 'keep-2' "$docs/store/hot.md"; then
  fail "cold adr landed in hot"
fi
rows="$(index_rows "$docs/README.md")"
grep -qF $'Store\tADR-001\thot one\taccepted\tstore/hot.md' <<<"$rows" || fail "split index hot"
grep -qF $'Store\tADR-003\thot two\taccepted\tstore/hot.md' <<<"$rows" || fail "split index hot two"
grep -qF $'Store\tADR-002\tcold one\taccepted\tstore/cold.md' <<<"$rows" || fail "split index cold"
genres="$(bash "$GENRES" --docs "$docs")"
grep -qF $'store\tStore\tdir' <<<"$genres" || fail "list-genres dir layout"
[[ "$(stat -c '%a' "$docs/store")" == "755" ]] || fail "split dir mode"
[[ "$(stat -c '%a' "$docs/store/hot.md")" == "644" ]] || fail "hot part mode"
[[ "$(stat -c '%a' "$docs/store/cold.md")" == "644" ]] || fail "cold part mode"

cp "$docs/store/hot.md" "$tmp/hot.before"
cp "$docs/store/cold.md" "$tmp/cold.before"
cp "$docs/README.md" "$tmp/index.before"
set +e
bash "$APPLY" --docs "$docs" --genre store --part cold --adr ADR-001 --heading 'stolen' \
  --background b --decision 'stolen' --reason r --impact i >/dev/null 2>"$tmp/cross.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "adr in another part should exit 1"
grep -q 'adr is in another part:' "$tmp/cross.err" || fail "another part message"
cmp -s "$docs/store/hot.md" "$tmp/hot.before" || fail "cross-part changed hot"
cmp -s "$docs/store/cold.md" "$tmp/cold.before" || fail "cross-part changed cold"
cmp -s "$docs/README.md" "$tmp/index.before" || fail "cross-part changed index"

apply_ok --replace --docs "$docs" --genre store --part hot --adr ADR-001 --heading 'hot one' \
  --background b --decision 'keep-1-new' --reason r --impact i >/dev/null
grep -qF 'keep-1-new' "$docs/store/hot.md" || fail "part rewrite missed"
grep -qF 'keep-3' "$docs/store/hot.md" || fail "part rewrite dropped the sibling"
if grep -qF 'superseded' "$docs/store/hot.md"; then
  fail "part rewrite introduced superseded"
fi
rows="$(index_rows "$docs/README.md")"
one="$(printf '%s\n' "$rows" | grep -c $'Store\tADR-001\t' || true)"
[[ "$one" -eq 1 ]] || fail "ADR-001 index rows: $one"

apply_ok --docs "$docs" --genre store --part warm --adr ADR-004 --heading 'warm one' \
  --background b --decision 'keep-4' --reason r --impact i >/dev/null
grep -qF 'genre: "Store"' "$docs/store/warm.md" || fail "new part title fell back to the slug"
rows="$(index_rows "$docs/README.md")"
grep -qF $'Store\tADR-004\twarm one\taccepted\tstore/warm.md' <<<"$rows" || fail "new part display name: [$rows]"
if grep -qF $'store\tADR-004\t' <<<"$rows"; then
  fail "new part index used the slug"
fi

# ファイルとディレクトリの同居は索引を拒否する
printf 'x\n' >"$docs/alpha.md.bak"
mkdir "$docs/alpha"
set +e
bash "$INDEX" --docs "$docs" >/dev/null 2>"$tmp/amb.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "ambiguous genre should exit 1"
grep -q 'ambiguous genre path:' "$tmp/amb.err" || fail "ambiguous message"
rmdir "$docs/alpha"

real="$tmp/real-docs"
mkdir "$real"
link="$tmp/docs-link"
ln -s "$real" "$link"
set +e
bash "$APPLY" --docs "$link" --genre alpha --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/sym.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink docs should exit 1"
grep -q 'refusing symlink:' "$tmp/sym.err" || fail "symlink docs message"
[[ -z "$(ls -A "$real")" ]] || fail "symlink docs was written through"

real_slash="$tmp/real-slash"
mkdir "$real_slash"
link_slash="$tmp/link-slash"
ln -s "$real_slash" "$link_slash"
for docs_arg in "$link_slash/" "$link_slash/."; do
  set +e
  bash "$APPLY" --docs "$docs_arg" --genre alpha --new-genre --adr ADR-001 --heading h \
    --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/symslash.err"
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "symlink docs $docs_arg should exit 1"
  grep -q 'refusing symlink:' "$tmp/symslash.err" || fail "symlink slash message"
done
set +e
bash "$SPLIT" --docs "$link_slash/" --genre alpha --map "$tmp/ok.map" >/dev/null 2>"$tmp/splitslash.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink split should exit 1"
grep -q 'refusing symlink:' "$tmp/splitslash.err" || fail "symlink split message"
set +e
bash "$INDEX" --docs "$link_slash/" >/dev/null 2>"$tmp/indexslash.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink index should exit 1"
grep -q 'refusing symlink:' "$tmp/indexslash.err" || fail "symlink index message"
set +e
bash "$GENRES" --docs "$link_slash/" >/dev/null 2>"$tmp/genreslash.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "symlink list-genres should exit 1"
grep -q 'refusing symlink:' "$tmp/genreslash.err" || fail "symlink list-genres message"
[[ -z "$(ls -A "$real_slash")" ]] || fail "slash symlink wrote through"

mkdir -p "$tmp/phys/adr"
ln -s "$tmp/phys" "$tmp/parent-link"
set +e
bash "$APPLY" --docs "$tmp/parent-link/adr" --genre alpha --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/parentsym.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "parent symlink should exit 1"
grep -q 'refusing symlink:' "$tmp/parentsym.err" || fail "parent symlink message"
[[ -z "$(ls -A "$tmp/phys/adr")" ]] || fail "parent symlink created files"

missing_genres="$(bash "$GENRES" --docs "$tmp/no-such-docs")"
[[ -z "$missing_genres" ]] || fail "missing docs should list nothing"
[[ ! -e "$tmp/no-such-docs" ]] || fail "list-genres created a directory"

if [[ "$repo_docs" -eq 0 && -e "$ROOT/docs" ]]; then
  fail "test created $ROOT/docs"
fi

# 新規ディレクトリは 0755。umask 077 でも part と索引は 0644
fresh="$tmp/fresh-canon"
apply_ok --docs "$fresh" --genre zeta --new-genre --title 'Zeta' \
  --adr ADR-001 --heading 'z1' \
  --background b --decision d --reason r --impact i >/dev/null
[[ "$(stat -c '%a' "$fresh")" == "755" ]] || fail "new docs mode"
[[ "$(stat -c '%a' "$fresh/zeta.md")" == "644" ]] || fail "new genre mode"
[[ "$(stat -c '%a' "$fresh/README.md")" == "644" ]] || fail "new index mode"
apply_ok --docs "$fresh" --genre zeta --adr ADR-002 --heading 'z2' \
  --background b --decision d --reason r --impact i >/dev/null
printf '%s\n' 'hot ADR-001' 'cold ADR-002' >"$tmp/zeta.map"
bash "$SPLIT" --docs "$fresh" --genre zeta --map "$tmp/zeta.map" >/dev/null
[[ "$(stat -c '%a' "$fresh/zeta")" == "755" ]] || fail "new split dir mode"
[[ "$(stat -c '%a' "$fresh/zeta/hot.md")" == "644" ]] || fail "new hot mode"
[[ "$(stat -c '%a' "$fresh/zeta/cold.md")" == "644" ]] || fail "new cold mode"
[[ "$(stat -c '%a' "$fresh/README.md")" == "644" ]] || fail "new split index mode"

readme_before="$(cat "$docs/README.md")"
set +e
bash "$APPLY" --docs "$docs" --genre readme --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/readme.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "genre readme should exit 2"
grep -q 'bad genre:' "$tmp/readme.err" || fail "bad genre message"
[[ ! -e "$docs/readme.md" ]] || fail "readme.md was created"
[[ "$(cat "$docs/README.md")" == "$readme_before" ]] || fail "readme genre rewrote the index"
set +e
bash "$APPLY" --docs "$docs" --genre Readme --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/readme2.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "genre Readme should exit 2"
[[ ! -e "$docs/Readme.md" ]] || fail "Readme.md was created"

apply_ok --docs "$docs" --genre inject --new-genre --title 'Inject' \
  --adr ADR-001 --heading 'inject heading' \
  --background b --decision $'d\n- status: superseded' --reason r --impact i >/dev/null
rows="$(index_rows "$docs/README.md")"
grep -qF $'Inject\tADR-001\tinject heading\taccepted\tinject.md' <<<"$rows" || fail "injected status changed the index: [$rows]"
grep -q '^- status: accepted$' "$docs/inject.md" || fail "section status was not accepted"
if grep -q '^- status: superseded$' "$docs/inject.md"; then
  fail "injected status became the section status"
fi

mkdir "$tmp/check-empty"
bash "$INDEX" --docs "$tmp/check-empty" --check >/dev/null
[[ ! -e "$tmp/check-empty/README.md" ]] || fail "--check wrote an index"

amb="$tmp/amb-canon"
mkdir "$amb"
apply_ok --docs "$amb" --genre store --new-genre --title 'Store' \
  --adr ADR-001 --heading h --background b --decision d --reason r --impact i >/dev/null
apply_ok --docs "$amb" --genre store --adr ADR-002 --heading h2 \
  --background b --decision d --reason r --impact i >/dev/null
cp "$amb/README.md" "$tmp/amb-index.before"
cp "$amb/store.md" "$tmp/amb-store.before"
printf 'x\n' >"$amb/alpha.md"
mkdir "$amb/alpha"
set +e
bash "$APPLY" --docs "$amb" --genre gamma --new-genre --title 'Gamma' \
  --adr ADR-001 --heading h --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/amb-apply.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "apply during ambiguous genre should exit 1"
grep -q 'ambiguous genre path:' "$tmp/amb-apply.err" || fail "apply ambiguous message"
[[ ! -e "$amb/gamma.md" ]] || fail "failed apply created a genre"
cmp -s "$amb/README.md" "$tmp/amb-index.before" || fail "failed apply changed the index"
cmp -s "$amb/store.md" "$tmp/amb-store.before" || fail "failed apply changed the flat file"
printf '%s\n' 'hot ADR-001' 'cold ADR-002' >"$tmp/amb.map"
set +e
bash "$SPLIT" --docs "$amb" --genre store --map "$tmp/amb.map" >/dev/null 2>"$tmp/amb-split.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "split during ambiguous genre should exit 1"
grep -q 'ambiguous genre path:' "$tmp/amb-split.err" || fail "split ambiguous message"
[[ -f "$amb/store.md" ]] || fail "failed split removed the flat file"
[[ ! -d "$amb/store" ]] || fail "failed split created a directory"
cmp -s "$amb/store.md" "$tmp/amb-store.before" || fail "failed split changed the flat file"
cmp -s "$amb/README.md" "$tmp/amb-index.before" || fail "failed split changed the index"

dupd="$tmp/dup-canon"
mkdir "$dupd"
cat >"$dupd/alpha.md" <<'EOF'
---
genre: "Alpha"
slug: "alpha"
---

# Alpha

## ADR-001 one

- id: ADR-001
- status: accepted
- 背景: b
- 決定: d
- 理由: r
- 影響: i

## ADR-001 two

- id: ADR-001
- status: accepted
- 背景: b
- 決定: d
- 理由: r
- 影響: i
EOF
set +e
bash "$INDEX" --docs "$dupd" >/dev/null 2>"$tmp/dup.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "duplicate adr should exit 1"
grep -q 'duplicate adr:' "$tmp/dup.err" || fail "duplicate adr message"
[[ ! -e "$dupd/README.md" ]] || fail "duplicate adr wrote an index"

# --new-genre と --part は同時に渡さない。新規はフラットファイルだけ。
solo="$tmp/solo-canon"
mkdir "$solo"
set +e
bash "$APPLY" --docs "$solo" --genre solo --new-genre --part hot \
  --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/newpart.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "--new-genre --part should exit 2"
grep -q 'cannot be combined with --part' "$tmp/newpart.err" || fail "--new-genre --part message"
[[ ! -e "$solo/solo" ]] || fail "--new-genre --part created a directory"
[[ ! -e "$solo/solo.md" ]] || fail "--new-genre --part created a flat file"
[[ ! -e "$solo/README.md" ]] || fail "--new-genre --part created an index"

# 索引とジャンルパスがディレクトリまたは symlink のときは、モードも中身も変えない。
refuse_unchanged() {
  local label="$1" dir="$2" err="$3"
  set +e
  bash "$INDEX" --docs "$dir" >/dev/null 2>"$err"
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label render-index should exit 1"
  set +e
  bash "$GENRES" --docs "$dir" >/dev/null 2>>"$err"
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label list-genres should exit 1"
  set +e
  bash "$APPLY" --docs "$dir" --genre alpha --new-genre --title 'Alpha' \
    --adr ADR-001 --heading h \
    --background b --decision d --reason r --impact i >/dev/null 2>>"$err"
  rc=$?
  set -e
  [[ "$rc" -eq 1 ]] || fail "$label apply should exit 1"
}

readme_dir="$tmp/readme-dir"
mkdir "$readme_dir"
mkdir -m 700 "$readme_dir/README.md"
printf 'keep\n' >"$readme_dir/README.md/marker"
refuse_unchanged "README dir" "$readme_dir" "$tmp/readme-dir.err"
grep -q 'not a file:' "$tmp/readme-dir.err" || fail "README dir message"
[[ "$(stat -c '%a' "$readme_dir/README.md")" == "700" ]] || fail "README dir mode changed"
[[ "$(cat "$readme_dir/README.md/marker")" == "keep" ]] || fail "README dir marker changed"
[[ -z "$(find "$readme_dir/README.md" -name '.adr-*' -print)" ]] || fail "README dir gained a temp file"

genre_dir="$tmp/genre-dir"
mkdir "$genre_dir"
mkdir -m 700 "$genre_dir/alpha.md"
printf 'keep\n' >"$genre_dir/alpha.md/marker"
refuse_unchanged "genre dir" "$genre_dir" "$tmp/genre-dir.err"
grep -q 'not a file:' "$tmp/genre-dir.err" || fail "genre dir message"
[[ "$(stat -c '%a' "$genre_dir/alpha.md")" == "700" ]] || fail "genre dir mode changed"
[[ "$(cat "$genre_dir/alpha.md/marker")" == "keep" ]] || fail "genre dir marker changed"
[[ ! -e "$genre_dir/README.md" ]] || fail "genre dir created an index"
[[ -z "$(find "$genre_dir/alpha.md" -name '.adr-*' -print)" ]] || fail "genre dir gained a temp file"

link_docs="$tmp/readme-link"
mkdir "$link_docs"
printf 'OLD INDEX\n' >"$tmp/elsewhere.md"
ln -s ../elsewhere.md "$link_docs/README.md"
refuse_unchanged "README symlink" "$link_docs" "$tmp/readme-link.err"
grep -q 'refusing symlink:' "$tmp/readme-link.err" || fail "README symlink message"
[[ -L "$link_docs/README.md" ]] || fail "README symlink was replaced"
[[ "$(cat "$tmp/elsewhere.md")" == "OLD INDEX" ]] || fail "README symlink target changed"
[[ ! -e "$link_docs/alpha.md" ]] || fail "README symlink apply created a genre"

# 分割ジャンルの --title は全部の part の表示名を揃える。
title_docs="$tmp/title-canon"
apply_ok --docs "$title_docs" --genre store --new-genre --title 'Store' \
  --adr ADR-001 --heading 'hot one' \
  --background b --decision d --reason r --impact i >/dev/null
apply_ok --docs "$title_docs" --genre store \
  --adr ADR-002 --heading 'cold one' \
  --background b --decision d --reason r --impact i >/dev/null
printf '%s\n' 'hot ADR-001' 'cold ADR-002' >"$tmp/title.map"
bash "$SPLIT" --docs "$title_docs" --genre store --map "$tmp/title.map" >/dev/null
apply_ok --replace --docs "$title_docs" --genre store --part hot --title 'New Store' \
  --adr ADR-001 --heading 'hot one' \
  --background b --decision 'renamed' --reason r --impact i >/dev/null
titles="$(grep -h '^genre:' "$title_docs"/store/*.md | sort -u)"
[[ "$titles" == 'genre: "New Store"' ]] || fail "split titles diverged: [$titles]"
rows="$(index_rows "$title_docs/README.md")"
grep -qF $'New Store\tADR-001\thot one\taccepted\tstore/hot.md' <<<"$rows" || fail "renamed hot index: [$rows]"
grep -qF $'New Store\tADR-002\tcold one\taccepted\tstore/cold.md' <<<"$rows" || fail "renamed cold index: [$rows]"
while IFS="$(printf '\t')" read -r genre _rest; do
  [[ -n "$genre" ]] || continue
  [[ "$genre" == "New Store" ]] || fail "index genre cell: [$genre]"
done <<<"$rows"
genres="$(bash "$GENRES" --docs "$title_docs")"
[[ "$genres" == $'store\tNew Store\tdir' ]] || fail "list-genres title: [$genres]"
[[ "$(stat -c '%a' "$title_docs/store/hot.md")" == "644" ]] || fail "renamed hot mode"
[[ "$(stat -c '%a' "$title_docs/store/cold.md")" == "644" ]] || fail "renamed cold mode"

# 表示名のタブは genre: で空白になる。改行と CR は断る。
ws_docs="$tmp/ws-canon"
apply_ok --docs "$ws_docs" --genre tab --new-genre --title $'a\tc' \
  --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null
grep -qxF 'genre: "a c"' "$ws_docs/tab.md" || fail "tab in the title: [$(grep '^genre:' "$ws_docs/tab.md")]"
for title in $'a\nc' $'a\rc'; do
  rc=0
  bash "$APPLY" --docs "$ws_docs" --genre line --new-genre --title "$title" \
    --adr ADR-001 --heading h \
    --background b --decision d --reason r --impact i >/dev/null 2>"$tmp/title.err" || rc=$?
  [[ "$rc" -eq 1 ]] || fail "line break in the title should exit 1: $rc"
  [[ "$(cat "$tmp/title.err")" == "apply-adr: title must be one line" ]] || fail "line break message: $(cat "$tmp/title.err")"
  [[ ! -e "$ws_docs/line.md" ]] || fail "line break in the title created a file"
done

# バックスラッシュと引用符を含む表示名は、書き込みと読み戻しで一致する。
slash_docs="$tmp/slash-canon"
apply_ok --docs "$slash_docs" --genre slash --new-genre --title 'A\B' \
  --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null
apply_ok --docs "$slash_docs" --genre quote --new-genre --title 'A"B' \
  --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i >/dev/null
grep -qF "$(printf 'genre: "A\\\\B"')" "$slash_docs/slash.md" || fail "backslash frontmatter"
grep -qF "$(printf '# A\\B')" "$slash_docs/slash.md" || fail "backslash heading"
grep -qF 'genre: "A\"B"' "$slash_docs/quote.md" || fail "quote frontmatter"
genres="$(bash "$GENRES" --docs "$slash_docs")"
expected_genres="$(printf 'quote\tA"B\tfile\nslash\tA\\B\tfile')"
[[ "$genres" == "$expected_genres" ]] || fail "list-genres escapes: [$genres]"
rows="$(index_rows "$slash_docs/README.md")"
grep -qF "$(printf 'A\\\\B\tADR-001\th\taccepted\tslash.md')" <<<"$rows" || fail "backslash index: [$rows]"
if grep -qF "$(printf 'A\\\\\\\\B')" <<<"$rows"; then
  fail "index doubled the backslash twice"
fi
grep -qF $'A"B\tADR-001\th\taccepted\tquote.md' <<<"$rows" || fail "quote index: [$rows]"

# --- --supersedes: 覆したときは新 id を振り、旧 ADR を superseded で残す ---
sup_docs="$tmp/supersede-canon"
apply_ok --docs "$sup_docs" --genre alpha --new-genre --title 'Alpha' \
  --adr ADR-001 --heading 'old rule' \
  --background b --decision OLDRULE --reason r --impact i \
  --source 'sup-a D-001' >/dev/null
apply_ok --docs "$sup_docs" --genre alpha --adr ADR-002 --heading 'new rule' \
  --background b2 --decision NEWRULE --reason r2 --impact i2 \
  --source 'sup-b D-001' --supersedes 'ADR-001' >/dev/null

# 旧 ADR の節は残り、status の直後に superseded-by が1行だけ入る
[[ "$(grep -c '^## ADR-001 ' "$sup_docs/alpha.md")" -eq 1 ]] || fail "supersede duplicated ADR-001"
[[ "$(grep -c '^## ADR-002 ' "$sup_docs/alpha.md")" -eq 1 ]] || fail "supersede did not add ADR-002"
[[ "$(grep -c '^- status: superseded$' "$sup_docs/alpha.md")" -eq 1 ]] || fail "superseded status count"
[[ "$(grep -c '^- superseded-by: ADR-002$' "$sup_docs/alpha.md")" -eq 1 ]] || fail "superseded-by count"
awk '
  /^## ADR-001 / { f = 1 }
  f && /^- status: superseded$/ { getline; if ($0 == "- superseded-by: ADR-002") ok = 1; exit }
  END { exit(ok ? 0 : 1) }
' "$sup_docs/alpha.md" || fail "superseded-by is not right after the status line"
grep -qF -- '- 決定: OLDRULE' "$sup_docs/alpha.md" || fail "supersede dropped the old decision body"
grep -qF -- '- source: sup-a D-001' "$sup_docs/alpha.md" || fail "supersede dropped the old source"
grep -qF -- '- 決定: NEWRULE' "$sup_docs/alpha.md" || fail "supersede dropped the new decision"
grep -q '^- status: accepted$' "$sup_docs/alpha.md" || fail "new ADR is not accepted"
rows="$(index_rows "$sup_docs/README.md")"
grep -qF $'Alpha\tADR-001\told rule\tsuperseded\talpha.md' <<<"$rows" || fail "superseded index row: [$rows]"
grep -qF $'Alpha\tADR-002\tnew rule\taccepted\talpha.md' <<<"$rows" || fail "accepted index row: [$rows]"

# 同じ --supersedes を2回実行しても superseded-by は増えない
apply_ok --docs "$sup_docs" --genre alpha --adr ADR-002 --heading 'new rule' \
  --background b2 --decision NEWRULE --reason r2 --impact i2 \
  --source 'sup-b D-001' --supersedes 'ADR-001' --replace >/dev/null
[[ "$(grep -c '^- superseded-by:' "$sup_docs/alpha.md")" -eq 1 ]] || fail "rerun duplicated superseded-by"
[[ "$(grep -c '^- status: superseded$' "$sup_docs/alpha.md")" -eq 1 ]] || fail "rerun duplicated the superseded status"

# --adr と同じ id、--new-genre との併用は usage error。どちらも何も作らない
cp "$sup_docs/alpha.md" "$tmp/sup-before.md"
cp "$sup_docs/README.md" "$tmp/sup-before-README.md"
set +e
bash "$APPLY" --docs "$sup_docs" --genre alpha --adr ADR-002 --heading h \
  --background b --decision d --reason r --impact i \
  --supersedes 'ADR-002' >/dev/null 2>"$tmp/sup-same.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "--supersedes repeating --adr should exit 2"
grep -q -- '--supersedes must not repeat --adr' "$tmp/sup-same.err" || fail "same id message"
set +e
bash "$APPLY" --docs "$sup_docs" --genre fresh --new-genre --adr ADR-001 --heading h \
  --background b --decision d --reason r --impact i \
  --supersedes 'ADR-001' >/dev/null 2>"$tmp/sup-new.err"
rc=$?
set -e
[[ "$rc" -eq 2 ]] || fail "--new-genre with --supersedes should exit 2"
grep -q -- '--new-genre cannot be combined with --supersedes' "$tmp/sup-new.err" || fail "new-genre message"
[[ ! -e "$sup_docs/fresh.md" ]] || fail "--new-genre with --supersedes created a genre"
cmp -s "$sup_docs/alpha.md" "$tmp/sup-before.md" || fail "usage errors changed the genre"
cmp -s "$sup_docs/README.md" "$tmp/sup-before-README.md" || fail "usage errors changed the index"

# 存在しない id、status の無い節、別 part の id は書かずに失敗する
set +e
bash "$APPLY" --docs "$sup_docs" --genre alpha --adr ADR-003 --heading h \
  --background b --decision d --reason r --impact i \
  --supersedes 'ADR-009' >/dev/null 2>"$tmp/sup-missing.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "unknown superseded id should exit 1"
grep -q 'superseded adr not in file: ADR-009' "$tmp/sup-missing.err" || fail "unknown id message"

nostat="$tmp/sup-nostat"
mkdir "$nostat"
cat >"$nostat/alpha.md" <<'EOF'
## ADR-001 one

- id: ADR-001
- 背景: b
EOF
set +e
bash "$APPLY" --docs "$nostat" --genre alpha --adr ADR-002 --heading h \
  --background b --decision d --reason r --impact i \
  --supersedes 'ADR-001' >/dev/null 2>"$tmp/sup-nostat.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "status-free superseded adr should exit 1"
grep -q 'superseded adr has no status: ADR-001' "$tmp/sup-nostat.err" || fail "no status message"
grep -q '^## ADR-002 ' "$nostat/alpha.md" && fail "failed supersede wrote the new adr" || true
[[ ! -e "$nostat/README.md" ]] || fail "failed supersede wrote the index"

part_docs="$tmp/sup-part"
apply_ok --docs "$part_docs" --genre store --new-genre --title 'Store' \
  --adr ADR-001 --heading 'hot one' \
  --background b --decision d --reason r --impact i >/dev/null
apply_ok --docs "$part_docs" --genre store --adr ADR-002 --heading 'cold one' \
  --background b --decision d --reason r --impact i >/dev/null
printf '%s\n' 'hot ADR-001' 'cold ADR-002' >"$tmp/sup-part.map"
bash "$SPLIT" --docs "$part_docs" --genre store --map "$tmp/sup-part.map" >/dev/null
cp "$part_docs/store/hot.md" "$tmp/sup-hot-before.md"
cp "$part_docs/store/cold.md" "$tmp/sup-cold-before.md"
cp "$part_docs/README.md" "$tmp/sup-part-before.md"
set +e
bash "$APPLY" --docs "$part_docs" --genre store --part cold --adr ADR-003 --heading h \
  --background b --decision d --reason r --impact i \
  --supersedes 'ADR-001' >/dev/null 2>"$tmp/sup-part.err"
rc=$?
set -e
[[ "$rc" -eq 1 ]] || fail "cross-part supersede should exit 1"
grep -q 'adr is in another part: hot' "$tmp/sup-part.err" || fail "cross-part message"
cmp -s "$part_docs/store/hot.md" "$tmp/sup-hot-before.md" || fail "cross-part supersede changed hot"
cmp -s "$part_docs/store/cold.md" "$tmp/sup-cold-before.md" || fail "cross-part supersede changed cold"
cmp -s "$part_docs/README.md" "$tmp/sup-part-before.md" || fail "cross-part supersede changed the index"


echo "test-apply-adr: OK"
