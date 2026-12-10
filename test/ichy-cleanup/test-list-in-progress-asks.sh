#!/usr/bin/env bash
# list-in-progress-asks.sh: status が in-progress の ASK と、SPEC の無い ready の ASK を、新しい順に「日付 TAB タイトル TAB 絶対パス」で出す。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
LA="$ROOT/skills/ichy-cleanup/scripts/list-in-progress-asks.sh"
tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

fail() {
  echo "test-list-in-progress-asks: FAIL: $*" >&2
  exit 1
}

# write_ask <dir> <file-name> <date> <title> <status>
write_ask() {
  mkdir -p "$1"
  {
    echo "---"
    echo "title: \"$4\""
    echo "slug: \"x\""
    echo "number: 001"
    echo "date: $3"
    echo "interviewer: \"agent\""
    echo "status: $5"
    echo "---"
    echo ""
    echo "# ASK: $4"
  } >"$1/$2"
}

expect_eq() {
  local got="$1" want="$2" what="$3"
  if [[ "$got" != "$want" ]]; then
    printf 'want:\n%s\ngot:\n%s\n' "$want" "$got" >&2
    fail "$what"
  fi
}

# --- AC-001 / AC-002 / AC-003 / AC-004: 対象の絞り込み、並び、SPEC/REVIEW を持つ ASK ---
S="$tmpd/a/.pistack/sessions"
write_ask "$S" "2026-12-08-古い-001-ASK.md" 2026-12-08 "古いタスク" in-progress
write_ask "$S" "2026-12-09-新しい-003-ASK.md" 2026-12-09 "新しいタスク" in-progress
write_ask "$S" "2026-12-09-同日-002-ASK.md" 2026-12-09 "同日の二つ目" in-progress
write_ask "$S" "2026-12-09-同日-001-ASK.md" 2026-12-09 "同日の一つ目" in-progress
write_ask "$S" "2026-12-07-完了-001-ASK.md" 2026-12-07 "完了したタスク" done
write_ask "$S" "2026-12-07-中止-001-ASK.md" 2026-12-07 "中止したタスク" abandoned
write_ask "$S" "2026-12-06-仕様あり-001-ASK.md" 2026-12-06 "SPECを持つタスク" in-progress
printf -- '---\nstatus: draft\n---\n' >"$S/2026-12-06-仕様あり-002-SPEC.md"
printf -- '---\nstatus: open\n---\n' >"$S/2026-12-06-仕様あり-003-REVIEW.md"
write_ask "$S" "2026-12-09-ASKでない-001-SPEC.md" 2026-12-09 "SPEC名のファイル" in-progress
mkdir -p "$S/2026-12-09-dir-001-ASK.md"

out="$(cd "$tmpd/a" && "$LA" .pistack)"
want="$(printf '%s\t%s\t%s\n' \
  2026-12-09 "新しいタスク" "$S/2026-12-09-新しい-003-ASK.md" \
  2026-12-09 "同日の二つ目" "$S/2026-12-09-同日-002-ASK.md" \
  2026-12-09 "同日の一つ目" "$S/2026-12-09-同日-001-ASK.md" \
  2026-12-08 "古いタスク" "$S/2026-12-08-古い-001-ASK.md" \
  2026-12-06 "SPECを持つタスク" "$S/2026-12-06-仕様あり-001-ASK.md")"
expect_eq "$out" "$want" "AC-001/002/003: in-progress only, newest first, SPEC/REVIEW-backed ASK included"

# 引数なし、.pistack、.pistack/、./.pistack は同じ <cwd>/.pistack/sessions を見る
for arg in "" .pistack .pistack/ ./.pistack; do
  if [[ -z "$arg" ]]; then
    got="$(cd "$tmpd/a" && "$LA")"
  else
    got="$(cd "$tmpd/a" && "$LA" "$arg")"
  fi
  expect_eq "$got" "$want" "AC-005: dir argument '$arg' resolves to cwd .pistack/sessions"
done

# 絶対パスの dir も受け、その直下だけを見る（非再帰）
got="$(cd "$tmpd" && "$LA" "$S")"
expect_eq "$got" "$want" "AC-001: absolute dir"

# --- タイトルの扱い: 引用符を外す、無ければ slug、タブは空白 ---
T="$tmpd/t/sessions"
mkdir -p "$T"
{
  echo "---"
  echo "date: 2026-12-05"
  echo "status: in-progress"
  echo "---"
} >"$T/2026-12-05-無題の依頼-001-ASK.md"
printf -- '---\r\ntitle: "CRLFの題"\r\ndate: 2026-12-04\r\nstatus: in-progress\r\n---\r\n' >"$T/2026-12-04-crlf-001-ASK.md"
got="$("$LA" "$T")"
want="$(printf '%s\t%s\t%s\n' \
  2026-12-05 "無題の依頼" "$T/2026-12-05-無題の依頼-001-ASK.md" \
  2026-12-04 "CRLFの題" "$T/2026-12-04-crlf-001-ASK.md")"
