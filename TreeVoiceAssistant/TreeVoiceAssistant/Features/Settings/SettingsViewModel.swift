// swiftlint:disable file_length
import AppKit
import AVFoundation
import Foundation

/// 設定画面の状態と保存。`settings.json` への永続化・一覧取得を配線する。
@Observable
@MainActor
final class SettingsViewModel { // swiftlint:disable:this type_body_length
    var showOsNotification: Bool = false {
        didSet { scheduleSave() }
    }
    var playSound: Bool = false {
        didSet { scheduleSave() }
    }
    var successSound: String = "" {
        didSet { scheduleSave() }
    }
    var errorSound: String = "" {
        didSet { scheduleSave() }
    }
    /// 成功時サウンドをランダム再生するか (checkbox label: ランダム)。
    var successSoundRandom: Bool = false {
        didSet { scheduleSave() }
    }
    /// 失敗時サウンドをランダム再生するか (checkbox label: ランダム)。
    var errorSoundRandom: Bool = false {
        didSet { scheduleSave() }
    }
    /// 成功時サウンドフォルダ。変更したらプルダウンを再取得する。
    var successSoundFolderPath: String = SoundService.defaultUserFolderURL.path {
        didSet {
            scheduleSave()
            refreshSounds(success: true)
        }
    }
    /// 失敗時サウンドフォルダ。変更したらプルダウンを再取得する。
    var errorSoundFolderPath: String = SoundService.defaultUserFolderURL.path {
        didSet {
            scheduleSave()
            refreshSounds(success: false)
        }
    }

    /// 現在の成功時サウンドフォルダURL。
    var successSoundFolderURL: URL {
        SoundService.resolvedFolderURL(
            savedPath: successSoundFolderPath, selectedSound: successSound,
            legacyFolder: legacySoundFolder(success: true))
    }

    /// 現在の失敗時サウンドフォルダURL。
    var errorSoundFolderURL: URL {
        SoundService.resolvedFolderURL(
            savedPath: errorSoundFolderPath, selectedSound: errorSound, legacyFolder: legacySoundFolder(success: false))
    }

    /// 旧バージョンのサウンド配置フォルダ。
    private func legacySoundFolder(success: Bool) -> URL {
        AppPaths().userSoundsURL.appendingPathComponent(success ? "success" : "error", isDirectory: true)
    }

    /// サウンドフォルダを切り替える。
    func setSuccessSoundFolder(_ url: URL) {
        successSoundFolderPath = url.path
    }

    func setErrorSoundFolder(_ url: URL) {
        errorSoundFolderPath = url.path
    }

    /// 指定フォルダのサウンドを再取得し、プルダウンへ反映する。
    /// フォルダにファイルが無い場合は同梱サンプルへ寄せる。
    func refreshSounds(success: Bool) {
        let folder = success ? successSoundFolderURL : errorSoundFolderURL
        let options = soundService.listSounds(success: success, in: folder)
        // Why not 読めないときも解決し直すか: 外付け未接続などで選択中のサウンドを失い、保存までされるため。
        let folderAvailable = FileManager.default.fileExists(atPath: folder.path)
        if success {
            successSounds = options
            guard folderAvailable else { return }
            let resolved = soundService.resolveSelected(successSound, options: options)
            if resolved != successSound { successSound = resolved }
        } else {
            errorSounds = options
            guard folderAvailable else { return }
            let resolved = soundService.resolveSelected(errorSound, options: options)
            if resolved != errorSound { errorSound = resolved }
        }
    }
    var successSounds: [SoundOption] = []
    var errorSounds: [SoundOption] = []
    var language: String = "" {
        didSet { scheduleSave() }
    }
    var appearance: String = AppearanceMode.auto.rawValue {
        didSet { scheduleSave() }
    }
    var fontSize: String = FontSizeOption.standard.rawValue {
        didSet { scheduleSave() }
    }
    var wallpaper: String = WallpaperSelection.noneName {
        didSet { scheduleSave() }
    }
    /// 背景画像フォルダ。変更したらプルダウンを再取得する。
    var wallpaperFolderPath: String = SettingsViewModel.defaultWallpaperFolderPath {
        didSet {
            scheduleSave()
            refreshWallpapers()
        }
    }

