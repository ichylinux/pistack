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
- 背景: 実装だけが先に進み、SKILL が旧挙動を説明し続ける期間が複数回あった。サブエージェントは SKILL を読んで動くので、誤った報告や誤った上書き説明につながる。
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

## ADR-031 検査の失敗確認は、実データの写しではなくテスト内で作る固定の ADR で行う

- id: ADR-031
- status: accepted
- source: adr-の-superseded-by-の参照先が実在するかを検査する D-002
- 背景: 初回実装は、壊した写しの対象を実 .pistack/adr の直下のファイルにある superseded-by の行から選んでいた。
- 決定: 参照切れと superseded-by 欠落の確認は固定の ADR で行う。実 .pistack/adr は成功の確認だけに使う。
- 理由: 実データの置き方に依存すると、superseded の ADR が無い構成や分割ジャンルだけの構成で、参照が正しくてもテストが原因を出さずに失敗する。
- 影響: ADR の削除や分割でテストの前提が崩れない。失敗確認は終了コードと報告文の両方を見る。

## ADR-032 採番ロックのまれな失敗は、追加修正もテストの再試行も入れず、既存の回帰テストで検出する

- id: ADR-032
- status: accepted
- source: test-number-lock.sh-のまれな失敗の原因を確かめる D-001
- 背景: 採番の並列テストがまれに失敗しており、ロック奪取処理を修正した `0b90175` で同じ症状が解消したか確認が必要だった。
- 決定: 追加修正もテスト側の再試行も入れず、既存の `vanished` と `swap` で回帰を検出する。
- 理由: 修正前は、旧所有者の死亡判定に基づいて新所有者の `meta` を消し得た。現行は削除前に PID とホストを読み直し、不一致・欠落・空なら削除しない。遅延付きの比較では修正前が10/100回失敗、現行が0/200回で、現行の通常テストも500回完了して失敗0回だった。再試行ではロックの不具合を隠してしまう。
- 影響: 製品コードと常設テストは変更せず、反復は一時コピーでの検証にとどめた。

## ADR-033 改称するのは当該の段を指す表示だけにする

- id: ADR-033
- status: accepted
- source: 序盤ゲートをセッショントークに改称する D-002
- 背景: 「ゲート」という語は、この段の略称のほかに別の意味でも使われている。図の状態 id とテストのファイル名にも `gate` がある。
- 決定: この段を指す略称「ゲート」と英語の early gate / intake gate は「セッショントーク」/ session talk にする。RETRO ゲート、fetch-origin のゲート、標準パターンの表の見出し「ゲート」、図の状態 id `gate`、`test-clarify-gate.sh` は変えない。
- 理由: 前者は同じ段の呼び名である。後者は別の意味であるか、用語の表示ではない。
- 影響: 振る舞い、手順、スクリプトの入出力は変わらない。「ゲート」を一括置換してはならない。

## ADR-034 サブエージェントの呼び方は「サブエージェント」に統一し、規則を ichy-mode に置いてテストで検査する

- id: ADR-034
- status: accepted
- source: サブエージェントの呼び方を統一する D-001 サブエージェントの呼び方を統一する D-002 サブエージェントの呼び方を統一する D-003
- 背景: 同じものを別の短い呼び方でも書く箇所があり、呼び方が揃っていなかった。置換しただけでは旧表現が戻りうる。旧表現に使う漢字は、OS のプロセスを指す語や、別の語の一部にも現れる。
- 決定: 文書、コメント、出力文言、テストの期待文字列、ADR の本文・見出し・アンカーで「サブエージェント」を使う。ichy-mode の SKILL.md に規則を1文置き、`test/tooling/test-docs-pistack.sh` で旧表現が無いことを検査する。置換は除外する語と行を指定して行い、OS のプロセスを指す用法、語の一部、ADR の `- source:` 行は残す。振る舞い、入出力の形式、英語の識別子は変えない。
- 理由: ユーザが統一を依頼した。文書、レポート、PdM の発話で、同じものを同じ名前で出すためである。無条件の一括置換は、OS のプロセスを指す表現や「識別子」などの語を壊す。
- 影響: 検査の対象は README.md、docs、shared、各 SKILL.md である。スクリプト、hooks、ADR に旧表現が戻っても検出しない。見出し、引用、`HOSTS.md` の節名を読むテストは同時に替える必要がある。

