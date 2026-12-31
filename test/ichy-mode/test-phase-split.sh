#!/usr/bin/env bash
# 大きな要件をフェーズに分け、全フェーズの ASK を in-progress のまま残して端末の ichy-durable を案内する、という契約。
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
has_text "$rule" 'ASK を作る前に、案を1回だけ出す。' 'フェーズへの分割'
has_text "$rule" '自由記述は案への修正として受け、反映して進む。' 'フェーズへの分割'
has_text "$rule" '全フェーズの ASK を質問より前に作る。レビュータイトルはフェーズ1の題名。' 'フェーズへの分割'
# 次のセッションが ASK だけで始められる
has_text "$rule" '`- フェーズ: <n>/<総数>`、全フェーズの題名（実施順）、このフェーズの範囲、範囲外（どのフェーズで行うか）、前のフェーズへの依存' 'フェーズへの分割'
has_text "$rule" '全体の回答は、受けたターンで全フェーズの ASK に記録する。' 'フェーズへの分割'
# 質問の時期と status
has_text "$rule" '質問はしない（全体の質問も含め）。' 'フェーズへの分割'
has_text "$rule" '全体に関わる未決の論点は、フェーズ1の ASK に `（全体）` を付けて未回答のまま残し、各フェーズの ASK へは写さない。' 'フェーズへの分割'
! grep -qF '全体に関わる未決の論点は、各フェーズの ASK に未回答のまま残す' "$mode" || fail 'overall questions must be recorded only in phase 1 with （全体）'
has_text "$rule" '後のフェーズ固有の質問は、そのフェーズを始めるときに聞く。' 'フェーズへの分割'
has_text "$rule" '全フェーズの ASK は `in-progress` のまま残す（分割案への答えは記録する）。`ready` にはしない。' 'フェーズへの分割'
# 進める範囲、前のフェーズ、再分割
has_text "$rule" 'フェーズ1は起動せず、実装もしない。' 'フェーズへの分割'
has_text "$rule" '端末で `ichy-durable` を実行して続きを準備・実行するよう案内する。' 'フェーズへの分割'
has_text "$rule" '`in-progress` か `ready` の残りのフェーズの ASK があるときだけ、端末で `ichy-durable` を実行するよう案内し' 'フェーズへの分割'
has_text "$rule" '分割直後は全フェーズの ASK を残りとして案内する。' 'フェーズへの分割'
has_text "$rule" '残りの ASK が0件になったときは案内しない。' 'フェーズへの分割'
! grep -qF '報告: 端末で `ichy-durable` を実行するよう案内する。' "$mode" || fail 'the durable hint must be conditional on remaining phases'
for old in \
  'フェーズ1だけを標準パターンの終わりまで進めて止まる。' \
  '全体に関わる質問とフェーズ1固有の質問だけ'; do
  if grep -qF -- "$old" "$mode"; then
    fail "the old phase-split wording must be gone: $old"
  fi
done
steps_t="$(section "$mode" '## 手順')"
patterns_t="$(section "$mode" '## 標準パターン')"
has_text "$steps_t" 'フェーズに分けたときは、実装フェーズの順序を計画しない。分割案の確認と全フェーズの ASK の作成で止まる（「フェーズへの分割」）。' '手順'
has_text "$steps_t" 'フェーズに分けたときは、進めるフェーズの題名を決めない。' '手順'
has_text "$patterns_t" '後からフェーズを始めるときは、そのフェーズの1つにこの行を適用する。' '標準パターン'
for old in 'フェーズ1だけ' '次のセッションで選ぶ' '`execute` に渡す仕様タイトルと揃える'; do
  if grep -qF -- "$old" "$mode"; then
    fail "the old phase-split wording must be gone: $old"
  fi
