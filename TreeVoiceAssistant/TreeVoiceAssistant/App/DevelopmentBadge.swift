import SwiftUI

/// 開発ビルドと配布版を見分けられるようにするバッジ。
/// Debugではツールバー中央（ウィンドウボタンの右）に表示し、Releaseでは何も表示しない。
/// ツールバーには言語環境と文字サイズ設定が届かないため、値を渡して明示的に解決する。
struct DevelopmentBadge: View {
    let language: String
    let fontScale: CGFloat
    @ViewBuilder
    var body: some View {
        #if DEBUG
        Text(L10n.string(.開発モード, language: language))
            .font(AppTheme.font(.subheadline, scale: fontScale).bold())
            .foregroundStyle(Color.black.opacity(0.85))
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
            .background(Color.orange)
            .clipShape(Capsule())
        #endif
    }
}
