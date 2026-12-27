// swiftlint:disable file_length
import AppKit
import SwiftUI

/// 設定の表示グループ。
enum SettingsGroup {
    case basic
    case action
}

/// 設定画面。group を指定した場合はそのグループのカードだけを表示する。
struct SettingsView: View { // swiftlint:disable:this type_body_length
    @State private var viewModel: SettingsViewModel
    private let group: SettingsGroup?

    init(viewModel: SettingsViewModel, group: SettingsGroup? = nil) {
        _viewModel = State(initialValue: viewModel)
        self.group = group
    }

    @Environment(\.locale) private var locale
    private var lang: String { locale.language.languageCode?.identifier ?? "" }
    private func t(_ key: LocalizedStringResource) -> String { L10n.string(key, language: lang) }

    @State private var bgHexDraft = ""
    @State private var bgHexInvalid = false
    @State private var bgHexFieldID = UUID()

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: { parseHex(viewModel.effectiveWallpaperBackgroundColorHex) ?? .white },
            set: {
                viewModel.wallpaperBackgroundColorHex = hexString($0)
                bgHexDraft = viewModel.wallpaperBackgroundColorHex
                bgHexInvalid = false
            }
        )
    }

    /// Enter確定時にドラフトを検証・反映する。
    private func commitBgHex() {
        let input = bgHexDraft
        if viewModel.commitBackgroundHex(input) {
            bgHexInvalid = false
        } else {
            bgHexInvalid = true
            bgHexDraft = viewModel.wallpaperBackgroundColorHex
            bgHexFieldID = UUID()
        }
    }

    /// サウンドフォルダの選択。
    private func selectSoundFolder(success: Bool) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = success ? viewModel.successSoundFolderURL : viewModel.errorSoundFolderURL
        if panel.runModal() == .OK, let url = panel.url {
            if success {
                viewModel.setSuccessSoundFolder(url)
            } else {
                viewModel.setErrorSoundFolder(url)
            }
        }
    }

    /// 背景画像フォルダの選択。
    private func selectWallpaperFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.directoryURL = viewModel.wallpaperFolderURL
        if panel.runModal() == .OK, let url = panel.url {
            viewModel.setWallpaperFolder(url)
        }
    }

    var body: some View {
        ScrollView {
            content
        }
        .onAppear {
            viewModel.refreshWallpapers()
            viewModel.refreshSounds(success: true)
            viewModel.refreshSounds(success: false)
        }
    }

    var content: some View {
            VStack(alignment: .leading, spacing: 16) {
                if group != .basic {
                GlassCard {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        GridRow {
                            Toggle(isOn: $viewModel.showOsNotification) {
                                Text(t(.sShowNotification)).appFont(.body)
                            }
                            .help(t(.sHelpShowNotification))
                            .gridCellColumns(2)
                        }
                        GridRow {
                            Toggle(isOn: $viewModel.playSound) {
                                Text(t(.sPlaySound)).appFont(.body)
                            }
                            .gridCellColumns(2)
                        }
                        GridRow {
                            Text(t(.sSuccessSoundFolder)).appFont(.body)
                            HStack(spacing: 8) {
                                Text(viewModel.successSoundFolderPath)
                                    .appFont(.body)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Button(t(.vFolderButton)) {
                                    selectSoundFolder(success: true)
                                }
                                .appFont(.body)
                                .nativeGlassButtonStyle(enabled: viewModel.glassEnabled)
                                Button {
                                    viewModel.refreshSounds(success: true)
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .help(t(.sWallpaperRefresh))
                                .accessibilityLabel(Text(t(.sWallpaperRefresh)))
                                Spacer()
                                HelpPopover(text: t(.sHelpSoundFolder))
                            }
                        }
                        GridRow {
                            Text(t(.sSuccessSound)).appFont(.body)
                            HStack {
                                soundPicker(
                                    titleKey: .sSuccessSound,
                                    selection: $viewModel.successSound,
                                    options: viewModel.successSounds,
                                    enabled: viewModel.playSound && !viewModel.successSoundRandom
                                )
                                Toggle(isOn: $viewModel.successSoundRandom) {
                                    Text(randomLabel).appFont(.body)
                                }
                                Button {
                                    viewModel.playSuccessSound()
                                } label: {
                                    Image(systemName: "play.fill")
                                }
                                .help(t(.sHelpPlayThis))
                                .disabled(viewModel.successSoundRandom || viewModel.successSound.isEmpty)
                                Spacer()
                                HelpPopover(text: t(.sHelpSuccessSound))
                            }
                        }
                        GridRow {
                            Text(t(.sErrorSoundFolder)).appFont(.body)
                            HStack(spacing: 8) {
                                Text(viewModel.errorSoundFolderPath)
                                    .appFont(.body)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Button(t(.vFolderButton)) {
                                    selectSoundFolder(success: false)
                                }
                                .appFont(.body)
                                .nativeGlassButtonStyle(enabled: viewModel.glassEnabled)
                                Button {
                                    viewModel.refreshSounds(success: false)
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .help(t(.sWallpaperRefresh))
                                .accessibilityLabel(Text(t(.sWallpaperRefresh)))
                                Spacer()
                                HelpPopover(text: t(.sHelpSoundFolder))
                            }
                        }
                        GridRow {
                            Text(t(.sErrorSound)).appFont(.body)
                            HStack {
                                soundPicker(
                                    titleKey: .sErrorSound,
                                    selection: $viewModel.errorSound,
                                    options: viewModel.errorSounds,
                                    enabled: viewModel.playSound && !viewModel.errorSoundRandom
                                )
                                Toggle(isOn: $viewModel.errorSoundRandom) {
                                    Text(randomLabel).appFont(.body)
                                }
                                Button {
                                    viewModel.playErrorSound()
                                } label: {
                                    Image(systemName: "play.fill")
                                }
                                .help(t(.sHelpPlayThis))
                                .disabled(viewModel.errorSoundRandom || viewModel.errorSound.isEmpty)
                                Spacer()
                                HelpPopover(text: t(.sHelpErrorSound))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Text(t(.sGroupAction)).appFont(.headline)
                }
                .frame(maxWidth: .infinity)
                }

                if group != .action {
                GlassCard {
                    Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 8) {
                        GridRow {
                            Text(t(.sAppearance)).appFont(.body)
                            HStack(spacing: 8) {
                                radioButton(
                                    title: t(.sAppearanceAuto),
                                    icon: "circle.lefthalf.filled",
                                    selected: viewModel.appearance == AppearanceMode.auto.rawValue
                                ) {
                                    viewModel.setAppearance(AppearanceMode.auto.rawValue)
                                }
                                radioButton(
                                    title: t(.sAppearanceLight),
                                    icon: "sun.max",
                                    selected: viewModel.appearance == AppearanceMode.light.rawValue
                                ) {
                                    viewModel.setAppearance(AppearanceMode.light.rawValue)
                                }
                                radioButton(
                                    title: t(.sAppearanceDark),
                                    icon: "moon",
                                    selected: viewModel.appearance == AppearanceMode.dark.rawValue
                                ) {
                                    viewModel.setAppearance(AppearanceMode.dark.rawValue)
                                }
                                Spacer()
                            }
                        }
                        GridRow {
                            Text(t(.sLanguage)).appFont(.body)
                            HStack {
                                Picker(t(.sLanguage), selection: $viewModel.language) {
                                    Text(t(.sLanguageAuto)).appFont(.body).tag("")
                                    Text(t(.sLanguageJa)).appFont(.body).tag("ja-JP")
                                    Text(t(.sLanguageEn)).appFont(.body).tag("en-US")
                                }
                                .labelsHidden()
                                Spacer()
                                HelpPopover(text: t(.sHelpLanguage))
                            }
                        }
                        GridRow {
                            Text(t(.sFontSize)).appFont(.body)
                            HStack(spacing: 8) {
                                radioButton(
                                    title: t(.sFontSizeSmall),
                                    icon: "textformat.size.smaller",
                                    selected: viewModel.fontSize == FontSizeOption.small.rawValue
                                ) {
                                    viewModel.fontSize = FontSizeOption.small.rawValue
                                }
                                radioButton(
                                    title: t(.sFontSizeStandard),
                                    icon: "textformat.size",
                                    selected: viewModel.fontSize == FontSizeOption.standard.rawValue
                                ) {
                                    viewModel.fontSize = FontSizeOption.standard.rawValue
                                }
                                radioButton(
                                    title: t(.sFontSizeLarge),
                                    icon: "textformat.size.larger",
                                    selected: viewModel.fontSize == FontSizeOption.large.rawValue
                                ) {
                                    viewModel.fontSize = FontSizeOption.large.rawValue
                                }
                                Spacer()
                            }
                        }
                        GridRow {
                            Text(t(.sWallpaperFolder)).appFont(.body)
                            HStack(spacing: 8) {
                                Text(viewModel.wallpaperFolderPath)
                                    .appFont(.body)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Button(t(.vFolderButton)) {
                                    selectWallpaperFolder()
                                }
                                .appFont(.body)
                                .nativeGlassButtonStyle(enabled: viewModel.glassEnabled)
                                Button {
                                    viewModel.refreshWallpapers()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                }
                                .help(t(.sWallpaperRefresh))
                                .accessibilityLabel(Text(t(.sWallpaperRefresh)))
                                Spacer()
                                HelpPopover(text: t(.sHelpWallpaperFolder))
                            }
                        }
                        GridRow {
                            Text(t(.sWallpaper)).appFont(.body)
                            HStack {
                                Picker(t(.sWallpaper), selection: $viewModel.wallpaper) {
                                    ForEach(viewModel.wallpapers) { option in
                                        Text(option.label(language: lang)).appFont(.body)
                                            .tag(option.name)
                                    }
                                }
                                .labelsHidden()
                                .disabled(viewModel.wallpaperRandom)
                                Spacer()
                                HelpPopover(text: t(.sHelpWallpaper))
                            }
                        }
                        GridRow {
                            Text(shuffleLabel).appFont(.body)
                            HStack {
                                Picker("", selection: $viewModel.wallpaperShuffleInterval) {
                                    ForEach(shuffleIntervalOptions, id: \.self) { minutes in
                                        Text(shuffleIntervalLabel(minutes)).appFont(.body).tag(minutes)
                                    }
                                }
                                .labelsHidden()
                                .disabled(!viewModel.wallpaperRandom)
                                Toggle(isOn: $viewModel.wallpaperRandom) {
                                    Text(randomLabel).appFont(.body)
                                }
                                Spacer()
                            }
                        }
                        GridRow {
                            Text(t(.sWallpaperOpacity)).appFont(.body)
                            HStack {
                                Slider(value: $viewModel.wallpaperOpacity, in: 0...1)
                                Text(String(format: "%.1f", viewModel.wallpaperOpacity))
                                    .appFont(.body)
                                    .frame(width: 30)
                                Spacer()
                                HelpPopover(text: t(.sHelpWallpaperOpacity))
                            }
                        }
                        GridRow {
                            Text(t(.sWallpaperBackgroundColor)).appFont(.body)
                            HStack {
                                ColorPicker("", selection: backgroundColorBinding)
                                    .labelsHidden()
                                TextField(t(.sWallpaperBackgroundColor), text: $bgHexDraft)
                                    .appFont(.body)
                                    .frame(width: 90)
                                    .id(bgHexFieldID)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6)
                                            .stroke(
                                                bgHexInvalid ? Color.red : Color.clear,
                                                lineWidth: 2
                                            )
                                    )
                                    .onSubmit { commitBgHex() }
                                    .onAppear { bgHexDraft = viewModel.wallpaperBackgroundColorHex }
                                Button(t(.sReset)) {
                                    viewModel.resetWallpaperBackgroundColor()
                                    bgHexDraft = viewModel.wallpaperBackgroundColorHex
                                    bgHexInvalid = false
                                }
                                .appFont(.body)
                                Spacer()
                                HelpPopover(text: t(.sHelpWallpaperBackgroundColor))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } label: {
                    Text(t(.sGroupBasic)).appFont(.headline)
                }
                .frame(maxWidth: .infinity)

                liquidGlassCard
                }
            }
            .padding(.horizontal)
            .padding(.top, 16)
            .padding(.bottom, 0)
    }

    /// Liquid Glass の有効・無効、厚み、ティント濃さ、ライト／ダーク別ティント、リセットを行うカード。
    private var liquidGlassCard: some View {
        GlassCard {
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 10) {
                GridRow {
                    Text(t(.sGlassEnabled)).appFont(.body)
                    HStack {
                        Toggle(t(.sGlassEnabled), isOn: $viewModel.glassEnabled)
                            .labelsHidden()
                            .toggleStyle(.switch)
                        Spacer()
                    }
                }
                Group {
                    GridRow {
                        Text(t(.sGlassStyle)).appFont(.body)
                        HStack {
                            Picker(t(.sGlassStyle), selection: $viewModel.glassStyleIndex) {
                                Text(t(.sGlassStyleThin)).appFont(.body).tag(0)
                                Text(t(.sGlassStyleRegular)).appFont(.body).tag(1)
                                Text(t(.sGlassStyleThick)).appFont(.body).tag(2)
                                Text(t(.sGlassStyleClear)).appFont(.body).tag(3)
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(width: 280)
                            Spacer()
                        }
                    }
                    glassSliderRow(
                        label: t(.sGlassTintOpacity),
                        value: $viewModel.glassTintOpacity
                    )
                    GridRow {
                        Text(t(.sGlassSeparateTint)).appFont(.body)
                        HStack {
                            Toggle(t(.sGlassSeparateTint), isOn: $viewModel.glassUseSeparateDarkTint)
                                .labelsHidden()
                                .toggleStyle(.switch)
                            Spacer()
                        }
                    }
                    if viewModel.glassUseSeparateDarkTint {
                        glassSliderRow(
                            label: t(.sGlassLightTintOpacity),
                            value: $viewModel.glassLightTintOpacity
                        )
                    }
                }
                .disabled(!viewModel.glassEnabled)
                GridRow {
                    Text("")
                    HStack {
                        Button(t(.sGlassReset)) {
                            viewModel.resetLiquidGlassSettings()
                        }
                        .appFont(.body)
                        .nativeGlassButtonStyle(enabled: viewModel.glassEnabled)
                        Spacer()
                    }
                }
            }
            .padding(.vertical, 4)
        } label: {
            Text("Liquid Glass").appFont(.headline)
        }
        .frame(maxWidth: .infinity)
    }

    private func glassSliderRow(label: String, value: Binding<Double>) -> some View {
        GridRow {
            Text(label).appFont(.body)
            HStack(spacing: 8) {
                Slider(value: value, in: 0...LiquidGlassConfiguration.maxTintOpacity, step: 0.01)
                    .frame(width: 160)
                Text("\(Int((value.wrappedValue * 100).rounded()))%")
                    .appFont(.caption)
                    .monospacedDigit()
                    .frame(width: 40, alignment: .trailing)
                Spacer()
            }
        }
    }

    /// 枠で囲んだラジオ風ボタン。ラベルの左にアイコンを表示する。
    private func radioButton(
        title: String, icon: String, selected: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: selected ? "circle.inset.filled" : "circle")
                Image(systemName: icon)
                Text(title).appFont(.body)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.4), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    /// サウンド選択プルダウン。一覧が空の場合はプレースホルダーを出す。
    @ViewBuilder
    private func soundPicker(
        titleKey: LocalizedStringResource, selection: Binding<String>, options: [SoundOption], enabled: Bool
    ) -> some View {
        if options.isEmpty {
            Text(t(.sNoSound)).appFont(.body).foregroundStyle(.secondary)
        } else {
            Picker(t(titleKey), selection: selection) {
                ForEach(options) { option in
                    Text(option.label(language: lang)).appFont(.body).tag(option.name)
                }
            }
            .labelsHidden()
            .disabled(!enabled)
        }
    }

    private var shuffleIntervalOptions: [Int] {
        [1, 5, 15, 30, 60, 240, 720, 1440]
    }

    private func shuffleIntervalLabel(_ minutes: Int) -> String {
        if lang.hasPrefix("ja") {
            if minutes == 1440 { return "1日ごと" }
            if minutes >= 60 { return "\(minutes / 60)時間ごと" }
            return "\(minutes)分ごと"
        } else {
            if minutes == 1440 { return "Every day" }
            if minutes == 60 { return "Every hour" }
            if minutes >= 60 { return "Every \(minutes / 60) hours" }
            if minutes == 1 { return "Every minute" }
            return "Every \(minutes) minutes"
        }
    }

    private var randomLabel: String {
        lang.hasPrefix("ja") ? "ランダム" : "Random"
    }

    private var shuffleLabel: String {
        lang.hasPrefix("ja") ? "背景画像のシャッフル" : "Wallpaper Shuffle"
    }

    private func parseHex(_ hex: String) -> Color? {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        if value.count == 6 { value = "FF" + value }
        guard value.count == 8, let number = UInt64(value, radix: 16) else { return nil }
        let alpha = Double((number >> 24) & 0xFF) / 255
        let red = Double((number >> 16) & 0xFF) / 255
        let green = Double((number >> 8) & 0xFF) / 255
        let blue = Double(number & 0xFF) / 255
        return Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    private func hexString(_ color: Color) -> String {
        let resolved = NSColor(color).usingColorSpace(.sRGB) ?? NSColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return String(
            format: "#%02X%02X%02X",
            Int(red * 255), Int(green * 255), Int(blue * 255)
        )
    }
}
