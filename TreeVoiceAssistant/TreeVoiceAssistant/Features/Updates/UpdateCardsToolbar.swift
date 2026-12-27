import AppKit
import SwiftUI

// swiftlint:disable file_length

/// ヘッダー下の右上に表示するアプリ本体・ツール更新の統合ステータスピル。
struct UpdateCardsToolbar: View { // swiftlint:disable:this type_body_length
    let updateCheck: UpdateCheckController
    let toolsUpdate: ToolsUpdateController
    let language: String
    let fontScale: CGFloat
    let colorScheme: ColorScheme
    var toolsInstallEnabled: Bool = true

    @Environment(\.liquidGlassConfiguration) private var glassConfiguration

    private var state: UpdateToolbarState {
        UpdateToolbarResolver.resolve(
            appCard: updateCheck.card,
            toolsCard: toolsUpdate.card,
            isChecking: updateCheck.isChecking || toolsUpdate.isChecking
        )
    }

    var body: some View {
        switch state {
        case .hidden:
            // Why not EmptyViewにするか: safeAreaInsetの高さが畳まれ、更新なしピルの消滅時に本文が上へ跳ねるため。
            noUpdateCard()
                .hidden()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        case .checking:
            checkingCard()
        case .available(let availability):
            availableCard(availability)
        case .appInstalling(let progress):
            installingAppCard(progress)
        case .toolsInstalling(let progress):
            installingToolsCard(progress)
        case .readyToRestart:
            restartReadyAppCard()
        case .appInstallFailed, .toolsInstallFailed:
            failedCard()
        case .noUpdate:
            noUpdateCard()
        }
    }

    private func availableCard(_ availability: UpdateAvailability) -> some View {
        toolbarPill(
            tint: .blue,
            opacity: GlassStyle.updateCardBlueTintOpacity,
            textColor: statusTextColor,
            showsFlowingBorder: true
        ) {
            HStack(spacing: 8) {
                statusIcon(availability.systemImage, color: .blue)
                statusText(t(availability.labelKey))
                actionButton(
                    title: availableActionTitle(availability),
                    tint: .blue,
                    foregroundColor: .blue,
                    enabled: canStart(UpdateToolbarResolver.plan(for: availability))
                ) {
                    start(UpdateToolbarResolver.plan(for: availability))
                }
                closeButton()
            }
        }
    }

    private func checkingCard() -> some View {
        toolbarPill(
            tint: .accentColor,
            opacity: GlassStyle.updateCardNoneTintOpacity,
            textColor: .primary,
            combineAccessibility: true
        ) {
            HStack(spacing: 8) {
                circularProgress(fraction: nil, tint: .primary)
                statusText(t(.navCheckingUpdates))
            }
        }
    }

    private func installingAppCard(_ progress: UpdateInstallProgress) -> some View {
        toolbarPill(
            tint: .blue,
            opacity: GlassStyle.updateCardBlueTintOpacity,
            textColor: statusTextColor,
            combineAccessibility: true
        ) {
            HStack(spacing: 8) {
                circularProgress(fraction: progress.fraction, tint: .blue)
                statusText(installingDetail(progress))
                if let fraction = progress.fraction {
                    percentLabel(fraction)
                }
            }
        }
    }

    private func installingToolsCard(_ progress: ToolsUpdateProgress) -> some View {
        toolbarPill(
            tint: .accentColor,
            opacity: GlassStyle.updateCardTintOpacity,
            textColor: accentTextColor,
            combineAccessibility: true
        ) {
            HStack(spacing: 8) {
                circularProgress(fraction: progress.fraction, tint: .accentColor)
                statusText(toolsInstallingText(progress))
                if let fraction = progress.fraction {
                    percentLabel(fraction)
                }
            }
        }
    }

    private func restartReadyAppCard() -> some View {
        toolbarPill(
            tint: .green,
            opacity: GlassStyle.updateCardGreenTintOpacity,
            textColor: statusTextColor
        ) {
            HStack(spacing: 8) {
                statusIcon("checkmark.circle.fill", color: .green)
                statusText(t(.navUpdateReady))
                actionButton(
                    title: updateCheck.isRestarting ? t(.aRestarting) : t(.navRestart),
                    tint: .green,
                    foregroundColor: .green,
                    enabled: !updateCheck.isRestarting && !updateCheck.isConversionRunning
                ) {
                    updateCheck.restart(language: language)
                }
                if !updateCheck.isRestarting {
                    closeButton()
                }
            }
        }
    }

