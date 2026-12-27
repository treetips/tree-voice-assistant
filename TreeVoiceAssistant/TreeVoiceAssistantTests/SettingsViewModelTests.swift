import Foundation
import Testing

@testable import TreeVoiceAssistant

@Suite("SettingsViewModel")
@MainActor
struct SettingsViewModelTests {
    func makeEnv() throws -> (store: SettingsStore, dir: URL) {
        let dir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = SettingsStore(fileURL: dir.appendingPathComponent("settings.json", isDirectory: false))
        return (store, dir)
    }

    @Test("サウンドランダム設定をsettings.jsonから復元する")
    func restoresSoundRandomFlags() throws {
        let (store, dir) = try makeEnv()
        var file = try store.load(maxParallel: 8)
        file.settings.successSoundRandom = true
        file.settings.errorSoundRandom = true
        try store.save(file)
        let viewModel = SettingsViewModel(
            store: store,
            soundService: SoundService()
        )
        #expect(viewModel.successSoundRandom == true)
        #expect(viewModel.errorSoundRandom == true)
    }

    @Test("ランダム設定の変更は保存され、選択中のサウンドは変更されない")
    func togglingRandomKeepsSelection() throws {
        let (store, dir) = try makeEnv()
        let viewModel = SettingsViewModel(
            store: store,
            soundService: SoundService()
        )
        viewModel.successSound = "user.mp3"
        viewModel.successSoundRandom = true
        viewModel.flushSaves()
        #expect(viewModel.successSound == "user.mp3")
        let saved = try store.load(maxParallel: 8)
        #expect(saved.settings.successSoundRandom == true)
        #expect(saved.settings.successSound == "user.mp3")
        viewModel.successSoundRandom = false
        viewModel.flushSaves()
        #expect(viewModel.successSound == "user.mp3")
        let reloaded = try store.load(maxParallel: 8)
        #expect(reloaded.settings.successSoundRandom == false)
        #expect(reloaded.settings.successSound == "user.mp3")
    }

    @Test("背景画像フォルダの既定値と反映")
    func wallpaperFolderDefaultAndRefresh() throws {
        let (store, dir) = try makeEnv()
        let folder = dir.appendingPathComponent("walls", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let viewModel = SettingsViewModel(
            store: store,
            soundService: SoundService()
        )
        #expect(viewModel.wallpaperFolderPath == SettingsViewModel.defaultWallpaperFolderPath)
        #expect(viewModel.wallpaperFolderPath.contains("Pictures"))
        viewModel.setWallpaperFolder(folder)
        #expect(viewModel.wallpapers.map(\.name) == [WallpaperSelection.noneName])
        try "x".write(
            to: folder.appendingPathComponent("new.png", isDirectory: false), atomically: true, encoding: .utf8)
        viewModel.refreshWallpapers()
        #expect(viewModel.wallpapers.map(\.name) == [WallpaperSelection.noneName, "new.png"])
        viewModel.wallpaper = "new.png"
        viewModel.flushSaves()
        let saved = try store.load(maxParallel: 8)
        #expect(saved.settings.wallpaperFolderPath == folder.path)
        #expect(saved.settings.wallpaper == "new.png")
    }

    @Test("サウンドフォルダの既定値と反映、無ければサンプルへ寄せる")
    func soundFolderDefaultAndRefresh() throws {
        let (store, dir) = try makeEnv()
        let folder = dir.appendingPathComponent("sfx", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let viewModel = SettingsViewModel(store: store)
        #expect(viewModel.successSoundFolderPath.contains("Music"))
        #expect(viewModel.errorSoundFolderPath.contains("Music"))
        viewModel.setSuccessSoundFolder(folder)
        #expect(!viewModel.successSounds.isEmpty)
        #expect(viewModel.successSounds.allSatisfy { $0.isBundled })
        #expect(viewModel.successSound == viewModel.successSounds[0].name)
        try "x".write(
            to: folder.appendingPathComponent("mine.mp3", isDirectory: false), atomically: true, encoding: .utf8)
        viewModel.refreshSounds(success: true)
        #expect(viewModel.successSounds.contains { $0.name == "mine.mp3" && !$0.isBundled })
        viewModel.successSound = "mine.mp3"
        viewModel.flushSaves()
        let saved = try store.load(maxParallel: 8)
        #expect(saved.settings.successSoundFolderPath == folder.path)
        #expect(saved.settings.successSound == "mine.mp3")
    }

    @Test("Liquid Glass設定は保存・復元され、リセットで既定値へ戻る")
    func glassSettingsPersistAndReset() throws {
        let (store, _) = try makeEnv()
        let viewModel = SettingsViewModel(store: store, soundService: SoundService())
        viewModel.glassEnabled = false
        viewModel.glassStyleIndex = 3
        viewModel.glassTintOpacity = 0.5
        viewModel.glassUseSeparateDarkTint = true
        viewModel.glassLightTintOpacity = 0.2
        viewModel.flushSaves()

        let reloaded = SettingsViewModel(store: store, soundService: SoundService())
        #expect(reloaded.glassEnabled == false)
        #expect(reloaded.glassStyleIndex == 3)
        #expect(reloaded.glassTintOpacity == 0.5)
        #expect(reloaded.glassUseSeparateDarkTint == true)
        #expect(reloaded.glassLightTintOpacity == 0.2)

        reloaded.resetLiquidGlassSettings()
        reloaded.flushSaves()
        let restored = SettingsViewModel(store: store, soundService: SoundService())
        #expect(restored.glassConfiguration == LiquidGlassConfiguration.default)
    }
}
