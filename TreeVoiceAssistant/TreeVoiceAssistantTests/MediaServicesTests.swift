import Foundation
import Testing

@testable import TreeVoiceAssistant

@Suite("MediaServices")
struct MediaServicesTests {
    func makeDirs() throws -> (bundled: URL, user: URL) {
        let fm = FileManager.default
        let base = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let bundled = base.appendingPathComponent("bundled", isDirectory: true)
        let user = base.appendingPathComponent("user", isDirectory: true)
        try fm.createDirectory(at: bundled, withIntermediateDirectories: true)
        try fm.createDirectory(at: user, withIntermediateDirectories: true)
        return (bundled, user)
    }

    func touch(_ url: URL) {
        FileManager.default.createFile(atPath: url.path, contents: Data("x".utf8))
    }

    @Test("壁紙一覧（フォルダ内・ソート・拡張子・圧縮フォーマット）")
    func wallpapers() throws {
        let (_, folder) = try makeDirs()
        touch(folder.appendingPathComponent("wallpaper2.jpg"))
        touch(folder.appendingPathComponent("wallpaper1.jpg"))
        touch(folder.appendingPathComponent("note.txt"))
        touch(folder.appendingPathComponent("main.avifs"))
        touch(folder.appendingPathComponent("custom.png"))
        touch(folder.appendingPathComponent("custom.webp"))
        touch(folder.appendingPathComponent("custom.jxl"))
        touch(folder.appendingPathComponent("custom.avif"))
        let service = WallpaperService()
        let list = service.listWallpapers(in: folder)
        #expect(list.map { $0.name } == [
            "custom.avif", "custom.jxl", "custom.png", "custom.webp", "wallpaper1.jpg", "wallpaper2.jpg"
        ])
    }

    @Test("壁紙のフォールバック")
    func wallpaperFallback() throws {
        let (_, folder) = try makeDirs()
        touch(folder.appendingPathComponent("wallpaper1.jpg"))
        let service = WallpaperService()
        let list = service.listWallpapers(in: folder)
        #expect(service.resolveSelected("wallpaper1.jpg", options: list) == "wallpaper1.jpg")
        #expect(service.resolveSelected("gone.png", options: list) == WallpaperSelection.noneName)
        touch(folder.appendingPathComponent("mine.png"))
        let list2 = service.listWallpapers(in: folder)
        #expect(service.resolveSelected("mine.png", options: list2) == "mine.png")
        try FileManager.default.removeItem(at: folder.appendingPathComponent("mine.png"))
        let list3 = service.listWallpapers(in: folder)
        #expect(service.resolveSelected("mine.png", options: list3) == WallpaperSelection.noneName)
    }

    @Test("サウンド一覧と選択補正")
    func sounds() throws {
        let (bundled, user) = try makeDirs()
        let success = bundled.appendingPathComponent("success", isDirectory: true)
        try FileManager.default.createDirectory(at: success, withIntermediateDirectories: true)
        touch(success.appendingPathComponent("b.mp3"))
        touch(success.appendingPathComponent("a.mp3"))
        let userSuccess = user.appendingPathComponent("success", isDirectory: true)
        try FileManager.default.createDirectory(at: userSuccess, withIntermediateDirectories: true)
        touch(userSuccess.appendingPathComponent("mine.wav"))
        let service = SoundService(bundledBaseURL: bundled, userBaseURL: user)
        let list = service.listSounds(success: true)
        #expect(list.map { $0.name } == ["a.mp3", "b.mp3", "mine.wav"])
        #expect(service.resolveSelected("b.mp3", options: list) == "b.mp3")
        #expect(service.resolveSelected("gone.mp3", options: list) == "a.mp3")
    }

    @Test("ランダム抽選はユーザー配置サウンドのみ対象")
    func randomPlaybackOption() throws {
        let (bundled, user) = try makeDirs()
        let success = bundled.appendingPathComponent("success", isDirectory: true)
        try FileManager.default.createDirectory(at: success, withIntermediateDirectories: true)
        touch(success.appendingPathComponent("sample.mp3"))
        let userSuccess = user.appendingPathComponent("success", isDirectory: true)
        try FileManager.default.createDirectory(at: userSuccess, withIntermediateDirectories: true)
        touch(userSuccess.appendingPathComponent("user1.mp3"))
        touch(userSuccess.appendingPathComponent("user2.mp3"))
        let service = SoundService(bundledBaseURL: bundled, userBaseURL: user)
        // ランダム無効時は選択中のサウンド
        let fixed = service.resolvePlaybackOption(success: true, name: "sample.mp3", random: false)
        #expect(fixed?.name == "sample.mp3")
        // ランダム有効時は同梱サンプルが選ばれない
        for _ in 0..<20 {
            let chosen = service.resolvePlaybackOption(success: true, name: "sample.mp3", random: true)
            #expect(chosen?.name == "user1.mp3" || chosen?.name == "user2.mp3")
        }
    }

    @Test("ユーザー配置が無い場合ランダムは選択中のサウンドへフォールバック")
    func randomPlaybackOptionFallback() throws {
        let (bundled, user) = try makeDirs()
        let success = bundled.appendingPathComponent("success", isDirectory: true)
        try FileManager.default.createDirectory(at: success, withIntermediateDirectories: true)
        touch(success.appendingPathComponent("sample.mp3"))
        let service = SoundService(bundledBaseURL: bundled, userBaseURL: user)
        let chosen = service.resolvePlaybackOption(success: true, name: "sample.mp3", random: true)
        #expect(chosen?.name == "sample.mp3")
    }

    @Test("空の一覧は現状維持")
    func emptyResolvesToCurrent() throws {
        let (bundled, user) = try makeDirs()
        let service = SoundService(bundledBaseURL: bundled, userBaseURL: user)
        #expect(service.listSounds(success: true).isEmpty)
        #expect(service.resolveSelected("", options: []) == "")
    }
}
