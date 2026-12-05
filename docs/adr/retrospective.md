---
genre: "RETRO の保存と同一性"
slug: "retrospective"
---

# RETRO の保存と同一性

## ADR-001 保存先は .pistack/retrospecives/（依頼の綴りのまま）

- id: ADR-001
- status: accepted
- source: ichy-retrospective D-001
- 背景: 依頼のディレクトリ名は `retrospecives` で、`retrospectives` の typo の可能性があった。パスは後から変えにくい。
- 決定: `.pistack/retrospecives/<開始日>-<slug>-RETRO.md` に保存する。綴りは直さない。
- 理由: 依頼の表記をそのまま採るのが利用者の意図に沿う。後から改名すると既存 RETRO の探索が壊れる。
- 影響: スクリプト・SKILL・README・テストのパスがこの綴りに固定される。将来改名するなら移行が必要。

## ADR-002 残す内容は5分類。決定は ADR に切り出せる4項目で書く

- id: ADR-002
- status: accepted
- source: ichy-retrospective D-002
- 背景: セッション本文の要約では次の作業に使えない。決定は将来 ADR に上げる予定がある。
- 決定: 決定と理由 / 学び・教訓 / 再利用できるパターン / 想定外だったこと / 次回への申し送り の5分類だけを残す。決定は1件1ブロックで背景・決定・理由・影響を埋める。
- 理由: 要約ではなく蒸留に徹すると、同じ判断の繰り返しを避けられる。ADR の材料を最初から揃えておけば切り出しが機械的になる。
- 影響: テンプレートと doc テストが5節と4項目の存在を要求する。

## ADR-003 1セッション1ファイル。名前は開始日と slug だけで決める

- id: ADR-003
- status: accepted
- source: ichy-retrospective D-003
- 背景: 実行ごとの集約ファイルでは cleanup 後に追跡できない。追記型の単一ファイルは上書き事故を招く。
- 決定: セッションごとに `<開始日>-<slug>-RETRO.md` を1本作る。`NNN` は名前に含めない。
- 理由: 再実行しても同じパスになり、既存 RETRO の検出とスキップが単純になる。
- 影響: 同 slug・同日の別セッションは名前が衝突する。衝突は同一性判定の ADR で扱う。

## ADR-004 単独起動の対象は cleanup の DELETE 判定を再利用する

- id: ADR-004
- status: accepted
- source: ichy-retrospective D-004 cleanup-は-retro-の無いセッションを消さない D-005 cleanupはgit管理下を気にしない D-003 cleanupはgit管理下を気にしない D-004
- 背景: 削除可能かどうかの判定を retro 側で二重実装すると、cleanup とずれる。
- 決定: 単独起動の既定対象は、cleanup のドライランが `DELETE` と判定したセッション、および解決済みだが `no RETRO` で `KEEP` になるセッション。PdM からは引数のセッションを対象にする。列挙はドライラン出力の `DELETE` 行と `no RETRO` の `KEEP` 行を読む。
- 理由: 判定の正が1か所になり、cleanup の条件変更に自動で追随する。
- 影響: 対象列挙は cleanup の出力形式に依存する。`DELETE` に加え、`no RETRO` の `KEEP` も蒸留対象として読む。git 追跡は削除条件ではない。

## ADR-005 ASK は RETRO の材料に含める

- id: ADR-005
- status: accepted
- source: ichy-retrospective D-007
- 背景: ASK には決定の理由が残るが、cleanup の対象外で二重保存になっていた。
- 決定: 同じ slug の ASK を読み、決定・理由・学びだけを拾う。回答文の丸写しとパスの記録はしない。未確定（暫定 / 未回答）の回答を確定として書かない。TARGET が複数あるときは、属する TARGET の直後に出す ASK だけを材料にする。SPEC / REVIEW が1件も無いセッションでは、その ASK だけが材料になる。
- 理由: 知識を1か所に集約でき、ASK を消しても理由が残る。ASK だけのセッションも、同じ経路で蒸留できる。
- 影響: ASK は開始日・タイトル・`NNN` を決めない（材料のみ）。ただし SPEC / REVIEW が1件も無いセッションでは、最古の ASK 日付とその日の最小 NNN の ASK が開始点になり、その ASK の `title` が RETRO のタイトルになる。

## ADR-006 既存 RETRO はスキップ。--force は同一セッションにだけ効く

