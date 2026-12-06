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

Conventional Commits 導入以前のコミット（`first commit` など）は遡って書き換えない。既存PR・既存リリースを壊さないため、**新規コミットから本ルールを適用**する。

## 同時進行

- `git-worktree` を使い、サブエージェントで同時作業が可能な場合は実施する。ただし煩雑でミスが増えそうな場合は無理をしないこと。

## commit時のチェック

Markdownの整形と機密情報の漏洩チェックは手順に依存させず、commit時に自動で実行します。設定はリポジトリ直下の `prek.toml` で管理し、Git shimはリポジトリごとに `prek install` で `.git/hooks/pre-commit` へ設置します（Git LFSの既存フックはそのまま維持します）。開発ツールの導入は [システム構成](./system.md) の開発ツールの導入を参照してください。

- `rumdl fmt` によるMarkdownのフォーマット。整形で差分が出た場合はcommitを中断し、変更を確認して再ステージします。
- [Betterleaks](https://github.com/betterleaks/betterleaks) による機密情報チェック。検査対象はこのcommitが持ち込むステージ済み差分だけにし、全体の履歴走査は毎回行いません。全体の走査が必要なときは `tools/betterleaks.sh git .` で手動実行します。
- ツールの起動は `tools/rumdl.sh` と `tools/betterleaks.sh` を経由します。GitHub DesktopなどのGUIからcommitするとhookプロセスのPATHにHomebrewのbinが含まれないため、環境変数（`RUMDL_BIN`・`BETTERLEAKS_BIN`）、PATH、既知のインストール先の順に実体を探すラッパーで起動できるようにします。
- BetterleaksはHomebrewのv1を使います。v2がHomebrewに提供されたら、hookの引数をv2形式（`betterleaks stdin --git-diff --redact`）に更新して移行します。
- hookの手動実行は `prek run --all-files` です。
