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

    var body: some View {
        Button(action: action) {
            if flowingLight {
                label
                    .background {
                        FlowingLightBackground(
                            shape: RoundedRectangle(
                                cornerRadius: GlassStyle.ctaCornerRadius, style: .continuous)
                        )
                    }
            } else {
                label
                    .glassEffect(
                        .regular.tint(Color.accentColor.opacity(GlassStyle.ctaTintOpacity)).interactive(),
                        in: RoundedRectangle(cornerRadius: GlassStyle.ctaCornerRadius)
                    )
            }
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.5 : 1)
    }

    private var label: some View {
        Text(title)
            .appFont(.headline)
            .fontWeight(flowingLight ? .semibold : nil)
            .foregroundStyle(flowingLight ? Color.white : Color.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
    }
}