done
gate="$(section "$mode" '## セッショントーク')"
has_text "$gate" '分けるとき、レビュータイトルはフェーズ1の題名になり、質問と ASK の作り方と閉じ方はその節が優先する。' 'セッショントーク'
has_text "$gate" '分けたときは質問せず、フェーズ1も起動しない（「フェーズへの分割」）。' 'セッショントーク'
has_text "$rule" '1. `前のフェーズ「<題名>」を先に進める` 2. `選んだフェーズを進める`' 'フェーズへの分割'
has_text "$rule" '`- フェーズ:` がある ASK を使うとき。' 'フェーズへの分割'
has_text "$rule" '分割し直さず、新しい ASK も作らない。' 'フェーズへの分割'
# 前のフェーズを選び直したときの続き、飛ばしたときの全体の質問、題名での依頼
has_text "$rule" '最新 REVIEW が解決済みでも、最新の SPEC を `spec-pending` の再開として扱う（`ready` か `implementing` なら `execute`（実装のみ）から、`implemented` なら `review` から始める）' 'フェーズへの分割'
# 仕様のレビューの指摘が解決しても、implemented 以外なら蒸留と掃除に進まない。入り口は問わない
has_text "$rule" '`next=retro` なら、依頼と再開の状態を問わず、`retro` の前に最新 SPEC' 'フェーズへの分割'
has_text "$rule" '`implemented` でなければ（`superseded` でない SPEC が無いときも含む）、実装が終わっていないので、`retro` にも `cleanup` にも進まない。' 'フェーズへの分割'
has_text "$rule" '`ready` なら `execute`（実装のみ）を起動し、ほかの `status` なら「未完了セッション」の `spec-pending` で続け、SPEC が無ければその ASK の行を選んだときと同じ。' 'フェーズへの分割'
has_text "$rule" '既に `execute` を起動していたときも、起動し直さず同じように止まる。' 'フェーズへの分割'
has_text "$(section "$mode" '## 手順')" '（フェーズの ASK を持つセッションでは、先に「フェーズへの分割」' '手順'
has_text "$(section "$mode" '## 未完了セッション')" '最新の SPEC が `implemented` でなければ、ループ出口に進まない' '未完了セッション'
has_text "$(section "$mode" '## 未完了セッション')" '- `draft`、`implementing`、`blocked` は、その SPEC で `execute` を続ける。' '未完了セッション'
has_text "$rule" '`--request implement` と、実装後の初回 `review` が作った REVIEW を `--start` として渡す' 'フェーズへの分割'
has_text "$rule" 'フェーズの ASK が無いセッションでは、最新 SPEC が `ready` か `implementing` のときだけこの規則を使う。ほかの `status`、または SPEC が無いときは、通常のループ出口に進む。' 'フェーズへの分割'
! grep -qF 'フェーズの ASK が無いセッションでは、この規則を使わない。' "$mode" || fail "the old phase-only rule must be gone"
has_text "$(section "$mode" '## 手順')" '書きかけの REVIEW から再開したときと、最新の SPEC が `ready` か `implementing` のときも同じである）' '手順'
has_text "$(section "$mode" '## 未完了セッション')" 'フェーズの ASK が無いセッションでも、最新の SPEC が `ready` か `implementing` なら進まない。' '未完了セッション'
for s in '## 手順' '## 未完了セッション'; do
  has_text "$(section "$mode" "$s")" '「フェーズへの分割」の「仕様のレビューの続き」' "$s"
done
has_text "$rule" '未回答の `（全体）` があれば、選んだフェーズの質問より先に聞く。' 'フェーズへの分割'
has_text "$rule" '回答は `in-progress` の全フェーズに記録し' 'フェーズへの分割'
has_text "$rule" '一覧の行でも題名でも行う' 'フェーズへの分割'
has_text "$(section "$mode" '## セッショントーク')" 'claim の取得と起動より先に、前のフェーズの確認をする（「フェーズへの分割」）' 'セッショントーク'
# 順序の変更と取りやめ
has_text "$rule" '回答が範囲だけを変えるときは、全フェーズの記述をその回答に合わせて直す。' 'フェーズへの分割'
has_text "$rule" '番号を新しい実施順に1から振り直す。' 'フェーズへの分割'
has_text "$rule" '要らない ASK も `abandoned`。' 'フェーズへの分割'
# commit-mode ごとの扱い
has_text "$rule" '`git cat-file -e "origin/<作業ブランチ>:<リポジトリ相対パス>"` と `git diff --quiet "origin/<作業ブランチ>" -- <ASK>` がどちらも exit 0' 'フェーズへの分割'
has_text "$rule" '「着手の前に、この ASK をコミットして作業ブランチにプッシュする」' 'フェーズへの分割'
has_text "$rule" '残りの ASK（`in-progress` か `ready`）を「セッション完了のコミット」に含める。' 'フェーズへの分割'
has_text "$rule" '- `none`: コミットしない。' 'フェーズへの分割'

# 他の節から辿れる
for s in '## 選択肢の提示' '## 手順' '## セッショントーク' '## 標準パターン' '## セッション完了のコミット' '## やらないこと'; do
  has_text "$(section "$mode" "$s")" '「フェーズへの分割」' "$s"
done
# 報告の例はコードフェンスの中に ## を含むので、節の見出しから末尾までを見る
report="$(awk '$0 == "## 報告フォーマット" { f=1 } f { print }' "$mode")"
has_text "$report" '残りのフェーズを `残` に書く（「フェーズへの分割」）' '報告フォーマット'

