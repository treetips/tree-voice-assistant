import AppKit
import Foundation
import SwiftUI
import Testing

@testable import TreeVoiceAssistant

/// ヘッドレスなスナップショット撮影。
/// カーソル操作や画面キャプチャを使わず、ImageRendererで描画してPNGを .build/snapshots へ出す。
/// 生成物の確認はファイルを読んで行う（ユーザーの画面を奪わない）。
@Suite("Snapshots")
@MainActor
struct SnapshotTests {
    private var outputDirectory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".build/snapshots", isDirectory: true)
    }

    private func tempPaths() -> AppPaths {
        AppPaths(
            baseURL: URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
                .appendingPathComponent(UUID().uuidString, isDirectory: true))
    }

    private func render<V: View>(name: String, size: CGSize, @ViewBuilder content: () -> V) throws {
        let view = content()
            .frame(width: size.width, height: size.height)
            .background(Color.black)
            .environment(\.colorScheme, .dark)
            .environment(\.locale, Locale(identifier: "ja_JP"))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let image = renderer.nsImage,
            let tiff = image.tiffRepresentation,
            let rep = NSBitmapImageRep(data: tiff),
            let png = rep.representation(using: .png, properties: [:])
        else {
            Issue.record("snapshot render failed: \(name)")
            return
        }
        let dir = outputDirectory
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name)
        try png.write(to: url, options: .atomic)
        #expect(png.count > 1000)
    }

    private func makeSettings() -> SettingsViewModel {
        let paths = tempPaths()
        return SettingsViewModel(
            store: SettingsStore(paths: paths),
            soundService: SoundService(),
            wallpaperService: WallpaperService()
        )
    }

    @Test("上段タブ（トラック・選択ピル）")
    func headerTabTrack() throws {
        let idle = [
            HeaderTabTrack.Item(
                id: .convert, title: "音声変換", systemImage: "waveform",
                isRunning: false, progressText: nil)
        ]
        let running = [
            HeaderTabTrack.Item(
                id: .convert, title: "音声変換", systemImage: "waveform",
                isRunning: true, progressText: "実行中")
        ]
        try render(name: "header-tab-track.png", size: CGSize(width: 700, height: 180)) {
            VStack(alignment: .leading, spacing: 16) {
                HeaderTabTrack(
                    selection: .constant(.convert), items: idle, glassEnabled: true, fontScale: 1)
                HeaderTabTrack(
                    selection: .constant(.convert), items: running, glassEnabled: true, fontScale: 1)
                HeaderTabTrack(
                    selection: .constant(.convert), items: idle, glassEnabled: false, fontScale: 1)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @Test("変換実行ボタン（流光）")
    func flowingCTAButton() throws {
        try render(name: "cta-flowing.png", size: CGSize(width: 700, height: 140)) {
            ZStack {
                GlassCTAButton(title: "変換実行", flowingLight: true) {}
                    .padding(24)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @Test("設定ダイアログ（基本設定）")
    func settingsDialogBasic() throws {
        let state = SettingsDialogState()
        state.section = .basic
        try render(name: "settings-dialog-basic.png", size: CGSize(width: 760, height: 540)) {
            SettingsDialogView(
                state: state,
                settings: makeSettings(),
                controller: UpdateCheckController()
            )
        }
    }

    @Test("設定内容（基本設定・ScrollViewなし）")
    func settingsBasicContent() throws {
        try render(name: "settings-basic-content.png", size: CGSize(width: 760, height: 620)) {
            SettingsView(viewModel: makeSettings(), group: .basic).content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @Test("設定内容（変換終了時アクション・ScrollViewなし）")
    func settingsActionContent() throws {
        try render(name: "settings-action-content.png", size: CGSize(width: 760, height: 640)) {
            SettingsView(viewModel: makeSettings(), group: .action).content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @Test("設定内容（About・ScrollViewなし）")
    func settingsAboutContent() throws {
        try render(name: "settings-about-content.png", size: CGSize(width: 760, height: 700)) {
            AboutView(controller: UpdateCheckController()).content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    @Test("設定ダイアログ（About）")
    func settingsDialogAbout() throws {
        let state = SettingsDialogState()
        state.section = .about
        try render(name: "settings-dialog-about.png", size: CGSize(width: 760, height: 540)) {
            SettingsDialogView(
                state: state,
                settings: makeSettings(),
                controller: UpdateCheckController()
            )
        }
    }

    @Test("設定ウィンドウのツールバー")
    func settingsWindowToolbar() throws {
        try render(name: "settings-window-toolbar.png", size: CGSize(width: 760, height: 80)) {
            VStack(spacing: 0) {
                SettingsWindowToolbar(title: "設定", showsDragArea: false)
                Divider()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    @Test("開発モードバッジ")
    func developmentBadge() throws {
        try render(name: "dev-badge.png", size: CGSize(width: 400, height: 160)) {
            DevelopmentBadge(language: "ja", fontScale: 1)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .padding(24)
        }
    }
}
