import AppKit
import SwiftUI

/// 設定ウィンドウ。Esc キーで閉じられるようにする。
/// Why not 標準の NSWindow をそのまま使うか: 通常のウィンドウは Esc で閉じないため、
/// `cancelOperation(_:)`（Esc で応答チェーンへ送られる）を上書きする。
final class SettingsWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(nil)
    }
}

/// 設定ウィンドウを単一インスタンスで管理する。
/// Why not 2つ目の WindowGroup にするか: 開くたびに新規ウィンドウが作られ、
/// 既存ウィンドウの前面化や Esc でのクローズを AppKit 側へ回す点で有利が無いため。
/// Why not メインアクター隔離を外すか: 生成・破棄・前面化はすべてメインスレッドで行うため。
@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private var window: SettingsWindow?
    private weak var state: SettingsDialogState?
    private var titleProvider: (() -> String)?
    private var contentProvider: (() -> AnyView)?
    /// フォーカス中のコントロールが Esc を消費しても閉じられるようにするローカルモニタ。
    private var escapeKeyMonitor: Any?

    func bind(
        state: SettingsDialogState,
        title: @escaping () -> String = { "" },
        content: @escaping () -> AnyView
    ) {
        self.state = state
        titleProvider = title
        contentProvider = content
        state.openWindow = { [weak self] section in
            self?.open(section)
        }
        state.closeWindow = { [weak self] in
            self?.close()
        }
    }

    func open(_ section: SettingsDialogSection) {
        state?.section = section
        // すでに開いていればアクティブにするだけ。最小化中は復元してから前面へ出す。
        if let existing = window {
            existing.deminiaturize(nil)
            existing.makeKeyAndOrderFront(nil)
            state?.isPresented = true
            return
        }
        guard let content = contentProvider else { return }
        let hosting = NSHostingController(rootView: content())
        // ツールバー(36)＋設定(540)の高さ。タイトルバー領域までコンテンツを広げて
        // 信号ボタンとツールバーを同じ行に置くため、フレームサイズとして扱う。
        let targetFrameSize = NSSize(width: 760, height: 576)
        // Why not 生成後に styleMask を変えるか: コンテンツ設定後の styleMask 変更は
        // 制約の再評価を招き、表示直後のレイアウトを不安定にするため、生成時に指定する。
        let window = SettingsWindow(
            contentRect: NSRect(origin: .zero, size: targetFrameSize),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = hosting
        window.title = titleProvider?() ?? ""
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        let contentSize = window.contentRect(
            forFrameRect: NSRect(origin: .zero, size: targetFrameSize)
        ).size
        window.setContentSize(contentSize)
        window.contentMinSize = contentSize
        window.isReleasedWhenClosed = false
        window.delegate = self
        // Why not 表示してから保持するか: 表示直後のレイアウト中にウィンドウが
        // 解放されないよう、先に保持してから前面へ出す。
        self.window = window
        installEscapeKeyMonitor(for: window)
        window.center()
        window.makeKeyAndOrderFront(nil)
        state?.isPresented = true
    }

    func close() {
        window?.performClose(nil)
    }

    private func installEscapeKeyMonitor(for window: NSWindow) {
        if let escapeKeyMonitor {
            NSEvent.removeMonitor(escapeKeyMonitor)
        }
        // Why not onExitCommand / cancelOperation だけにするか: フォーカス中の
        // コントロールに Esc が奪われる場合があるため、このウィンドウ宛てだけ先に受ける。
        escapeKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.window === window,
                  event.keyCode == 53,
                  event.modifierFlags.isDisjoint(with: [.command, .control, .option]),
                  NSApp.modalWindow == nil,
                  NSApp.keyWindow?.attachedSheet == nil
            else { return event }
            self?.close()
            return nil
        }
    }

    private func removeEscapeKeyMonitor() {
        if let escapeKeyMonitor {
            NSEvent.removeMonitor(escapeKeyMonitor)
        }
        escapeKeyMonitor = nil
    }

    func windowWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSWindow, window === closing else { return }
        window = nil
        removeEscapeKeyMonitor()
        // ウィンドウ操作で閉じた場合も状態を閉じる（再クローズの再入を避け直接代入する）。
        state?.isPresented = false
    }
}

