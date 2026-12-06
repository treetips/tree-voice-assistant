# Git運用ルール

Git の操作に関するルールをまとめる。GitHub 上の PR・ラベル・リリースの運用は
[GitHub運用ルール](./github.md) を参照する。

## コミットメッセージ

コミットメッセージは [Conventional Commits](https://www.conventionalcommits.org/ja/) を採用する。

### 基本形式

```text
<type>[optional scope]: <description>

[optional body]

[optional footer(s)]
```

### type

| type       | 用途                                               |
| :--------- | :------------------------------------------------- |
| `feat`     | 新機能の追加                                       |
| `fix`      | バグ修正                                           |
| `refactor` | 振る舞いを変えないコードの整理・改善               |
| `perf`     | パフォーマンス改善                                 |
| `docs`     | ドキュメントのみの変更                             |
| `style`    | コードの動作に影響しない整形（空白・セミコロン等） |
| `test`     | テストの追加・修正                                 |
| `chore`    | その他（依存更新・設定変更・雑務）                 |
| `build`    | ビルドシステム・外部依存の変更                     |
| `ci`       | CI設定・スクリプトの変更                           |

### 例

```text
feat: 変換結果のサマリーを画面下部に固定表示
fix: 配布版でツール実行に失敗する問題を修正
refactor: パス解決をOS標準APIへ統一
docs: リリースフローにConventional Commitsの規約を追記
ci: Releaseワークフローにupdate-info.json生成ステップを追加
chore(deps): 同梱ツールをlibjxl v0.13.0に更新
```

### 規約

- **description は日本語**で記述する。
- description は簡潔な命令形にする（例: `追加しました` ではなく `追加` / `修正しました` ではなく `修正`）。
- scope は必要な場合のみ付与する（例: `feat(slider): ...`）。

## ブランチ命名規則

| ブランチ    | 用途                       |
| :---------- | :------------------------- |
| `feature/*` | 機能追加                   |
| `fix/*`     | バグ修正・リリース前の修正 |
| `release/*` | リリース準備（必要時のみ） |

例:

```text
feature/result-summary-fixed
fix/tools-app-support
release/v0.1.0
```

## 既存コミットの扱い

**新規コミットから本ルールを適用**します。

## 同時進行

- サブエージェントで同時作業が可能な場合は、`git-worktree` を使い並行作業します。

## commit時のチェック

commit時にMarkdownの整形と機密情報チェックを実行します。設定はリポジトリ直下の `prek.toml` で管理し、Git shimはリポジトリごとに `prek install` で `.git/hooks/pre-commit` へ設置します。Git LFSの既存フックは維持します。開発ツールの導入は[システム構成](./system.md)参照。

- `rumdl fmt` によるMarkdownのフォーマット。整形で差分が出た場合はcommitを中断し、変更を確認して再ステージします。
- [Betterleaks](https://github.com/betterleaks/betterleaks) による機密情報チェック。検査対象はステージ済み差分です。全体の走査は `tools/betterleaks.sh git .` で手動実行します。
- ツールの起動は `tools/rumdl.sh` と `tools/betterleaks.sh` を経由します。ラッパーは環境変数（`RUMDL_BIN`・`BETTERLEAKS_BIN`）、PATH、既知のインストール先の順に実体を探します。
- BetterleaksはHomebrewのv1を使います。v2がHomebrewに提供されたら、hookの引数をv2形式（`betterleaks stdin --git-diff --redact`）に更新して移行します。
- hookの手動実行は `prek run --all-files` です。
