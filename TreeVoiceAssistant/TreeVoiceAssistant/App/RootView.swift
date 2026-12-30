import AppKit
import Combine
import SwiftUI

// swiftlint:disable file_length

/// 背景画像切替のクロスフェード時間（秒）。
private let wallpaperCrossfadeSeconds: Double = 0.5

/// 最上段タブ＋コンテンツ。設定とAboutは独立ウィンドウで開く。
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
            #if DEBUG
            // 開発ビルドと配布版を見分けられるようにバッジを表示する。
            // 最上段バーに置くとタブのラベルが省略されるため、画面下部に浮かせる。
            // 下部のコンテンツと重ならないよう、その上に少しずらす。
            DevelopmentBadge(language: settings.language)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(.trailing, 16)
                .padding(.bottom, 60)
                .allowsHitTesting(false)
            #endif
        }
        .background {
            ConfigurableWindowGlassConfigurator(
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
        // 設定ウィンドウ表示中は同じアラートを設定ウィンドウ側で出すため、こちらは抑止する。
        .alert(
            Text(L10n.string(.aLatest, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { !settingsDialog.isPresented && updateCheck.latestDialog },
                set: { updateCheck.latestDialog = $0 }
            )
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
                get: { !settingsDialog.isPresented && updateCheck.errorDialog != nil },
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
                get: { !settingsDialog.isPresented && updateCheck.restartErrorDialog != nil },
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
                get: { !settingsDialog.isPresented && toolsUpdate.errorDialog != nil },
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

    /// 背景色が明るいかどうか。ガラス無効時は外観モードと背景色の組み合わせで
    /// 選択ピルが埋もれないよう、実際の背景色の輝度でタブの色を決めるために使う。
    private var isLightBackground: Bool {
        guard let color = NSColor(backgroundColor).usingColorSpace(.sRGB) else { return false }
        let luminance = 0.299 * color.redComponent + 0.587 * color.greenComponent + 0.212 * color.blueComponent
        return luminance > 0.5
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

    /// 最上段バー。信号ボタンの右にタブを並べ、右端に更新ピルと設定／Aboutをまとめる。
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
                fontScale: fontScale,
                isLightBackground: isLightBackground
            )
            // Why not ウィンドウ背景ドラッグに任せないか: 背景ドラッグがボタンの mouseDown を奪うため、
            // ボタンの無い余白だけを AppKit のドラッグ領域にしてウィンドウを移動できるようにする。
            // Why not 理想幅のままに任せるか: ドラッグ領域が幅を取る前にタブが圧縮されて
            // ラベルが省略されるため、理想幅0・最低優先度にして最初に縮むようにする。
            WindowDragRepresentable()
                .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, maxHeight: 24)
                .layoutPriority(-1)
            UpdateCardsToolbar(
                updateCheck: updateCheck,
                toolsUpdate: toolsUpdate,
                language: settings.language,
                fontScale: fontScale,
                colorScheme: appearanceScheme,
                toolsInstallEnabled: !convertJobStore.isRunning
            )
            // ネイティブ .toolbar に入れると標準のツールバー枠に吸収されるため、コンテンツ側に置く。
            ToolbarIconGroup(
                glassEnabled: settings.glassEnabled,
                items: [
                    ToolbarIconGroup.Item(
                        systemImage: "gearshape",
                        help: L10n.string(.navSettings, language: settings.language)
                    ) {
                        settingsDialog.open(.basic)
                    },
                    ToolbarIconGroup.Item(
                        systemImage: "info.circle",
                        help: L10n.string(.navAbout, language: settings.language)
                    ) {
                        settingsDialog.open(.about)
                    }
                ]
            )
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
    private var detailContent: some View {
        switch navigation.selection {
        case .convert:
            ConvertView(
                jobStore: convertJobStore,
                toolsReady: !toolsUpdate.isInstalling && !toolsUpdate.isChecking
            )
        }
    }

}

/// 上段タブ群。アクティビティモニタのセグメントコントロールと同じく、
/// カプセル型の帯（トラック）にまとめ、選択中のタブだけを中立色のピルで示す。
/// 非選択タブには常時の背景を付けず、ホバー時だけ薄い背景を出す。
/// Why not アクセント色の塗りピルにするか: 標準のセグメントよりもボタンらしく見え、
/// 切り替え可能な選択肢だと伝わりにくいため。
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
    /// ガラス無効時に背面へ敷く背景色が明るいかどうか。ガラス有効時は外観モードで決める。
    var isLightBackground = false

    @State private var hoveredID: MainTab?
    @Namespace private var selectedPill
    @Environment(\.colorScheme) private var colorScheme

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
        .padding(3)
        .background { trackBackground }
        .animation(.snappy(duration: 0.2), value: selection)
    }

    @ViewBuilder
    private var trackBackground: some View {
        if glassEnabled {
            Color.clear.glassEffect(.regular, in: Capsule())
        } else {
            // Why not controlBackgroundColor か: ライトモードでは白くて白ピルが埋もれるため、
            // 標準セグメントと同じく薄いグレーでトラックを沈めてピルを浮かせる。
            Capsule().fill(Color.primary.opacity(0.08))
        }
    }

    /// ピルと文字色の明暗の基準。ガラス有効時は外観モード、無効時は実際の背景色の輝度。
    /// 背景色は外観モードと独立に選べるため、無効時は輝度で決めないと
    /// ダーク＋白背景のような組み合わせで選択中のタブが背景に埋もれる。
    private var isLightTrack: Bool {
        glassEnabled ? colorScheme != .dark : isLightBackground
    }

    /// 選択中ピルの中立色。暗いトラックでは明るいグレー、
    /// 明るいトラックでは白いピルとし、どちらも標準セグメントの見た目に合わせる。
    private var selectedPillFill: Color {
        isLightTrack ? Color.white.opacity(0.85) : Color.white.opacity(0.20)
    }

    /// 選択中タブの文字色。ピルの明暗に合わせて読める色にする。
    private var selectedTextColor: Color {
        glassEnabled ? Color.primary : (isLightTrack ? Color.black : Color.white)
    }

    /// 非選択タブの文字色。ガラス無効時は背景色の輝度に合わせる。
    private var unselectedTextColor: Color {
        glassEnabled ? Color.secondary : (isLightTrack ? Color.black.opacity(0.55) : Color.white.opacity(0.65))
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
        let tint: Color = selected ? selectedTextColor : .accentColor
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
        .foregroundStyle(selected ? selectedTextColor : unselectedTextColor)
        .padding(.horizontal, 18)
        .padding(.vertical, 5)
        .background {
            if selected {
                Capsule()
                    .fill(selectedPillFill)
                    .shadow(color: Color.black.opacity(0.18), radius: 2, y: 1)
                    .matchedGeometryEffect(id: "selectedTabPill", in: selectedPill)
            } else if hovering {
                Capsule()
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
        .contentShape(Capsule())
    }
}

/// タブバー右端のアイコンボタン群。アクティビティモニタのツールバーと同じく、
/// 複数のアイコンを1つのカプセル枠にくっつけて並べ、間に細い区切りを入れる。
/// Why not アイコンごとに独立したガラス面にするか: ばらばらのボタンに見え、
/// ツールバーの一群としてまとまりにくいため。
/// 面は群全体で1枚だけにし、個々のボタンはホバー・押下時だけ薄い背景を出す。
struct ToolbarIconGroup: View {
    struct Item {
        let systemImage: String
        let help: String
        let action: () -> Void
    }

    let glassEnabled: Bool
    let items: [Item]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { index in
                if index > 0 {
                    Rectangle()
                        .fill(Color.primary.opacity(0.14))
                        .frame(width: 1, height: 16)
                }
                ToolbarIconGroupButton(item: items[index])
            }
        }
        .padding(.horizontal, 3)
        .padding(.vertical, 3)
        .background { groupBackground }
    }

    @ViewBuilder
    private var groupBackground: some View {
        if glassEnabled {
            Color.clear.glassEffect(.regular, in: Capsule())
        } else {
            Capsule().fill(Color.primary.opacity(0.08))
        }
    }
}

/// 群内のアイコンボタン1つ。ホバーと押下でだけ薄い背景を出してフィードバックする。
private struct ToolbarIconGroupButton: View {
    let item: ToolbarIconGroup.Item

    @State private var hovering = false

    var body: some View {
        // .buttonStyle(.glass) では合成マウスイベントが効かないケースがあるため、
        // .plain + 群のガラス面の内側でクリック領域を確保する。
        Button(action: item.action) {
            Image(systemName: item.systemImage)
                .font(.system(size: 13, weight: .medium))
                .frame(width: 36, height: 28)
                .background {
                    if hovering {
                        Capsule().fill(Color.primary.opacity(0.08))
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(ToolbarIconGroupButtonStyle())
        .help(item.help)
        .accessibilityLabel(item.help)
        .onHover { hovering = $0 }
    }
}

/// 押下時だけ薄い背景を出すボタンスタイル。ホバー背景はラベル側で出す。
private struct ToolbarIconGroupButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    Capsule().fill(Color.primary.opacity(0.12))
                }
            }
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
