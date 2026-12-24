---
title: "フェーズ1 ichy-durable最小構成"
slug: "フェーズ1-ichy-durable最小構成"
number: 002
date: 2026-12-24
owner: "agent"
status: implemented
supersedes: []
---

# SPEC: フェーズ1 ichy-durable最小構成

## 1. 目的と背景

- 解決する問題: 複数の実装タスクを夜間に続けて流したいが、いまの `ichy-mode` は1セッション1タスクである。PdM のプロセスが落ちるか Claude の5時間枠に当たると、朝まで止まったままになる。
- なぜ今か: 残りを待てば続けられるのに、待って再開する仕組みが無い。また Claude の5時間枠の文言は、いまの検出パターンに一致しない（下の「確認した事実」）。
- 参照した根拠: 同じ slug の `001-ASK`、`shared/hosts.md`（利用上限、リンク先と配布）、`skills/ichy-mode/SKILL.md`（序盤ゲート、未完了セッション、手順の5）、`skills/ichy-mode/scripts/{dispatch,quota-fallback,session-claim,model-billing}.sh`、`skills/ichy-cleanup/scripts/claim.sh`、`.pistack/adr/{dispatch,session-claim,skill-add,verify}.md`

### 確認した事実（2026-12-24、このマシン）

| 項目 | 事実 |
| --- | --- |
| 5時間枠の文言 | Claude Code 2.1.330 / 2.1.332 / 2.1.353 の実ログに `You've hit your 5-hour limit · resets 1:50am (Asia/Tokyo)`。2.1.357 の実行ファイルには `You've hit your session limit` もある |
| pi での出方（ソースからの推定） | `pi-claude-code` は、上の文言を `Claude Code API error: <文言>`、relay 経由の 429 を `Incomplete Claude Code upstream response (status 429, …, upstream said: …)` として投げる。後者の `exceed your account's rate limit` は登録済み、前者は**未登録** |
| `pi -p` | 最後の応答がエラーなら、エラー文を stderr に出して exit 1。途中の子の失敗は exit code に出ない |
| `/skill:` の展開 | `pi "/skill:x …"` と `pi -p "/skill:x …"` の両方で展開される。スキルが見つからないと、展開されずにそのまま送られる |
| usage API | `five_hour` / `seven_day` に `utilization`（0〜100 の数）と `resets_at`（例 `2026-12-23T17:40:00+00:00`）がある。1回の GET で確認した |
| `続き` | 題名の無い `続き` は `pick-resume-session.sh` が対象を決める。未完了が複数あると `choose` で止まりうるので、無人では使えない |
| `ICHY_SETUP_CONFIG` | 設定すると、cloud の pull / push は両方とも飛ばされる。一時設定がユーザストアに漏れない |

## 2. ユーザーとユースケース

- 主な利用者: 手元の pi で pistack を使い、夜間に複数タスクを流したい人
- 代表的なユースケース:
  1. `ichy-durable` を実行する。対話でタスクを選び、質問にまとめて答える。pi を終了すると、無人ループが始まる。
  2. 夜中に5時間枠に当たる。リセットまで待ち、同じタスクを途中から続ける。
  3. マシンの再起動などでランナーが落ちた。もう一度 `ichy-durable` を実行すると、残りから続く。
  4. pi / Cursor / Claude Code で `ichy-autonomous` だけを使って queue を作り、あとで端末から `ichy-durable --queue <id>` を実行する。

## 3. スコープ

### やること

- `bin/ichy-durable`（単一入口、無人ループ、待機と再開）
- `skills/ichy-autonomous/`（対話入口の `SKILL.md`、`HOSTS.md` の symlink、`scripts/run-queue.sh`、`scripts/claude-usage.sh`）
- `quota-fallback.sh` への Claude の上限文言の追加、`dispatch.sh` への上限の記録の追加
- `link.sh` の `bin/` → `~/.local/bin` 対応と、`ichy-autonomous` の3ホスト配布
- `.gitignore`、`verify.sh`、README（日英）、`shared/hosts.md`、`ichy-mode` の入口の記述、テスト

### やらないこと

