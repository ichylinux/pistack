---
genre: "スキルのスクリプトの構成"
slug: "scripts"
---

# スキルのスクリプトの構成

## ADR-001 大きいスクリプトは bash のまま `source` する `*-lib.sh` に逐語で分け、入口は変えない

- id: ADR-001
- status: accepted
- source: スクリプトの責務分離の見直し D-003
- 背景: `claim.sh`（878行）にはホスト名の決定、slug、mkdir ロック、claim の分類が同居し、`ichy-models.sh`（2924行）には設定の読み書き、一覧の検証、モデルの発見、PdM の基準、メニューが同居していて、変更の影響を読み取りにくかった。
- 決定: 関数の名前も本体も変えずに移す。`claim.sh` から `claim-host-lib.sh`、`slug-lib.sh`、`claim-mutex-lib.sh` を分け、`claim.sh` がこの順に読む。`ichy-models.sh` から `models-{config,list,candidates,baseline,menu}-lib.sh` を分け、使い方、引数の解析、分岐、`show` / `list` / `get` / `set` / `unset` / `validate` は本体に残す。呼び出し元は今までどおり `claim.sh` を読み、`ichy-models.sh` を実行する。スキルをまたぐライブラリは `skills/ichy-cleanup/scripts/` に置く。
- 理由: 呼び出し元とテストが `claim.sh` の関数と `ichy-models.sh` のコマンドを契約として使っている。逐語移動なら旧版との差分を機械的に確かめられる。呼び出し元が必要なライブラリを個別に読む案は、14か所の契約が変わり、ホスト名の二重初期化も起きうるので捨てた。`show` や `set` まで分ける案は、本体が分岐だけになり、追うときに開くファイルが増えるので捨てた。
- 影響: 依存は host ← mutex ← claim の一方向で、host と mutex を直接読むのは `claim.sh` だけにする（二重に読むと、決めたホスト名が消える）。スクリプトを1本だけコピーしたり、ファイル単体へ symlink したりすると、ライブラリが見つからず失敗する。配布とテストの偽ツリーは、ディレクトリ単位で写す。

## ADR-002 front matter の読み書きは `frontmatter-lib.sh` に集め、`yaml_escape` は改行とタブを空白にする版へ統一する

- id: ADR-002
- status: accepted
- source: スクリプトの責務分離の見直し D-002
- 背景: `yaml_escape` は5か所にあり、改行・CR・タブを空白にする版と、しない版の2種類に分かれていた。RETRO の front matter を読む処理も `cleanup-reviews.sh` と `new-retro-file.sh` に別々にあった。
- 決定: `skills/ichy-cleanup/scripts/frontmatter-lib.sh` に `yaml_escape`（空白にする版）と `fm_read` を置き、作成スクリプト、`cleanup-reviews.sh`、`ichy-adr` の `common.sh` が使う。読み取り側の4関数（`retro_fm_field`、`retro_fm_list`、`retro_frontmatter_field`、`frontmatter_title`）は、名前と、末尾の空白や同じ行の値の扱いの違いを残し、中で `fm_read` を呼ぶ。
- 理由: 2種類の違いに意味は無く、しない版の呼び出しは改行を別の場所で先に防いでいるだけだった。一方、4関数を完全に1つにすると、手で編集した RETRO の読み方が変わる。
- 影響: 出力が変わるのは、ADR の表示名にタブを含むとき（`genre:` のタブが空白になる）と、区切りの空白に垂直タブか改頁があるときだけである。ほかのスクリプトにある front matter の読み取り（`fix-retro-start-date.sh`、`retro-slugs.sh`、`session-classify.sh`、`find-ask.sh` など）は統一していない。

## ADR-003 Rust などの CLI 化は見送り、bash のまま進める

- id: ADR-003
- status: accepted
- source: スクリプトの責務分離の見直し D-005
- 背景: 以前に見送った Rust の CLI 化について、重複の排除、呼び出しの容易さ、SKILL.md の簡素化によるトークンの抑制という効果から、評価が変わっていないかを確かめる依頼があった。
- 決定: CLI 化は行わない。重複の解消と SKILL.md の簡素化は、bash のライブラリへの分割と、契約のコメントへの移動で行う。
- 理由: 期待した効果のうち、重複の解消と SKILL.md の簡素化は、言語を変えなくても bash のままで得られる。PdM がこの理由で見送りを提案し、ユーザは bash のまま進める範囲を選んだ。
- 影響: スクリプトは引き続き bash 3.2 と GNU / BSD / BusyBox で動く必要がある。呼び出しの容易さの効果は測っていない。

