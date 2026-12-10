---
genre: "検証と文書契約"
slug: "verify"
---

# 検証と文書契約

## ADR-001 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない

- id: ADR-001
- status: accepted
- source: github-actions-verify-失敗 D-003
- 背景: 失敗は CI で見つかったが、レビュー環境から Actions を再実行できない。
- 決定: 合格は `PISTACK_TITLE_IO_COUNT=1` のハーネス exit 0 と `./scripts/verify.sh` exit 0 の2つとする。node の版（22 系、v22.23.5）を記録する。Actions の再実行は受け入れにしない。
- 理由: 同じスクリプトを同じ node で回せば同じ結果になる。再実行できないものを合格条件にすると、確認できないまま合格と書くことになる。
- 影響: 未確認として Actions は未再実行が残る。次の push で確認する前提。

## ADR-002 手順・README・SPEC を実装の契約に追随させる

- id: ADR-002
- status: accepted
- source: ichy-mode-origin-fetch D-009 fetch-originゲートの緩和 D-004
- 背景: 実装に停止条件と `.pistack/` 例外が入ったあと、SKILL.md と SPEC はその停止を書いておらず、逆のことを書いていた。
- 決定: 手順と README の停止条件の列挙、SPEC の要件・テスト計画、`docs/adr` の該当 ADR を実装に合わせる。判断（ASK）が ADR の更新を決めていなくても、実装と ADR は一致させる。索引は生成物として再生成する。SPEC は版を重ね、前の版を supersede する。
- 理由: 正本が実装と違うと、次の担当が古い契約で判断する。
- 影響: 判定表と停止条件が文書の正本になる。

## ADR-003 判定語を SKILL / usage / 実装 / テストで揃え、doc テストで固定する

- id: ADR-003
- status: accepted
- source: ichy-retrospective D-011 fetch-originゲートの緩和 D-005
- 背景: 実装だけが先に進み、SKILL が旧挙動を説明し続ける期間が複数回あった。子は SKILL を読んで動くので、誤った報告や誤った上書き説明につながる。
- 決定: 判定語（同一セッションの条件、`--force` の範囲、`skip` の2種、復旧手順の `session_id` の値など）を SKILL と usage に書き、`grep -qF` の doc テストで固定する。新しい文の存在と旧文の不在を両方固定する。SKILL が引用する stderr 文言がスクリプトに実在することも突き合わせる。SKILL.md の契約文は実装と1対1にする。
- 理由: 文字列契約なら、doc だけが先に変わる drift を `./scripts/verify.sh` で検出できる。
- 影響: 文言を変えるたびに doc テストも直す必要がある。契約はセッションファイルではなく SKILL / usage にだけ置く。

## ADR-004 恒久契約はセッション配下に置かず、verify はセッション非依存で green にする

- id: ADR-004
- status: accepted
- source: ichy-retrospective D-012
- 背景: doc テストがセッション配下の SPEC を必須にしたため、セッションが cleanup で消えると `verify` が赤になる経路が生まれた。リポジトリは解決済みセッションを削除してコミットする運用である。
- 決定: 文字列契約は SKILL / usage / README にだけ置く。テストの fixture が要るときは `mktemp -d` の下に作る。`.pistack` を持たない複製で `./scripts/verify.sh` を丸ごと走らせる回帰テストを置き、再帰は環境変数で止める。テストは実リポジトリの `.pistack/` を対象にしない。
- 理由: `verify` はリポジトリの状態（セッションの有無）に依存せず green であるべきで、依存は CI を不意に赤くする。
- 影響: `verify` の所要時間が約2倍になる（実測 61s → 118s）。CI 時間が問題になったら複製で走らせる対象を狭めるか、静的なガードに置き換える。

## ADR-005 遷移の観測は文書の文言と doc テストで固定し、判定実装を足さない