- id: ADR-006
- status: accepted
- source: ichy-retrospective D-008
- 背景: 上書きは過去の蒸留を黙って失う。同日・同 slug の再利用でも衝突する。当初はセッション最小 NNN ファイルの内容ハッシュを識別子にしたが、編集で上書きできず、内容が同じ別セッションを同一と誤判定した。
- 決定: 既定は `skip (exists)` で内容不変。`--force` は同一セッションの作り直しだけを許し、別セッションは `skip (other session)` / `refusing to overwrite another session` で拒否する。同一判定は RETRO に記録した `session_id`（内容に依存しない）で行い、`session_id` の無い旧 RETRO だけ `sources` の交差で判定する。新しい RETRO に `sources` は書かない。開始点が増減しても、記録済みの開始ファイルが残っているか `session_id` が一致すれば同じ RETRO に寄せる（`session_date` は初回の値のまま）。
- 理由: 同一性は最初の実行で確定する不変な値から決める。内容や現在の最小 NNN に依存させると、通常の編集・ファイル追加・採番の振り直しで壊れる。
- 影響: `session_id` の意味と `--force` の範囲を SKILL と usage に書く義務が生じる。旧 RETRO の `sources` 交差は同一セッションと、同名ファイルを作り直した別セッションを区別できない既知の限界を持つ。

### 経緯

当初はセッション最小 NNN ファイルの内容ハッシュを識別子にした。編集で上書きできず、内容が同じ別セッションを同一と誤判定したため、内容に依存しない `session_id` に変えた。

## ADR-007 RETRO にセッションファイルのパスもファイル名も書かない

- id: ADR-007
- status: accepted
- source: ichy-retrospective D-009
- 背景: cleanup は SPEC / REVIEW / ASK を削除する。RETRO は残る。
- 決定: 本文にも frontmatter にもパス・ファイル名・レポート番号での参照を書かない。残すのは slug と開始日だけ。旧 RETRO の `sources` は書き戻さない。
- 理由: 消えたファイルを開かないと意味が通らない記録は、cleanup 後に読めない。
- 影響: 根拠を示すときはどのファイルの何番ではなく、内容と理由で書く。復旧手順も自己完結した文にする。恒久的な契約は SKILL / usage に置く。

## ADR-008 セッション開始日は SPEC がある日付。複数日にまたがる1セッションは1本

- id: ADR-008
- status: accepted
- source: ichy-retrospective D-010
- 背景: 開始点を対象ファイルの日付やその日の最小 NNN から導くと、REVIEW が翌日になる通常のセッションが分割され、材料と title を失う。逆に slug 全体を1本にまとめると、同居する後発セッションが先発に吸収され、`--force` で先発の蒸留が消える。SPEC / REVIEW が1件も無い ASK だけのセッションは、この規則だけでは開始日が決まらなかった。
- 決定: 開始日はそのセッションの SPEC がある日付。SPEC の無い日の後続 REVIEW は直前のセッションの続きとして同じ RETRO にまとめる。別の日付の SPEC は別セッションとして別ファイルにする。同じ日付でより小さい NNN が後から足されたときは、記録済みの開始ファイルが残っている限り同じ RETRO のまま。TARGET も1セッション1行にし、SPEC だけの日付を追加行にしない。ASK は属する TARGET の直後にだけ出す。材料・開始点・`session_id`・`session_date`・`title`・ファイル名はすべてこの同じ開始点から導く。SPEC / REVIEW が1件も無いセッションだけは、最古の ASK 日付を開始日とし、その日の最小 NNN の ASK を開始ファイルにする。
- 理由: 1セッション1ファイルを保ちながら、削除・採番・列挙の単位と衝突しない唯一の境界が SPEC の有無だった。日付だけでは継続と後発開始を区別できないので、SPEC を開始の印にした。ASK だけのセッションには SPEC が無いので、そのセッションに限って ASK を開始の印にする。
- 影響: 日付が変われば別記録にしたい場合は明示の開始指定（例: `--session-start`）が要る。今は未実装で、既知の限界として残る。TARGET 列挙・材料の収集・`title` 解決・テストを同じ変更単位で揃える必要がある。ASK だけのセッションは、すべての ASK が `done` のときだけ対象になる（cleanup の判定と同じ）。

## ADR-009 旧 RETRO の復旧値はスクリプトが今回作る session_id を書く

- id: ADR-009
- status: accepted
- source: ichy-retrospective D-013
- 背景: `session_id` の無い旧 RETRO は `sources` の交差でしか同一判定できず、開始ファイルが消えていると `--force` が拒否される。手で足す値の指示が記録済み開始日とその日の最小 NNN だと、その日付にファイルが残っていない場合に一致せず、2本目の RETRO ができる。
- 決定: 復旧手順の値は、残っている SPEC / REVIEW のうち最小 NNN の日付と NNN（スクリプトが今回作る値）。記録済み `session_date` の日付にファイルが残っているならその日付とその日付の最小 NNN を使い、`session_date` も同じ日付に揃える。そのファイルは対象の日付に限らず同じ slug 全体から探す。
- 理由: 手順の値が実装の計算値と一致していれば、既存 RETRO に当たって2本目を作らない。実装側も旧 RETRO の ID と日付を組で決めれば、`session_id` と `session_date` の食い違いが残らない。
- 影響: 復旧手順を文言だけでなく、その値で既存 RETRO に当たることを回帰テストで固定する義務が生じる。

