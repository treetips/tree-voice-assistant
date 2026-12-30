# アーキテクチャ

## 技術選定

- macOS向けのSwiftUIアプリです（配布は[リリースフロー](./release-flow.md)参照）。
- シェルスクリプト版の文字起こし・音声合成をSwiftUIへ移植したものです。

## 文字起こし

- [argmax-oss-swift](https://github.com/argmaxinc/argmax-oss-swift) の `WhisperKit`（`Core ML` 実装）を使います。
- 変換画面の8モデルをargmaxのモデルIDに対応付けます。言語は日本語に固定します。モデルは初回利用時に取得します。

## 音声合成

### Qwen3-TTS（外部プロセス）

- `mlx_audio.tts.generate` を外部プロセスで実行します。引数はシェル版と同一です（`--model`、`--lang_code ja`、`--ref_audio`、`--ref_text`、`--text`、`--file_prefix result`、`--audio_format wav`、`--output`、`--verbose`）。
- モデルIDは以下とします。
  - 1.7B: `mlx-community/Qwen3-TTS-12Hz-1.7B-Base-6bit`
  - 0.6B: `mlx-community/Qwen3-TTS-12Hz-0.6B-Base-bf16`
- 生成物は一時フォルダで受け取り、`${yyyyMMddHHmmss}.wav` に改名します。
- 文字起こし・音声合成は画面の実行ボタンで手動実行します。取り消しは実行中のプロセスへ伝播します。

### Irodori-TTS（外部プロセス）

- [Irodori-TTS](https://github.com/Aratako/Irodori-TTS) をQwen3-TTSと併設します。モデル一覧と選択条件は[音声変換](./feature/convert.md)参照。
- `uv` 管理の別環境 `~/Library/Application Support/tree-voice-assistant/tools/tts-irodori` で `infer.py` を実行します（`--hf-checkpoint`、`--text`、`--ref-wav`、`--caption`、`--output-wav`）。
- Irodori側は別環境で実行します。
- 選択時は事前に文字起こしが必要です。captionは任意です。

### 実行環境の調達

- 初回TTS実行時に公式の単体バイナリ `uv-aarch64-apple-darwin.tar.gz`（0.12.9）を取得し、`~/Library/Application Support/tree-voice-assistant/tools/bin/uv` に配置します。検証はTLS取得・展開成功・版表示で行います。内蔵 `uv` が使えない場合はホストの `uv` を使います。
- `~/Library/Application Support/tree-voice-assistant/tools/tts` にプロジェクト定義を置き、初回実行時に `uv sync` で仮想環境を作ります。`mlx-audio` はPyPI版0.5.1に固定します。同期失敗時は内容付きエラーにします。
- Pythonは `uv` が調達します。音声形式はWAVです。
- TTSプロジェクト定義はアプリ内リソースにも保持します。ツールの配布・更新手順は[リリースフロー](./release-flow.md)参照。
- Python仮想環境と音声モデルは初回利用時に取得します。

## 画面構成

- 画面上部のタブに「音声変換」を表示します。タブはアクティビティモニタのセグメントコントロールと同じカプセル型の1つの帯にまとめ、選択中のピルとして表示します。切り替え先が1つだけの間は押せるボタンにしません。幅が足りないときはタブより先に余白が縮むようにし、ラベルの省略を防ぎます。設定とAboutはタイトルバー右端のアイコンから開く独立した設定ウィンドウにあります。開発ビルドでは開発バッジを画面右下に浮かせます。
- 実装はUIから始め、その後実処理を配線しました。

## サウンドの再生

- 音声再生には[AVFoundation](https://developer.apple.com/av-foundation/)を使います。音声ファイルはXcodeのリソースとして同梱します。
- 再生対象フォルダは以下とします。
  - アプリバンドル内の `assets/sounds/success`（同梱の成功音声）
  - アプリバンドル内の `assets/sounds/error`（同梱の失敗音声）
  - 設定した成功時サウンドフォルダ（初期値はミュージックフォルダ）
  - 設定した失敗時サウンドフォルダ（初期値はミュージックフォルダ）
- ランダム再生時はユーザー配置サウンドから1つ抽選します。ユーザー配置が無い・空の場合は、選択中のサウンドにフォールバックします。設定画面の仕様は[設定画面](./feature/settings.md)参照。

## 通知

- [UserNotifications](https://developer.apple.com/documentation/usernotifications/)を使います。起動時に許可を求めます。アプリ前面表示中もバナーを表示します。

## 国際化

- String Catalogs（`Resources/Localizable.xcstrings`、ja/en）を使います。文言はString Catalogのシンボル生成で得たシンボルを参照し、キーの文字列リテラルをコードに書きません。カタログに手動で追加する文言は手動扱いとし、シンボルを生成します。
- メニュー・通知・ダイアログの文言も設定言語に従い、シンボルを設定言語へ解決する共通の文言解決を通します。
- 書式付き文言は書式指定子に合う型の引数をシンボルへ渡します。進捗のパーセントは整数（`%lld`）に統一します。

## Xcodeプロジェクト設定

- Xcode 27の新規プロジェクトの既定値に合わせ、以下をプロジェクト全体で有効にします。
  - Approachable Concurrency
  - メンバーインポート可視性
  - String Catalogの優先
  - String Catalogのシンボル生成
  - アセットカタログのSwiftシンボル生成
  - ユーザースクリプトのサンドボックス
  - デフォルトのアクター分離（メインアクター）
- メンバーインポート可視性に合わせ、利用するメンバーのモジュールを明示してインポートします。
- デフォルトのアクター分離に合わせ、画面外で動くService・共有の値型・純粋関数は `nonisolated` を明示します。画面状態を持つModelやViewには付けません。
- プロジェクトとスキームの最終アップグレード確認をXcode 27相当にします。

## Linter・Formatter

- MarkdownのLinter・Formatterは [rumdl](https://rumdl.dev/) を使う。設定はリポジトリ直下の `.rumdl.toml` で管理する。導入はHomebrew（`brew install rumdl`）。
  - Markdownを修正した場合は `rumdl fmt` でフォーマットし、`rumdl check` でlintチェックする。
  - 対象は自前のMarkdownすべて（`**/*.md`）です。
- GitHub Actions（`.github/workflows/markdown.yml`）でも `rumdl check` と `rumdl fmt --check` を実行する。rumdlの版はワークフローで固定します。
  - 実行は全ブランチへのpushごとに毎回行います。
  - トリガーはpushに一本化します。PRブランチへの追加pushも同じ実行で検査します。違反箇所はPRのFiles changedタブにアノテーション表示します。

## 開発ツールの導入

- 開発ツールは `Brewfile` で管理し、`./setup.sh` から `brew bundle install` で導入します。対象は以下とします。
  - rumdl
  - prek
  - Betterleaks
  - jq

  git hooksの設置は[Git運用ルール](./git.md)のcommit時チェック参照。
- `setup.sh` は `.vscode/extensions.json` の `recommendations` を `jq` で列挙し、`code --install-extension` で全件導入します。導入済み拡張はスキップします。
- VSCode拡張の正は `.vscode/extensions.json` です。

## Build & TestのCI

- `.github/workflows/ci.yml` は全PRと `main` へのpushで起動します。先頭の変更確認ジョブでSwift関連の変更有無を判定し、Swift関連の変更があるときだけmacOSで `Build & Test` を実行します。
  - Swift関連パスは以下とします。
    - `TreeVoiceAssistant/**`
    - `assets/**`
    - `.xcode-version`
    - `.github/workflows/ci.yml`
  - 非該当時はSkippedとして報告します。必須ステータスチェックはSkippedを合格として扱います。ジョブ名は必須チェック名と一致させます。

## アプリケーション

- アプリケーションアイコンは `Resources/TreeVoiceAssistant.icns` を使用します。
- About画面の表示アイコンは `assets/images/icon-tree-01.png` を使用します。