- id: ADR-005
- status: accepted
- source: retro後のcleanup D-004 ループ後の振り返り D-004
- 背景: ループ出口の retro や cleanup をスクリプトの判定に足すと、依頼の範囲を越えて観測が文書契約から外れる。
- 決定: 変えるファイルは `skills/ichy-mode/SKILL.md`、README のセッションの流れ、`test/ichy-mode/test-session-cleanup.sh`、`test/tooling/test-readme-session-flow.sh` に限る。cleanup のスクリプト、`dispatch.sh`、`HOSTS.md` は変えない。遷移の観測は節と図の文言をテストが固定し、スクリプトの判定は足さない。断言を消して緩めない。
- 理由: 観測点を文書の文言に保てば、実装の判定を増やさずに遷移を固定できる。
- 影響: 差分は技能文書・図・文書テストだけになる。既存の削除条件の行は維持し、矛盾していた複製だけを同じ続きに書き換える。

## ADR-006 手順を消すときは doc テストの期待も一緒に直す

- id: ADR-006
- status: accepted
- source: 旧形式レポートのリネーム手順を残さない D-004
- 背景: `test/tooling/test-docs-pistack.sh` は `pdir=.pistack/sessions` が文書にあることを要求していた。この文字列は手順そのものである。
- 決定: その要求を外す。
- 理由: 手順を消したのに、手順の存在を要求するテストを残すと矛盾する。
- 影響: 手順を消す変更は、必ずドキュメントテストの期待も一緒に直す。

## ADR-007 文書検査は、語の不在だけでなく肯定と否定を組にし、崩したコピーで落ちることを同じテストで確かめる

- id: ADR-007
- status: accepted
- source: readmeのセッションの流れをゴールデンルートに D-005 readmeのセッションの流れをゴールデンルートに D-006
- 背景: 行集合の一致は順不同で、リードの段落構造と状態宣言の並びは未検査だった。ADR の影響行の再発防止に「ラベル」の不在だけを見る検査を置いたが、「7依頼」に戻したコピーは通った。
- 決定: 契約の再発防止は既存テストに否定ケースを足す形にする。分割・段落内空行・文追加・並び入れ替えなど崩したコピーを同じテスト内で実行し、exit 1 を確認する。文書の行は肯定（例: `9本` がある）と否定（例: `7依頼` と `ラベル` が無い）を組にして検査し、旧文言のコピーを注入して exit 1 を確認する。禁止語を含むと説明が不正確になるときは、行の文言を検査の語彙に合わせる。
- 理由: 検査を足すだけでは退行を捕まえたか分からない。1語の不在だけでは、その語を避けた旧契約が通る。
- 影響: テストが仕様の実行可能な写しになる。期待値を変えるときは否定ケースも同時に直す。同じ契約を語る ADR の行は、テストの語彙に合わせて書き直す。

## ADR-008 実行環境が無い要件の未検証は open のまま残し、resolved にしない

- id: ADR-008
- status: accepted
- source: adr-索引の文書リンク D-006
- 背景: 要件は bash 3.2 での動作だが、検証環境は bash 4.4.20 と GNU Awk 4.2.1 のみで、代替の awk も bash 3.2 も無かった。
- 決定: 実行環境が無いことを確認したうえで、状態を open のまま維持し、resolved にしない。コードは変えない。
- 理由: 未実行を「対応済み」と書くと、根拠のない完了になるため。
- 影響: 残課題として次回に申し送る。修正は「実環境で実行」か「依存前提の明記」のどちらか。

## ADR-009 完了の確認は契約テストだけにし、チャット発話の手動確認は残さない

- id: ADR-009
- status: accepted
- source: ask後に席を外せる一言 D-006 pdmが判断して自分で対応 D-006
- 背景: チャットに出た一文は実行中の発話であり、テストからは見えない。文言の矛盾は、仕様が列挙した文の有無だけを見るテストでは残ったまま exit 0 になった。
- 決定: 完了の確認は契約テストと `./scripts/verify.sh` だけである。スキルに意味と条件が書いてあることを見る。契約テストは、新しい文の有無と旧文の不在に加え、残した禁止と境界の文が残っていることも成功条件にし、旧文を戻したフィクスチャで exit 1 を確認する。手動確認は残さない。
- 理由: 観測すべきは条件がスキルに書いてあることであり、そこは自動化できる。矛盾は文言なので、手動確認には残さない。
- 影響: `test-leave-seat.sh` と `test-pdm-self-step.sh` が、各文を削ったフィクスチャで exit 1 になる。

