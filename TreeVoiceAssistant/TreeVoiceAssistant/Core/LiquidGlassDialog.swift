import AppKit
import SwiftUI

private struct GlassDialogInnerCardKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// ガラス製ダイアログの内側かどうか。内側のカードはガラス上のガラスを避けて薄い塗りに切り替える。
    var isGlassDialogContent: Bool {
        get { self[GlassDialogInnerCardKey.self] }
        set { self[GlassDialogInnerCardKey.self] = newValue }
    }
}

/// ガラス枠の内側に置く非ガラスのカード背景。
/// Why not ガラスにしないか: ガラス上にガラスを重ねると屈折が二重になり、文字のコントラストと視認性が落ちるため。
func glassDialogInnerCardShape() -> RoundedRectangle {
    RoundedRectangle(cornerRadius: 12, style: .continuous)
}

extension View {
    func glassDialogInnerCard() -> some View {
        background {
            glassDialogInnerCardShape()
                .fill(Color.primary.opacity(0.04))
        }
        .overlay {
            glassDialogInnerCardShape()
                .strokeBorder(Color(nsColor: .separatorColor).opacity(0.35), lineWidth: 1)
        }
    }
}

/// macOS 26 未満のガラス下地（behindWindow ブレンドの Material）。
private struct GlassDialogFallbackBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.blendingMode = .behindWindow
        view.material = .hudWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// シートのウィンドウ自体を非不透明・透明背景にし、ガラスが背後のコンテンツを屈折できるようにする。
/// Why not 通常のシート設定だけにしないか: AppKit のシート専用バックドロップ層（alpha 0.9 前後の塗り）が残り、
/// 背景を透明にしてもグレー一色の板になるため。
private struct GlassSheetWindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        GlassSheetWindowProbeView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? GlassSheetWindowProbeView)?.configureWindow()
    }
}

private final class GlassSheetWindowProbeView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        configureWindow()
        // Why not 一度だけにするか: シート表示アニメーションの後に AppKit が層の状態を書き戻すため。
        for delay in [0.05, 0.4, 1.5] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                self?.configureWindow()
            }
        }
    }

    func configureWindow() {
        guard let window else { return }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        if let contentView = window.contentView {
            contentView.wantsLayer = true
            contentView.layer?.backgroundColor = NSColor.clear.cgColor
            if let superview = contentView.superview {
                superview.wantsLayer = true
                superview.layer?.backgroundColor = NSColor.clear.cgColor
            }
        }
        // contentLayer 本体は隠さず、シート用の全面マテリアル層だけを隠す。
        if let contentLayer = window.contentView?.layer, let rootLayer = contentLayer.superlayer {
            func hasStrongTint(_ layer: CALayer) -> Bool {
                if (layer.backgroundColor?.alpha ?? 0) > 0.5 { return true }
                return (layer.sublayers ?? []).contains { hasStrongTint($0) }
            }
            for sibling in rootLayer.sublayers ?? [] where sibling !== contentLayer {
                if sibling.bounds == contentLayer.bounds, hasStrongTint(sibling) {
                    sibling.isHidden = true
                }
            }
        }
    }
}

private struct LiquidGlassSheetModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tintOpacity: Double

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return
            content
            .background {
                if #available(macOS 26, *) {
                    // Why not 白や無色のティントにしないか: 明るい背景が透けたときに白文字が読めなくなるため。
                    Color.clear.glassEffect(
                        Glass.regular.tint(Color.black.opacity(tintOpacity)),
                        in: shape
                    )
                } else {
                    GlassDialogFallbackBackdrop()
                        .clipShape(shape)
                }
            }
            .presentationBackground(.clear)
            .background(GlassSheetWindowConfigurator())
    }
}

private struct LiquidGlassOverlayCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tintOpacity: Double
    var glassConfiguration: LiquidGlassConfiguration?

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        // Why not シート用のウィンドウプローブを併用しないか: ウィンドウ内オーバーレイでは
        // メインウィンドウ本体の層が透明化・非表示化されて画面全体が壊れるため。
        return
            content
            .background {
                if let glassConfiguration {
                    ConfigurableGlassBackground(configuration: glassConfiguration, shape: shape)
                } else {
                    Color.clear.glassEffect(
                        Glass.regular.tint(Color.black.opacity(tintOpacity)),
                        in: shape
                    )
                }
            }
            // Why not 背景だけを角丸にするか: 内側の直角な塗りが四隅からはみ出さないようにするため。
            .clipShape(shape)
    }
}

extension View {
    /// 独立した `.sheet` のシート全体を1枚の Liquid Glass にする。外周に余白を入れずダイアログ本体の最後に掛ける。
    func liquidGlassSheet(cornerRadius: CGFloat = 10, tintOpacity: Double = 0.15) -> some View {
        modifier(LiquidGlassSheetModifier(cornerRadius: cornerRadius, tintOpacity: tintOpacity))
    }

    /// メインウィンドウ内のオーバーレイカードを Liquid Glass にする外枠。ウィンドウ設定は一切変更しない。
    func liquidGlassOverlayCard(
        cornerRadius: CGFloat = 12,
        tintOpacity: Double = 0.15,
        glassConfiguration: LiquidGlassConfiguration? = nil
    ) -> some View {
        modifier(LiquidGlassOverlayCardModifier(
            cornerRadius: cornerRadius, tintOpacity: tintOpacity, glassConfiguration: glassConfiguration))
    }
}