# 関連スキル
has_text "$(cat skills/ichy-execute/SKILL.md)" '`pr` に限り、実装の差分が無くても、着手の前にその ASK だけをコミットしてプッシュする' 'ichy-execute'
has_text "$(cat skills/ichy-execute/SKILL.md)" 'そのフェーズの範囲だけを SPEC にする。' 'ichy-execute'
has_text "$(cat shared/hosts.md)" '着手の前にその ASK をコミットしてプッシュする' 'hosts.md'
# チャットの分割は in-progress で残し、端末の対話（ichy-autonomous）では ready にする
has_text "$(cat skills/ichy-ask/SKILL.md)" 'チャットで分割したときは、固有の質問をそのフェーズの開始時に聞くので、それまで `in-progress` で残す。端末の対話（`ichy-autonomous`）で分割したとき、または残っているフェーズの ASK を端末の対話で選んだときは、固有の質問をその対話の中で聞き、`ready` にする。' 'ichy-ask'
has_text "$(cat skills/ichy-ask/SKILL.en.md)" 'When the split happens in chat, unique questions are asked when that phase starts, so the ASK stays `in-progress` until then. When the split happens in the terminal dialogue (`ichy-autonomous`), or a remaining phase ASK is selected in that dialogue, its unique questions are asked there and it becomes `ready`.' 'ichy-ask (en)'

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

# 仕様のレビューまで終えて止まったフェーズ1は、未完了セッションには出ないが、ファイルは残る
slug1="$(slug "フェーズ1 $long")"
s="$tmpd/spec-only"
mkdir -p "$s/.pistack/sessions"
cp "${asks[1]}" "${asks[2]}" "$s/.pistack/sessions/"
bash "$ROOT/skills/ichy-ask/scripts/finalize-ask.sh" "$s/.pistack/sessions/${asks[1]##*/}" --status done >/dev/null
spec="$s/.pistack/sessions/2026-01-01-$slug1-002-SPEC.md"
printf -- '---\nstatus: ready\n---\n' >"$spec"
printf -- '---\nstatus: ok\n---\n\n# レビュー\n' >"$s/.pistack/sessions/2026-01-01-$slug1-003-REVIEW.md"
got="$(cd "$s" && bash "$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh")"
[[ "$got" == "no open session" ]] || fail "a reviewed spec must not be an open session: [$got]"
got="$(cd "$s" && bash "$ROOT/skills/ichy-cleanup/scripts/latest-session-file.sh" --slug "$slug1" --kind SPEC)"
[[ "$got" -ef "$spec" ]] || fail "the ready SPEC must be found by slug: [$got]"

# 仕様のレビューに指摘が残るフェーズは review-open に出る。指摘が解決すると loop-next.sh は
# SPEC の status に関係なく retro を返す。implemented と読めるのは、実装済みのときだけ
finding() { # <状態>
  printf -- '---\nstatus: open\n---\n\n## 指摘事項\n\n### R-001 [high] 仕様の抜け\n- 場所: a:1\n- 問題: x\n- 状態: %s\n' "$1"
}
r1="$s/.pistack/sessions/2026-01-01-$slug1-003-REVIEW.md"
r2="$s/.pistack/sessions/2026-01-01-$slug1-004-REVIEW.md"
for st in draft ready implementing blocked superseded none implemented; do
  rm -f "$spec" "$r2"
  [[ "$st" == none ]] || printf -- '---\nstatus: %s\n---\n' "$st" >"$spec"
  finding open >"$r1"
  got="$(cd "$s" && bash "$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh" | cut -f1,2)"
  [[ "$got" == "review-open"$'\t'"$slug1" ]] || fail "$st: a review with must-fix must be review-open: [$got]"
  finding fixed >"$r1"
  printf -- '---\nstatus: ok\n---\n\n# レビュー\n' >"$r2"
  for req in resume review-fix; do
    got="$(bash "$ROOT/skills/ichy-mode/scripts/loop-next.sh" --request "$req" --start "$r1" --latest "$r2")"
    [[ "$got" == "next=retro"* ]] || fail "$st: the resolved $req loop must reach its exit: [$got]"
  done
  latest="$(cd "$s" && bash "$ROOT/skills/ichy-cleanup/scripts/latest-session-file.sh" --slug "$slug1" --kind SPEC 2>/dev/null)" || latest=""
  case "$st" in
    superseded | none) [[ -z "$latest" ]] || fail "$st: no SPEC must be found: [$latest]" ;;
    *) grep -qx "status: $st" "$latest" || fail "$st: the latest SPEC must keep its status: [$latest]" ;;
  esac
done

