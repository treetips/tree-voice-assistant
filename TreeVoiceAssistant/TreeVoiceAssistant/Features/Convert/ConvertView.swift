import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// 音声変換画面。
/// 実行状態は共有の `ConvertJobStore` を参照するため、画面切替で
/// Viewが再生成されても進捗・結果が維持される。
struct ConvertView: View {
    @State private var viewModel: ConvertViewModel
    private let jobStore: ConvertJobStore
    private let toolsReady: Bool
    @State private var isDropTargeted = false
    @Environment(\.locale) private var locale
    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    init(jobStore: ConvertJobStore, toolsReady: Bool = true) {
        self.jobStore = jobStore
        self.toolsReady = toolsReady
        _viewModel = State(initialValue: ConvertViewModel(jobStore: jobStore))
    }

    private var lang: String { locale.language.languageCode?.identifier ?? "" }
    private func t(_ key: LocalizedStringResource) -> String { L10n.string(key, language: lang) }

    private func selectAudioFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.audio]
        if panel.runModal() == .OK {
            viewModel.acceptAudioURLs(panel.urls)
        }
    }

    private func selectOutputFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.outputFolderPath = url.path
        }
    }

    /// 直近の変換結果に応じたエリアの枠色。成功=緑、失敗=赤、未実行=グレー。
    private var dropBorderColor: Color {
        if isDropTargeted { return .accentColor }
        switch jobStore.lastRunSucceeded {
        case true: return .green
        case false: return .red
        case nil: return glassConfiguration.glassEnabled ? Color.primary.opacity(0.16) : Color.secondary.opacity(0.4)
        }
    }

    /// 入力エリアの有効条件。実行中は受け付けない。
    private var inputEnabled: Bool {
        toolsReady && !jobStore.isRunning
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GlassCard {
                    AudioDropView(
                        isEnabled: inputEnabled,
                        onDropURLs: { viewModel.acceptAudioURLs($0) },
                        onHighlightChanged: { isDropTargeted = $0 },
                        content: {
                            VStack(spacing: 8) {
                                if !viewModel.audioFileName.isEmpty {
                                    Text(viewModel.audioFileName)
                                        .appFont(.body)
                                } else {
                                    Text(t(.vDropHint))
                                        .appFont(.body)
                                        .multilineTextAlignment(.center)
                                        .foregroundStyle(.secondary)
                                }
                                if !jobStore.resultMessage.isEmpty {
                                    Text(jobStore.resultMessage)
                                        .appFont(.body)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 80)
                            .padding(.vertical, 4)
                        }
                    )
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(
                                dropBorderColor,
                                lineWidth: isDropTargeted || jobStore.lastRunSucceeded != nil ? 2 : 1
                            )
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if inputEnabled {
                            selectAudioFile()
                        }
                    }
                    .onHover { hovering in
                        if hovering {
                            NSCursor.pointingHand.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
                    .disabled(!inputEnabled)
                } label: {
                    Text(t(.vGroupInput)).appFont(.headline)
                }

                TranscriptionSection(viewModel: viewModel, jobStore: jobStore, toolsReady: toolsReady, text: t)

                GlassCard {
                    HStack {
                        Text(t(.vLabelOutputFolder)).appFont(.headline)
                        Button {
                            selectOutputFolder()
                        } label: {
                            Text(t(.vFolderButton)).appFont(.body)
                        }
                        .nativeGlassButtonStyle(enabled: glassConfiguration.glassEnabled)
                        TextField(t(.vLabelOutputFolder), text: $viewModel.outputFolderPath)
                            .appFont(.body)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(
                                        viewModel.outputFolderHasError ? Color.red : Color.clear,
                                        lineWidth: 2
                                    )
                            )
                        HelpPopover(text: t(.vHelpOutputFolder))
                    }
                    .padding(.vertical, 4)
                } label: {
                    Text(t(.vGroupOutput)).appFont(.headline)
                }

                TtsSection(viewModel: viewModel, jobStore: jobStore, toolsReady: toolsReady, text: t)
            }
            .padding(.horizontal)
            .padding(.bottom, 0)
        }
    }
}

/// 実行ボタンと取り消しボタンの並び。実行中のみ取り消しを受け付ける。
private struct RunCancelButtons: View {
    var runTitle: String
    var runDisabled: Bool
    var runAction: () -> Void
    var cancelTitle: String
    var cancelDisabled: Bool
    var cancelAction: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            GlassCTAButton(title: runTitle, disabled: runDisabled, flowingLight: true, action: runAction)
            GlassCTAButton(title: cancelTitle, disabled: cancelDisabled, action: cancelAction)
        }
    }
}

