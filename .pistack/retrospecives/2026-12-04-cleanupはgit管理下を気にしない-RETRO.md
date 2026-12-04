---
title: "cleanupはgit管理下を気にしない"
slug: "cleanupはgit管理下を気にしない"
session_date: 2026-12-04
date: 2026-12-05
session_id: "cleanupはgit管理下を気にしない/2026-12-04/2"
status: draft
---

# RETRO: cleanupはgit管理下を気にしない

## 対象セッション

- slug: cleanupはgit管理下を気にしない
- セッション開始日: 2026-12-04

## 決定と理由

<!-- 決定ごとに1ブロック。「背景・決定・理由・影響」は ADR に切り出せる形で書く。 -->

### D-001 削除判定から git 追跡を外す

- 背景: 自宅とオフィスの移動で WIP をコミットすることがあり、コミット済みの解決済みセッションが `--allow-tracked` 無しでは `tracked by git` で残っていた。
- 決定: git 管理下の SPEC / REVIEW / ASK も、他の削除条件を満たせばフラグなしの `--apply` で削除する。追跡の有無を理由に KEEP しない。削除は `rm` のみで、cleanup は `git add` / `git commit` / `git checkout` をしない。
- 理由: 追跡の有無が削除を止めると、依頼どおり掃除できない。未解決、spec only、未レビューの新しい SPEC、一致する RETRO が無い、`--keep-latest`、`--keep-superseded`、閉じていないフェンスは今までどおり残す。
- 影響: `cleanup-reviews.sh` から `is_tracked` と `git -C` を除く。追跡 REVIEW / SPEC / ASK の削除と HEAD 不変を契約テストで固定する。NFR として判定に git を呼ばない。

### D-002 `--allow-tracked` はオプションごと削除する

- 背景: 判定を外すだけならフラグを残して無視する選択もあった。
- 決定: `--allow-tracked` は受け付けない。渡すと未知オプションと同じく stderr に `unknown option: --allow-tracked` を出し exit 1 とし、ファイルは消さない。`--help` にも載せない。
- 理由: ASK Q-001 で確定した。残して無視すると誤用に気づきにくい。
- 影響: ichy-cleanup / ichy-review / ichy-execute / ichy-ask / ichy-fix / ichy-mode の技能文書と手順から `--allow-tracked` を除く。6 SKILL の保存先の一文は同じ内容に揃える。

### D-003 正典は ADR-002 の当該語と ADR-004 の決定・影響を今回の範囲で直す

- 背景: フラグ削除で ADR-002 が古くなり、追跡撤去で ADR-004 の「git 追跡の KEEP」と技能文書が実装と食い違う。
- 決定: `docs/adr/cleanup.md` ADR-002 から `--allow-tracked` を外す。`--force` は書かない、は残す。ADR-002 の他の文は変えない。`docs/adr/retrospective.md` ADR-004 は、列挙対象を `DELETE` 行に加え `no RETRO for this session; run ichy-retrospective first` の `KEEP` 行も読む決定・影響に合わせる。git 追跡は削除条件ではない。
- 理由: ASK Q-002 で ADR-002 の当該語だけを今回直すと確定。レビューで ADR-004 と `ichy-retrospective` の対象表が追跡のまま残ったため、影響行と決定行を実装に追随させた。
- 影響: `test/tooling/test-docs-pistack.sh` が ADR-004 の決定行（`DELETE` 行だけ、が無い）と影響行、SPEC のスコープを固定する。`skills/ichy-retrospective/SKILL.md` の入力と対象表から「git 追跡のため KEEP」を外す。

### D-004 蒸留列挙は `no RETRO` の KEEP を読み、追跡分岐は持たない

- 背景: cleanup が追跡で KEEP すると、解決済みだが RETRO が無いセッションが蒸留対象から外れ、RETRO と削除のデッドロックになりうる。
- 決定: `list-retro-targets.sh` は `tracked by git` を分岐に持たず、`no RETRO for this session; run ichy-retrospective first` の KEEP を蒸留対象のまま読む。git 管理下でも RETRO が無い解決済みセッションは TARGET、一致する RETRO がある解決済みは DELETE で TARGET である。
- 理由: 追跡撤去後に残すべき KEEP 理由は RETRO ゲートと他の既存理由だけである。
- 影響: `test/ichy-retrospective/test-list-retro-targets.sh` で分岐と TARGET 判定を固定。must-fix が open の追跡セッションは TARGET にならない。

### D-005 追跡ファイル削除の帰結を cleanup の手順に書く