/// 設定ウィンドウの中身。上段のドラッグ可能なツールバーと設定ダイアログで構成する。
struct SettingsWindowView: View {
    @Bindable var state: SettingsDialogState
    let settings: SettingsViewModel
    let controller: UpdateCheckController
    let toolsUpdate: ToolsUpdateController

    private var fontScale: CGFloat { AppTheme.fontScale(for: settings.fontSize) }
    private var appearanceScheme: ColorScheme {
        switch settings.appearance {
        case AppearanceMode.light.rawValue: return .light
        case AppearanceMode.dark.rawValue: return .dark
        default: return SettingsViewModel.systemIsDark() ? .dark : .light
        }
    }

    private var backgroundColor: NSColor {
        guard let hex = parseHex(settings.effectiveWallpaperBackgroundColorHex) else { return .white }
        return NSColor(hex)
    }

    var body: some View {
        SettingsDialogView(
            state: state,
            settings: settings,
            controller: controller,
            sidebarHeader: AnyView(toolbar)
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.locale, settings.effectiveLocale)
        .preferredColorScheme(appearanceScheme)
        .environment(\.sizeCategory, AppTheme.sizeCategory(for: settings.fontSize))
        .environment(\.appFontScale, fontScale)
        .environment(\.liquidGlassConfiguration, settings.glassConfiguration)
        .background {
            ConfigurableGlassBackground(
                configuration: settings.glassConfiguration,
                shape: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: .black.opacity(0.35), radius: 24, y: 8)
        .background {
            ConfigurableWindowGlassConfigurator(
                glassEnabled: settings.glassEnabled,
                fallbackBackgroundColor: backgroundColor
            )
        }
        // 信号ボタンとツールバーを同じ行に置くため、タイトルバー領域まで広げる。
        .ignoresSafeArea(.container, edges: .top)
        // 設定ウィンドウ前面のAbout操作でも更新関連のアラートが見えるよう、ここでも表示する。
        .alert(
            Text(L10n.string(.aLatest, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { controller.latestDialog },
                set: { controller.latestDialog = $0 }
            )
        ) {
            Button {} label: {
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
                get: { controller.errorDialog != nil },
                set: { if !$0 { controller.errorDialog = nil } }
            )
        ) {
            Button {} label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(controller.errorDialog ?? "")
                .font(AppTheme.font(.body, scale: fontScale))
        }
        .alert(
            Text(L10n.string(.aRestartFailed, language: settings.language))
                .font(AppTheme.font(.headline, scale: fontScale)),
            isPresented: Binding(
                get: { controller.restartErrorDialog != nil },
                set: { if !$0 { controller.restartErrorDialog = nil } }
            )
        ) {
            Button {} label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(controller.restartErrorDialog ?? "")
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
            Button {} label: {
                Text(L10n.string(.aOk, language: settings.language))
                    .font(AppTheme.font(.body, scale: fontScale))
            }
        } message: {
            Text(toolsUpdate.errorDialog ?? "")
                .font(AppTheme.font(.body, scale: fontScale))
        }
    }

    /// 左サイドバー上部に置くツールバー。
    /// 信号ボタンの右をドラッグ領域にし、ツールバー全体でウィンドウを移動できるようにする。
    private var toolbar: some View {
        SettingsWindowToolbar(title: L10n.string(.menuSettings, language: settings.language))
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

/// 設定ウィンドウの上段ツールバー。
struct SettingsWindowToolbar: View {
    let title: String
    /// Why not 常にドラッグ領域を出すか: ImageRenderer では NSViewRepresentable が
    /// 描画できないため、スナップショットでラベル配置を確認するときだけ外す。
    var showsDragArea = true

    var body: some View {
        HStack(spacing: 8) {
            // 赤黄緑のトラフィックライト領域を空ける（メインウィンドウと同じ余白）。
            Color.clear.frame(width: 72, height: 1)
            Image(systemName: "gearshape")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title)
                .appFont(.headline)
            if showsDragArea {
                WindowDragRepresentable()
                    .frame(maxWidth: .infinity, maxHeight: 28)
            } else {
                Spacer(minLength: 0)
            }
        }
        .frame(height: 36)
        .padding(.horizontal, 12)
    }
}
