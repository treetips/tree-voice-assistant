import SwiftUI

/// Liquid Glassの濃さ・形状を一元管理する定義。
/// 透明度や屈折率を変えたい場合はここだけを変更すれば全画面に反映される。
/// カードの初期値は透明。青が必要な場所（フッター等）は呼び出し側でtintを上書きする。
enum GlassStyle {
    static let cardTintOpacity: Double = 0.0
    static let cardCornerRadius: CGFloat = 22
    static let footerTintOpacity: Double = 0.2
    static let footerCornerRadius: CGFloat = 22
    static let ctaTintOpacity: Double = 0.5
    static let ctaCornerRadius: CGFloat = 14
    /// ヘッダー更新カードの濃さ。更新ありは青、再起動待ちは緑で目立たせ、
    /// 更新なしは透明に近い目立たない色にする。
    static let updateCardTintOpacity: Double = 0.3
    static let updateCardBlueTintOpacity: Double = 0.35
    static let updateCardGreenTintOpacity: Double = 0.3
    static let updateCardNoneTintOpacity: Double = 0.05
}

/// 全画面共通のLiquid Glassカード。`GroupBox` の置き換え用。
/// 初期値は透明。場所ごとに `tint` で背景色を上書きできる。
struct GlassCard<Content: View, Label: View>: View {
    var tint: Color?
    @ViewBuilder var content: () -> Content
    @ViewBuilder var label: () -> Label

    @Environment(\.isGlassDialogContent) private var isGlassDialogContent
    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    init(tint: Color? = nil, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.tint = tint
        self.content = content
        self.label = label
    }

    var body: some View {
        // Apple HIGのBoxesに合わせ、タイトルはガラス枠の外・上に置く。
        VStack(alignment: .leading, spacing: 6) {
            label()
                .padding(.leading, 4)
            cardBody
        }
    }

    @ViewBuilder
    private var cardBody: some View {
        let inner = VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        if isGlassDialogContent {
            // Why not ガラスのままにしないか: ガラス製ダイアログの内側でガラスが二重になり、背景が濁るため。
            inner.glassDialogInnerCard()
        } else if glassConfiguration.glassEnabled {
            let shape = RoundedRectangle(cornerRadius: GlassStyle.cardCornerRadius, style: .continuous)
            inner
                .glassEffect(glass(), in: shape)
                .overlay {
                    shape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
                        .allowsHitTesting(false)
                }
        } else {
            // ガラス無効時は Liquid Glass を使わず、Material と任意の tint で従来の面を描く。
            let shape = RoundedRectangle(cornerRadius: GlassStyle.cardCornerRadius, style: .continuous)
            inner.background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    if let tint {
                        shape.fill(tint)
                    }
                }
            }
        }
    }

    private func glass() -> Glass {
        if let tint {
            return .regular.tint(tint).interactive()
        }
        if glassConfiguration.glassEnabled {
            // ガラス本文の上でも面と縁の光沢が分かるよう、ごく薄い白ティントを載せる。
            return .regular.tint(Color.white.opacity(0.07)).interactive()
        }
        return .regular.interactive()
    }
}
