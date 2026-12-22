#!/usr/bin/env bash
# 大きな要件をフェーズに分け、フェーズごとに ASK を残して最初のフェーズだけを進める、という契約。
# 文書の決まりと、その決まりが頼るスクリプトの振る舞い（slug、並び、cleanup、コミット）を検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-phase-split: FAIL: $*" >&2
  exit 1
}

section() {
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() {
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

mode="skills/ichy-mode/SKILL.md"
rule="$(section "$mode" '## フェーズへの分割')"
[[ -n "$rule" ]] || fail "SKILL.md lacks ## フェーズへの分割"

# 判断は例で示し、迷ったら分けない。仕様の委譲とは別の判断
has_text "$rule" '件数や行数の閾値も、点数の表も作らない。' 'フェーズへの分割'
has_text "$rule" '判断が付かないときは分割しない。' 'フェーズへの分割'
has_text "$rule" '- 大きい例: ' 'フェーズへの分割'
has_text "$rule" '- 大きくない例: ' 'フェーズへの分割'
has_text "$rule" '仕様の委譲はフェーズの中であらためて判断する。' 'フェーズへの分割'
# 確認は1回。ASK はそのあとに作る
has_text "$rule" 'ASK を作る前に、案をチャットに1回だけ出す。' 'フェーズへの分割'
has_text "$rule" '自由記述は案への修正として受け、反映して進む。' 'フェーズへの分割'
has_text "$rule" '全フェーズの ASK を質問より前に作る。レビュータイトルはフェーズ1の題名になる。' 'フェーズへの分割'
# 次のセッションが ASK だけで始められる
has_text "$rule" '`- フェーズ: <n>/<総数>` の行、全フェーズの題名の一覧（実施順）、このフェーズの範囲、範囲外（どのフェーズで行うか）、前のフェーズへの依存' 'フェーズへの分割'
has_text "$rule" '全体の回答は、受けたターンで全フェーズの ASK に `append-ask-answer.sh` で記録する。' 'フェーズへの分割'
# 質問の時期と status
has_text "$rule" '後のフェーズに固有の質問は、そのフェーズを始めるときに聞く。' 'フェーズへの分割'
has_text "$rule" '固有の質問が残らない ASK は `finalize-ask.sh --status ready` にし、残る ASK は `in-progress` で残す。' 'フェーズへの分割'
# 進める範囲、前のフェーズ、再分割
has_text "$rule" 'フェーズ1だけを依頼の標準パターンの終わりまで進めて止まる。' 'フェーズへの分割'
has_text "$rule" '1. `前のフェーズ「<題名>」を先に進める` 2. `選んだフェーズを進める`' 'フェーズへの分割'
has_text "$rule" '`## 前提` に `- フェーズ:` の行がある ASK を使うとき。' 'フェーズへの分割'
has_text "$rule" '分割し直さず、新しい ASK も作らない。' 'フェーズへの分割'
# commit-mode ごとの扱い
has_text "$rule" '「着手の前に、この ASK をコミットして作業ブランチにプッシュする」' 'フェーズへの分割'
has_text "$rule" '残りのフェーズの ASK は「セッション完了のコミット」に入れない。' 'フェーズへの分割'
has_text "$rule" '- `none`: コミットしない。' 'フェーズへの分割'

# 他の節から辿れる
for s in '## 選択肢の提示' '## 手順' '## 序盤ゲート' '## 標準パターン' '## セッション完了のコミット' '## やらないこと'; do
  has_text "$(section "$mode" "$s")" '「フェーズへの分割」' "$s"
done
# 報告の例はコードフェンスの中に ## を含むので、節の見出しから末尾までを見る
report="$(awk '$0 == "## 報告フォーマット" { f=1 } f { print }' "$mode")"
has_text "$report" '残りのフェーズを `残` に書く（「フェーズへの分割」）' '報告フォーマット'

# 関連スキル
has_text "$(cat skills/ichy-execute/SKILL.md)" '`pr` に限り、実装の差分が無くても、着手の前にその ASK だけをコミットしてプッシュする' 'ichy-execute'
has_text "$(cat skills/ichy-execute/SKILL.md)" 'そのフェーズの範囲だけを SPEC にする。' 'ichy-execute'
has_text "$(cat shared/hosts.md)" '着手の前にその ASK をコミットしてプッシュする' 'hosts.md'
has_text "$(cat skills/ichy-ask/SKILL.md)" 'それまで `in-progress` で残す。' 'ichy-ask'

# 番号が先頭なら40文字の切り捨てに残り、末尾なら同じ slug に潰れる
slug() { bash "$ROOT/skills/ichy-cleanup/scripts/session-slug.sh" "$1"; }
long="とても長い題名の大きな要件を一つのセッションで終わらせずに順番に進めるための新しい認証基盤への移行"
[[ "$(slug "フェーズ1 $long")" != "$(slug "フェーズ2 $long")" ]] || fail "leading numbers must keep slugs apart"
[[ "$(slug "$long フェーズ1")" == "$(slug "$long フェーズ2")" ]] || fail "the long title must be cut before a trailing number"

# フェーズの ASK を作り、承認だけを記録する。作る順は並びに効かない
w="$tmpd/w"
mkdir -p "$w/src"
git -C "$w" init -q
git -C "$w" config user.email t@example.com
git -C "$w" config user.name t
git -C "$w" config commit.gpgsign false
printf 'a\n' >"$w/src/a.ts"
git -C "$w" add -A
git -C "$w" commit -qm init
asks=()
for n in 3 1 2; do
  f="$(cd "$w" && ASK_DIR='' bash "$ROOT/skills/ichy-ask/scripts/new-ask-file.sh" "フェーズ$n $long")"
  bash "$ROOT/skills/ichy-ask/scripts/append-ask-answer.sh" "$f" \
    --question "この分割案で進めるか" --answer "この分割案で進める" >/dev/null
  asks[n]="$f"
done
for n in 1 3; do
  bash "$ROOT/skills/ichy-ask/scripts/finalize-ask.sh" "${asks[n]}" --status ready >/dev/null ||
    fail "an ASK with only the approval must close with ready"
done

# in-progress と ready が混ざっても、一覧も番号もフェーズの順
want="$(printf '%s\n' "${asks[1]}" "${asks[2]}" "${asks[3]}")"
got="$(cd "$w" && bash "$ROOT/skills/ichy-cleanup/scripts/list-in-progress-asks.sh" | cut -f3)"
[[ "$got" == "$want" ]] || fail "phases must be listed in order: [$got]"
menu="$(cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/request-menu.sh" build)"
got="$(awk -F'\t' '$2 == "ask" { print $1 "\t" $5 }' <<<"$menu")"
want="$(printf '1\t%s\n2\t%s\n3\t%s\n' "${asks[1]}" "${asks[2]}" "${asks[3]}")"
[[ "$got" == "$want" ]] || fail "menu numbers must follow the phases: [$menu]"

# フェーズ1を実装し、レビューまで終えた状態にする
slug1="$(slug "フェーズ1 $long")"
bash "$ROOT/skills/ichy-ask/scripts/finalize-ask.sh" "${asks[1]}" --status done >/dev/null
day="$(basename "${asks[1]}")"
day="${day:0:10}"
printf -- '---\nstatus: implemented\n---\n\n## 9. 実装メモ\n\n- 変更ファイル: `src/a.ts`\n' \
  >"$w/.pistack/sessions/$day-$slug1-002-SPEC.md"
review="$w/.pistack/sessions/$day-$slug1-003-REVIEW.md"
printf -- '---\nstatus: ok\n---\n\n# レビュー\n' >"$review"
printf 'a2\n' >"$w/src/a.ts"
mkdir -p "$w/.pistack/retrospecives"
retro="$w/.pistack/retrospecives/$day-$slug1-RETRO.md"
printf -- '---\nslug: "%s"\nsession_date: %s\n---\n' "$slug1" "$day" >"$retro"
(cd "$w" && bash "$ROOT/skills/ichy-cleanup/scripts/session-scope.sh" --slug "$slug1") >"$tmpd/scope"

# cleanup はフェーズ1だけを消す
(cd "$w" && bash "$ROOT/skills/ichy-cleanup/scripts/cleanup-reviews.sh" --apply "$review") >"$tmpd/cleanup" 2>&1 ||
  fail "cleanup failed: $(cat "$tmpd/cleanup")"
[[ ! -e "$review" && ! -e "${asks[1]}" ]] || fail "phase 1 must be deleted: $(cat "$tmpd/cleanup")"
[[ -f "${asks[2]}" && -f "${asks[3]}" ]] || fail "the remaining phases must stay"

# 完了のコミットに残りのフェーズの ASK は入らない
(cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/session-commit.sh" --scope "$tmpd/scope" \
  --subject 'feat: フェーズ1' --add "$retro") >"$tmpd/commit"
grep -q '^commit=[0-9a-f]' "$tmpd/commit" || fail "phase 1 must be committed: $(cat "$tmpd/commit")"
files="$(git -C "$w" -c core.quotePath=false show --name-only --format= HEAD | sort)"
want="$(printf '%s\n' ".pistack/retrospecives/$day-$slug1-RETRO.md" src/a.ts | sort)"
[[ "$files" == "$want" ]] || fail "the commit must hold phase 1 only: [$files]"

echo "test-phase-split: OK"
