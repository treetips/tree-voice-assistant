# コードレビュー

## 環境

- [Open Code Review](https://open-codereview.ai/) でレビューする。
- 初回だけAPIキーを Keychain に登録し、`~/.opencodereview/config.json` を設定する。

## 運用

- 疎通確認: `ocr llm test`
- 実行: `ocr review`（ワークスペース）、`ocr review --from main --to <branch>`（ブランチ区間）
  重要な内容の際は `--effort high`、モデルを上げるときは `ocr config set model deepseek-v4-pro`。
- レビュー対象はSwift関連のみです。
- レビューはPR作成前に実行する。
  - 指摘は必要かどうかを検討してから適用する。
- レビュー観点は `.opencodereview/rule.json` で共有。観点を変える場合はすぐに確認する。

## レビュー結果

- レビュー結果のログは記録しない（`docs/code-review/` はgit管理しない）。
- 指摘の採否判断はその場で行い、対応はコミットやPR本文にまとめる。