- 背景: 追跡判定を外すと git 管理下のセッションも `rm` で消え、作業ツリーに未コミットの ` D` が残る。ichy-mode の origin 取得は未追跡の `.pistack`（`??`）だけを未コミットに数えない。
- 決定: 技能文書のユーザー確認の段に、追跡ファイルを消すと削除は未コミットの ` D` として残ること、先端が HEAD の祖先でないときに次の起動が `uncommitted changes` で止まること、後始末はユーザが（または依頼があったときに）その削除をコミットすることを1文で書く。振る舞いは fetch-origin 側で `.pistack` の削除も除外する変更は本セッションの範囲外とする。
- 理由: 依頼の動機は `.pistack` が追跡されている WIP コミットのリポジトリであり、この経路を通る。SKILL が「git 管理下かどうかは問わない」だけだと後始末が読めない。
- 影響: `test-cleanup-reviews.sh` の git ブロックで `--apply` 後の `git status --porcelain` に ` D` が残り HEAD が変わらないことを assert。同じ一文を `test-docs-pistack.sh` で固定。`test-fetch-origin.sh` に追跡した `.pistack/sessions` を `rm` して ` D` を作り origin を進めたとき `uncommitted changes` で止まる integration を足した。

### D-006 六 SKILL の保存先の一文を共通化する

- 背景: 各技能文書の保存先の説明が追跡条件や `--allow-tracked` を含んでいた。
- 決定: ichy-cleanup / ichy-review / ichy-execute / ichy-ask / ichy-fix / ichy-mode の6つが同じ一文で、git 管理下かどうかを削除条件にしない、と書く。
- 理由: 挙動を一箇所の契約で揃え、再劣化を `test-docs-pistack.sh` の `canonical` で検出する。
- 影響: ichy-mode の `--allow-tracked` 指示も除く。`test-session-cleanup.sh` と doc テストで固定する。

## 学び・教訓

- 削除条件を変えると、cleanup・蒸留列挙・正典・技能文書の4か所が同時に古くなる。次はスコープの「やらないこと」だけでなく、変更した ADR の決定行まで要件とテストに含める。
- 追跡を外すと正典の「git 追跡の KEEP」は嘘になる。次は ADR の影響行だけでなく決定行も実装と突き合わせる。
- `env -u ICHY_MODE_SUBAGENT` を外した `verify.sh` は dispatch のネスト拒否で exit 4 になる。次は親に `ICHY_MODE_SUBAGENT=1` が残っているときも外して検証する。
- SPEC の「やらないこと」と後から入れた ADR 修正が矛盾すると、後続が変更を見落とす。次は実装メモと変更履歴を同一コミット単位で揃える。

## 再利用できるパターン

- 未知オプションへの移行: 廃止フラグは無視せず、既存の `--*` 分岐と同じく `unknown option` で exit 1。`--help` からも消し、スクリプト本文に旧語が無いことを静的テストで固定する。
- KEEP 理由の差し替え: 追跡分岐を抜くだけで優先順は維持。`list-retro-targets.sh` と cleanup のドライラン出力を `pair_clean` / `tracked_clean` で両方向に突き合わせる。
- 正典の最小修正: ASK で「当該語だけ」と決めたら ADR 全体は書き換えない。`awk` で決定行・影響行を抜いて `has` / `lacks` し、旧語の再来を検出する。
- git 副作用の文書化: 振る舞いを変えず SKILL に帰結と後始末を1文足し、`git status` の assert と origin 取得の integration で根拠を固定する。

## 想定外だったこと

- ADR-004 を影響行だけ直すと、`ichy-retrospective` の SKILL が「git 追跡のため KEEP」のまま残り、正典と技能文書が食い違った。SPEC の「やらないこと」が retrospective を除外していたため、レビューでは一度「現状維持」とされたが、後続 fix で範囲を広げて揃えた。
- 追跡撤去は RETRO ゲートや fetch-origin の別セッション未コミット分と同居しうる。レビューは相互作用だけを見て、範囲外ファイルの中身は読まない前提になった。

## 次回への申し送り

- must-fix の open は無し。最終レビューは status fixed。確認は `env -u ICHY_MODE_SUBAGENT bash scripts/verify.sh`。
- `docs/adr/cleanup.md` ADR-001 は「ASK は SPEC / REVIEW と一緒に削除する」のままで、RETRO 一致が前提であることには触れていない。本セッションの範囲外として残っている。
- 追跡ファイルを `--apply` したあとは作業ツリーに ` D` が残る。origin が先に進んでいる環境では、削除をコミットするまで次の ichy-mode 起動が止まる。
- ichy-cleanup で消したあと、必要なら `ichy-cleanup --apply` で本セッションの SPEC / REVIEW / ASK を削除してよい（RETRO の保存を確認してから）。