#!/usr/bin/env bash
# PdM が起動直前のステップの難易度を判断し、軽いときは自分でやってよい、という契約。
# 依頼は権限であり、義務ではない。判断が付かないときは子に渡す。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"

fail() {
  echo "test-pdm-self-step: FAIL: $*" >&2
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
  printf '%s\n' "$1" | grep -qF -- "$2" || fail "$3 should mention: $2"
}

lacks_text() {
  if printf '%s\n' "$1" | grep -qF -- "$2"; then
    fail "$3 still has: $2"
  fi
}

skill="skills/ichy-mode/SKILL.md"
body="$(cat "$skill")"
principles="$(section "$skill" '## 原則')"
steps="$(section "$skill" '## 手順')"
avoid="$(section "$skill" '## やらないこと')"
seat="$(section "$skill" '## 席を外せる一言')"
failsec="$(section "$skill" '## 失敗時')"
gate="$(section "$skill" '## 序盤ゲート')"

[[ -n "$principles" ]] || fail "missing ## 原則"
[[ -n "$steps" ]] || fail "missing ## 手順"
[[ -n "$avoid" ]] || fail "missing ## やらないこと"
[[ -n "$seat" ]] || fail "missing ## 席を外せる一言"
[[ -n "$failsec" ]] || fail "missing ## 失敗時"
[[ -n "$gate" ]] || fail "missing ## 序盤ゲート"

has_text "$principles" '依頼は、そのステップを自分でやる権限であり、必ず自分でやる義務ではない。' '原則'
has_text "$principles" '判断の対象は、`execute` / `review` / `fix` / `retro` / `cleanup` を起動する直前のそのステップだけである。' '原則'
has_text "$principles" 'ロール名だけでは決めない。' '原則'
has_text "$principles" '難易度の見方は、子を起動するときのエフォート判断と同じである。' '原則'
has_text "$principles" '自分でやった方が効率的なら、ユーザに確認せずそのステップを自分でやってよい。' '原則'
has_text "$principles" '自分でやってよい側の例は、ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro である。' '原則'
has_text "$principles" '子に渡す側の例は、新規の仕様と実装、広い差分のレビュー、同じ指摘が残った再修正、ホスト差分とスクリプトとテストにまたがる変更である。' '原則'
has_text "$principles" '何段動かすかの表は作らない。' '原則'
has_text "$principles" '判断が付かないときは子に渡す。' '原則'
has_text "$principles" 'ユーザへの確認は、この自分でやるかどうかの判断にはしない。' '原則'
has_text "$principles" '席を外せる一言は「席を外せる一言」の節に従う。' '原則'
has_text "$principles" '自分でやったステップは子を起動しない。' '原則'
has_text "$principles" '自分でやるときも、そのステップの子が作る成果物と完了条件に従う。' '原則'
has_text "$principles" '子を起動するときのエフォート選択は残す。' '原則'
has_text "$principles" 'ループの起動条件（must-fix、retro、cleanup）は変えない。' '原則'
has_text "$principles" '序盤ゲート（ユーザにしか分からない製品判断）は残す。' '原則'
has_text "$principles" '前提不足で子を起動できないときの代行禁止は、この難易度判断ではない。' '原則'

has_text "$steps" 'そのステップを起動する直前に、自分でやるかを判断する。' '手順'
has_text "$steps" '依頼は権限であり、必ず自分でやる義務ではない。' '手順'
has_text "$steps" '判断の対象は、そのステップだけである。' '手順'
has_text "$steps" 'ロール名だけでは決めない。' '手順'
has_text "$steps" '難易度の見方は、上のエフォート判断と同じである。' '手順'
has_text "$steps" '自分でやった方が効率的なら、ユーザに確認せず自分でやる。' '手順'
has_text "$steps" '上の軽い例は、自分でやってよい側の例である。' '手順'
has_text "$steps" '上の重い例は、子に渡す側の例である。' '手順'
has_text "$steps" '軽い例は、ドライランだけの cleanup、箇所が明らかな小さい fix、差分が小さい再レビュー、短いセッションの retro である。' '手順'
has_text "$steps" '重い例は、新規の仕様と実装、広い差分のレビュー、同じ指摘が残った再修正、ホスト差分とスクリプトとテストにまたがる変更である。' '手順'
has_text "$steps" '明らかに軽い子は下げる。' '手順'
has_text "$steps" '判断が付かないときは保存値にする。' '手順'
has_text "$steps" '何段動かすかの表は作らない。' '手順'
has_text "$steps" '判断が付かないときは子に渡す。' '手順'
has_text "$steps" 'ユーザへの確認は、この自分でやるかどうかの判断にはしない。' '手順'
has_text "$steps" '自分でやったステップは子を起動しない。' '手順'
has_text "$steps" '席を外せる一言は「席を外せる一言」の節に従う。' '手順'
has_text "$steps" '自分でやるときも、そのステップの子が作る成果物と完了条件に従う。' '手順'
has_text "$steps" 'ループの起動条件（must-fix、retro、cleanup）は変えない。' '手順'
has_text "$steps" '子を起動するときのエフォート選択は残す。' '手順'
has_text "$steps" '前提不足で子を起動できないときは、この判断をせず、失敗時の代行禁止に従う。' '手順'
has_text "$steps" '次の周の `fix` を起動するのは、渡したレポートに対する `list-findings.sh --must-fix` が1行以上のときだけ。' '手順'

