#!/usr/bin/env bash
# 子を起動するたびに出す「委譲の一言」の契約テスト。
# 文言は固定しない。ここはスキルの規則（意味・出す条件・値の取り方）と、
# pi の値の元になる dispatch.sh --dry-run の出力だけを検査する。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
D="$ROOT/skills/ichy-mode/scripts/dispatch.sh"
skill="skills/ichy-mode/SKILL.md"
hosts="shared/hosts.md"
readme="README.md"

fail() {
  echo "test-delegation-line: FAIL: $*" >&2
  exit 1
}

# awk で「見出し」直後から次の「##」見出し（コードフェンスの外）までを切り出す。
# ### の小節は「##」で止まらないので、同じ節の中に含まれる。
section() { # <file> <heading>
  awk -v start="$2" '
    $0 == start { f=1; next }
    f && /^```/ { fence = !fence }
    f && !fence && /^## / { exit }
    f { print }
  ' "$1"
}

has_text() { # <text> <needle> <where>
  grep -qF -- "$2" <<<"$1" || fail "$3 should mention: $2"
}

lacks_text() { # <text> <needle> <where>
  if grep -qF -- "$2" <<<"$1"; then
    fail "$3 still has: $2"
  fi
}

tmpd="$(mktemp -d)"
trap 'rm -rf "$tmpd"' EXIT

# --- AC-001: 「委譲の一言」節の規則 -----------------------------------------
delegation="$(section "$skill" '## 委譲の一言')"
[[ -n "$delegation" ]] || fail "SKILL.md lacks ## 委譲の一言"
has_text "$delegation" '子を起動するたびに、その直前に PdM はユーザへ1文を出す。' '委譲の一言'
has_text "$delegation" '対象は `spec` / `execute` / `review` / `fix` / `retro` / `cleanup` の各子の起動、セッショントークの1回の再起動、利用上限の再起動、接続の中断の再起動である。' '委譲の一言'
has_text "$delegation" '再起動の直前にも出す。' '委譲の一言'
has_text "$delegation" '担当ロール名（`implementer` / `reviewer` / `techlead` / `staff`）' '委譲の一言'
has_text "$delegation" 'ステップ名（`spec` / `execute` / `review` / `fix` / `retro` / `cleanup`）' '委譲の一言'
has_text "$delegation" 'その起動の provider・model・エフォート' '委譲の一言'
has_text "$delegation" '値は、その起動に実際に渡す値である。' '委譲の一言'
has_text "$delegation" '報告のモデル行と同じ書式' '委譲の一言'
has_text "$delegation" '`inherit`' '委譲の一言'
has_text "$delegation" '一覧の値そのものではなく、その起動で選んだモデルとエフォートである。' '委譲の一言'
has_text "$delegation" '子が自分で書いたモデルは使わない。' '委譲の一言'
has_text "$delegation" '`HOSTS.md` の「サブエージェントのモデル表示」の「委譲の一言」' '委譲の一言'
has_text "$delegation" '文言は固定しない。' '委譲の一言'
has_text "$delegation" 'PdM 自身が行うステップ（子を起動しない）では出さない。' '委譲の一言'
has_text "$delegation" '最初の子の直前は、先に「席を外せる一言」を出し、続けてこの一文を出す。' '委譲の一言'
has_text "$delegation" '自分でやるステップで「席を外せる一言」を既に出したとき、またはその節の例外に当たるときは、この一文だけを出す。' '委譲の一言'
has_text "$delegation" 'この一文は、最終の12行報告には入れない。' '委譲の一言'
lacks_text "$delegation" 'pi' '委譲の一言'
lacks_text "$delegation" 'Cursor' '委譲の一言'
lacks_text "$delegation" 'Claude' '委譲の一言'

# 配置: 席を外せる一言 → 委譲の一言 → 未完了セッション
line_of() { grep -nF -- "$1" "$skill" | head -1 | cut -d: -f1; }
seat_line="$(line_of '## 席を外せる一言')"
deleg_line="$(line_of '## 委譲の一言')"
sess_line="$(line_of '## 未完了セッション')"
[[ -n "$seat_line" && -n "$deleg_line" && -n "$sess_line" ]] || fail "missing section headings"
[[ "$seat_line" -lt "$deleg_line" && "$deleg_line" -lt "$sess_line" ]] ||
  fail "委譲の一言 must sit between 席を外せる一言 and 未完了セッション"

# --- AC-002: 各起動箇所が委譲の一言を参照する -------------------------------
steps="$(section "$skill" '## 手順')"
has_text "$steps" '子を起動する直前ごとに、下の「委譲の一言」を1文ユーザへ出す。' '手順3'
gate="$(section "$skill" '## セッショントーク')"
has_text "$gate" '再起動の直前には「委譲の一言」を出す。' 'セッショントークの再起動'
limit="$(section "$skill" '## 利用上限')"
has_text "$limit" '再起動の直前には「委譲の一言」を出す。' '利用上限の再起動'
has_text "$limit" 'その一文の値は、再起動に実際に渡した値である。' '利用上限の再起動'
# セッショントークのあとの自分実行（子を起動しない）には出さない旨が、やらないこと側にもある
avoid="$(section "$skill" '## やらないこと')"
has_text "$avoid" '子を起動する直前の「委譲の一言」を省くこと。' 'やらないこと'
has_text "$avoid" '子を起動しないステップで「委譲の一言」を出すこと。' 'やらないこと'

# 報告フォーマットの項目は増やさない（委譲の一言は12行報告に入れない）
report="$(section "$skill" '## 報告フォーマット')"
lacks_text "$report" '委譲' '報告フォーマット'

# --- AC-004: hosts.md の「委譲の一言」小節 ----------------------------------
model_sec="$(section "$hosts" '## サブエージェントのモデル表示')"
[[ -n "$model_sec" ]] || fail "hosts.md lacks ## サブエージェントのモデル表示"
deleg_host="$(printf '%s\n' "$model_sec" | awk '
  $0 == "### 委譲の一言" { f=1; next }
  f && /^### / { exit }
  f { print }
')"
[[ -n "$deleg_host" ]] || fail "hosts.md lacks ### 委譲の一言 under the model section"
has_text "$deleg_host" 'dispatch.sh --dry-run' 'hosts 委譲の一言'
has_text "$deleg_host" 'provider=' 'hosts 委譲の一言'
has_text "$deleg_host" 'model=' 'hosts 委譲の一言'
has_text "$deleg_host" 'thinking=' 'hosts 委譲の一言'
has_text "$deleg_host" 'ICHY_MODE_THINKING' 'hosts 委譲の一言'
has_text "$deleg_host" '--dry-run` は子を起動せず' 'hosts 委譲の一言'
has_text "$deleg_host" 'model slug' 'hosts 委譲の一言'
has_text "$deleg_host" '省略したときは `inherit`' 'hosts 委譲の一言'
has_text "$deleg_host" 'effort は付けない' 'hosts 委譲の一言'
has_text "$deleg_host" '一覧の値ではない' 'hosts 委譲の一言'

# --- AC-003: 席を外せる一言の節は変わっていない（既存テストが本体） -----------
bash "$ROOT/test/ichy-mode/test-leave-seat.sh" >/dev/null ||
  fail "test-leave-seat.sh must still pass (席を外せる一言 is unchanged)"

# --- AC-005: dispatch.sh --dry-run が前置の値をそのまま出す（pi の値の元） ----
printf 'version=1\n[pi]\n' >"$tmpd/empty.conf"
out="$(env -u PI_MODEL -u PI_PROVIDER -u PI_REASONING_LEVEL \
  ICHY_SETUP_CONFIG="$tmpd/empty.conf" \
  ICHY_MODE_PROVIDER=prov-a ICHY_MODE_MODEL=model-b ICHY_MODE_THINKING=high \
  bash "$D" review --title t --task x --dry-run)"
grep -qx 'provider=prov-a' <<<"$out" || fail "dry-run provider from ICHY_MODE_PROVIDER"
grep -qx 'model=model-b' <<<"$out" || fail "dry-run model from ICHY_MODE_MODEL"
grep -qx 'thinking=high' <<<"$out" || fail "dry-run thinking from ICHY_MODE_THINKING"

# 何も前置しないとき、model が空なら provider と model は空（inherit に変換される）
out="$(env -u PI_MODEL -u PI_PROVIDER -u PI_REASONING_LEVEL -u ICHY_MODE_PROVIDER \
  -u ICHY_MODE_MODEL -u ICHY_MODE_THINKING \
  ICHY_SETUP_CONFIG="$tmpd/empty.conf" \
  bash "$D" execute --task x --dry-run)"
grep -qx 'provider=' <<<"$out" || fail "empty provider when nothing is set"
grep -qx 'model=' <<<"$out" || fail "empty model when nothing is set"
grep -qx 'thinking=' <<<"$out" || fail "empty thinking when nothing is set"

# --- AC-006: dry-run は pi を呼ばず、状態ファイルも stderr 行も出さない -------
mkdir -p "$tmpd/bin" "$tmpd/tmpdir"
cat >"$tmpd/bin/pi" <<'FAKE'
#!/usr/bin/env bash
touch "$FAKE_PI_CALLED"
FAKE
chmod +x "$tmpd/bin/pi"
set +e
err="$(env ICHY_PI="$tmpd/bin/pi" FAKE_PI_CALLED="$tmpd/called" TMPDIR="$tmpd/tmpdir" \
  ICHY_SETUP_CONFIG="$tmpd/empty.conf" ICHY_MODE_THINKING=high \
  bash "$D" review --title t --task x --dry-run 2>&1 >/dev/null)"
rc=$?
set -e
[[ "$rc" -eq 0 ]] || fail "dry-run should exit 0 (got $rc)"
[[ ! -e "$tmpd/called" ]] || fail "dry-run must not start pi"
lacks_text "$err" 'dispatch: model' 'dry-run stderr'
[[ -z "$(ls -A "$tmpd/tmpdir")" ]] || fail "dry-run must not write a title state file"

# --- README: ichy-mode の節に要点が1行ある（AC-008） ------------------------
readme_sec="$(section "$readme" '### ichy-mode')"
has_text "$readme_sec" '子を起動するたびに、その直前に担当ロール・ステップ・provider/model/エフォートを1文でユーザに伝える。' 'README ichy-mode'

echo "test-delegation-line: OK"
