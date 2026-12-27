import AppKit
import SwiftUI

/// Liquid Glass の材質・ティントを設定から解決する共有ロジック。
/// タブバー・ツールバー・設定ダイアログの外枠で同じ値を使うため、ここに集約する。

/// ガラスの厚みプリセット。インデックスは settings.json の保存値と対応する。
nonisolated enum LiquidGlassStyle: Int, CaseIterable {
    case thin = 0
    case regular = 1
    case thick = 2
    case clear = 3

    var material: Glass {
        switch self {
        case .thin, .thick, .regular: return .regular
        case .clear: return .clear
        }
    }

    /// スタイルに応じたティント不透明度の補正値。
    var tintOffset: Double {
        switch self {
        case .clear: return -0.15
        case .thin: return -0.08
        case .regular: return 0.0
        case .thick: return 0.10
        }
    }
}

/// Liquid Glass 関連の設定値だけを切り出したスナップショット。
/// SwiftUI の environment 経由で配ることで、Observable オブジェクトの直接参照なしに反応的に更新できる。
nonisolated struct LiquidGlassConfiguration: Equatable, Sendable {
    static let defaultTintOpacity = 0.14
    static let defaultLightTintOpacity = 0.12
    static let maxTintOpacity = 0.6
    static let `default` = LiquidGlassConfiguration()

    var glassEnabled: Bool
    var glassStyleIndex: Int
    var glassTintOpacity: Double
    var glassUseSeparateDarkTint: Bool
    var glassLightTintOpacity: Double

    init(
        glassEnabled: Bool = true,
        glassStyleIndex: Int = 1,
        glassTintOpacity: Double = defaultTintOpacity,
        glassUseSeparateDarkTint: Bool = false,
        glassLightTintOpacity: Double = defaultLightTintOpacity
    ) {
        self.glassEnabled = glassEnabled
        self.glassStyleIndex = Self.sanitizeStyleIndex(glassStyleIndex)
        self.glassTintOpacity = Self.sanitizeTintOpacity(glassTintOpacity, fallback: Self.defaultTintOpacity)
        self.glassUseSeparateDarkTint = glassUseSeparateDarkTint
        self.glassLightTintOpacity = Self.sanitizeTintOpacity(
            glassLightTintOpacity, fallback: Self.defaultLightTintOpacity)
    }

    init(settings: ScreenSettings) {
        self.init(
            glassEnabled: settings.glassEnabled,
            glassStyleIndex: settings.glassStyleIndex,
            glassTintOpacity: settings.glassTintOpacity,
            glassUseSeparateDarkTint: settings.glassUseSeparateDarkTint,
            glassLightTintOpacity: settings.glassLightTintOpacity
        )
    }

    static func sanitizeStyleIndex(_ value: Int) -> Int {
        (0...3).contains(value) ? value : 1
    }

    static func sanitizeTintOpacity(_ value: Double, fallback: Double) -> Double {
        guard value.isFinite else { return fallback }
        return min(max(value, 0.0), maxTintOpacity)
    }
}

/// 設定値から実際に使うガラスのティント色と材質を解決する。
enum LiquidGlassStyleResolver {
    /// 外観と厚みプリセットに応じたティント不透明度。
    static func tintOpacity(settings: LiquidGlassConfiguration, colorScheme: ColorScheme) -> Double {
        let base = settings.glassUseSeparateDarkTint
            ? (colorScheme == .dark ? settings.glassTintOpacity : settings.glassLightTintOpacity)
            : settings.glassTintOpacity
        let style = LiquidGlassStyle(rawValue: settings.glassStyleIndex) ?? .regular
        return min(max(base + style.tintOffset, 0.0), LiquidGlassConfiguration.maxTintOpacity)
    }

    static func tintColor(settings: LiquidGlassConfiguration, colorScheme: ColorScheme) -> Color {
        Color.black.opacity(tintOpacity(settings: settings, colorScheme: colorScheme))
    }

    static func glass(settings: LiquidGlassConfiguration, colorScheme: ColorScheme) -> Glass {
        let style = LiquidGlassStyle(rawValue: settings.glassStyleIndex) ?? .regular
        return style.material.tint(tintColor(settings: settings, colorScheme: colorScheme))
    }
}

private struct LiquidGlassConfigurationKey: EnvironmentKey {
    static let defaultValue = LiquidGlassConfiguration.default
}

extension EnvironmentValues {
    /// アプリ全体の Liquid Glass 設定。`glassEnabled == false` のときは Material 等の非ガラス表現へ切り替える。
    var liquidGlassConfiguration: LiquidGlassConfiguration {
        get { self[LiquidGlassConfigurationKey.self] }
        set { self[LiquidGlassConfigurationKey.self] = newValue }
    }
}

