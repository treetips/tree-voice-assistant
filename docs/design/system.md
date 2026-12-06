# アーキテクチャ

## 技術選定

- macOS向けのネイティブアプリとしてSwiftUIで実装します。クロスプラットフォームは不要とし、Windows/Linux向けには提供しません（配布は[リリースフロー](./release-flow.md)参照）。
- 個人開発でmacOS以外をサポートするのは手が回らず、OSごとにライブラリが異なる点も厳しいためです。同じ内容をFlutterで作るよりバイナリサイズが遥かに小さく済み、SwiftUIのUIコンポーネントも洗練されているため、SwiftUIを選びました。
- もともとシェルスクリプトで動いていた文字起こしと音声合成の仕組みを、SwiftUIアプリへ移植したものです。

## 文字起こし

- [argmax-oss-swift](https://github.com/argmaxinc/argmax-oss-swift) の `WhisperKit` を使います。音声合成も当初は同製品のTTSでSwift化を検討しましたが、TTS側にSwift版が無く外部プロセスへ切り替えた経緯があり、現在argmax製品は文字起こしにのみ使います。
- `WhisperKit` は `Core ML` 実装で `MLX` ではありませんが、遅いという情報は見当たらなかったため採用しました。
- 変換画面の8モデルはargmaxのモデルIDに対応付け、言語は日本語に固定します。モデルは初回利用時に取得します。

## 音声合成

### Qwen3-TTS（外部プロセス）

- argmax製品のTTSには参照音声から声をクローンする機能が無く、内蔵ボイスのみではシェル版の声質再現ができないことを確認したため、音声合成は外部プロセスで実行します。一時期プリセットの声を使うargmax版TTSへ戻した時期もありましたが、現在は外部プロセス版が正です。
- `mlx_audio.tts.generate` を、シェル版と同一の引数（`--model`、`--lang_code ja`、`--ref_audio`、`--ref_text`、`--text`、`--file_prefix result`、`--audio_format wav`、`--output`、`--verbose`）で実行し、参照音声の声クローンを行います。
- モデルIDは1.7Bが `mlx-community/Qwen3-TTS-12Hz-1.7B-Base-6bit`、0.6Bが `mlx-community/Qwen3-TTS-12Hz-0.6B-Base-bf16` です。
- 生成物は一時フォルダで受け取り、`${yyyyMMddHHmmss}.wav` に改名して出力フォルダへ置きます（出力ファイル名の仕様は[音声変換](./feature/convert.md)参照）。
- 文字起こし・音声合成は画面の実行ボタンからの手動実行のみとし、自動で連鎖させません。取り消しは実行中のプロセスへ伝播させ、後から届く古い完了結果で画面状態を上書きしないようにします。

### Irodori-TTS（外部プロセス）

- [Irodori-TTS](https://github.com/Aratako/Irodori-TTS) をQwen3-TTSと併設します。モデルの一覧と選択条件は[音声変換](./feature/convert.md)参照。モデル情報の参照元は[Hugging FaceのAratakoモデル一覧](https://huggingface.co/Aratako/models?sort=modified)です。
- `uv` 管理の別環境 `~/Library/Application Support/tree-voice-assistant/tools/tts-irodori` で `infer.py` を実行します（`--hf-checkpoint`、`--text`、`--ref-wav`、`--caption`、`--output-wav`）。`--ref_text` は渡しません。
- Qwen側の環境 `tools/tts`（mlx-audio）とは混載しません。依存が衝突するため、環境を分けます。
- Irodori-TTSを選択した場合は、事前に文字起こししておく必要があります。captionは任意で、入力した場合だけ渡します。
- v2／v3系は対象外です。

### 実行環境の調達

- ホストに `uv` を事前インストールする必要はありません。初回TTS実行時に公式の単体バイナリ `uv-aarch64-apple-darwin.tar.gz`（0.12.9）を取得し、`~/Library/Application Support/tree-voice-assistant/tools/bin/uv` に配置します。取得はTLSで行い、検証は展開の成功と版表示で行います。内蔵した `uv` が使えない場合は、ホストの `uv` を探して使います。
- Qwen側の実行環境は `~/Library/Application Support/tree-voice-assistant/tools/tts` にプロジェクト定義を置き、初回に `uv sync` で仮想環境を作ります。`mlx-audio` はPyPI版0.5.1に固定し、ホストの `git` を不要にします。同期に失敗した場合は内容付きのエラーにします。
- Pythonは `uv` が調達します。音声形式はWAV運用のため `ffmpeg` は不要で、初回のみ通信が必要な以外はホスト要件なしにします。
- フォールバック用にTTSプロジェクト定義をアプリ内リソースとしても保持します。`tools-latest` から配布された定義は、起動時の動的調達で上書きしません。ツールの配布と更新の手順は[リリースフロー](./release-flow.md)参照。
- Python仮想環境と音声モデルはアプリZIPやツールZIPに同梱せず、初回利用時に取得します。

## 画面構成

- サイドナビは「音声変換」「設定」「About」の3つだけです（[サイドナビ](./feature/sidenavi.md)参照）。以前あった「かんたん音声変換」画面は全面削除済みで、対応する画面・状態・設定・文言・テスト・プロジェクト定義は残っていません。
- 旧設定に残る `easyConvert` 欄は読みませんが、残っていても読み込みは成功します（未知の欄は無視されます）。
- 実装はUIを先行させ、動作確認とレビュー指摘の反映を回してから、文字起こし・音声合成・通知・音声・更新チェックの実処理を配線しました。現在は実処理が配線済みです。ルート画面の状態は、初期化時の制約に合わせて呼び出し側で生成して明示的に渡します。

## サウンドの再生

- [AVFoundation](https://developer.apple.com/av-foundation/)（`AVAudioPlayer`）を `SoundService` 経由で使います。音声ファイルはXcodeのリソースとして同梱します。
- 再生対象のフォルダは以下の通りです。
  - アプリバンドル内の `assets/sounds/success` 。最初から同梱されている `成功音声` のフォルダです。このフォルダには必ず音声ファイルが配置されています。
  - アプリバンドル内の `assets/sounds/error` 。最初から同梱されている `失敗音声` のフォルダです。このフォルダには必ず音声ファイルが配置されています。
  - `~/.config/tree-voice-assistant/sounds/success` 。ユーザーが自分で用意した `成功音声` のフォルダです。このフォルダはユーザーが任意に配置するので、フォルダ・ファイルが存在しない場合があります。
  - `~/.config/tree-voice-assistant/sounds/error` 。ユーザーが自分で用意した `失敗音声` のフォルダです。このフォルダはユーザーが任意に配置するので、フォルダ・ファイルが存在しない場合があります。
- 変換終了時の再生では、ランダム再生が有効な場合にユーザーが配置したサウンドから1つを抽選して再生します。同梱サンプルは抽選対象外です。ユーザー配置サウンドが無い・空の場合は選択中のサウンドへフォールバックし、音が鳴らない事態を防ぎます。設定画面側の仕様は[設定画面](./feature/settings.md)参照。

## 通知

- [UserNotifications](https://developer.apple.com/documentation/usernotifications/)（`UNUserNotificationCenter`）を `NotificationService` 経由で使います。起動時に許可を求め、アプリ前面表示中もバナーを出します。

## 国際化

- String Catalogs（`Resources/Localizable.xcstrings`、ja/en）を使います。SwiftUIの `.environment(\.locale)` が届かない箇所（メニュー・通知・ダイアログ文言）は `L10n.string(_:language:)` で設定言語に従わせます。

## Linter・Formatter

- MarkdownのLinter・Formatterは [rumdl](https://rumdl.dev/) を使う。設定はリポジトリ直下の `.rumdl.toml` で管理する。導入はHomebrew（`brew install rumdl`）。
  - Markdownを修正した場合は `rumdl fmt` でフォーマットし、`rumdl check` でlintチェックして違反があれば修正する。
  - 対象は自前のMarkdownすべて（`**/*.md`）です。同梱しているスキルの文書 `.opencode`（外部由来）と `.github` は対象外にします。
  - Node.jsランタイムを不要としフォーマッタも兼ねること、ローカル導入がHomebrew1コマンドで済むためrumdlを選びました。
- GitHub Actions（`.github/workflows/markdown.yml`）でも `rumdl check` と `rumdl fmt --check` を実行し、違反があるとCIに失敗する。rumdlのバージョンはワークフローで固定し、ローカルとCIで検査結果が変わらないようにする。
  - 実行は全ブランチへのpushごとに毎回行い、変更ファイルでは絞りません。Markdown以外の変更でも検査を素通りさせず、どのブランチでも違反が無い状態を常に確認するためです（実行は数秒で終わります）。
  - PRのブランチへの追加pushも同じpush実行でカバーするため、トリガーはpushに一本化します。pushとpull_requestを併用すると1コミットで2回実行され、実行一覧とChecks一覧に同じ結果が2件並びます。PRのFiles changedタブへのアノテーション表示は、PRのheadコミットに対するcheck runであればpush実行でも維持されます。
  - このプロジェクトは個人開発で、同一リポジトリ内のブランチからのPRのみを想定します。forkからのPRではpushイベントが起きずCIは動きませんが、対応しません。

## 開発ツールの導入

- 開発ツール（rumdl・prek・Betterleaks・jq）は `Brewfile` で管理し、`./setup.sh` から `brew bundle install` で導入します。あわせてgit hooksを設置します（[Git運用ルール](./git.md)のcommit時チェック参照）。
- `setup.sh` は `.vscode/extensions.json` の `recommendations` を `jq` で列挙し、`code --install-extension` で全件導入します。導入済みの拡張はスキップされるため、何度実行しても同じ結果になります。
- VSCode拡張の正は `.vscode/extensions.json` に置きます。拡張を `Brewfile` のエントリで管理すると情報源が分かれ、ワークスペースの推奨拡張と食い違うためです。
- `code` コマンドが無い環境ではエラーにせずスキップします。VSCodeを使わない環境でもツールのセットアップを完結させるためです。

## Build & TestのCI

- `.github/workflows/ci.yml` は全PRと `main` へのpushで起動します。ワークフローの `paths` フィルタは使わず、先頭の変更確認ジョブ（ubuntu上で数秒）でSwift関連の変更の有無を判定し、macOSでの `Build & Test` はSwift関連の変更があるときだけ実行します。
  - Swift関連とみなすパスは `TreeVoiceAssistant/**`、`assets/**`、`.xcode-version`、`.github/workflows/ci.yml` です。`assets/**` はアプリに同梱するリソースの変更を取りこぼさないため含めます。
  - 非該当時は `Build & Test` を実行せずSkippedとして報告します。必須ステータスチェックはSkippedを合格として扱うため、未報告のまま滞留する状態は起きません。ジョブ名 `Build & Test` は必須チェック名と一致させるため変更しません。
  - `paths` で絞ると非該当のPRでチェックが一度も報告されず、マージできないまま残る事態が起きました。Swift関連の変更が無いPRでmacOSランナーのビルド・テストを毎回走らせる運用では、ランナー容量の制約でキュー待ちのままキャンセルされる事象も続発しました。そのため、常時実行でも `paths` 絞り込みでもなく、報告は常に残して実行だけを絞る方式にしています。

## アプリケーション

- アプリケーションアイコンは `Resources/TreeVoiceAssistant.icns` を使用します。
- About画面の表示アイコンは `assets/images/icon-tree-01.png` を使用します。