## ADR-035 タイトル hook の実物を起動するテストは `PISTACK_TITLE_TTY` で書き込み先を渡し、hook の側では打ち消さない

- id: ADR-035
- status: accepted
- source: テストが端末のタイトルを積み残す漏れを直す D-001 テストが端末のタイトルを積み残す漏れを直す D-002
- 背景: サブエージェントが動かしたテストが実 hook を書き込み先の指定なしで起動し、`CSI 22 t` を祖先の端末へ1回書いていた。余分に1段積まれると、ホストの終了時の `CSI 23 t` は途中のタイトルへ戻る。
- 決定: 実 hook を起動するテストは `PISTACK_TITLE_TTY` でテスト用のファイルを渡し、そのファイルに書かれたことも検査する。hook には余分な push の打ち消しを足さない。
- 理由: hook はこの値があるときそのファイルだけに書き、ほかの端末を探さない。書かれたことを検査すれば、上書きが効かなくなった回帰を検出できる。hook の側では、余分な段を別のプロセスが積んだ段と区別できない。
- 影響: 実 hook を起動するテストは、それぞれが書き込み先を指定する必要がある。hook と pi 拡張の動作は変わらない。

## ADR-036 検証コンテナに procps 版の ps を入れ、BusyBox の ps には対応しない

- id: ADR-036
- status: accepted
- source: bash-3.2-の-ci-でタイトル-hook-のテストが失敗する D-001
- 背景: verify-bash32 のコンテナの ps は BusyBox 版で、端末を pts/0 ではなく 136,0 と出す。実物の ps の検査が必ず失敗していた。
- 決定: コンテナに procps-ng を入れる。hook の読み取りも検査も変えない。
- 理由: hook が ps を使うのは /proc の無い環境（macOS など）だけで、BusyBox の ps は使わない。読めるようにしても使われないコードになり、検査を飛ばすと bash 3.2 での検査が減る。
- 影響: コンテナの依存が1つ増える。

## ADR-037 GitHub Actions の action 参照はメジャータグ @v7 にし、node-version: 22 は維持する

- id: ADR-037
- status: accepted
- source: github-actions-の-node-20-警告を解消 D-001
- 背景: ランナーが Node.js 24 で動くようになり、Node 20 向けにビルドされた actions/checkout@v4 / actions/setup-node@v4 が CI ログに非推奨警告を出していた。将来のランナー更新で破損しうる状態だった。
- 決定: verify.yml の actions/checkout 3 箇所と actions/setup-node 1 箇所を @v7 に更新する。node-version: 22 は変えない。v6 は採用しない。
- 理由: 両 action の v7 の action.yml は runs.using: node24 で、タグも実在する（git ls-remote と raw.githubusercontent.com の action.yml で確認）。リポジトリの従来どおりメジャータグでピンする。v6 はタスクが v7 を指定していたため。
- 影響: 変更は verify.yml と test/tooling/test-verify.sh に限定。verify ジョブの手順・条件・スクリプト、他のワークフローは触らない。test-title-stack.sh が Node 22.6+ の TypeScript stripping に依存するため、Node 22 を外す変更は静的テストが検出する。

## ADR-038 verify のテスト1本ごとに時間の上限を入れる

- id: ADR-038
- status: accepted
- source: ci-の-verify-ジョブが終わらない原因を直す D-001
- 背景: verify ジョブが結果を出さずに走り続けた run で、止まったテストの名前がログに出なかった。verify.sh はテストの終了後にしか名前も出力も出さない。原因の修正とジョブの timeout-minutes は、このセッションの前に済んでいた。
- 決定: scripts/verify.sh がテスト1本ごとに上限（VERIFY_TEST_TIMEOUT、既定 600 秒）を持ち、超えたら止めて名前とそこまでの出力を出して失敗にする。
- 理由: ジョブや step の timeout-minutes では止まったテストの名前が出る保証が無い。step の上限は手元にも効かない。600 秒は、CI のジョブ全体が 3〜5 分なので正常なテストは掛からず、ジョブの上限 30 分より十分前に止まる。
- 影響: 上限超過は timed out after Ns と出る。1〜99999 の整数でない指定はテスト開始前に exit 1。テストが自分で別のプロセスグループに移した子は残りうる。

## ADR-039 上限の監視は verify.sh 内の python3 スクリプトで行う