    /// 背景画像フォルダの初期値。OSの写真フォルダ（macOSならピクチャ）。
    nonisolated static var defaultWallpaperFolderURL: URL {
        FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures", isDirectory: true)
    }

    nonisolated static var defaultWallpaperFolderPath: String {
        defaultWallpaperFolderURL.path
    }

    /// 現在の背景画像フォルダURL。
    var wallpaperFolderURL: URL {
        wallpaperFolderPath.isEmpty
            ? Self.defaultWallpaperFolderURL
            : URL(fileURLWithPath: wallpaperFolderPath, isDirectory: true)
    }

    /// 背景画像フォルダのファイルを再取得し、プルダウンへ反映する。
    /// フォルダへ追加したファイルは、ダイアログを開き直すかこの反映で表示する。
    func refreshWallpapers() {
        // Why not フォルダが読めないときも解決し直すか: 外付け未接続などで選択中の壁紙を失い、保存までされるため。
        guard FileManager.default.fileExists(atPath: wallpaperFolderPath) else {
            wallpapers = [WallpaperOption(name: WallpaperSelection.noneName)]
            return
        }
        let files = wallpaperService.listWallpapers(in: wallpaperFolderURL)
        wallpapers = [WallpaperOption(name: WallpaperSelection.noneName)] + files
        let resolved = wallpaperService.resolveSelected(wallpaper, options: files)
        // Why not 常に代入するか: 値が同じでもdidSetで保存が走り、開いただけで設定ファイルを書き換えるため。
        if resolved != wallpaper {
            wallpaper = resolved
        }
    }

    /// 背景画像フォルダを切り替える。
    func setWallpaperFolder(_ url: URL) {
        wallpaperFolderPath = url.path
    }

    /// 起動時のフォルダ初期値。旧バージョンの配置に選択中の画像があればそちらを引き継ぎ、無ければピクチャを使う。
    /// Why not 常にピクチャ固定にするか: 旧配置のユーザ画像への選択が無言で失われるため。
    nonisolated static func initialWallpaperFolderPath(saved: ScreenSettings, paths: AppPaths) -> String {
        if !saved.wallpaperFolderPath.isEmpty { return saved.wallpaperFolderPath }
        let legacyFolder = paths.configDirectoryURL.appendingPathComponent("wallpaper", isDirectory: true)
        if saved.wallpaper != WallpaperSelection.noneName,
           FileManager.default.fileExists(atPath: legacyFolder.appendingPathComponent(saved.wallpaper).path) {
            return legacyFolder.path
        }
        return defaultWallpaperFolderPath
    }
    var wallpaperRandom: Bool = false {
        didSet {
            scheduleSave()
            updateWallpaperShuffleTimer()
        }
    }
    var wallpaperShuffleInterval: Int = 1 {
        didSet {
            scheduleSave()
            updateWallpaperShuffleTimer()
        }
    }
    // 別名 (互換用)。いずれも `wallpaperRandom` / `wallpaperShuffleInterval` の読み書きに委譲する。
    var wallpaperShuffle: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var randomWallpaper: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var shuffleWallpaper: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var shuffleEnabled: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var wallpaperShuffleEnabled: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var isRandom: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var isShuffle: Bool {
        get { wallpaperRandom }
        set { wallpaperRandom = newValue }
    }
    var wallpaperShuffleMinutes: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var wallpaperRandomInterval: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var shuffleInterval: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var shuffleMinutes: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var wallpaperShuffleTime: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var wallpaperShuffleIntervalMinutes: Int {
        get { wallpaperShuffleInterval }
        set { wallpaperShuffleInterval = newValue }
    }
    var wallpapers: [WallpaperOption] = []
    var wallpaperOpacity: Double = 1.0 {
        didSet { scheduleSave() }
    }
    var wallpaperBackgroundColorHex: String = "#1E1E1E" {
        didSet { scheduleSave() }
    }
    var glassEnabled: Bool = true {
        didSet { scheduleSave() }
    }
    // 範囲外の値は glassConfiguration / save 側で丸める（didSet 内の自己代入は再帰を招くため行わない）。
    var glassStyleIndex: Int = 1 {
        didSet { scheduleSave() }
    }
    var glassTintOpacity: Double = LiquidGlassConfiguration.defaultTintOpacity {
        didSet { scheduleSave() }
    }
    var glassUseSeparateDarkTint: Bool = false {
        didSet { scheduleSave() }
    }
    var glassLightTintOpacity: Double = LiquidGlassConfiguration.defaultLightTintOpacity {
        didSet { scheduleSave() }
    }