# プッシュ済みの確認は、コミットもプッシュもされていない ASK を通さない
pushed() { # <repo> <リポジトリ相対パス>
  git -C "$1" cat-file -e "origin/work:$2" 2>/dev/null &&
    git -C "$1" diff --quiet "origin/work" -- "$2" 2>/dev/null
}
p="$tmpd/p"
ask=".pistack/sessions/${asks[2]##*/}"
git init -q --bare "$tmpd/remote.git"
git clone -q "$tmpd/remote.git" "$p" 2>/dev/null
git -C "$p" config user.email t@example.com
git -C "$p" config user.name t
git -C "$p" config commit.gpgsign false
git -C "$p" checkout -q -b work
mkdir -p "$p/.pistack/sessions"
cp "${asks[2]}" "$p/$ask"
git -C "$p" add -A
git -C "$p" commit -qm ask
! pushed "$p" "$ask" || fail "a branch missing on the remote must not count as pushed"
git -C "$p" -c push.negotiate=false push -q origin work
pushed "$p" "$ask" || fail "a pushed ASK must count as pushed"
printf '\n追記\n' >>"$p/$ask"
! pushed "$p" "$ask" || fail "an edited ASK must not count as pushed"
ask=".pistack/sessions/${asks[3]##*/}"
printf '.pistack/\n' >"$p/.gitignore"
cp "${asks[3]}" "$p/$ask"
git -C "$p" check-ignore -q "$ask" || fail "the fixture must be ignored"
! pushed "$p" "$ask" || fail "an ignored ASK must not count as pushed"

# フェーズ1を実装し、レビューまで終えた状態にする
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

# 完了のコミットに残りのフェーズの ASK も入り、範囲外に出ない
(cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/session-commit.sh" --scope "$tmpd/scope" \
  --subject 'feat: フェーズ1' --add "$retro" --add "${asks[2]}" --add "${asks[3]}") >"$tmpd/commit"
grep -q '^commit=[0-9a-f]' "$tmpd/commit" || fail "phase 1 must be committed: $(cat "$tmpd/commit")"
files="$(git -C "$w" -c core.quotePath=false show --name-only --format= HEAD | sort)"
want="$(printf '%s\n' ".pistack/retrospecives/$day-$slug1-RETRO.md" src/a.ts \
  ".pistack/sessions/${asks[2]##*/}" ".pistack/sessions/${asks[3]##*/}" | sort)"
[[ "$files" == "$want" ]] || fail "the commit must hold phase 1 and the remaining ASKs: [$files]"
if grep -q '^out' "$tmpd/commit"; then
  fail "the remaining ASKs must not be reported as outside: $(cat "$tmpd/commit")"
fi

# コミット済みの ASK を取りやめたら、次の完了コミットに入る
bash "$ROOT/skills/ichy-ask/scripts/finalize-ask.sh" "${asks[3]}" --status abandoned >/dev/null
printf 'a3\n' >"$w/src/a.ts"
printf 'in\tsrc/a.ts\nout\t%s\n' ".pistack/sessions/${asks[3]##*/}" >"$tmpd/scope2"
(cd "$w" && bash "$ROOT/skills/ichy-mode/scripts/session-commit.sh" --scope "$tmpd/scope2" \
  --subject 'feat: 次' --add "${asks[3]}") >"$tmpd/commit2"
git -C "$w" show "HEAD:.pistack/sessions/${asks[3]##*/}" | grep -xF 'status: abandoned' >/dev/null ||
  fail "an abandoned tracked ASK must be committed: $(cat "$tmpd/commit2")"

# フェーズに分けていないセッション: 解決済みの ready の SPEC は一覧に出ないが、題名から引ける
title="仕様だけ先に止めた作業"
tslug="$(slug "$title")"
n="$tmpd/no-phase"
mkdir -p "$n/.pistack/sessions"
nask="$n/.pistack/sessions/2026-01-01-$tslug-001-ASK.md"
nspec="$n/.pistack/sessions/2026-01-01-$tslug-002-SPEC.md"
printf -- '---\ntitle: "%s"\nstatus: done\n---\n' "$title" >"$nask"
printf -- '---\nstatus: ready\n---\n' >"$nspec"
printf -- '---\nstatus: ok\n---\n\n# レビュー\n' >"$n/.pistack/sessions/2026-01-01-$tslug-003-REVIEW.md"
got="$(cd "$n" && bash "$ROOT/skills/ichy-cleanup/scripts/pick-resume-session.sh")"
[[ "$got" == "no open session" ]] || fail "a reviewed spec without phases must not be open: [$got]"
got="$(cd "$n" && bash "$ROOT/skills/ichy-cleanup/scripts/list-open-sessions.sh")"
[[ "$got" != *"$tslug"* ]] || fail "a reviewed spec must not be listed: [$got]"
got="$(cd "$n" && bash "$ROOT/skills/ichy-cleanup/scripts/latest-session-file.sh" --slug "$tslug" --kind SPEC)"
[[ "$got" -ef "$nspec" ]] || fail "the ready SPEC must be found by title: [$got]"
got="$(cd "$n" && bash "$ROOT/skills/ichy-ask/scripts/find-ask.sh" --title "$title" --status done,ready)"
[[ "$got" == *"${nask##*/}"* ]] || fail "the ASK must be found by title: [$got]"

echo "test-phase-split: OK"