## ADR-010 検証コマンドは CURSOR_AGENT と ICHY_MODE_SUBAGENT を外して実行する

- id: ADR-010
- status: accepted
- source: ask後に席を外せる一言 D-007
- 背景: `dispatch.sh` は子に `ICHY_MODE_SUBAGENT=1` を export する。子が verify を実行すると `test-dispatch.sh` が `dispatch: refusing nested dispatch` で exit 4 になる。`CURSOR_AGENT` があるとホストを cursor と判定し、範囲外の `test-ichy-models.sh` が exit 1 になる。
- 決定: 記録する検証コマンドは `env -u CURSOR_AGENT -u ICHY_MODE_SUBAGENT ./scripts/verify.sh` とし、環境依存の理由を1行添える。`test-dispatch.sh` 側で環境を分離する恒久対策は範囲外として残す。
- 理由: 子環境で赤になるコマンドを記録すると、次の子がその赤を変更の失敗と誤認する。外すと pi 判定になり、GitHub Actions の `./scripts/verify.sh` と同じ解決になる。
- 影響: SPEC の検証コマンドをこの形で書く。

## ADR-011 verify-bash32 のコンテナに python3 を入れる

- id: ADR-011
- status: accepted
- source: 読めないfallbackは子の終了を保つ D-003
- 背景: 同じイメージ（`bash:3.2.57`）では `apk add git nodejs` のあと python3 が無く、`test-quota-fallback.sh` が `python3 is required` で落ちる。dispatch が先に落ちていたため、失敗ランでは見えていなかった。
- 決定: `scripts/verify-bash32.sh` のコンテナに python3 を入れる。
- 理由: quota-fallback のテストが python3 を要求し、nodejs には含まれない。
- 影響: `./scripts/verify-bash32.sh` は `verify: all checks passed`（`test-dispatch: OK`、`test-quota-fallback: OK`）。

## ADR-012 ホスト固有の語は shared/hosts.md にだけ置き、SKILL.md には書かない

- id: ADR-012
- status: accepted
- source: cleanup用staffロール追加 D-004
- 背景: verify.sh が落ちた。原因は ichy-mode/SKILL.md に CURSOR_SESSION_ID があり、drift テストの禁止語と test-fetch-origin.sh の必須文字列が食い違っていたこと。該当文は以前から HEAD にあり、直近の変更の差分ではなかった。
- 決定: ホスト固有トークンを SKILL.md から外し、shared/hosts.md に節として移す。test-fetch-origin.sh の検査先も shared/hosts.md に向ける。
- 理由: リポジトリ方針が「ホスト差分は HOSTS.md にだけ書く」であり、drift テストはその方針を機械的に検査している。検査の食い違いは方針側に寄せれば解ける。
- 影響: ドキュメントの正本が1箇所に戻り、drift テストと fetch-origin テストが同時に通る。HOSTS.md にスクリプト名を書くと別の検査が落ちるため、スクリプト名は書かない。

## ADR-013 ドキュメントの行番号を固定したテストは、内容の検査に直す

- id: ADR-013
- status: accepted
- source: 委譲時にモデルを伝える D-005
- 背景: 既存のテストが shared/hosts.md などの行番号を固定して検査しており、追記のたびに失敗していた。
- 決定: ichy-mode の dispatch / effort-slug のテストと tooling の docs 検査で、行番号固定を内容検査に置き換える。
- 理由: ドキュメントへの追記のたびにテストが壊れるのを防ぐ。
- 影響: 以後の hosts.md や SKILL.md への追記で、これらのテストは行番号起因では落ちない。

## ADR-014 verify.sh は README.en.md を必須ファイルとし、README.md と同じ検証をかける

