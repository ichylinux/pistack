---
name: ichy-execute
description: Turn a user request into a written SPEC (goal, scope, requirements, acceptance criteria) and do the first implementation from that spec, with automated tests. Use when asked to build or implement a new feature or change from scratch (実装して, 機能を作って, 仕様を起こして), before the ichy-review / ichy-fix loop. Not for fixing review findings (ichy-fix) or reviewing (ichy-review).
---

# ichy-execute

依頼を**仕様（SPEC）**に落とし、その仕様から**初回実装**する。仕様が正であり、実装は仕様に従う。実装後は `ichy-review` → `ichy-fix` のループに渡す。

同じエージェントが2つの帽子を順に被る。**Phase 1 は PdM（コードを書かない）**、**Phase 2 はエンジニア**。帽子を混ぜない。

ホスト差分（呼び出し記法、子の起動方法、モデル解決、リンク先）は同じディレクトリの `HOSTS.md` を先に読む。

## 原則

- **Phase 1 ではコードを書かない。** 要件・スコープ・受け入れ基準・未解決の質問を SPEC に書くだけ。
- **Phase 2 は SPEC の受け入れ基準を満たす最小実装**にする。依頼に無い改善・リファクタ・依存更新を混ぜない。
- 判断があるときは status: blocked にしない。判断があるとは、タスクに `判断:` の行があることである。値は ASK の絶対パスか `なし` である。パスなら、その回答を SPEC の要件と受け入れ基準に書く。`なし` なら、曖昧さを non-blocking の前提 `現状維持` と書いて実装を続ける。
- `判断:` の行が無いときは、プロダクト判断を勝手に埋めない。スコープや振る舞いが変わる不明点は「未解決の質問」に書き、blocking なら実装せず止める。
- テストは受け入れ基準と対応させる。手動確認・目視で自動テストの代わりにしない。
- コミットとプルリクエストは `scripts/commit-mode.sh` の結果に従う（条件は `HOSTS.md`）。`none` と `resolved` のときはコミットもプッシュもしない（依頼があったときだけ。その指示を守る）。`resolved` では、残0件でセッションが完了したときに PdM（ichy-mode）が1コミットにする。`pr` のときは、実装の差分があるとき、依頼が無くてもコミットし、プッシュし、プルリクエストを作る。差分が無いときは作らない。
- 既存の規約（README / AGENTS.md / 近傍のコードとテスト）を先に読む。無い規約を発明しない。

## 入力

- ユーザの依頼（スキル呼び出しの引数、またはタスク文。呼び出し記法は `HOSTS.md`）。
- 作業ディレクトリ。未指定ならカレント。
- フェーズ指示。既定は「仕様作成 + 初回実装」。`今回の範囲: 仕様のみ` なら Phase 1 で止める。
- 既存 SPEC が渡されたら、それを改訂するのか新規に起こすのかを従う（指定が無ければ新規）。

## Phase 1 — 要件化と SPEC 作成（PdM）

1. **文脈を読む**
   - 依頼の目的・利用者・解決する問題を一文で言い直す。
   - README / AGENTS.md / 近傍コード / 既存テスト / 関連 issue を読み、現状の仕組みと制約を把握する。
   - 保存先は `<cwd>/.pistack/sessions/`。ディレクトリは書き込み側が自動作成する。スキルは git add も .gitignore も書かない。cleanup は git 管理下かどうかを削除条件にしない。リポジトリに `docs/specs/` や `specs/` を作らない。
   - 旧既定の `docs/specs/` にある SPEC は自動移行されない。残すときは `new-spec-file.sh` に `--dir docs/specs` を渡す。
2. **要件を分解する**
   - 機能要件 `FR-###` / 非機能要件 `NFR-###` / 受け入れ基準 `AC-###` に分ける。
   - `AC-###` は**自動テストで判定できる形**（入力・操作・期待結果）で書く。曖昧な「使いやすい」「速い」は数値か観測可能な条件にする。
   - スコープ（やること / やらないこと）を明示する。依頼に無いものを勝手に足さない。
3. **SPEC ファイルを作る**
   ```bash
   bash <skill-dir>/scripts/new-spec-file.sh "<仕様タイトル>"
   ```
   - 出力された絶対パスを控える。保存先の優先順位は `--dir`、空でない `$SPEC_DIR`、`<cwd>/.pistack/sessions`。
   - 命名は `YYYY-MM-DD-<slug>-<NNN>-SPEC.md`。`slug` はタイトルの正規化で**最大40文字（超過分は切り捨て）**（`new-review-file.sh` と同じ上限・同じ規則）。`NNN` は同 slug の SPEC と REVIEW を合わせた最大 + 1（001 始まり、日付が変わっても継続）。同タイトルのセッションでは `001-SPEC` → `002-REVIEW` → `003-REVIEW` のように実施順が並ぶ。採番は保存先ディレクトリ内で閉じるので、`--dir` / `$SPEC_DIR` を既定と変えると REVIEW とは別系列になる。
   - 同じ slug の直前の SPEC があれば `supersedes` に入り、`number` は共有連番の次の値になる。旧 SPEC は `status: superseded` になる（`--no-touch-old` で旧版を保持）。REVIEW の `status` には触れない。旧 SPEC に `status:` 行が無いと supersede できないため、スクリプトは新 SPEC を作らずに exit 1 で止まる。
   - 自分でファイル名を組み立てない。スクリプトを使う。
   - SPEC の元にした ASK（`判断:` の値、または依頼に書かれた ASK のパス）の `status` が `ready`（ヒアリングを終え、実装を待つ ASK）なら、SPEC を作ったあとで `done` にする。`<ichy-ask-dir>` は `skills/ichy-ask` の絶対パス（このスキルのディレクトリから見て `../ichy-ask`）である。`ready` 以外の ASK の status は変えない。`今回の範囲: 仕様のみ` でも同じである。
     ```bash
     bash <ichy-ask-dir>/scripts/finalize-ask.sh "<ASK の絶対パス>" --status done
     ```