- フェーズ2の内容: 走行中の question を park して次のタスクへ進むこと、`--payg-after`、7日枠到達時の詳細な扱い、朝のサマリログの整備、usage API の macOS 対応（Keychain）
- タスクの並列実行、バックグラウンド常駐（cron / systemd / tmux の起動）、通知
- PdM のモデルの選択。PdM は pi の既定モデルで動く
- 通常の `models.conf` の書き換え、OAuth トークンの更新、Claude 以外の枠のリセット待ち
- Cursor / Claude Code での利用上限の検出（`shared/hosts.md` の v1 の規則のまま）
- コミットモードの変更。ランナー自身はコミットもプッシュもしない

## 4. 要件

### 機能要件

**入口（`bin/ichy-durable`）**

- [x] FR-001: 使い方は `ichy-durable [--queue <id>] [--mode wait|payg] [--deadline HH:MM] [--max-resumes <n>]` と `-h` / `--help` である。既定は `--mode wait`、deadline なし、`--max-resumes 5`。不正な値と未知の引数は exit 2。プロジェクトルートで実行し、対象は `<cwd>/.pistack/runs/` である。
- [x] FR-002: `--queue` が無いとき、未完了の queue（`done` でない行が1つ以上ある）の数で決める。0件なら対話を始める（FR-003）。1件ならそれを再開する。2件以上なら ID の一覧と `--queue <id>` の案内を stderr に出して exit 2。`--queue <id>` は ID の形（`^[0-9]{8}-[0-9]{6}-[0-9]+$`）と実在を確かめ、違えば exit 2。すべて `done` なら何もせず exit 0。
- [x] FR-003: 対話では、新しい ID を決めて `ICHY_DURABLE_RUN_ID=<id>` を渡し、`pi "/skill:ichy-autonomous"` を前面で起動する。stdin か stdout が端末でなければ、起動せず exit 2。pi が終わったあと、その ID の queue があれば同じプロセスで無人ループへ入る。無ければ「queue が作られなかった」と1行出して exit 0。
- [x] FR-004: `ICHY_MODE_SUBAGENT=1` なら exit 4。pi か python3 が無ければ exit 3。

**対話スキル（`ichy-autonomous`）**

- [x] FR-005: SKILL.md は差分だけを書く。origin の取得、一覧、序盤ゲート、フェーズ分割、claim は `ichy-mode` の SKILL.md の節名を挙げて従い、手順を写さない。差分は次の5点である。
  1. 一覧から複数の番号（例 `1,3`）と、自由記述の新しい依頼を複数受ける。番号は1つずつ `request-menu.sh resolve` で解決する。選べるのは `ask` / `resume` / `session` の行と新しい依頼だけである。
  2. 全タスクの序盤ゲートを続けて行い、すべての ASK を `ready` にする。質問が空の依頼でも ASK を作る（`ichy-mode` の「Issue の番号」と同じ作り方で、依頼文を回答として1問記録する）。
  3. フェーズに分けたときは、選んだフェーズを番号順に queue へ入れる。
  4. 子を起動しない。実装もしない。取得した claim は、終わる前にすべて解放する。
  5. `run-queue.sh create` で queue を作り、その `next=` の行を案内して終わる。ループもバックグラウンドプロセスも起動しない。
- [x] FR-006: `run-queue.sh create --slug <slug> [--slug <slug> ...]` は、`.pistack/runs/<id>/queue` を引数の順で作る。ID は、`ICHY_DURABLE_RUN_ID` があればそれ、無ければ `YYYYMMDD-HHMMSS-<pid>` である。各 slug は、`ready` の ASK があるか、`list-open-sessions.sh` に行があり、かつ `in-progress` の ASK が無いことを確かめる。1件でも満たさない、重複する、または同じ ID がすでにあるときは、何も作らず exit 1。stdout は `queue=<絶対パス>` と `next=<案内>` の2行。案内は、`ICHY_DURABLE_RUN_ID` があれば「このセッションを終了すると無人ループが始まる」、無ければ `ichy-durable --queue <id>` である。

**無人ループ**