    /// 描画側へ渡す Liquid Glass 設定のスナップショット。
    var glassConfiguration: LiquidGlassConfiguration {
        LiquidGlassConfiguration(
            glassEnabled: glassEnabled,
            glassStyleIndex: glassStyleIndex,
            glassTintOpacity: glassTintOpacity,
            glassUseSeparateDarkTint: glassUseSeparateDarkTint,
            glassLightTintOpacity: glassLightTintOpacity
        )
    }

    /// Liquid Glass 関連の設定だけを既定値へ戻す。
    func resetLiquidGlassSettings() {
        glassEnabled = true
        glassStyleIndex = 1
        glassTintOpacity = LiquidGlassConfiguration.defaultTintOpacity
        glassUseSeparateDarkTint = false
        glassLightTintOpacity = LiquidGlassConfiguration.defaultLightTintOpacity
    }

    /// 保存予約。連続した変更を1回の書き込みにまとめる。
    private func scheduleSave() {
        saver.schedule { self.save() }
    }

    /// 予約中の保存を即時実行する。
    func flushSaves() {
        saver.flush { self.save() }
    }

    /// 外観モード別の背景色初期値。ライト=#FFFFFF、ダーク=#1E1E1E、自動=システムに従う。
    nonisolated static func defaultWallpaperBackgroundColorHex(for appearance: String) -> String {
        switch appearance {
        case AppearanceMode.light.rawValue:
            return "#FFFFFF"
        case AppearanceMode.dark.rawValue:
            return "#1E1E1E"
        default:
            return systemWallpaperBackgroundColorHex()
        }
    }

    /// 自動用の初期値。システム設定に従う。
    nonisolated static func systemWallpaperBackgroundColorHex() -> String {
        systemIsDark() ? "#1E1E1E" : "#FFFFFF"
    }

    /// システム設定の外観名。
    nonisolated static func systemAppearanceName() -> String? {
        UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
    }

    /// システム設定がダークモードかどうか。
    nonisolated static func systemIsDark() -> Bool {
        (systemAppearanceName() ?? "").lowercased() == "dark"
    }

    /// 外観モードが自動の場合、システム設定に合わせて背景色を更新する。
    func refreshAutoBackgroundColor() {
        guard appearance == AppearanceMode.auto.rawValue else { return }
        wallpaperBackgroundColorHex = Self.systemWallpaperBackgroundColorHex()
    }

    /// 外観モードを変更する。背景色をモード別の初期値に戻す。
    func setAppearance(_ value: String) {
        appearance = value
        wallpaperBackgroundColorHex = Self.defaultWallpaperBackgroundColorHex(for: value)
    }

    /// 実表示に使う背景色。自動モードでは保存値ではなく常にシステム値を使う。
    var effectiveWallpaperBackgroundColorHex: String {
        if appearance == AppearanceMode.auto.rawValue {
            return Self.systemWallpaperBackgroundColorHex()
        }
        return wallpaperBackgroundColorHex
    }

