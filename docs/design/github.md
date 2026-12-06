# GitHub運用ルール

GitHub 上の PR・ラベル・リリースに関するルールをまとめる。コミットメッセージやブランチ名など
Git の操作に関するルールは [Git運用ルール](./git.md) を参照する。

## ブランチ運用

- 必ず `feature/*` または `fix/*` ブランチから PR を作成する。
- `main` へは PR 経由でマージする。

## PR運用

- PRタイトルも Conventional Commits 形式を推奨する（例: `feat: 変換結果のサマリーを固定表示`）。
- PRタイトルの type 接頭辞から `.github/workflows/label-pr.yml` がラベルを自動付与する。接頭辞を正しく付ける。
- PR作成前に [コードレビュー](./code-review.md) を実施する。

### PRラベルの自動付与

- `.github/workflows/label-pr.yml` が、PRオープン時にタイトルのConventional Commits接頭辞からラベルを自動付与します。タイトル変更（`edited`）時は対象ラベルを一度外して付け直します。
- 対応表は次のとおりです。

| 接頭辞                                                             | ラベル          | リリースノートのカテゴリ               |
| ------------------------------------------------------------------ | --------------- | -------------------------------------- |
| `feat`                                                             | `feature`       | ✨ 新機能 (Features)                   |
| `fix`                                                              | `fix`           | 🐛 バグ修正 (Bug Fixes)                |
| `perf`                                                             | `performance`   | ⚡ パフォーマンス・改善 (Improvements) |
| `refactor`                                                         | `improvement`   | ⚡ パフォーマンス・改善 (Improvements) |
| `docs`                                                             | `documentation` | 📝 ドキュメント (Documentation)        |
| `build` / `chore` / `ci`（scopeが `deps` / `dependencies` のとき） | `dependencies`  | 📦 依存パッケージ更新 (Dependencies)   |
| Dependabot形式（`Bump ...`）                                       | `dependencies`  | 📦 依存パッケージ更新 (Dependencies)   |
| その他・接頭辞なし                                                 | なし            | 🔧 その他 (Other Changes)              |

- 自動付与するラベルはリポジトリに事前に作成しておきます。

## リリースタグ

- アプリ本体のタグは `vMajor.Minor.Patch` 形式（例: `v0.1.0`）とし、通常リリースとして公開する。
- ツールは `tools-latest` の事前リリースとして公開する。
- アプリのタグはReleaseワークフロー（`workflow_dispatch`）で公開する。
- ツールのAssetsはRelease Toolsワークフローで公開する。手動実行（`workflow_dispatch`）に加え、月・水・金 00:00（JST）に定期実行する。
  リリース手順の全体は [リリースフロー](./release-flow.md) を参照する。

## スタックプルリクエスト

- [stacked pull requests](https://docs.github.com/en/pull-requests/get-started/about-stacked-prs) を使った方が効率が良い場合は使う。

## プルリクエストは自分でマージする

- エージェントがPRを作成した場合、CIが成功したらマージする。
- マージが成功したら、ローカルの該当ブランチを削除し、mainブランチをpullして最新化する。