/// 文字起こしの区分。モデル選択・実行・結果表示を持つ。
private struct TranscriptionSection: View {
    @Bindable var viewModel: ConvertViewModel
    var jobStore: ConvertJobStore
    var toolsReady: Bool
    var text: (LocalizedStringResource) -> String
    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    var body: some View {
        GlassCard {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text(text(.vLabelModel)).appFont(.headline)
                    HStack {
                        Picker(text(.vLabelModel), selection: $viewModel.whisperModel) {
                            ForEach(WhisperModel.allCases) { model in
                                Text(model.rawValue).appFont(.body).tag(model.rawValue)
                            }
                        }
                        .labelsHidden()
                        if !viewModel.whisperCached {
                            HelpPopover(
                                text: text(.vWarnModelDownload),
                                icon: "exclamationmark.triangle.fill",
                                tint: .yellow
                            )
                        }
                        Spacer()
                        HelpPopover(text: text(.vHelpModel))
                    }
                }
                GridRow {
                    RunCancelButtons(
                        runTitle: jobStore.isTranscribing
                            ? viewModel.stageText(jobStore.transcriptionStage, runningKey: .vTranscribing)
                            : text(.vLabelTranscribeRun),
                        runDisabled: !toolsReady || !viewModel.canRunTranscription,
                        runAction: { viewModel.runTranscription() },
                        cancelTitle: text(.aCancel),
                        cancelDisabled: !jobStore.isTranscribing || jobStore.isCancellingTranscribing,
                        cancelAction: { viewModel.cancelTranscription() }
                    )
                    .gridCellColumns(2)
                }
                GridRow {
                    TextEditor(text: $viewModel.transcriptionText)
                        .appFont(.body)
                        .glassTextInputSurface(enabled: glassConfiguration.glassEnabled)
                        .frame(minHeight: 100)
                        .overlay(
                            Group {
                                if viewModel.transcriptionText.isEmpty {
                                    Text(text(.vTranscriptionPlaceholder))
                                        .appFont(.body)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 8)
                                        .allowsHitTesting(false)
                                }
                            },
                            alignment: .topLeading
                        )
                        .gridCellColumns(2)
                }
            }
            .padding(.vertical, 4)
        } label: {
            HStack {
                Text(text(.vGroupTranscription)).appFont(.headline)
                HelpPopover(text: text(.vHelpTranscriptionTips))
            }
        }
    }
}

/// 音声合成の区分。モデル選択・文章入力・実行・再生を持つ。
private struct TtsSection: View {
    @Bindable var viewModel: ConvertViewModel
    var jobStore: ConvertJobStore
    var toolsReady: Bool
    var text: (LocalizedStringResource) -> String
    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    var body: some View {
        GlassCard {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text(text(.vLabelModel)).appFont(.headline)
                    HStack {
                        Picker(text(.vLabelModel), selection: $viewModel.ttsModel) {
                            ForEach(TTSModel.allCases) { model in
                                Text(model.rawValue).appFont(.body).tag(model.rawValue)
                            }
                        }
                        .labelsHidden()
                        if !viewModel.ttsCached {
                            HelpPopover(
                                text: text(.vWarnModelDownload),
                                icon: "exclamationmark.triangle.fill",
                                tint: .yellow
                            )
                        }
                        Spacer()
                        HelpPopover(text: text(.vHelpTtsModel))
                    }
                }
                if viewModel.isIrodoriSelected {
                    GridRow {
                        Text(text(.vLabelCaption)).appFont(.headline)
                        TextField(text(.vCaptionPlaceholder), text: $viewModel.captionText)
                            .appFont(.body)
                            .disabled(jobStore.isSynthesizing)
                    }
                }
                GridRow {
                    TextEditor(text: $viewModel.speechText)
                        .appFont(.body)
                        .glassTextInputSurface(enabled: glassConfiguration.glassEnabled)
                        .frame(minHeight: 100)
                        .disabled(jobStore.isSynthesizing)
                        .overlay(
                            Group {
                                if viewModel.speechText.isEmpty {
                                    Text(text(.vSpeechPlaceholder))
                                        .appFont(.body)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 8)
                                        .allowsHitTesting(false)
                                }
                            },
                            alignment: .topLeading
                        )
                        .gridCellColumns(2)
                }
                GridRow {
                    HStack(spacing: 12) {
                        GlassCTAButton(
                            title: jobStore.isSynthesizing
                                ? viewModel.stageText(jobStore.synthesisStage, runningKey: .vSynthesizing)
                                : text(.vLabelTtsRun),
                            disabled: !toolsReady || !viewModel.canRunSynthesis,
                            flowingLight: true
                        ) {
                            viewModel.runSynthesis()
                        }
                        GlassCTAButton(
                            title: jobStore.isPlaying
                                ? text(.vPlaying) : text(.vLabelPlay),
                            disabled: !viewModel.canPlay
                        ) {
                            viewModel.playOutput()
                        }
                        GlassCTAButton(
                            title: text(.aCancel),
                            disabled: !jobStore.isSynthesizing || jobStore.isCancellingSynthesis
                        ) {
                            viewModel.cancelSynthesis()
                        }
                    }
                    .gridCellColumns(2)
                }
            }
            .padding(.vertical, 4)
        } label: {
            Text(text(.vGroupTts)).appFont(.headline)
        }
    }
}