    /// 背景色を初期値に戻す。
    func resetWallpaperBackgroundColor() {
        wallpaperBackgroundColorHex = Self.defaultWallpaperBackgroundColorHex(for: appearance)
    }

    /// 表示言語から適用するロケール。空文字は環境に従う。
    var effectiveLocale: Locale {
        switch language {
        case "ja-JP": return Locale(identifier: "ja_JP")
        case "en-US": return Locale(identifier: "en_US")
        default: return Locale.autoupdatingCurrent
        }
    }

    private let store: SettingsStore
    private let soundService: SoundService
    private let wallpaperService: WallpaperService
    private let notificationService: NotificationService
    private var audioPlayer: AVAudioPlayer?
    private var wallpaperShuffleTimer: Timer?
    private let saver = SaveCoalescer()

    init(
        store: SettingsStore? = nil,
        soundService: SoundService? = nil,
        wallpaperService: WallpaperService? = nil,
        notificationService: NotificationService? = nil
    ) {
        let paths = AppPaths()
        self.store = store ?? SettingsStore(paths: paths)
        self.soundService = soundService ?? SoundService()
        self.wallpaperService = wallpaperService ?? WallpaperService()
        self.notificationService = notificationService ?? NotificationService()
        load()
    }

    /// 起動時に完了通知の許可を求める。拒否時は通知なしになる。
    nonisolated func requestNotificationAuthorization() {
        let service = notificationService
        Task {
            _ = await service.requestAuthorization()
        }
    }

    private func load() {
        guard let file = try? store.load(maxParallel: ProcessInfo.processInfo.processorCount) else { return }
        let saved = file.settings
        showOsNotification = saved.showOsNotification
        playSound = saved.playSound
        language = saved.language
        appearance = saved.appearance
        fontSize = saved.fontSize
        wallpaperOpacity = saved.wallpaperOpacity
        wallpaperBackgroundColorHex = saved.wallpaperBackgroundColor
        successSoundFolderPath = SoundService.resolvedFolderURL(
            savedPath: saved.successSoundFolderPath,
            selectedSound: saved.successSound,
            legacyFolder: legacySoundFolder(success: true)
        ).path
        errorSoundFolderPath = SoundService.resolvedFolderURL(
            savedPath: saved.errorSoundFolderPath,
            selectedSound: saved.errorSound,
            legacyFolder: legacySoundFolder(success: false)
        ).path
        successSound = saved.successSound
        errorSound = saved.errorSound
        refreshSounds(success: true)
        refreshSounds(success: false)
        successSoundRandom = saved.successSoundRandom
        errorSoundRandom = saved.errorSoundRandom
        wallpaperFolderPath = Self.initialWallpaperFolderPath(saved: saved, paths: AppPaths())
        wallpaper = saved.wallpaper
        refreshWallpapers()
        // シャッフル設定を復元する。wallpapers設定後に代入し、タイマーが候補を参照できるようにする。
        wallpaperRandom = saved.wallpaperRandom
        wallpaperShuffleInterval = saved.wallpaperShuffleInterval
        glassEnabled = saved.glassEnabled
        glassStyleIndex = saved.glassStyleIndex
        glassTintOpacity = saved.glassTintOpacity
        glassUseSeparateDarkTint = saved.glassUseSeparateDarkTint
        glassLightTintOpacity = saved.glassLightTintOpacity
    }