has_text "$avoid" '依頼があるからといって、必ずそのステップを自分でやること。' 'やらないこと'
has_text "$avoid" '起動直前の難易度判断を、ユーザへの確認にすること。' 'やらないこと'
has_text "$avoid" '判断が付かないときに自分でやること。' 'やらないこと'
has_text "$avoid" '自分でやると判断したステップで、さらに子を起動すること。' 'やらないこと'
has_text "$avoid" '自分でやるときに、そのステップの子が作る成果物と完了条件を外すこと。' 'やらないこと'
has_text "$avoid" 'ロール名だけで自分でやるか決めること。' 'やらないこと'
has_text "$avoid" '何段動かすかの表を作ること。' 'やらないこと'
has_text "$avoid" '「席を外せる一言」の節に反して出すこと。' 'やらないこと'
has_text "$avoid" 'ドライランだけの cleanup を、`cleanup --apply` を自分で行うことに読み替えること。' 'やらないこと'
has_text "$avoid" '前提不足で子を起動できないとき（exit 3、ワーカー定義が揃わない）に、このプロセスで代行すること。それは難易度判断ではない。' 'やらないこと'
has_text "$avoid" '序盤ゲート（ユーザにしか分からない製品判断）を、自分でやるかどうかの判断で飛ばすこと。' 'やらないこと'
has_text "$avoid" 'ループの起動条件（must-fix、retro、cleanup）を変えること。' 'やらないこと'
has_text "$avoid" 'PdM が直接削除しない。' 'やらないこと'

has_text "$seat" '自分でやるステップそのものでは出さない。' '席を外せる一言'
has_text "$seat" '自分でやったステップのあとでも、そのセッションで最初に起動する子の直前には出す。' '席を外せる一言'
has_text "$seat" 'そのセッションで最初に子を起動する直前に、PdM はユーザへ一文を出す。' '席を外せる一言'
lacks_text "$seat" '席を外せる一言は、子を起動するときだけであり、自分でやるときは出さない。' '席を外せる一言'

has_text "$failsec" '**PdM がこのプロセスで代行しない**。' '失敗時'
has_text "$failsec" '前提不足（exit 3、ワーカー定義が揃わない）で子を起動できないときの代行禁止は、起動直前の難易度判断ではない。軽いステップでも、子を起動できないときは自分でやらない。' '失敗時'

has_text "$gate" '序盤ゲート（ユーザにしか分からない製品判断）は残す。自分でやるかどうかの難易度判断ではない。' '序盤ゲート'
has_text "$gate" '画面に出す文言、互換を壊すかどうか、セキュリティ上の選び方' '序盤ゲート'
has_text "$gate" '判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。' '序盤ゲート'

lacks_text "$principles" 'その ASK ファイルだけは PdM が書く。' '原則'
has_text "$principles" '序盤ゲートの ASK ファイルは PdM が書く。' '原則'
has_text "$gate" '次の2文は、序盤ゲートのあいだだけに掛かる。ゲートを出たあとの、起動直前の自分実行には掛からない。' '序盤ゲート'
has_text "$gate" 'PdM はコードを編集しない。REVIEW と SPEC は書かない。' '序盤ゲート'
has_text "$principles" '自分でやるときも、コミットとプッシュはしない。`commit-mode.sh` が `pr` で、そのステップの完了にコミットまたはプルリクエストが含まれるときは、そのステップは子に渡す。' '原則'
has_text "$principles" 'この1コミットを除き、PdM 自身はコミットしない。' '原則'
has_text "$principles" '`resolved` のときも、子にはコミットもプッシュもさせない。残0件でセッションを完了したときだけ、PdM がそのセッションの変更を1コミットにする（「セッション完了のコミット」）。' '原則'
has_text "$avoid" '自分でやるときにコミットまたはプッシュをすること。' 'やらないこと'

# 逆の文が残るフィクスチャは、同じ断言で exit 1 になる。
old_ask='その ASK ファイルだけは PdM が書く。'
new_ask='序盤ゲートの ASK ファイルは PdM が書く。'
bad_principles="${principles/$new_ask/$old_ask}"
printf '%s\n' "$bad_principles" | grep -qF -- "$old_ask" || fail "fixture should contain the old ASK sentence"
if printf '%s\n' "$bad_principles" | grep -qF -- "$new_ask"; then
  fail "fixture should drop the corrected ASK sentence"
fi
set +e
(
  lacks_text "$bad_principles" "$old_ask" '原則'
) >/dev/null 2>&1
fixture_rc=$?
set -e
[[ "$fixture_rc" -eq 1 ]] || fail "fixture with the old ASK sentence should exit 1 (got ${fixture_rc})"

lacks_text "$body" 'PdM は手を動かさない。' 'SKILL.md'
lacks_text "$body" '実務は必ずサブエージェントに渡す。' 'SKILL.md'
lacks_text "$body" 'PdM 自身はコード編集・レビュー・レポート作成をしない。' 'SKILL.md'
lacks_text "$body" 'PdM 自身によるコード編集・レビュー・レポートの作成/更新・削除。' 'SKILL.md'

echo "test-pdm-self-step: OK"