expect_eq "$got" "$want" "title fallback to slug, quotes stripped, CRLF accepted"

# --- 引用符（単引用符も外す）と不正な date（ファイル名の日付へフォールバック） ---
Q="$tmpd/q/sessions"
mkdir -p "$Q"
printf -- "---\ntitle: '単引用符の題'\ndate: 2026/12/03\nstatus: in-progress\n---\n" >"$Q/2026-12-02-sq-001-ASK.md"
got="$("$LA" "$Q")"
want="$(printf '%s\t%s\t%s\n' 2026-12-02 "単引用符の題" "$Q/2026-12-02-sq-001-ASK.md")"
expect_eq "$got" "$want" "single-quoted title is unquoted; invalid date falls back to file name date"

# --- AC-004: 対象が無い・ディレクトリが無いときは空出力、exit 0、ディレクトリを作らない ---
E="$tmpd/e"
mkdir -p "$E"
got="$(cd "$E" && "$LA")"
expect_eq "$got" "" "AC-004: no sessions dir gives empty output"
[[ ! -e "$E/.pistack" ]] || fail "AC-004: script created .pistack"

write_ask "$tmpd/none/sessions" "2026-12-01-x-001-ASK.md" 2026-12-01 "done only" done
got="$("$LA" "$tmpd/none/sessions")"
expect_eq "$got" "" "AC-004: no in-progress ASK gives empty output"

# --- ready: SPEC の無い ready は in-progress と同じ形・同じ並びで出す。SPEC があれば出さない ---
R="$tmpd/r/sessions"
write_ask "$R" "2026-12-09-実装待ち-001-ASK.md" 2026-12-09 "実装待ちのタスク" ready
write_ask "$R" "2026-12-08-聞き途中-001-ASK.md" 2026-12-08 "聞き途中のタスク" in-progress
write_ask "$R" "2026-12-10-仕様済み-001-ASK.md" 2026-12-10 "仕様を作ったタスク" ready
printf -- '---\nstatus: draft\n---\n' >"$R/2026-12-10-仕様済み-002-SPEC.md"
write_ask "$R" "2026-12-07-レビューだけ-001-ASK.md" 2026-12-07 "REVIEWだけのタスク" ready
printf -- '---\nstatus: open\n---\n' >"$R/2026-12-07-レビューだけ-002-REVIEW.md"
write_ask "$R" "2026-12-09-同日-002-ASK.md" 2026-12-09 "同日の実装待ち" ready
write_ask "$R" "2026-12-06-終わり-001-ASK.md" 2026-12-06 "終わったタスク" done
# 別の slug の SPEC は ready を外さない（slug が前方一致するだけの SPEC も含む）
printf -- '---\nstatus: draft\n---\n' >"$R/2026-12-09-実装待ち2-001-SPEC.md"
got="$("$LA" "$R")"
want="$(printf '%s\t%s\t%s\n' \
  2026-12-09 "同日の実装待ち" "$R/2026-12-09-同日-002-ASK.md" \
  2026-12-09 "実装待ちのタスク" "$R/2026-12-09-実装待ち-001-ASK.md" \
  2026-12-08 "聞き途中のタスク" "$R/2026-12-08-聞き途中-001-ASK.md" \
  2026-12-07 "REVIEWだけのタスク" "$R/2026-12-07-レビューだけ-001-ASK.md")"
expect_eq "$got" "$want" "ready without a SPEC is listed like in-progress; ready with a SPEC and done are not"

# SPEC の日付が ASK と違っても、同じ slug の SPEC があれば ready は出さない
L="$tmpd/later/sessions"
write_ask "$L" "2026-12-09-後日仕様-001-ASK.md" 2026-12-09 "後日に仕様を作ったタスク" ready
printf -- '---\nstatus: draft\n---\n' >"$L/2026-12-11-後日仕様-002-SPEC.md"
got="$("$LA" "$L")"
expect_eq "$got" "" "ready with a SPEC from a later date is not listed"

# --- 引数の誤り ---
set +e
"$LA" a b >/dev/null 2>&1
code=$?
set -e
[[ "$code" -ne 0 ]] || fail "two arguments should fail"

echo "test-list-in-progress-asks: OK"
