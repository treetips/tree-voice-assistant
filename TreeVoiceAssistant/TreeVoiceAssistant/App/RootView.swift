import AppKit
import Combine
import SwiftUI

// swiftlint:disable file_length

/// 背景画像切替のクロスフェード時間（秒）。
private let wallpaperCrossfadeSeconds: Double = 0.5

/// 最上段タブ＋コンテンツ。設定とAboutはダイアログで開く。
/// 背景に設定画面で選んだ壁紙（不透明度・背景色付き）を表示し、選択言語を適用する。
/// 更新ダイアログは常時表示のここで出す（メニュー操作時も前面に表示するため）。
struct RootView: View { // swiftlint:disable:this type_body_length
    @State private var navigation: MainNavigation
    @Bindable var settingsDialog: SettingsDialogState
    @State private var settings: SettingsViewModel
    @State private var updateCheck: UpdateCheckController
    @State private var toolsUpdate: ToolsUpdateController
    @State private var convertJobStore: ConvertJobStore
    // クロスフェード中に前面の下へ置いておく直前の壁紙。フェード完了後に解放する。
    @State private var outgoingWallpaper: OutgoingWallpaper?
    // 直前に背景画像の切替が起きた時刻。フェードの中断判定に使う。
    @State private var lastWallpaperChangeDate = Date.distantPast
    @State private var showUsageConsent = false
    // ダイアログ表示中のEscキー監視。表示が終わったら必ず外す。
    @State private var escapeKeyMonitor: Any?
    private let agreementStore = AgreementStore(paths: AppPaths())