4. **SPEC を埋める**
   - フロントマターの `status` を `draft` のまま、本文の各節を埋める。書けない項目は空欄で残す（捏造しない）。
   - 未解決の質問は「スコープ・振る舞い・受け入れ基準が変わるか」で **blocking / non-blocking** に分類する。判断があるときは blocking にしない。
5. **状態を決める**
   - 判断があるときは、`今回の範囲: 仕様のみ` なら `status: ready` にする。それ以外は `status: implementing` にして Phase 2 へ進む。
   - `判断:` の行が無いときだけ、blocking な質問があれば `status: blocked` にし、Phase 2 に進まず、質問を最大3件に絞って返す。質問が無ければ、仕様のみは `ready`、それ以外は `implementing` にする。

## Phase 2 — 初回実装（エンジニア）

1. **SPEC を読み直してから触る**
   - 変更対象ファイルを決める。既存の命名・エラー処理・テストの書き方に合わせる。
   - 仕様から外れる必要が出たら、判断があるときは `現状維持` を SPEC に書いて実装を続ける。`判断:` の行が無いときは実装を止め、SPEC の「未解決の質問」に戻す。勝手に仕様を曲げない。
2. **最小実装する**
   - `AC-###` を満たす最小の変更にする。ついでの整形・リネーム・依存更新を混ぜない。
   - 秘密情報・デバッグ出力・コメントアウトしたコードを残さない。
   - ソースに、pistack のセッションの中でしか辿れない根拠を書かない。`Q-###` と `R-###` をコメント、識別子、リテラルに残さない。
   - 不変条件を書くときは、その ID を付けない。ASK と SPEC には ID を書いてよい。
3. **自動テストを足す**
   - `AC-###` ごとに、層（unit / integration / e2e）を明示したテストを追加または更新する。
   - 異常系・境界値・権限・エラー時の復旧も、受け入れ基準に含まれていればテストする。
   - テストが実行しづらい構造なら、テスト可能にする最小の分離まで行う（過剰な設計変更はしない）。
4. **検証する**
   - リポジトリが定める検証を実行する（例: `./scripts/verify.sh`、`npm test`、`pytest`、`go test ./...`）。複数あるなら主要なものをすべて。
   - 実行できなかった検証は「未確認」と明記する。推測で「通った」と書かない。
5. **SPEC を更新する**
   - `status` を `implemented` にする。
   - 「実装メモ」に変更ファイル・検証コマンドと結果・残課題を書く。
   - 「変更履歴」に版を追記する。
   - 受け入れ基準を満たしたものは `- [x]` にする（満たしていないものは `- [ ]` のまま残す）。
   - **要件・スコープ・受け入れ基準は実装に合わせて書き換えない。** 変えるなら新しい版の SPEC を作る。

## 停止条件

次のいずれかで止まり、理由と次の判断を返す。

- blocking な未解決質問がある（`status: blocked`）。この停止は、`判断:` の行が無いときだけ使う。
- 仕様のみの依頼を完了した（`status: ready`）。
- 実装中に仕様の前提が崩れた。判断があるときは `現状維持` で続ける。行が無いときは `status: blocked` に戻す。
- 検証が環境要因で実行できない（`status: implemented` にせず、未確認として返す）。

## 要約（12行以内）

```text
SPEC: /abs/path/to/spec.md
状態: implemented | ready | blocked
要件: FR n / NFR n / AC n（未達 AC: n）
変更: path1, path2, ...
テスト: <実行コマンド> — pass/fail（未実行なら理由）
未解決: なし / <`判断:` の行が無いときの質問。最大3件>
次: ichy-review で SPEC と差分をレビュー
```

パッチ全文や SPEC 本文の丸写しはチャットに貼らない。求められたときだけ該当節を出す。判断があるときは、未解決に質問を書かない。

## 引き継ぎ

- 実装後は `ichy-review` に **SPEC のパスと変更差分**を渡す。レビューは仕様との整合も見る。
- レビュー指摘の修正は `ichy-fix`（このスキルではない）。仕様自体の欠陥が見つかったら、新しい版の SPEC を作ってから実装し直す。
- 仕様だけ先にレビューしたい場合は、`今回の範囲: 仕様のみ` で Phase 1 を完了し、`ichy-review` に SPEC を渡す。

## やらないこと

- レビュー指摘の修正（`ichy-fix`）、レビュー（`ichy-review`）、レポートの削除（`ichy-cleanup`）。
- SPEC に無い機能の追加、スコープの拡大。`none` と `resolved` のときの依頼なしのコミット。`pr` のときに、差分があるのにプルリクエストを作らないこと。
- 手動確認だけでの完了宣言、検証せず `implemented` にすること。
