---
title: "回帰の混在"
status: partial
---

# 回帰の混在

## 指摘事項

### R-001 [high] 新規の未対応

- 観点: correctness
- 分類: 新規（fix と無関係）
- 場所: lib/a.sh:10
- 問題: 残っている
- 状態: open

### R-002 [medium] fix が壊した箇所

- 観点: errors
- 分類: 回帰（fix 由来）
- 場所: lib/b.sh:20
- 問題: fix の差分で壊れた
- 根拠: lib/b.sh:20 の変更
- 状態: regression

### R-003 [low] 回帰の低重要度

- 観点: readability
- 分類: 回帰（fix 由来）
- 場所: lib/c.sh:5
- 問題: 軽い回帰
- 状態: regression

### R-004 [info] 参考

- 観点: readability
- 場所: lib/d.sh:1
- 問題: 参考情報
- 状態: open