    private func failedCard() -> some View {
        toolbarPill(
            tint: .red,
            opacity: GlassStyle.updateCardTintOpacity,
            textColor: accentTextColor
        ) {
            HStack(spacing: 8) {
                statusIcon("exclamationmark.triangle.fill", color: .red)
                statusText(t(.navInstallFailed))
                actionButton(
                    title: t(.navRetry),
                    tint: .red,
                    foregroundColor: .red,
                    enabled: canStart(UpdateToolbarResolver.retryPlan(
                        appCard: updateCheck.card,
                        toolsCard: toolsUpdate.card
                    ))
                ) {
                    start(UpdateToolbarResolver.retryPlan(
                        appCard: updateCheck.card,
                        toolsCard: toolsUpdate.card
                    ))
                }
                closeButton()
            }
        }
    }

    private func noUpdateCard() -> some View {
        toolbarPill(
            tint: .accentColor,
            opacity: GlassStyle.updateCardNoneTintOpacity,
            textColor: .primary
        ) {
            HStack(spacing: 8) {
                statusIcon("checkmark.circle.fill", color: .green)
                statusText(t(.navUpdateNone))
                closeButton()
            }
        }
    }

    /// 両方ある場合はツールの成功を待ってアプリを開始する。
    private func start(_ plan: UpdateInstallPlan) {
        guard canStart(plan) else { return }
        switch plan {
        case .none:
            return
        case .app(let info):
            updateCheck.startDownload(info, language: language)
        case .tools(let info):
            toolsUpdate.install(info)
        case .toolsThenApp(let appInfo, let toolsInfo):
            toolsUpdate.install(toolsInfo) { success in
                guard success else { return }
                updateCheck.startDownload(appInfo, language: language)
            }
        }
    }

    private func canStart(_ plan: UpdateInstallPlan) -> Bool {
        switch plan {
        case .none:
            return false
        case .app:
            return true
        case .tools, .toolsThenApp:
            return toolsInstallEnabled
        }
    }

    private func dismissNotification() {
        switch state {
        case .available:
            updateCheck.dismissCard()
            toolsUpdate.dismissCard()
        case .noUpdate:
            updateCheck.dismissCard()
        case .readyToRestart:
            // Why not 再起動待ちを閉じずに残すか: 完了ピルの閉じるボタンで消す操作がスクショのフローにあり、
            // 閉じても次回確認で更新ありとして再表示されるため。
            // Why not メッセージを残すか: About画面に準備完了の文言が残り、ボタンと不整合になるため。
            updateCheck.message = ""
            updateCheck.dismissCard()
        case .appInstallFailed:
            updateCheck.dismissCard()
            // Why not アプリ失敗だけを閉じるか: 統合カードの再実行対象に残るツール通知も同じ操作で閉じるため。
            switch toolsUpdate.card {
            case .available, .installFailed:
                toolsUpdate.dismissCard()
            default:
                break
            }
        case .toolsInstallFailed:
            toolsUpdate.dismissCard()
            // Why not ツール失敗だけを閉じるか: アプリの更新あり・更新なし通知が再表示されるため。
            switch updateCheck.card {
            case .noUpdate, .available:
                updateCheck.dismissCard()
            default:
                break
            }
        default:
            // 実行中は閉じず、進捗と操作を失わないようにする。
            return
        }
    }

