---
genre: "検証と文書契約"
slug: "verify"
---

# 検証と文書契約

## ADR-001 合格はローカルの verify.sh とし、再実行できない CI を受け入れにしない

- id: ADR-001
- status: superseded
- superseded-by: ADR-028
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
- 決定: 手順と README の停止条件の列挙、SPEC の要件・テスト計画、`.pistack/adr` の該当 ADR を実装に合わせる。判断（ASK）が ADR の更新を決めていなくても、実装と ADR は一致させる。索引は生成物として再生成する。SPEC は版を重ね、前の版を supersede する。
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
## ADR-022 テストでは `printf` の出力を `grep -q` にパイプで渡さず、`grep -q ... <<<"$text"` を使い、検査器で固定する

- id: ADR-022
- status: superseded
- superseded-by: ADR-027
- source: 環境と負荷で落ちるテストを直す D-003
- 背景: `pipefail` のもとで `grep -q` が一致した時点で終わると、負荷で `printf` が SIGPIPE（141）になり、一致していてもパイプが失敗する。同じ形を12並列で動かすと3600回中4回起きた。テスト24ファイルにこの形があった。
- 決定: 肯定、否定、多段の絞り込みのどれも、パイプを使わない形に書き換える。`test/tooling/test-no-printf-grep-pipe.sh` が全テストを走査し、この形があれば失敗する。
- 理由: 肯定の検査は偽の失敗になり、否定の検査は違反を見逃す側に倒れる。どちらもまれにしか起きないので、再実行では気づけない。
- 影響: 検査器は `test/*/*.sh` と `scripts/*.sh` を走査し、`printf` に限らず、どのコマンドの出力でも `grep -q` へのパイプを検出する。`| { grep -q x; }` と `| \grep -q x` は検出しない。

## ADR-023 文書を検査するテストは、結果がロケールで変わらない書き方にする

- id: ADR-023
- status: accepted
- source: 環境と負荷で落ちるテストを直す D-004
- 背景: `test-skill-host-drift.sh` の `[^。]` は、C ロケールではバイト単位になる。`。` と先頭バイトが同じ文字で一致が切れ、`LANG` も `LC_ALL` も空のクラウド環境で毎回失敗した。
- 決定: テストの先頭で `LC_ALL=C` に固定し、「`。` を含まない」の判定は正規表現ではなくシェルの文字列比較で行う。
- 理由: テストで `C.UTF-8` を指定する案は、macOS と bash 3.2 の環境にあるとは限らないので採らなかった。日本語に接する `\b` の判定もロケールで変わるので、固定が要る。
- 影響: ロケールが POSIX でも UTF-8 でも同じ結果になる。禁止語の直後に日本語が続く行も検出する。

## ADR-024 待ちの回数と期限の検査は仮想の時計で行い、実時間は下限だけを確かめる

- id: ADR-024
- status: accepted
- source: 環境と負荷で落ちるテストを直す D-006
- 背景: claim の待ちの検査は、秒の境界を実時間で数えていた。負荷で最初の待ちの前に秒が進むと、期限切れが先に来て `sleep 1` が0回になり、本体が正しくても落ちた。
- 決定: 待ちの回数と期限は、差し替えた時計で決める。実時間の検査は、負荷で破れない下限だけにする。
- 理由: 上限を延ばすだけでは、負荷への依存が残る。仮想の時計なら、回数と待ち時間を範囲ではなく厳密に比べられる。
- 影響: `test-session-claim.sh` は8並列24回で失敗0回になった。並列の試行は時間がかかるので `verify.sh` に入れていない。

## ADR-025 verify.sh はテストを並列に実行し、本数は VERIFY_JOBS で変える

- id: ADR-025
- status: accepted
- source: verifyの並列化と待ち時間の短縮 D-001
- 背景: `./scripts/verify.sh` は88本のテストを1本ずつ実行し、4コアで約201秒かかっていた。
- 決定: ワーカーを本数分起動し、未着手のテストを取り合う。既定は CPU 数（上限8）、`VERIFY_JOBS=1` で1本ずつ。失敗が出たら新しいテストを始めず、始めた分の失敗はすべて名前・終了コード・出力を出す。
- 理由: ユーザがテストの遅さを指摘し、並列化を選んだ。`xargs -P` は失敗での打ち切りと出力の分離が GNU / BSD / BusyBox で違い、`wait -n` は bash 3.2 に無いので、どちらも使わない。
- 影響: 手元の所要は約47秒、CI の verify ジョブは約3分から約1分半になった。テストは他のテストと同時に動く負荷の中で通る必要がある。

## ADR-026 並列の取り合いは noclobber（O_EXCL）で決め、mkdir の成否に頼らない

- id: ADR-026
- status: accepted
- source: verifyの並列化と待ち時間の短縮 D-002
- 背景: 最初の実装は「`mkdir` が成功したら自分のテスト」とした。CI の verify が2回とも失敗した。
- 決定: サブシェルの `set -C` と `: >file` で取り、取れたワーカーだけがディレクトリを作る。
- 理由: uutils coreutils 0.8.0 の `mkdir` は、作成が競合で負けてもディレクトリがあれば成功を返す（ソースで確認）。2つのワーカーが同じテストを取り、全テストが通っても exit 1 になりうる。noclobber は bash 3.2 でも使える。
- 影響: 外部コマンドの実装差に排他が依存しない。uutils の判定順をまねたスタブの検査が `test-verify.sh` にある。

