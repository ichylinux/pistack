---
title: "origin-HEAD 欠落時の自動復旧"
slug: "origin-head-欠落時の自動復旧"
session_date: 2026-12-10
date: 2026-12-10
session_id: "origin-head-欠落時の自動復旧/2026-12-10/1"
sessions:
  - "origin-head-欠落時の自動復旧/2026-12-10/1"
status: draft
---

# RETRO: origin-HEAD 欠落時の自動復旧

## 対象セッション

- slug: origin-head-欠落時の自動復旧
- セッション開始日: 2026-12-10

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。理由が書けない決定は D-### にしない。 -->

### D-001 origin/HEAD が欠落しているときだけ `git remote set-head origin -a` で自動設定して続ける

- 背景: クラウド環境（Claude Code on the web など）ではリポジトリ取得時に `refs/remotes/origin/HEAD` が作られず、ichy-mode 起動直後の `fetch-origin.sh` が `fetch-origin: origin/HEAD is missing` で exit 1 になり、実際に起動が止まった。
- 決定: origin/HEAD を解決する処理を `resolve_origin_head`（成功で既定ブランチ名と先端コミットを設定、失敗で非0）にまとめる。解決できず、かつ origin/HEAD がシンボリック ref としても通常の ref としても存在しないときだけ、`GIT_TERMINAL_PROMPT=0 git remote set-head origin -a` を出力を捨てて1回実行し、再解決する。再解決できなければ従来どおり `origin/HEAD is missing` / exit 1 で止め、作業ツリーと HEAD を動かさない。fetch を省略する session-cached の経路にも同じ復旧を掛ける。
- 理由: `set-head -a` は origin に既定ブランチを問い合わせるので、既定ブランチ名を誤らない。`refs/remotes/origin/main` などを推測して設定する案は、既定ブランチ名を誤る可能性があるため却下した。既にある origin/HEAD（別ブランチを指すもの、ダングリングなもの、通常 ref のもの）を書き換えると利用者の設定を壊すので、欠落時に限る。
- 影響: 復旧は stdout / stderr に何も出さず、成功時 stdout の1行の契約（already-aligned / session-cached / fast-forward / checkout）と停止文言・exit は変わらない。欠落時だけ origin へのネットワーク問い合わせが1回増え、到達不能なら従来どおり停止する。ダングリングな origin/HEAD や通常 ref の origin/HEAD は、変更前と同じく自動復旧せず停止する。テストは欠落からの復旧（fetch 経路と session-cached 経路）、already-aligned、origin の HEAD が無いブランチを指す場合、既存の origin/other を書き換えないこと、到達不能 origin での停止、SKILL.md の文言を固定した。SKILL.md「origin の取得」節に自動設定の記述を足した。

## 学び・教訓

- origin/HEAD の有無は clone の経路と git の設定で変わる。origin/HEAD に依存するスクリプトは「無い」を正常な入力として扱い、推測ではなく origin への問い合わせで埋める。
- 「欠落」と「既にあるが壊れている」を分けて判定する。シンボリック ref として読めるか、通常の ref として存在するかのどちらかなら「既にある」とみなし、触らない。
- 復旧を足すときは、fetch を省略する早道（session-cached）にも同じ処理が要るかを確かめる。早道だけ復旧が抜けると、2回目以降の起動で止まる。

## 再利用できるパターン

- 欠落の再現: ローカルの bare リポジトリから clone し、`followRemoteHEAD never` を設定して `refs/remotes/origin/HEAD` を消す。クラウド環境の clone 直後の状態をローカルで代替できる。
- 失敗系の再現: origin の URL を存在しないパスにする（到達不能）、origin の HEAD を存在しないブランチに向ける（`set-head -a` が既定ブランチを決められない）。どちらも exit 1、HEAD 不変、origin/HEAD が作られないことを見る。
- 回帰の効き目を確かめる: 新しいテストを修正前のスクリプト（origin/main の worktree）に当て、復旧のケースで落ちることを確認してから採用する。
- 無関係な既存 fail の切り分け: 変更前（origin/main の worktree）でも同じ箇所で落ちるかを確かめ、落ちるなら今回の変更と無関係として記録する。

## 想定外だったこと

- 期待: 全テストが通れば `./scripts/verify.sh` で完了を確かめられる。実際: `test-quota-fallback.sh`（python3 不在を模擬する経路が環境要因で exit 127）と `test-skill-host-drift.sh`（ichy-mode SKILL.md の既存行）が変更前から fail し、verify.sh はその手前で止まった。次回: 変更前の状態で同じテストを流して無関係を示し、記録してから進む。
- 期待: docker があれば `scripts/verify-bash32.sh` で bash 3.2 を確かめられる。実際: docker コマンドはあるがデーモンに接続できず未確認。次回: docker が使える環境で実行する。

## 次回への申し送り

- 未確認: bash 3.2 での実行（`scripts/verify-bash32.sh`。差分は関数定義、`case`、`[[ ]]`、`||` だけで既存と同じ構文の範囲、目視のみ）。git 2.48 以降の `followRemoteHEAD` 既定動作下での実行（ローカルは git 2.43.0）。実際のクラウド環境での再現（ローカルの bare リポジトリで代替）。
- 変更前から fail する `test/ichy-mode/test-quota-fallback.sh` と `test/tooling/test-skill-host-drift.sh`（`skills/ichy-mode/SKILL.md` のプールの選択の記述の行）は未対応のまま残っている。
- リポジトリ外の対策として、クラウド環境のセットアップスクリプトにも `git remote set-head origin -a` を足した（PdM からの前提）。