    private func save() {
        guard let file = try? store.load(maxParallel: ProcessInfo.processInfo.processorCount) else { return }
        var updated = file
        updated.settings.showOsNotification = showOsNotification
        updated.settings.playSound = playSound
        updated.settings.successSound = successSound
        updated.settings.errorSound = errorSound
        updated.settings.successSoundRandom = successSoundRandom
        updated.settings.successSoundFolderPath = successSoundFolderPath
        updated.settings.errorSoundFolderPath = errorSoundFolderPath
        updated.settings.errorSoundRandom = errorSoundRandom
        updated.settings.language = language
        updated.settings.appearance = appearance
        updated.settings.fontSize = fontSize
        updated.settings.wallpaper = wallpaper
        updated.settings.wallpaperFolderPath = wallpaperFolderPath
        updated.settings.wallpaperOpacity = wallpaperOpacity
        updated.settings.wallpaperBackgroundColor = wallpaperBackgroundColorHex
        updated.settings.wallpaperRandom = wallpaperRandom
        updated.settings.wallpaperShuffle = wallpaperRandom
        updated.settings.wallpaperShuffleEnabled = wallpaperRandom
        updated.settings.randomWallpaper = wallpaperRandom
        updated.settings.shuffleWallpaper = wallpaperRandom
        updated.settings.shuffleEnabled = wallpaperRandom
        updated.settings.isRandom = wallpaperRandom
        updated.settings.isShuffle = wallpaperRandom
        updated.settings.wallpaperShuffleInterval = wallpaperShuffleInterval
        updated.settings.wallpaperShuffleMinutes = wallpaperShuffleInterval
        updated.settings.wallpaperRandomInterval = wallpaperShuffleInterval
        updated.settings.shuffleInterval = wallpaperShuffleInterval
        updated.settings.shuffleMinutes = wallpaperShuffleInterval
        updated.settings.wallpaperShuffleTime = wallpaperShuffleInterval
        updated.settings.wallpaperShuffleIntervalMinutes = wallpaperShuffleInterval
        let glass = glassConfiguration
        updated.settings.glassEnabled = glass.glassEnabled
        updated.settings.glassStyleIndex = glass.glassStyleIndex
        updated.settings.glassTintOpacity = glass.glassTintOpacity
        updated.settings.glassUseSeparateDarkTint = glass.glassUseSeparateDarkTint
        updated.settings.glassLightTintOpacity = glass.glassLightTintOpacity
        try? store.save(updated)
    }

    /// 表示用の壁紙URLを解決する。「背景無し」選択時はnilを返す。
    func wallpaperFileURL() -> URL? {
        if wallpaper == WallpaperSelection.noneName { return nil }
        return wallpaperService.fileURL(for: wallpaper, in: wallpaperFolderURL)
    }

    /// ランダム設定に応じてシャッフルタイマーを起動/停止する。
    private func updateWallpaperShuffleTimer() {
        wallpaperShuffleTimer?.invalidate()
        wallpaperShuffleTimer = nil
        guard wallpaperRandom else { return }
        let seconds = Double(wallpaperShuffleInterval) * 60.0
        guard seconds > 0 else { return }
        wallpaperShuffleTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.performWallpaperShuffle()
            }
        }
    }

    /// 背景画像フォルダの中からランダムに1枚を選択する。
    private func performWallpaperShuffle() {
        let candidates = wallpapers.filter { $0.name != WallpaperSelection.noneName }
        guard let chosen = candidates.randomElement() else { return }
        wallpaper = chosen.name
    }

    /// Hex入力を検証し、正常値なら反映してtrueを返す。不正値なら保存せずfalseを返す。
    func commitBackgroundHex(_ draft: String) -> Bool {
        guard SettingsStore.isValidColor(draft) else { return false }
        wallpaperBackgroundColorHex = draft
        return true
    }

    func playSuccessSound() {
        play(name: successSound, success: true)
    }

    func playErrorSound() {
        play(name: errorSound, success: false)
    }

    isolated deinit {
        wallpaperShuffleTimer?.invalidate()
    }

    private func play(name: String, success: Bool) {
        let folder = success ? successSoundFolderURL : errorSoundFolderURL
        guard let option = soundService.resolvePlaybackOption(
                success: success, name: name, random: false, in: folder),
              let player = soundService.makePlayer(for: option, in: folder)
        else { return }
        audioPlayer = player
        player.play()
    }
}