    // @MainActorの状態は呼び出し側で生成して渡す。
    // 既定引数での生成は呼び出し元文脈の扱いになり、新しい toolchain で誤りになる。
    init(
        navigation: MainNavigation,
        settingsDialog: SettingsDialogState,
        settings: SettingsViewModel,
        updateCheck: UpdateCheckController,
        toolsUpdate: ToolsUpdateController,
        convertJobStore: ConvertJobStore
    ) {
        _navigation = State(initialValue: navigation)
        self.settingsDialog = settingsDialog
        _settings = State(initialValue: settings)
        _updateCheck = State(initialValue: updateCheck)
        _toolsUpdate = State(initialValue: toolsUpdate)
        _convertJobStore = State(initialValue: convertJobStore)
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topTabBar
                ZStack {
                    if !settings.glassEnabled {
                        contentBackdrop
                    }
                    detailContent
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
            .background {
                if settings.glassEnabled {
                    // バーと本体を別々のガラス面にすると継ぎ目に縁線が出るため、1枚のガラス面で敷き通す。
                    ZStack {
                        if wallpaperURL != nil {
                            backgroundImage.opacity(0.25)
                        }
                        ConfigurableGlassBackground(
                            configuration: settings.glassConfiguration,
                            shape: Rectangle()
                        )
                    }
                    .allowsHitTesting(false)
                    .ignoresSafeArea(edges: .top)
                }
            }
            // Why not 背景タップで遮るだけにするか: ポインタ以外にキーボードフォーカスが背後へ届くため。
            .disabled(settingsDialog.isPresented)
            if settingsDialog.isPresented {
                settingsDialogOverlay
            }
        }
        .background {
            MainWindowGlassConfigurator(
                glassEnabled: settings.glassEnabled,
                fallbackBackgroundColor: NSColor(backgroundColor)
            )
        }
        .ignoresSafeArea(edges: [.top])
        .environment(\.liquidGlassConfiguration, settings.glassConfiguration)
        .environment(\.locale, settings.effectiveLocale)
        .preferredColorScheme(appearanceScheme)
        .environment(\.sizeCategory, AppTheme.sizeCategory(for: settings.fontSize))
        .environment(\.appFontScale, AppTheme.fontScale(for: settings.fontSize))
        .onAppear {
            syncConversionRunning()
            if agreementStore.isAgreed {
                updateCheck.refreshAvailability()
                toolsUpdate.refreshAvailability()
            } else {
                showUsageConsent = true
            }
        }
        .onChange(of: convertJobStore.isRunning) {
            syncConversionRunning()
        }
        .sheet(isPresented: $showUsageConsent) {
            ConsentView(
                language: settings.language,
                requiresAgreement: true,
                onAgree: {
                    try? agreementStore.agree()
                    showUsageConsent = false
                    updateCheck.refreshAvailability()
                    toolsUpdate.refreshAvailability()
                },
                onClose: {}
            )
        }
        .onReceive(
            DistributedNotificationCenter.default().publisher(
                for: Notification.Name("AppleInterfaceThemeChangedNotification")
            )
        ) { _ in
            settings.refreshAutoBackgroundColor()
        }
        .alert(
            Text(L10n.string(.aLatest, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: $updateCheck.latestDialog
        ) {
            Button {
            } label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(L10n.string(.aLatestMsg, language: settings.language))
                .font(AppTheme.font(.body, scale: fontScale))
        }
        .alert(
            Text(L10n.string(.aCheckFailed, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { updateCheck.errorDialog != nil },
                set: { if !$0 { updateCheck.errorDialog = nil } }
            )
        ) {
            Button {
            } label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(updateCheck.errorDialog ?? "")
                .font(AppTheme.font(.body, scale: fontScale))
        }
        .alert(
            Text(L10n.string(.aRestartFailed, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { updateCheck.restartErrorDialog != nil },
                set: { if !$0 { updateCheck.restartErrorDialog = nil } }
            )
        ) {
            Button {
            } label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(updateCheck.restartErrorDialog ?? "")
                .font(AppTheme.font(.body, scale: fontScale))
        }
        .alert(
            Text(L10n.string(.navInstallFailed, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { toolsUpdate.errorDialog != nil },
                set: { if !$0 { toolsUpdate.errorDialog = nil } }
            )
        ) {
            Button {
            } label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(toolsUpdate.errorDialog ?? "")
                .font(AppTheme.font(.body, scale: fontScale))
        }
    }

    /// 設定の外観モードを配色に反映する。自動はシステム設定を読み取って解決する。
    private var appearanceScheme: ColorScheme {
        switch settings.appearance {
        case AppearanceMode.light.rawValue: return .light
        case AppearanceMode.dark.rawValue: return .dark
        default: return systemScheme
        }
    }

    private var systemScheme: ColorScheme {
        SettingsViewModel.systemIsDark() ? .dark : .light
    }

    private var fontScale: CGFloat {
        AppTheme.fontScale(for: settings.fontSize)
    }

    /// キャンセル完了待ちを含め、変換タスクが生きている間は配置・再起動を禁止する。
    private func syncConversionRunning() {
        let isRunning = convertJobStore.isRunning
        updateCheck.isConversionRunning = isRunning
        toolsUpdate.isConversionRunning = isRunning
    }

    /// 実行中メニューの右端に表示する汎用ラベル。
    private var convertProgressLabel: String {
        L10n.string(.navRunning, language: settings.language)
    }

    /// 実行中のタブはアイコンをローディング表示に切り替える。
    private func isItemRunning(_ item: MainTab) -> Bool {
        switch item {
        case .convert: return convertJobStore.isRunning
        }
    }

    private var backgroundColor: Color {
        parseHex(settings.effectiveWallpaperBackgroundColorHex) ?? .white
    }

    /// 表示対象の壁紙URL。「背景無し」選択時はnil。
    private var wallpaperURL: URL? {
        settings.wallpaperFileURL()
    }

    /// 直近の切替から、フェードと裏面解放が静まるまでの期間内かどうか。
    /// 期間内の追加切替はフェードを打ち切り即時切替にする。
    private var isWallpaperFadeSuppressed: Bool {
        lastWallpaperChangeDate.addingTimeInterval(wallpaperCrossfadeSeconds * 2) > Date.now
    }

    @ViewBuilder
    private var backgroundImage: some View {
        ZStack {
            // 直前の壁紙。不透明のまま背面に置き、新壁紙をその上へフェードインさせる。
            // 旧画像だけをフェードアウトさせると中間点で新旧が半透明になり、
            // 背景色が透けて一瞬濁って見えるため、不透明の裏面で隙間を埋める。
            if let outgoing = outgoingWallpaper {
                wallpaperLayer(outgoing.image)
                    .opacity(settings.wallpaperOpacity)
                    .transition(.opacity)
                    .task(id: outgoing.url) {
                        // フェード完了後に背面レイヤを解放する。解放もフェードさせることで、
                        // 不透明度が1未満のときに透明度が一度跳ねるのを防ぐ。
                        do {
                            try await Task.sleep(for: .milliseconds(Int(wallpaperCrossfadeSeconds * 1000)))
                        } catch {
                            // 解放待ちの間に次の切り替えが始まった場合は何もしない。
                            return
                        }
                        withAnimation(.easeInOut(duration: wallpaperCrossfadeSeconds)) {
                            outgoingWallpaper = nil
                        }
                    }
            }
            if let url = wallpaperURL, let image = NSImage(contentsOf: url) {
                wallpaperLayer(image)
                    .opacity(settings.wallpaperOpacity)
                    .id(url)
                    .transition(.opacity)
            }
        }
        .animation(
            isWallpaperFadeSuppressed ? nil : .easeInOut(duration: wallpaperCrossfadeSeconds), value: wallpaperURL
        )
        .onChange(of: wallpaperURL) { oldURL, newURL in
            guard let oldURL, let newURL, oldURL != newURL else { return }
            let changeDate = Date.now
            defer { lastWallpaperChangeDate = changeDate }
            // フェード中の追加切替では裏面を張り替えない。
            // 裏面と進行中のフェードアウト残骸の内容が食い違い画像がガタつくため。
            // .animation 側がこの時刻でフェードを無効化し、即時切替になる。
            guard !isWallpaperFadeSuppressed else { return }
            // 「背景無し」への切り替えは新壁紙が無いため背面レイヤを張らず、
            // 旧壁紙のフェードアウトでそのまま背景色へ戻す。
            guard let outgoingImage = NSImage(contentsOf: oldURL) else { return }
            outgoingWallpaper = OutgoingWallpaper(url: oldURL, image: outgoingImage)
        }
    }

    /// 壁紙1枚のレイヤ。縦にピッタリ合わせ、アスペクト比は維持する。
    private func wallpaperLayer(_ image: NSImage) -> some View {
        GeometryReader { geometry in
            let aspect = image.size.width / max(image.size.height, 1)
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(
                    width: geometry.size.height * aspect,
                    height: geometry.size.height
                )
                .clipped()
                .position(
                    x: geometry.frame(in: .local).midX,
                    y: geometry.frame(in: .local).midY
                )
        }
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
}

extension RootView {
    /// 上段タブへ渡す表示内容。実行中のタブは不確定バーと実行中ラベルを持つ。
    private var headerTabItems: [HeaderTabTrack.Item] {
        MainTab.allCases.map { item in
            let running = isItemRunning(item)
            return HeaderTabTrack.Item(
                id: item,
                title: item.title(language: settings.language),
                systemImage: item.systemImage,
                isRunning: running,
                progressText: running ? convertProgressLabel : nil
            )
        }
    }

    /// ガラス無効時のメインコンテンツの背面（従来のベタ塗り背景と壁紙）。
    private var contentBackdrop: some View {
        ZStack {
            backgroundColor
            backgroundImage
        }
    }

    /// 最上段バー。信号ボタンの右にタブと開発バッジを並べ、右端に更新ピルと設定／Aboutをまとめる。
    private var topTabBar: some View {
        HStack(spacing: 4) {
            // 赤黄緑のトラフィックライト領域を空け、タブを同じ行に並べる（外側paddingと合わせ84pt）。
            Color.clear.frame(width: 72, height: 1)
            HeaderTabTrack(
                selection: Binding(
                    get: { navigation.selection },
                    set: { navigation.selection = $0 }
                ),
                items: headerTabItems,
                glassEnabled: settings.glassEnabled,
                fontScale: fontScale
            )
            #if DEBUG
            DevelopmentBadge(language: settings.language, fontScale: fontScale)
                .allowsHitTesting(false)
                .padding(.leading, 8)
            #endif
            // Why not ウィンドウ背景ドラッグに任せないか: 背景ドラッグがボタンの mouseDown を奪うため、
            // ボタンの無い余白だけを AppKit のドラッグ領域にしてウィンドウを移動できるようにする。
            WindowDragRepresentable()
                .frame(maxWidth: .infinity, maxHeight: 24)
            UpdateCardsToolbar(
                updateCheck: updateCheck,
                toolsUpdate: toolsUpdate,
                language: settings.language,
                fontScale: fontScale,
                colorScheme: appearanceScheme,
                toolsInstallEnabled: !convertJobStore.isRunning
            )
            // ネイティブ .toolbar に入れると標準のツールバー枠に吸収されるため、コンテンツ側の HStack に置く。
            HStack(spacing: 10) {
                tabBarIconButton(
                    systemImage: "gearshape", help: L10n.string(.navSettings, language: settings.language)
                ) { settingsDialog.open(.basic) }
                tabBarIconButton(
                    systemImage: "info.circle", help: L10n.string(.navAbout, language: settings.language)
                ) { settingsDialog.open(.about) }
            }
        }
        .frame(height: 36)
        .padding(.horizontal, 12)
        .background {
            if settings.glassEnabled {
                // 背面の共通ガラス面（VStackのbackground）をそのまま透かす。
                Color.clear
            } else {
                backgroundColor
            }
        }
        .overlay(alignment: .bottom) {
            if !settings.glassEnabled {
                Divider()
            }
        }
    }

    @ViewBuilder
    private func tabBarIconButton(
        systemImage: String, help: String, action: @escaping () -> Void
    ) -> some View {
        if settings.glassEnabled {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.system(size: 13, weight: .medium))
            }
            .buttonStyle(.glass)
            .help(help)
        } else {
            Button(action: action) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 28, height: 24)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .help(help)
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch navigation.selection {
        case .convert:
            ConvertView(
                jobStore: convertJobStore,
                toolsReady: !toolsUpdate.isInstalling && !toolsUpdate.isChecking
            )
        }
    }

    /// 設定ダイアログのオーバーレイ表示。
    /// シートはモーダルでダイアログ外を押しても閉じないため、背景のタップで閉じる形にする。
    private var settingsDialogOverlay: some View {
        ZStack {
            // Why not 濃いスクリムにしないか: ガラス越しに背面のコンテンツが見えなくなるため、透け感を残せる濃さにする。
            Color.black.opacity(0.25)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    settingsDialog.close()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(L10n.string(.aClose, language: settings.language)))
                .accessibilityAddTraits(.isButton)
                .accessibilityAction {
                    settingsDialog.close()
                }

            SettingsDialogView(
                state: settingsDialog,
                settings: settings,
                controller: updateCheck
            )
            .environment(\.locale, settings.effectiveLocale)
            .preferredColorScheme(appearanceScheme)
            .environment(\.sizeCategory, AppTheme.sizeCategory(for: settings.fontSize))
            .environment(\.appFontScale, AppTheme.fontScale(for: settings.fontSize))
            // Why not シート用修飾子にしないか: このダイアログはウィンドウ内オーバーレイであり、
            // シート用のウィンドウ透明化を行うとメインウィンドウの背景・層が壊れるため。
            .liquidGlassOverlayCard(cornerRadius: 12, glassConfiguration: settings.glassConfiguration)
            .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
            .onExitCommand {
                settingsDialog.close()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity.combined(with: .scale(scale: 0.98)))
        // Why not onExitCommandだけにするか: フォーカス中のコントロールにEsckeyが奪われ、届かないため。
        // ローカルモニタで先に受けて閉じ、イベントは消費する。
        .onAppear {
            if let escapeKeyMonitor {
                NSEvent.removeMonitor(escapeKeyMonitor)
            }
            escapeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [settingsDialog] event in
                // Why not 無条件に閉じるか: 前面のシートやモーダルのEscを奪うとそちらが閉じなくなるため。
                guard event.keyCode == 53,
                      event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                      NSApp.modalWindow == nil,
                      NSApp.keyWindow?.attachedSheet == nil
                else { return event }
                settingsDialog.close()
                return nil
            }
        }
        .onDisappear {
            if let escapeKeyMonitor {
                NSEvent.removeMonitor(escapeKeyMonitor)
            }
            escapeKeyMonitor = nil
        }
    }
}

/// 上段タブ群。1つの帯（トラック）にまとめ、選択中のタブだけをアクセント色のピルで示す。
/// 非選択タブには常時の背景を付けず、ホバー時だけ薄い背景を出す。
/// タブごとに独立したガラス面や枠を与えると、設定アイコンなどと同じ「押せるボタン」に見えて
/// 切り替え可能な選択肢だと伝わらないため、面は帯全体で1枚だけにする。
struct HeaderTabTrack: View {
    struct Item: Identifiable, Equatable {
        let id: MainTab
        let title: String
        let systemImage: String
        let isRunning: Bool
        /// 実行中にラベル右へ出す補助ラベル。`nil` なら出さない。
        let progressText: String?
    }

    @Binding var selection: MainTab
    let items: [Item]
    let glassEnabled: Bool
    let fontScale: CGFloat

    @State private var hoveredID: MainTab?
    @Namespace private var selectedPill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items) { item in
                if items.count == 1 {
                    // Why not ボタンにするか: 切り替え先が1つしかないと押しても何も変わらず、死んだボタンになるため。
                    tabLabel(item, selected: true, hovering: false)
                } else {
                    tabButton(item)
                }
            }
        }
        .padding(2)
        .background { trackBackground }
        .animation(.snappy(duration: 0.2), value: selection)
    }