- [x] FR-007: queue の順に1タスクずつ処理する。試行ごとに新しいプロセス `pi -p --no-skills --skill <repo>/skills/ichy-mode "<プロンプト>"` を、stdin を `/dev/null` にして起動する。`ICHY_MODE_PROVIDER` / `ICHY_MODE_MODEL` / `ICHY_MODE_THINKING` / `ICHY_MODE_PDM_BASELINE_FILE` / `ICHY_DURABLE_RUN_ID` は外し、`ICHY_COMMIT_MODE` は触らない。
- [x] FR-008: 起動の前後に `run-queue.sh state --slug <slug>` でタスクの状態を決める。上から最初に当てはまるものを使う。

  | 順 | 条件 | 出力 | ランナーの動作 |
  | --- | --- | --- | --- |
  | 1 | `list-open-sessions.sh` に slug の行がある | `resume` TAB その再開ファイル | 続きから |
  | 2 | `superseded` でない SPEC がある | `resume` TAB 最新の SPEC | 続きから |
  | 3 | REVIEW がある | `stuck` TAB 最新の REVIEW | 止める |
  | 4 | ASK が `ready` か `done` | `start` TAB その ASK | 初回と同じ |
  | 5 | ASK が `in-progress` | `ask-open` TAB その ASK | 止める |
  | 6 | どれも無い | `done` | 完了（試行のあとは pi が 0 で終わったときだけ。0 以外は止める） |

- [x] FR-009: プロンプトは必ず対象を名指しする。`start` は `/skill:ichy-mode 実装して。タイトルは「<title>」、判断の ASK は <path>。`、`resume` は `/skill:ichy-mode 続き。対象は「<title>」のセッションで、再開ファイルは <path>。完了（retro、cleanup --apply、セッション完了のコミット）まで進める。` とする。両方の末尾に `無人実行なので質問しない。ほかのセッションには進まない。利用上限で候補が尽きたら、待たずに終える。` を付ける。
- [x] FR-010: 試行のあとの判定は次の順である。
  1. 状態が `done` で、pi が 0 で終わったなら、タスクを `done` にして次へ進む。状態が `done` で、pi が 0 以外で終わったときは、完了のコミットなどが未確認で `続き` でも再開できないため、タスクを `stopped` にし、「セッションのファイルは消えたが、完了のコミットを確認できない」と出力のパスを stderr に出して exit 1 で止める。
  2. 上限の証拠（FR-012）があれば、FR-013 に従う。
  3. pi が 0 以外で終わったら、プロセスの死亡とみなし、30秒待って同じタスクを再開する。
  4. pi が 0 で終わったのに完了していなければ、PdM が自分で止まった（question、regression、周回の上限など）とみなす。タスクを `stopped` にし、**次のタスクへ進まず** exit 1。
- [x] FR-011: 再開（待機のあとの再開を含む）はタスクごとに `--max-resumes` 回までで、超えたら `stopped` にして exit 1。回数は queue に残す。`ichy-durable` を起動し直したときは、`done` でないタスクの回数を 0 に、`running` と `stopped` を `pending` に戻す。

**利用上限と待機**

- [x] FR-012: 上限の証拠は、その試行について次のどれかである。
  - 上限の記録（FR-016）に provider が `claude-code` の行がある。
  - PdM の stderr が `quota-fallback.sh match --failed-provider claude-code` に一致し、かつ `Claude Code` を含む。
  - `wait` モードで、使った一覧に `claude-code/` の要素があり、usage API で5時間枠か7日枠の `utilization` が 100 以上である。
- [x] FR-013: 証拠があるとき、usage API の結果で決める。
  1. 7日枠が 100 以上なら、待たずに止める。`resets_at` を含む1行を出し、タスクを `pending` に戻して exit 5。
  2. 5時間枠の `resets_at` が未来なら、その60秒後まで待って再開する（`utilization` は問わない）。
  3. `resets_at` が過去なら、すぐに再開する。
  4. usage API が使えない、または `resets_at` が空なら、1800秒待って再開する。