    private func toolbarPill<Content: View>(
        tint: Color,
        opacity: Double,
        textColor: Color,
        showsFlowingBorder: Bool = false,
        combineAccessibility: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        content()
            .fixedSize(horizontal: true, vertical: true)
            .foregroundStyle(textColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .padding(.top, 4)
            .frame(minHeight: 36)
            .background {
                if glassConfiguration.glassEnabled {
                    Color.clear.glassEffect(.regular.tint(tint.opacity(opacity)), in: Capsule())
                } else {
                    Capsule().fill(.regularMaterial)
                }
            }
            // Why not 流光の黒い地まで置き換えるか: 更新ありの既存デザイン（ガラス地・青tint・文字色）を踏襲し、
            // 縁の光だけを追加するため。overlayなのでサイズも変わらない。
            .overlay {
                if showsFlowingBorder {
                    FlowingLightBackground(shape: Capsule(), borderOnly: true)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
            }
            // Why not 圧縮に任せるか: 本文と操作部を失わず、Rex風の固有サイズを保つため。
            .fixedSize(horizontal: true, vertical: true)
            .accessibilityElement(children: combineAccessibility ? .combine : .contain)
    }

    private func statusIcon(_ systemName: String, color: Color) -> some View {
        Image(systemName: systemName)
            .font(AppTheme.font(.caption, scale: fontScale).bold())
            .foregroundStyle(color)
            .frame(width: 22, height: 22)
            .background(color.opacity(0.18), in: Circle())
    }
    private func statusText(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.font(.body, scale: fontScale).bold())
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func actionButton(
        title: String,
        tint: Color,
        foregroundColor: Color? = nil,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        UpdateCardActionButton(
            title: title,
            tint: tint,
            foregroundColor: foregroundColor,
            enabled: enabled,
            fontScale: fontScale,
            action: action
        )
    }

    private func closeButton() -> some View {
        Button {
            dismissNotification()
        } label: {
            Image(systemName: "xmark")
                .font(AppTheme.font(.caption, scale: fontScale).bold())
                .foregroundStyle(Color.primary.opacity(0.65))
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.08), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(t(.aClose)))
    }
    private func circularProgress(fraction: Double?, tint: Color) -> some View {
        Group {
            if let fraction {
                ProgressView(value: fraction, total: 1)
                    .progressViewStyle(.circular)
            } else {
                ProgressView()
            }
        }
        .tint(tint)
        .frame(width: 22, height: 22)
    }

    private func percentLabel(_ fraction: Double) -> Text {
        Text(fraction, format: .percent.precision(.fractionLength(0)))
            .font(AppTheme.font(.body, scale: fontScale))
            .monospacedDigit()
            .foregroundStyle(.secondary)
    }
    private func availableActionTitle(_ availability: UpdateAvailability) -> String {
        switch availability {
        case .tools, .appAndTools:
            return t(.aInstall)
        case .app:
            return t(.navDownload)
        }
    }

    private func installingDetail(_ progress: UpdateInstallProgress) -> String {
        switch progress.phase {
        case .downloading:
            return t(.navDownloading)
        case .verifying:
            return t(.navVerifying)
        case .extracting:
            return t(.navExtracting)
        case .installing:
            return t(.navPreparingUpdate)
        }
    }
    private func toolsInstallingText(_ progress: ToolsUpdateProgress) -> String {
        let key: LocalizedStringResource
        switch progress.phase {
        case .downloading:
            key = .navDownloading
        case .verifying:
            key = .navVerifying
        case .extracting:
            key = .navExtracting
        case .installing:
            key = .navPreparingUpdate
        }
        guard !progress.label.isEmpty else { return t(key) }
        return "\(t(key)) \(progress.label)"
    }
    private func t(_ key: LocalizedStringResource) -> String {
        L10n.string(key, language: language)
    }
    private var statusTextColor: Color {
        colorScheme == .dark ? .white : Color.black.opacity(0.8)
    }
    private var accentTextColor: Color {
        colorScheme == .dark ? .white : Color(nsColor: .textColor)
    }
}

private struct UpdateCardActionButton: View {
    let title: String
    let tint: Color
    let foregroundColor: Color?
    let enabled: Bool
    let fontScale: CGFloat
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button {
            action()
        } label: {
            Text(title)
                .font(AppTheme.font(.body, scale: fontScale).bold())
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(foregroundColor ?? tint)
                .background(tint.opacity(0.28), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.5)
        .onHover { hovering in
            isHovering = hovering
            updateCursor()
        }
        .onChange(of: enabled) { _, _ in
            updateCursor()
        }
        .onDisappear {
            NSCursor.arrow.set()
        }
    }

    private func updateCursor() {
        if isHovering && enabled {
            NSCursor.pointingHand.set()
        } else {
            NSCursor.arrow.set()
        }
    }
}