- id: ADR-014
- status: accepted
- source: readme英語版 D-002
- 背景: verify.sh は README.md についてだけ、スキル一覧（`### ` 見出し）と skills/ 直下の一致、相対リンクの実在、`--links` / `--links-only` の外部 URL を検査していた。
- 決定: 同じ検証を README.en.md にもかける（英語版のスキル節は `## Skills`）。README.en.md が無いと verify は FAIL する。検査は対象ファイルと表示名を引数に取る関数にまとめ、両版を同じ経路に通す。
- 理由: スキルを追加・改名したとき、英語版のスキル一覧の更新漏れとリンク切れを機械で検出するため（ユーザの確定）。英語版を任意（無ければ skip）にすると、英語版の消し忘れや欠落を検出できないため必須にした。
- 影響: verify.sh とそのテストの skeleton は README.en.md を前提にする。スキルの追加・改名では両 README の更新が必要になり、片方だけだと verify が FAIL する。外部 URL の検査対象が README.en.md の分だけ増える。

## ADR-015 ロック競合テストのラウンドを 10 から 3 に減らし、並列度と各ラウンドの検査は変えない

- id: ADR-015
- status: accepted
- source: verify.sh-高速化 D-002
- 背景: 採番ロックと取得ロックの奪取テストは、死んだロックを 8 プロセスが奪う反復を 10 回回していた。
- 決定: 反復を 3 回にする。並列 8、各回の検査（終了がすべて 0、NNN が `001`〜`008` で一意、ロックと `.steal` が残らない）とループ後のラウンド番号の検査は残す。
- 理由: ユーザ判断（最速の案を選び、競合の間欠失敗を検出する力が弱くなることを受け入れた）。
- 影響: 奪取の間欠的な競合は以前より見つかりにくい。間欠失敗を疑うときは、ラウンドを一時的に増やして手元で回す。

## ADR-016 sessions を読まないことの検査は verify 全体の再実行をやめ、対象の検査に絞る

- id: ADR-016
- status: accepted
- source: verify.sh-高速化 D-003
- 背景: `test-verify-session-free.sh` は verify 全体を内側でもう一度実行しており、verify の時間をほぼ倍にしていた。
- 決定: verify を再実行しない。`scripts/verify.sh` が `.pistack/sessions` を読まないこと、`test/*/test-*.sh` がリポジトリの `.pistack/sessions`（`$ROOT` 系の 4 表記）を読まないこと、README と `skills/ichy-cleanup/SKILL.md` に恒久の削除契約の文があることを直接検査する。再帰ガードの環境変数は置かない。各検査はパスを引数に取る関数にし、実ファイルと壊したコピーの両方に当てる。
- 理由: ユーザ判断（速いが契約の一部だけになる案を選択）。
- 影響: 相対パス（`cd "$ROOT"` 後の `.pistack/sessions`）、`$ROOT` 以外の変数名、`test/*/` 直下以外のヘルパーからの読み込みは検出しない。この穴は受け入れ済みで、直さない。

## ADR-017 `test-fetch-origin.sh` の `run_at` は子から `PI_SESSION_ID` と `CURSOR_SESSION_ID` を外す

- id: ADR-017
- status: accepted
- source: verify.sh-高速化 D-006
- 背景: エージェントセッションの中で verify を回すと、親のセッション ID が子に渡り、揃った作業ツリーの判定が `already-aligned` ではなく `session-cached` になってテストが落ちていた。
- 決定: `run_at` は `env -u PI_SESSION_ID -u CURSOR_SESSION_ID` で実行する。明示した `CURSOR_SESSION_ID` を渡す既存ケース（2 回目が `session-cached`）は残す。
- 理由: verify はエージェントセッションの中でも緑であるべきで、セッション ID によるキャッシュの検査は明示的に ID を渡すケースが担っているため。
- 影響: 親に両方の ID があっても 2 回の `run_at` は `already-aligned` になる。

## ADR-018 「含まない」の文言検査は、番号付きの項目の形を禁止語にする