- [x] FR-014: `payg` モードは通常の `models.conf` を使う。子の上限は既存のフォールバックに任せ、証拠として見るのは PdM の stderr だけである（PdM 自身は途中でモデルを替えられないため、このときだけ待つ）。
- [x] FR-015: `wait` モードは、起動のたびに `.pistack/runs/<id>/models.conf` を作り直す。中身は、`ichy-models.sh get pool` の要素のうち `model-billing.sh` が `subscription` を返すものを、元の順で `ichy-models.sh set --pool` に渡したものである。課金種別が読めない要素は外す。`ICHY_SETUP_CONFIG` でこのファイルを pi に渡す。1件も残らなければ、`--mode payg` か `ichy-setup` を案内して exit 2。暗黙の `inherit` は残るので、PdM のモデルが payg なら payg に戻りうる。
- [x] FR-016: `dispatch.sh` は、`ICHY_USAGE_LIMIT_LOG` が空でなく、`dispatch: usage limit` を出すときだけ、そのファイルに `<epoch>` TAB `<role>` TAB `<provider。空なら ->` TAB `<terminal|subscription_rate>` を追記する。書けないときは警告だけ出す。未設定のときの出力と終了コードは変えない。
- [x] FR-017: `quota-fallback.sh` の `subscription_rate_patterns` に `hit your 5-hour limit`、`hit your session limit`、`hit your weekly limit` を足す。`terminal_patterns` には足さない（同じ provider の候補を飛ばす `--subscription-rate-limit` を効かせるため）。
- [x] FR-018: `claude-usage.sh` は `~/.claude/.credentials.json` の `claudeAiOauth.accessToken` で `GET https://api.anthropic.com/api/oauth/usage`（`anthropic-beta: oauth-2025-04-20`、期限20秒）を呼ぶ。stdout は `five_hour_utilization=` / `five_hour_resets_at=` / `seven_day_utilization=` / `seven_day_resets_at=` の4行で、`resets_at` は epoch 秒（無ければ空）である。`--from <file>` は保存した JSON を読む。資格情報が無い、HTTP エラー、形が違うときは、stdout を空にして exit 3。
- [x] FR-019: `--deadline HH:MM` は、起動時刻より後で最初に来るその時刻（ローカル）である。過ぎたら新しい試行を始めない。待機の終わりが deadline 以降なら、待たずに止める。どちらも exit 6 で、タスクは `pending` に戻す。実行中の試行は打ち切らない。

**状態、排他、後始末**

- [x] FR-020: `.pistack/runs/<id>/` には次を置く。ディレクトリは 700、ファイルは 600 で作り、symlink は拒む。
  - `queue`: 1行目は `version=1`。続く行は `<pending|running|done|stopped>` TAB `<再開回数>` TAB `<slug>` TAB `<title>`。更新は一時ファイルと `mv` で行う。
  - `runner.log`: `<ISO 時刻>` TAB `<event>` TAB `<詳細>`。event は `start` / `attempt` / `exit` / `limit` / `wait` / `done` / `stopped` / `end`。
  - `logs/<nn>-<試行>.out` と `.err`: PdM の stdout と stderr。`usage-limit.log`: FR-016 の記録（試行ごとに空にする）。`models.conf`: FR-015。
- [x] FR-021: ランナーはプロジェクトごとに1つだけ動く。`claim.sh` の `claim_mutex_acquire` で `.pistack/runs/.acquire-runner.lock` を取り、取れなければ exit 7。持ち主の pid が死んでいるロックは、既存の規則で奪う。対話の間は取らず、ループに入る前に取る。
- [x] FR-022: ランナーはセッションの claim を取らない。各 PdM がこれまでどおり取得し、前の PdM が死んでいれば、同じホストの pid の判定で `stale` になって取り直せる。`--steal` は使わない。
- [x] FR-023: 試行には `ICHY_DURABLE_ATTEMPT=<id>-<nn>-<試行>` を渡す。試行が終わるたびに、`/proc/*/environ` にこの値を持つ自分のプロセスが残っていれば TERM し、10秒後も残れば KILL してから次へ進む。PdM が死んでも、`setsid` で離れた子が作業ツリーを書き続けうるためである。`/proc` が無い環境では警告を1回出して続ける。
- [x] FR-024: INT / TERM では、pi に TERM を送って終了を待ち、FR-023 の後始末をし、タスクを `pending` に戻し、ロックを外して 130 / 143 で終わる。待機中でも同じである。
- [x] FR-025: 終了コードは `0` 全タスク完了（または対話の取りやめ）/ `1` タスクが止まった / `2` 引数か設定の誤り / `3` 前提不足 / `4` ネスト / `5` 7日枠 / `6` deadline / `7` 別のランナーが実行中。0 以外で queue が残るときは、続け方（`ichy-durable --queue <id>`）とログのパスを stderr に出す。

**配布と文書**