## ADR-027 テストと `skills/`・`scripts/` のスクリプトでは、コマンドの出力を `grep -q` にパイプで渡さず、`grep -q ... <<<"$text"` を使い、検査器で固定する

- id: ADR-027
- status: accepted
- source: 完了コミットの削除漏れと周回判定の不安定を直す D-002
- 背景: `pipefail` のもとで `grep -q` が一致した時点で終わると、負荷で書き手が SIGPIPE（141）になり、一致していてもパイプが失敗する。ADR-022 はテストでこの形を禁止していたが、`skills/` のスクリプト9本に18か所残っていた。`loop-next.sh` では、同じ指摘が残っていても `next=fix` を返しうる状態で、`verify.sh` が `test-loop-next.sh` で1回落ちた。
- 決定: `skills/` のスクリプトにも同じ禁止を適用し、18か所すべてを `grep -q ... <<<"$text"` に書き換える。`test/tooling/test-no-printf-grep-pipe.sh` の走査対象に `skills/*/scripts/*.sh` を足す。`loop-next.sh` だけを直す案と、`grep -q` をやめて出力を捨てる案は採らない。
- 理由: 本番のスクリプトでは、まれな偽の結果が判定そのものを誤らせる。走査対象を広げれば再発を検査で止められる。直す範囲はユーザの回答で確定した。出力を捨てる案は、テストで既に使っている形と揃わない。
- 影響: 検査器は `test/*/*.sh`、`scripts/*.sh`、`skills/*/scripts/*.sh` を走査し、`printf` に限らず、どのコマンドの出力でも `grep -q` へのパイプを検出する。`| { grep -q x; }` と `| \grep -q x` は検出しない。`grep -q` 以外の、途中で読むのをやめるコマンドは見ない。

## ADR-028 手元の作業は関連テストだけで確認し、全件は CI に任せる

- id: ADR-028
- status: accepted
- source: verify.shで関連テストだけを流す D-001
- 背景: `./scripts/verify.sh` は全105本を毎回実行し、手元で数分かかった。ichy-fix は修正の周回ごとに全件の実行を求めていた。これまでの決定は、手元の `verify.sh` 全体の成功を完了の合格条件にしていた。
- 決定: 実装、レビュー、修正の確認は、変更に関連するテストをおおまかに選んで実行すればよい。全件は CI が引数なしの `verify.sh` で実行する。ichy-execute と ichy-fix の指示は、CI が全件を実行するリポジトリに限って関連テストでよいとし、CI が無いか分からないときは全件とする。
- 理由: ユーザが「必ずCIが全件を拾うので各タスクは関連テストをおおまかに拾って確認でOK」と決めた。スキルは他のリポジトリでも使うので、CI が無い所で検証が弱くならないように条件を付けた。
- 影響: 選び漏れは、プッシュして CI が動くまで見つからない。`AGENTS.md` に選び方の目安を置き、`test-verify.sh` が規則の文と、CI が引数なしで実行することを検査する。

## ADR-029 awk の正規表現では、マルチバイト文字を角括弧に入れず、選択で書く

- id: ADR-029
- status: accepted
- source: verify.shの失敗テスト2本を直す D-001
- 背景: 申し送りの判定が `[。.]?` を使っていて、mawk では「なし。」に一致せず、テストが失敗していた。
- 決定: `(。|\.)?` のように選択で書く。gawk を必須にしない。
- 理由: mawk はバイト単位で照合するので、角括弧の中の「。」は1バイトにしか一致しない。選択なら awk の実装とロケールに依存しない。gawk を必須にすると依存が増える。
- 影響: mawk と gawk、`LC_ALL=C` と `C.UTF-8` のどの組み合わせでも同じ結果になる。

## ADR-030 ロックの待ちの合否は、実時間ではなく `sleep` で要求した秒数の合計で決める

- id: ADR-030
- status: accepted
- source: test-number-lock.sh-の時間上限が高負荷で落ちるのを直す D-001
- 背景: `test-number-lock.sh` は実時間が15秒以上だと失敗し、ロックが正しくても高負荷で落ちた。待ちが延びる不具合を見つける役割は残す必要があった。
- 決定: 実時間の判定をやめ、記録用の `sleep` を `PATH` の先頭に置いて、呼んだプロセス、秒数、ロックの状態をケースごとの上限と比べる。
- 理由: 負荷で `sleep` の間が延びても、要求した秒数の合計は増えない。上限を延ばす案は延びを見逃し、負荷を測る案は測定後の変化で誤り、CPU 時間で測る案は待ちを検出できない。
- 影響: `sleep` を使わない待ちと、小さい延びは検出できない。正確な期限は、仮想の時計を使う `test-session-claim.sh`（ADR-024）が確かめる。

