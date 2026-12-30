# Multiview — ここが入口

**作業を始めるとき、最初に開くのはこのファイルだけでよい。**

最終更新: 2026-12-30

## 1. 次に何をやるか

→ **[BACKLOG.md](../BACKLOG.md)（課題台帳・唯一）**

## 2. いまの姿はどうなっているか（仕様の正本）

設計の要点は [README](../README.md) にある。

## 3. 動かす・確かめる

```bash
swift test --scratch-path "${TMPDIR:-$HOME/Library/Caches}/multiview-build"
# → 221 tests, 0 failures が正常（2026-12-30 時点）
scripts/make_app.sh    # build/Multiview.app を作る
```

`--scratch-path` を付けると、フォルダのパスに ASCII 以外の文字があってもビルドできる。`make_app.sh` も同じ場所を使う（`SCRATCH_PATH` で変えられる）。

## 文書の置き場ルール

「この文書は3ヶ月後に書き換えるか？」で決める。

| 書き換えるか | 種別 | 置き場 |
|---|---|---|
| 書き換える | 課題台帳 | `BACKLOG.md` |
| 書き換える | 入口 | `docs/README.md` |
| 書き換える | 正本仕様 | `docs/spec/` |
| 書き換えない | 時点レポート | `docs/reports/`（日付付き） |