- [x] FR-026: `link.sh` は `bin/*` を `${PISTACK_BIN_DIR:-$HOME/.local/bin}/<name>` へリンクする。`--dry-run`、`--unlink`、symlink でない実体の `skip:` は、既存の `link_one` と同じである。`bin/ichy-durable` は symlink 経由で呼ばれても、リポジトリの実パスを解決する（`readlink -f` に頼らない）。
- [x] FR-027: `ichy-autonomous` を `ichy-mode` / `ichy-setup` と同じく3ホストへ配布する。README（日英）、`shared/hosts.md`、`ichy-mode` の description と本文の「入口は2つ」の記述を3つに改める。内部スキルは7つのままである。
- [x] FR-028: README（日英）に `### ichy-autonomous`、レイアウトの `bin/` と `runs/`、セットアップの `PISTACK_BIN_DIR` を足す。`shared/hosts.md` に「夜間実行」の節を足し、ランナーが pi を起動することと `ICHY_USAGE_LIMIT_LOG` を書く。
- [x] FR-029: `.gitignore` に `/.pistack/runs/` を足す。スキルは `.gitignore` を書かないので、他のプロジェクトでは `claims/` と同じく利用者が無視を決める。`verify.sh` の `bash -n` と bash 4 構文の検査に `bin/*` を足す。

### 非機能要件

- [x] NFR-001: `bin/` とスクリプトは bash 3.2 と BusyBox で動く。`jq`、`flock`、GNU 専用の `date -d` を使わない。JSON と時刻の計算は python3（3.6 で動く書き方。`fromisoformat` は使わず、`%z` に渡す前にオフセットのコロンを外す）で行う。
- [x] NFR-002: アクセストークンを argv、環境変数、ログ、標準出力、エラー文に出さない。トークンは python3 の中だけで読み、送り先の URL は固定で、環境変数で変えられないようにする。
- [x] NFR-003: 待機は60秒以下に刻み、そのつど壁時計と比べる。サスペンドから復帰しても、過ぎた時刻まで余分に待たない。
- [x] NFR-004: テストは実 pi、実 API、実ホームに触れない。`date` と `sleep` は PATH のスタブで仮想の時計にし、pi は既存の `ICHY_PI` で差し替える。

## 5. 受け入れ基準

各基準は自動テストで判定できる形で書く。「偽 pi」は、呼び出しを記録し、`.pistack/sessions/` のファイルを筋書きどおりに変えるスタブである。

