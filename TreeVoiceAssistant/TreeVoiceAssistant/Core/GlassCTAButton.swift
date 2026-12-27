import SwiftUI

/// 実行・アップデート確認で共用するCTAボタン。
/// 横幅いっぱいにし、素通しのLiquid Glassでグラス感を出す。
/// flowingLight を有効にしたボタンだけ流光デザイン（黒地に虹色の縁が巡る）にする。
/// 対象は原則1つに絞るため、既定は無効で変換実行ボタンなど呼び出し側が明示する。
struct GlassCTAButton: View {
    var title: String
    var disabled: Bool = false
    /// 流光デザインにするか。黒い地に虹色の縁が巡り、文字は白になる。
    var flowingLight: Bool = false
    var action: () -> Void

    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    var body: some View {
        Button(action: action) {
            if glassConfiguration.glassEnabled {
                glassLabel
            } else {
                legacyLabel
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }

    /// ガラス有効時: 黒い塗りを使わず、ガラス面の上に縁の流光だけを重ねる。
    private var glassLabel: some View {
        let shape = RoundedRectangle(cornerRadius: GlassStyle.ctaCornerRadius, style: .continuous)
        return label
            .foregroundStyle(Color.primary)
            .glassEffect(
                .regular.tint(Color.accentColor.opacity(flowingLight ? 0.35 : 0.14)).interactive(),
                in: shape
            )
            .overlay {
                if flowingLight {
                    FlowingLightBackground(shape: shape, borderOnly: true)
                        .allowsHitTesting(false)
                }
            }
    }

    /// ガラス無効時の従来表現。
    private var legacyLabel: some View {
        Group {
            if flowingLight {
                label
                    .foregroundStyle(Color.white)
                    .background {
                        FlowingLightBackground(
                            shape: RoundedRectangle(
                                cornerRadius: GlassStyle.ctaCornerRadius, style: .continuous)
                        )
                    }
            } else {
                // ガラス無効時は Liquid Glass を使わず、Material にテーマカラーの tint を重ねる。
                let shape = RoundedRectangle(cornerRadius: GlassStyle.ctaCornerRadius, style: .continuous)
                label
                    .foregroundStyle(Color.primary)
                    .background {
                        ZStack {
                            shape.fill(.ultraThinMaterial)
                            shape.fill(Color.accentColor.opacity(GlassStyle.ctaTintOpacity))
                        }
                    }
            }
        }
    }

    private var label: some View {
        Text(title)
            .appFont(.headline)
            .fontWeight(flowingLight ? .semibold : nil)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
    }
}