/// 設定に従った Liquid Glass の背景。無効時は Material に落とす。
struct ConfigurableGlassBackground<S: Shape>: View {
    let configuration: LiquidGlassConfiguration
    let shape: S

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if configuration.glassEnabled {
            Color.clear.glassEffect(
                LiquidGlassStyleResolver.glass(settings: configuration, colorScheme: colorScheme),
                in: shape
            )
        } else {
            shape.fill(.ultraThinMaterial)
        }
    }
}

/// タブの背景。OS標準のLiquid Glassまたは従来の塗りを適用する。
/// タブが隣接して1つに結合しないよう、GlassEffectContainer でまとめず1枚ずつ独立したガラス面にする。
struct TabChipGlassModifier: ViewModifier {
    var isActive: Bool
    var nativeGlass: Bool

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        if nativeGlass {
            let glass = isActive
                ? Glass.regular.tint(Color.accentColor.opacity(0.25)).interactive()
                : Glass.regular.interactive()
            content.glassEffect(glass, in: shape)
        } else {
            content.background {
                shape.fill(isActive ? Color.accentColor : Color(nsColor: .controlBackgroundColor))
            }
        }
    }
}

extension View {
    /// ガラス有効時は OS 標準の `.glass` ボタンスタイルを適用する（OS標準部品との二重ガラスを許容する）。
    @ViewBuilder
    func nativeGlassButtonStyle(enabled: Bool) -> some View {
        if enabled {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.automatic)
        }
    }
}

/// テキスト入力欄の既定の不透明背景を消し、ガラス上で馴染む薄い塗りに切り替える。
struct GlassTextInputSurfaceModifier: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content
                .scrollContentBackground(.hidden)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
        } else {
            content
        }
    }
}

extension View {
    func glassTextInputSurface(enabled: Bool) -> some View {
        modifier(GlassTextInputSurfaceModifier(enabled: enabled))
    }
}

/// メインウィンドウの背景を、Liquid Glass が背後のデスクトップ壁紙を屈折できる状態へ切り替える。
/// 無効時は不透明なウィンドウと従来の背景色へ戻す。
struct MainWindowGlassConfigurator: NSViewRepresentable {
    let glassEnabled: Bool
    let fallbackBackgroundColor: NSColor

    func makeNSView(context: Context) -> NSView {
        MainWindowGlassProbeView(glassEnabled: glassEnabled, fallbackBackgroundColor: fallbackBackgroundColor)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let probe = nsView as? MainWindowGlassProbeView else { return }
        probe.glassEnabled = glassEnabled
        probe.fallbackBackgroundColor = fallbackBackgroundColor
        probe.configureWindow()
    }
}

private final class MainWindowGlassProbeView: NSView {
    var glassEnabled: Bool
    var fallbackBackgroundColor: NSColor

    init(glassEnabled: Bool, fallbackBackgroundColor: NSColor) {
        self.glassEnabled = glassEnabled
        self.fallbackBackgroundColor = fallbackBackgroundColor
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWindow()
        // Why not 一度だけにするか: SwiftUI 側のウィンドウ初期化で背景設定が上書きされるタイミングがあるため。
        for delay in [0.05, 0.4, 1.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.configureWindow()
            }
        }
    }

    func configureWindow() {
        guard let window, !window.isSheet, !(window is NSPanel) else { return }
        // ガラスの有無にかかわらずタイトルバーを統合し、単一のカスタムバーに揃える。
        if !window.styleMask.contains(.fullSizeContentView) {
            window.styleMask.insert(.fullSizeContentView)
        }
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // カスタムバー上にAppKit標準のタイトルバー区切り線（黒い細線）を出さないようにする。
        window.titlebarSeparatorStyle = .none
        window.isOpaque = !glassEnabled
        window.backgroundColor = glassEnabled ? .clear : fallbackBackgroundColor
        window.contentView?.wantsLayer = true
        window.contentView?.layer?.backgroundColor =
            (glassEnabled ? NSColor.clear : fallbackBackgroundColor).cgColor
        window.contentView?.superview?.wantsLayer = true
        window.contentView?.superview?.layer?.backgroundColor =
            (glassEnabled ? NSColor.clear : fallbackBackgroundColor).cgColor
        // Why not true にしないか: 背景ドラッグが SwiftUI ボタンの mouseDown を奪ってクリックを無効化するため。
        window.isMovableByWindowBackground = false
    }

    // プローブビュー自身がウィンドウのマウスイベントを吸収しないようにする。
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// 上段バーのボタンが無い余白をウィンドウのドラッグ領域にする表現。
/// ボタン類の上には置かず、このビューの上で押した場合だけウィンドウを移動する。
struct WindowDragRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> WindowDragView { WindowDragView() }

    func updateNSView(_ nsView: WindowDragView, context: Context) {}
}

/// 押下イベントをそのままウィンドウ移動へ渡すビュー。
final class WindowDragView: NSView {
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}