- [x] AC-001: `--mode x`、`--deadline 25:00`、`--max-resumes a`、未知の引数、形の違う ID、無い ID は、それぞれ exit 2 で、pi を起動しない。
- [x] AC-002: 未完了 queue が1件なら、引数なしでそれを再開し、対話を起動しない。2件なら両方の ID を stderr に出して exit 2。
- [x] AC-003: queue が無く端末でもないときは、pi を起動せず exit 2。端末の分岐は、判定を関数に分けて単体で確かめる。偽 pi が queue を作れば続けてループに入り、作らなければ exit 0。
- [x] AC-004: `ICHY_MODE_SUBAGENT=1` は exit 4、pi が無ければ exit 3。
- [x] AC-005: 2タスクの queue で、偽 pi が各セッションのファイルを消して exit 0 なら、pi は別プロセスで2回、queue の順に起動し、両行が `done`、exit 0。
- [x] AC-006: FR-008 の6状態それぞれの fixture で、`run-queue.sh state` が表の出力を返す。
- [x] AC-007: 1回目に偽 pi が SPEC を残して exit 137 なら、2回目のプロンプトは `続き`、タイトル、その SPEC の絶対パスを含む。未完了セッションがほかに2件あっても、対象は変わらない。
- [x] AC-008: 偽 pi が SPEC を残して exit 0、証拠なしなら、その行は `stopped`、次のタスクは起動せず、exit 1。もう一度実行すると、同じタスクから再開する。
- [x] AC-009: 常に exit 1 の偽 pi と `--max-resumes 2` で、pi の起動はちょうど3回、exit 1。
- [x] AC-010: PdM の stderr が `Claude Code API error: You've hit your 5-hour limit · resets …` で、5時間枠の `resets_at` が仮想時刻の2時間後なら、仮想時計が `resets_at + 60` 以上になってから再開する。
- [x] AC-011: 偽 pi が exit 0 で、上限の記録に `claude-code` の行があるときも、AC-010 と同じに待つ。`cursor` の行だけなら待たず、AC-008 の扱いになる。
- [x] AC-012: 7日枠が 100 なら、`sleep` を呼ばず exit 5 で、行は `pending`、stderr にリセット時刻がある。
- [x] AC-013: usage API が失敗し、証拠があるときは、1800秒待って再開する。証拠が無ければ待たない。
- [x] AC-014: `wait` では、偽 pi に渡った `ICHY_SETUP_CONFIG` の一覧が、混在した一覧のうちサブスクの要素だけで、順序が同じである。通常の `models.conf` は実行の前後でバイト単位で同じ。サブスクが0件なら exit 2。
- [x] AC-015: `payg` では `ICHY_SETUP_CONFIG` を差し替えない。上限の記録があっても待たず、PdM の stderr が一致したときだけ待つ。
- [x] AC-016: 待機の終わりが deadline を越えるなら、`sleep` を呼ばず exit 6。deadline を過ぎたら、次のタスクを始めない。現在より前の `HH:MM` は翌日になる。
- [x] AC-017: 生きている pid のロックがあれば exit 7 で、pi を起動しない。死んだ pid のロックなら動く。
- [x] AC-018: 実行中と待機中の TERM で、偽 pi が終わり、ロックが消え、行が `pending` になり、exit 143。
- [x] AC-019: 偽 pi が `setsid` の子を残して死んだとき、次の試行の前にその子が終わっている（`/proc` がある環境だけ。無ければ警告が出ることを確かめる）。
- [x] AC-020: `run-queue.sh create` は、正しい slug で `version=1` と順序どおりの行を作り、`next=` に `ichy-durable --queue <id>` を出す。`in-progress` の ASK、無い slug、重複では exit 1 で、`runs/<id>` を作らない。`ICHY_DURABLE_RUN_ID` があればその ID になる。
- [x] AC-021: `claude-usage.sh --from` は、確認した形の JSON から4行を返し、epoch が正しい。`resets_at` が null なら空になる。壊れた JSON、欠けたキー、無い資格情報は exit 3 で、stdout は空。偽のトークンが、どの失敗の出力にも出ない。
- [x] AC-022: `quota-fallback.sh match` は、足した3文言を `claude-code` では `subscription_rate` と判定し、payg の provider と provider なしでは一致しない。`You've hit your fast limit` は一致しない。
- [x] AC-023: `dispatch.sh` は、`ICHY_USAGE_LIMIT_LOG` があり上限のときだけ1行追記する。上限でない失敗では書かない。未設定なら出力と終了コードが従来と同じ。書けないパスでも終了コードは 5 のまま。
- [x] AC-024: `link.sh` は `ichy-durable` を `PISTACK_BIN_DIR` へリンクし、`--dry-run` は何も作らず、`--unlink` は外し、実体があれば `skip:` と exit 1。リンク経由の `ichy-durable --help` が exit 0。
- [x] AC-025: 配布スキルは3ホストとも3つで、内部スキル7つはリンクされない。`skills/` は10個で、全部に `HOSTS.md` の symlink がある。
- [x] AC-026: `ichy-autonomous` の SKILL.md は、参照する `ichy-mode` の節名が実在し、「子を起動しない」「バックグラウンドプロセスを起動しない」「claim を解放する」を含み、ホスト固有の語を含まない。これらを消したコピーでは検査が落ちる。
- [x] AC-027: `.pistack/runs/x` が git で無視され、`.pistack` 自体は無視されない。`bin/` に構文エラーがあると `verify.sh` が落ちる。
- [x] AC-028: `./scripts/verify.sh` が exit 0。

## 6. 設計方針

### 構成と流れ

```text
ichy-durable ── queue なし ──> pi "/skill:ichy-autonomous"（対話）──> runs/<id>/queue
     │                                                                    │
     └── queue あり ───────────────> 無人ループ <─────────────────────────┘
                                       │ タスクごと、試行ごとに新しい pi -p（ichy-mode）
                                       ├ done ─> 次のタスク
                                       ├ 5時間枠 ─> resets_at + 60秒まで待つ ─> 再開
                                       ├ プロセスの死亡 ─> 30秒後に再開
                                       └ PdM が停止 / 7日枠 / deadline ─> 止めて報告
```

### 選んだ設計と理由

