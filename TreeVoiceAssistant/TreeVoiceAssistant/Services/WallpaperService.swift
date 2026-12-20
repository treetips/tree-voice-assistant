import Foundation

/// 壁紙選択の特別な値。
nonisolated enum WallpaperSelection {
    /// プルダウン先頭の「背景無し」。画像を表示しない。
    static let noneName = "背景無し"
}

/// 背景画像フォルダの一覧取得。同梱のサンプル壁紙は使わない。
nonisolated struct WallpaperService: Sendable {
    /// 指定フォルダの画像ファイルをファイル名順に返す。
    func listWallpapers(in folder: URL) -> [WallpaperOption] {
        listWallpaperFiles(in: folder).map {
            WallpaperOption(name: $0.lastPathComponent)
        }.sorted { $0.name < $1.name }
    }

    /// 選択中の壁紙が一覧に無い場合は「背景無し」へ戻す。
    /// 「背景無し」はファイル存在確認なしでそのまま通す。
    func resolveSelected(_ current: String, options: [WallpaperOption]) -> String {
        if current == WallpaperSelection.noneName { return current }
        if options.contains(where: { $0.name == current }) { return current }
        return WallpaperSelection.noneName
    }

    /// 表示用URLを解決する。
    func fileURL(for name: String, in folder: URL) -> URL? {
        let url = folder.appendingPathComponent(name, isDirectory: false)
        if FileManager.default.fileExists(atPath: url.path) { return url }
        return nil
    }

    private func listWallpaperFiles(in dir: URL) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        return contents.filter { url in
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            guard values?.isRegularFile == true else { return false }
            return ["jpg", "jpeg", "png", "jxl", "avif", "webp"].contains(url.pathExtension.lowercased())
        }
    }
}
