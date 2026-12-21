import AVFoundation
import Foundation

/// 変換完了時の通知・サウンド再生。設定に従い、無効なら何もしない。
nonisolated struct CompletionNotifier: Sendable {
    let store: SettingsStore
    let notificationService: NotificationService
    let soundService: SoundService
    let maxParallel: Int
    let paths: AppPaths

    init(paths: AppPaths = AppPaths(), notificationService: NotificationService = NotificationService()) {
        self.store = SettingsStore(paths: paths)
        self.notificationService = notificationService
        self.soundService = SoundService()
        self.maxParallel = max(1, ProcessInfo.processInfo.processorCount)
        self.paths = paths
    }

    init(
        store: SettingsStore,
        notificationService: NotificationService = NotificationService(),
        soundService: SoundService? = nil
    ) {
        self.store = store
        self.notificationService = notificationService
        self.soundService = soundService ?? SoundService()
        self.maxParallel = max(1, ProcessInfo.processInfo.processorCount)
        self.paths = AppPaths()
    }

    /// 完了を通知する。再生すべきプレイヤーがあれば返す。
    /// 呼び出し側が保持・再生すること（保持しないと再生前に破棄される）。
    func finish(allSuccess: Bool, language: String) async -> AVAudioPlayer? {
        let settings: ScreenSettings
        do {
            settings = try store.load(maxParallel: maxParallel).settings
        } catch {
            return nil
        }
        if settings.showOsNotification {
            let body = L10n.string(allSuccess ? .notifySuccess : .notifyFailure, language: language)
            await notificationService.notify(body: body)
        }
        let legacyBase = paths.userSoundsURL
        let folder = SoundService.resolvedFolderURL(
            savedPath: allSuccess ? settings.successSoundFolderPath : settings.errorSoundFolderPath,
            selectedSound: allSuccess ? settings.successSound : settings.errorSound,
            legacyFolder: legacyBase.appendingPathComponent(allSuccess ? "success" : "error", isDirectory: true)
        )
        if settings.playSound,
           let option = soundService.resolvePlaybackOption(
               success: allSuccess,
               name: allSuccess ? settings.successSound : settings.errorSound,
               random: allSuccess ? settings.successSoundRandom : settings.errorSoundRandom,
               in: folder
           ),
           let player = soundService.makePlayer(for: option, in: folder) {
            return player
        }
        return nil
    }
}