- id: ADR-039
- status: accepted
- source: ci-の-verify-ジョブが終わらない原因を直す D-002
- 背景: bash 3.2 と bash 4 以上の両方で動く必要があり、中断（INT / TERM / HUP）の既存の契約も保つ。
- 決定: verify.sh の変数に持つ python3 の監視がテストを別のプロセスグループで起動し、シグナルを転送し、上限で TERM、5 秒後に KILL する。上限超過はマーカーファイルで判定する。
- 理由: coreutils の timeout は macOS に無く BusyBox と挙動が違う。bash の背景監視は SIGINT の扱いが変わり、bash の版ごとの信号処理の差を踏む。骨格 repo は verify.sh だけをコピーするので別ファイルにしない。終了コード 124 だけではテスト自身の exit 124 と区別できない。
- 影響: verify.sh は python3 が無いと開始前に失敗する。監視がシグナルを転送しないと、中断でテストが残る。

## ADR-040 まれなシグナル取りこぼしの回帰は、動作ではなく書き方の検査で防ぐ

- id: ADR-040
- status: accepted
- source: ichy-durable-の停止シグナルの取りこぼしを直す D-002
- 背景: 失う時刻の幅が狭く、直す前でも数百から数千回に1回しか起きない。
- 決定: test-durable-park.sh で、待つ間に毎回通る関数を declare -f で取り出し、continue / break とコマンド置換が無いこと、wait_current_pi がバックグラウンドのジョブと wait で待つことを調べる。
- 理由: 動作で確かめるテストは、頻度が低いため CI では安定しない。書き方の検査は、修正前の版で必ず失敗する。
- 影響: 検査する関数名はテストの一覧に手で書いてある。待ちのループから新しい関数を呼ぶときは、一覧にも足さないと検査から漏れる。

## ADR-041 利用者向けの停止手順は README に書く

- id: ADR-041
- status: accepted
- source: ichy-durable-の停止手段 D-001
- 背景: 仕様の実装後、README を利用者向けに絞るコミット `698af1f` が停止の詳細を `docs/durable.md` / `docs/durable.en.md` に移し、README には `Ctrl-C` と再開の1文だけが残った。仕様は実装済みの扱いのまま、README の要件を満たさなくなっていた。
- 決定: docs への移動を正として仕様を改訂するのではなく、`README.md` と `README.en.md` に停止手順と停止後の状態を戻す。
- 理由: ユーザは、止める手順と止めたときの状態の反映先を README と回答していた。docs への移動を正とするには仕様の改訂と利用者の判断が要る。
- 影響: 両 README の `ichy-durable` の節に、`Ctrl-C`（exit 130）、別端末の `kill <pid>`（exit 143）、`pi` と子孫プロセスの停止と後始末、行が `pending` に戻り次回そのタスクから再開すること、セッションファイルが消えているときの例外を書いた。コードの挙動は変えていない。詳細は docs にも残る。

## ADR-042 確率的な不具合の多数回テストは常設せず、環境変数で指定する手動の確認にする

- id: ADR-042
- status: accepted
- source: bash5.2のコマンド置換中の信号を調べる D-004
- 背景: bash 5.2 以上で 2b を 1,000 回にしたら、`verify.sh` の1テスト 600 秒の上限を超えて失敗した。
- 決定: 通常は bash の版によらず 20 回。多数回は `ICHY_TEST_TERM_2B_TRIALS=1000` を指定してテストファイルを直接実行する。
- 理由: 1,000 回は確認の方法であって常設の回数ではない。後始末そのものは故障注入が毎回確かめる。
- 影響: `test-durable-signal.sh`。通常の実行は exit 2 の分岐を毎回は通らない。

## ADR-043 受け入れは自動テストで判定し、get の stdout 全体を見る

- id: ADR-043
- status: accepted
- source: cloud-models-conf-の通知が-list-get-の-stdout D-004
- 背景: 既存の変換テストは pull が stdout に1行出す前提で、クラウド同期の get の最終行だけを見ていた。
- 決定: 受け入れは自動テストで判定する。クラウド同期の get は stdout 全体が一覧1行であることを見る。最終行だけを見る回避は残さない。
- 理由: 最終行だけを見ると、先頭に混ざった通知を見逃す。手動確認だけで完了にしない。
- 影響: 一時ストアと runtime を用意した list / get / pull / push / skip の検査を足し、変換テストのクラウド get を stdout 全体の検査に直した。