- id: ADR-018
- status: accepted
- source: 依頼未指定時の番号付き選択肢 D-005
- 背景: 最初のテストは、`resume` の行に `レビューして` が無いことを全角括弧付きの部分一致で検査していた。実際の行は「`レビューして` は出さない」と説明する文を含むため、検査語は現状にも悪化形（`4. レビューして` を足す）にも一致せず、何を足しても落ちなかった。`choose` の `続き` も同じ構造だった。
- 決定: `lacks_item` で `[0-9]\. ` に続く項目の形を禁止する。`resume` は一覧部分（最初の「。」まで）だけを切り出して `レビューして` の不在も検査する。
- 理由: 説明文に同じ語が出る行では、語そのものの不在は検査できず、部分一致は空振りする。番号付きの項目の形なら、一覧に足されたときだけ落ちる。
- 影響: 複製に悪化形を足すと FAIL（exit 1）になることを確認済み。

## ADR-019 hosts.md の不在検査は、ホスト差分を表す語だけに絞る

- id: ADR-019
- status: accepted
- source: 依頼未指定時の番号付き選択肢 D-006
- 背景: 最初のテストは hosts.md 全体に「選択肢」という語が無いことを要求していた。
- 決定: `AskUserQuestion`、「選択肢の提示」、「番号付き箇条書き」の不在だけを検査する。
- 理由: 意図はホスト別の選択肢の書き分けを足さないことであり、無関係な将来の文章（モデル選択の説明など）で落ちるのは脆い。
- 影響: 無関係な「選択肢」を含む文を hosts.md に足してもテストは通る。

## ADR-020 link.sh を呼ぶテストは HOME と hook 系 env を tmp に向け、それを検査するテストを置く

- id: ADR-020
- status: accepted
- source: claude-codeのターミナルタイトル D-007
- 背景: link.sh が新しい env の既定を `$HOME` 配下に向けたため、env を渡さずに link.sh → `--unlink` を呼ぶ既存テストが、verify のたびにユーザの実 `settings.json` を再整形し、本物の hook 登録を外していた（critical）。
- 決定: link.sh を呼ぶ全テストで `CLAUDE_HOOKS_DIR` / `CLAUDE_SETTINGS_FILE` / `CURSOR_HOOKS_DIR` / `CURSOR_HOOKS_FILE` と `HOME` を tmp に向ける。`test/tooling/test-tests-keep-home.sh` が、link 系 env を外した空の HOME で該当テストを回し、HOME 配下に何か作れば FAIL にする（検査器自体が捕まえられることを fixture で先に確かめる）。
- 理由: スコープは「ユーザのホーム配下の実ファイルを直接書き換えない」としていたのに、テスト経由で破っていた。同じ形の漏れを今後も機械的に捕まえるため。
- 影響: 対象テストは `scripts/link.sh"` の文字列で選ぶので、別の書き方で link.sh を呼ぶテストが増えると漏れる。

## ADR-021 テストの時刻付け・時間計測・pid 取得は node と POSIX sh に寄せる

- id: ADR-021
- status: accepted
- source: claude-codeのターミナルタイトル D-010
- 背景: README は verify とテストが bash 3.2 で動くことを要件にし、その確認手段の `scripts/verify-bash32.sh` は docker の Alpine（BusyBox）で動く。修正のたびに足したテストが `EPOCHREALTIME`（bash 5）、`touch -d '1 hour ago'`（GNU のみ）、`$BASHPID`（bash 4）で順に落ちた。
- 決定: 古い mtime は node の `fs.utimesSync`（`age_1h`）、ミリ秒は `node -e 'console.log(Date.now())'`（`now_ms`）、サブシェルの pid は `$(exec sh -c 'echo "$PPID"')` で取る。
- 理由: hook と同じ依存（node）で足り、GNU / BusyBox / BSD / bash 3.2 の差に依らない。
- 影響: `test-hook-title.sh` が bash 4.4 と docker の bash 3.2 の両方で通る。