- **完了はファイルで判定する。** PdM の文章は当てにしない。完了したセッションのファイルは cleanup が消すので、起動の前は「何も残っていない」が完了である（`ichy-mode` が前のフェーズの完了を見る方法と同じ）。試行のあとは、cleanup のあとのコミット前に PdM が落ちた場合を除くため、ファイルが無くかつ pi が 0 で終わったときだけ完了とし、0 以外なら止める。
- **再開の対象はランナーが決める。** `続き` だけでは `choose` で止まるか、別のセッションに進む。
- **PdM が自分で止まったら、全体を止める。** 次へ進む方針はフェーズ2の park である。未コミットの変更が残った作業ツリーで次のタスクを始めないためでもある。
- **上限の証拠と、待つ時刻を分ける。** 証拠はログと文言、時刻は usage API から取る。文言の `resets 1:50am` は日付が無く、形も変わりうるので解析しない。
- **`dispatch.sh` に記録を足す。** 子の上限は PdM の exit code にも stderr にも出ない。PdM の報告文の解析より確実で、未設定なら何も変わらない。
- **スクリプトは `skills/ichy-autonomous/scripts/` に置く。** `bin/` はループだけにする。`verify.sh` とテストの既存の規則（`test/<skill>/`）にそのまま乗る。

### 捨てた案

| 案 | 理由 |
| --- | --- |
| 1つの長い PdM セッションで全タスクを回す | コンテキストが膨らみ、プロセスが死ぬと全部止まる |
| ランナーが `dispatch.sh` を直接呼ぶ | ループ、retro、cleanup の判断を二重に持つことになる |
| queue ができたら対話の pi を自動で終わらせる | 利用者が読んでいる画面を消す。終了は利用者に任せる |
| queue に ASK の絶対パスを持つ | slug から既存のスクリプトで引ける。持つと食い違う |
| `runs/` の中に `.gitignore` を作る | スキルは `.gitignore` を書かない、という既存の規則に反する |
| 期限切れのトークンをランナーが更新する | Claude Code の更新と競合し、ログアウトさせうる |

### 変更する箇所

| ファイル | 変更 |
| --- | --- |
| `bin/ichy-durable`（新規、実行可能） | FR-001〜004、007、009〜015、019〜025 |
| `skills/ichy-autonomous/{SKILL.md,HOSTS.md}`（新規） | FR-005 |
| `skills/ichy-autonomous/scripts/{run-queue,claude-usage}.sh`（新規） | FR-006、008、018、020 |
| `skills/ichy-mode/scripts/{quota-fallback,dispatch}.sh` | FR-016、017（冒頭のコメントも） |
| `skills/ichy-mode/SKILL.md` | description と本文の「唯一の入口」の例外に `ichy-autonomous` を足すだけ |
| `shared/hosts.md`、`README.md`、`README.en.md` | FR-027、028。終端パターンの列挙も更新 |
| `scripts/link.sh`、`scripts/verify.sh`、`.gitignore` | FR-026、027、029 |
| `test/tooling/` の `test-{link,entry-points,hosts-doc,skill-host-drift,cursor-agents,claude-agents,tests-keep-home}.sh` | 2→3 と 9→10 の期待値、`PISTACK_BIN_DIR` の追加 |

### 守る既存の契約

- `ichy-mode` の SKILL.md は、いまも「唯一の入口」の文字列を検査されている。文言は残し、例外だけを足す。
- SKILL.md にホスト固有の語（`pi`、`Cursor`、`/skill:` など）を書かない。起動方法は `shared/hosts.md` に書く。
- 終端パターンは `quota-fallback.sh` だけが持つ。ランナーに文言を写さない（`Claude Code` の有無だけを見る）。
- コマンドの出力を `grep -q` にパイプで渡さない。`link.sh` を呼ぶテストは、`HOME` と出力先を tmp に向ける。`PISTACK_BIN_DIR` を `test-tests-keep-home.sh` の `LINK_ENV` にも足す。
- ソースに `Q-###` / `R-###` を書かない。

### 実装の順序

1. `quota-fallback.sh` と `dispatch.sh`（AC-022、023）
2. `claude-usage.sh` と `run-queue.sh`（AC-006、020、021）
3. `bin/ichy-durable`: 引数と入口、正常系、再開、待機、deadline、シグナルの順（AC-001〜005、007〜019）
4. `SKILL.md`、`link.sh`、`.gitignore`、`verify.sh`、文書、既存テストの期待値（AC-024〜027）
5. `./scripts/verify.sh`（AC-028）

## 7. テスト計画