    @ViewBuilder
    private var trackBackground: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        if glassEnabled {
            Color.clear.glassEffect(.regular, in: shape)
        } else {
            shape.fill(Color(nsColor: .controlBackgroundColor))
        }
    }

    private func tabButton(_ item: Item) -> some View {
        let selected = selection == item.id
        let hovering = hoveredID == item.id
        return Button {
            selection = item.id
        } label: {
            tabLabel(item, selected: selected, hovering: hovering)
        }
        .buttonStyle(.plain)
        .onHover { isHovering in
            if isHovering {
                hoveredID = item.id
            } else if hoveredID == item.id {
                hoveredID = nil
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tabLabel(_ item: Item, selected: Bool, hovering: Bool) -> some View {
        let tint: Color = selected ? .white : .accentColor
        return HStack(spacing: 6) {
            if item.isRunning {
                TabLoadingIcon(tint: tint)
            } else {
                Image(systemName: item.systemImage)
            }
            Text(item.title)
                .font(AppTheme.font(.body, scale: fontScale))
            if let progressText = item.progressText {
                Text(progressText)
                    .font(AppTheme.font(.caption, scale: fontScale))
                    .foregroundStyle(tint)
            }
        }
        .fontWeight(selected ? .semibold : .regular)
        .foregroundStyle(selected ? Color.white : Color.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.accentColor)
                    .matchedGeometryEffect(id: "selectedTabPill", in: selectedPill)
            } else if hovering {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(0.08))
            }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if item.isRunning {
                    IndeterminateLinearBar(tint: tint)
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

/// クロスフェード中に背面へ残しておく直前の壁紙。
private struct OutgoingWallpaper {
    let url: URL
    let image: NSImage
}

/// 実行中タブ用のローディングアイコン。
private struct TabLoadingIcon: View {
    var tint: Color = .accentColor
    @State private var spinning = false

    var body: some View {
        Image(systemName: "arrow.triangle.2.circlepath")
            .foregroundStyle(tint)
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .animation(.linear(duration: 1).repeatForever(autoreverses: false), value: spinning)
            .onAppear { spinning = true }
    }
}

/// 不確定の細いリニアバー。
private struct IndeterminateLinearBar: View {
    var tint: Color = .accentColor
    @State private var move = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let barWidth = max(width * 0.35, 24)
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(tint.opacity(0.25))
                    .frame(height: 3)
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(tint)
                    .frame(width: barWidth, height: 3)
                    .offset(x: move ? width - barWidth : 0)
                    .animation(
                        .easeInOut(duration: 1).repeatForever(autoreverses: true),
                        value: move
                    )
                    .onAppear { move = true }
            }
        }
        .frame(height: 3)
    }
}

private extension MainTab {
    func title(language: String) -> String {
        switch self {
        case .convert: return L10n.string(.navConvert, language: language)
        }
    }

    var systemImage: String {
        switch self {
        case .convert: return "waveform"
        }
    }
}