| ID | 層 | ファイル | 期待結果 |
| --- | --- | --- | --- |
| AC-001〜005、007〜009、014、015、017 | integration | `test/ichy-autonomous/test-durable.sh` | 偽 pi の起動回数、引数、環境変数、queue、終了コードが基準どおり |
| AC-010〜013、016 | integration | `test/ichy-autonomous/test-durable-wait.sh` | 仮想時計の経過と `sleep` の呼び出しが基準どおり |
| AC-018、019 | integration | `test/ichy-autonomous/test-durable-signal.sh` | プロセスとロックが残らない |
| AC-006、020 | unit | `test/ichy-autonomous/test-run-queue.sh` | 出力と、作られるファイルが基準どおり |
| AC-021 | unit | `test/ichy-autonomous/test-claude-usage.sh` | 4行の出力。トークンが漏れない |
| AC-022 | unit | `test/ichy-mode/test-quota-fallback.sh`（追記） | 種別が基準どおり |
| AC-023 | integration | `test/ichy-mode/test-dispatch.sh`（追記） | 記録の有無が基準どおり |
| AC-024、025 | integration | `test/tooling/test-link.sh` ほか既存（更新） | リンクの有無と件数が基準どおり |
| AC-026 | unit | `test/ichy-autonomous/test-skill-doc.sh` | 崩したコピーで exit 1 |
| AC-027 | integration | `test/tooling/test-verify.sh`（追記） | 無視の判定と、構文エラーの検出 |
| AC-028 | e2e | `scripts/verify.sh` | exit 0 |

- `ICHY_CLAUDE_USAGE` は、`claude-usage.sh` の代わりに実行するスクリプトのパスである（`ICHY_PI` と同じ、テスト用の差し替え）。トークンの送り先は変えられない。
- 自動化できない残余と理由: 実際に5時間枠に当たったときの pi の stderr。枠を使い切らないと再現できない。文言は Claude Code の実ログ、形は `pi-claude-code` のソースで確かめた。
- 手動で確認する場合の操作と合格条件: 最初に枠に当たった夜の `runs/<id>/runner.log` に `limit` と `wait` があり、そのあとに同じタスクの `attempt` が続くこと。

## 8. 未解決の質問

- [x] Q-001 [non-blocking] 未完了 queue が複数あるときの選び方（置いた前提: 推測で選ばず、一覧を出して `--queue` を求める）
- [x] Q-002 [non-blocking] PdM が自分で止まったタスクのあと、次へ進むか（置いた前提: 進まない。park はフェーズ2）
- [x] Q-003 [non-blocking] サブスクの要素が無いときの `wait`（置いた前提: payg に黙って落とさず、exit 2）
- [x] Q-004 [non-blocking] `--max-resumes` の既定（置いた前提: 5。一晩の5時間枠2回と、プロセスの死亡数回に足りる）

## 9. 実装メモ

<!-- 初回実装時に追記する。設計から外れた場合は理由を書く。 -->

- 変更ファイル:
  - 新規: `bin/ichy-durable`、`skills/ichy-autonomous/SKILL.md`、`skills/ichy-autonomous/HOSTS.md`（symlink）、`skills/ichy-autonomous/scripts/{run-queue,claude-usage}.sh`、`test/ichy-autonomous/test-{durable,durable-wait,durable-signal,run-queue,claude-usage,skill-doc}.sh`
  - 更新: `skills/ichy-mode/scripts/{quota-fallback,dispatch}.sh`、`skills/ichy-mode/SKILL.md`、`scripts/{link,verify}.sh`、`.gitignore`、`shared/hosts.md`、`README.md`、`README.en.md`、`test/ichy-mode/test-{quota-fallback,dispatch}.sh`、`test/ichy-adr/test-skill-doc.sh`、`test/tooling/test-{link,entry-points,hosts-doc,skill-host-drift,cursor-agents,claude-agents,tests-keep-home,no-printf-grep-pipe,readme-session-flow,verify}.sh`
  - テスト容易性のため、`bin/ichy-durable` は `ICHY_DURABLE_SOURCE_ONLY=1` での `is_interactive_tty` 単体読み込みと、`ICHY_DURABLE_PROC` による `/proc` 不在の模擬に対応した。
- 検証コマンドと結果:
  - `./scripts/verify.sh`: pass（exit 0、全検査・全テスト通過）
- 残課題:
  - 実運用で Claude の5時間枠に到達した夜の `runs/<id>/runner.log` の目視確認（7節「自動化できない残余」）。フェーズ2の内容（park、`--payg-after`、朝のサマリ、macOS Keychain 対応など）は本フェーズ範囲外。

## 10. 変更履歴

| 日付 | 版 | 変更 |
| --- | --- | --- |
| 2026-12-24 | 002 | 初版 |
| 2026-12-24 | 002 | 初回実装完了（`status: implemented`） |
