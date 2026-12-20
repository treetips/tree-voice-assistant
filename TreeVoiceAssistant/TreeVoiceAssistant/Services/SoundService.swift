import AVFoundation
import Foundation

/// サウンドの一覧取得と再生。
nonisolated final class SoundService: Sendable {
    let bundledBaseURL: URL?

    init(bundledBaseURL: URL? = nil) {
        self.bundledBaseURL = bundledBaseURL
    }

    /// サウンドフォルダの初期値。OSのミュージックフォルダ。
    nonisolated static var defaultUserFolderURL: URL {
        FileManager.default.urls(for: .musicDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Music", isDirectory: true)
    }

    /// 保存済みフォルダパスから実際に使うフォルダを求める。
    /// 空の場合は、旧配置に選択中のサウンドがあればそちらを引き継ぎ、無ければミュージックフォルダを使う。
    /// Why not 常にミュージック固定にするか: 旧配置のユーザサウンドへの選択が無言で失われるため。
    nonisolated static func resolvedFolderURL(
        savedPath: String, selectedSound: String, legacyFolder: URL
    ) -> URL {
        if !savedPath.isEmpty {
            return URL(fileURLWithPath: savedPath, isDirectory: true)
        }
        if !selectedSound.isEmpty,
           FileManager.default.fileExists(atPath: legacyFolder.appendingPathComponent(selectedSound).path) {
            return legacyFolder
        }
        if legacyFolderHasSoundFiles(legacyFolder) {
            return legacyFolder
        }
        return defaultUserFolderURL
    }

    /// 旧配置フォルダにサウンドファイルがあるか。
    /// Why not 選択中のファイルだけ見るか: ランダム再生時は選択名がサンプルになり得て旧サウンドを取りこぼすため。
    nonisolated static func legacyFolderHasSoundFiles(_ folder: URL) -> Bool {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey]
        ) else { return false }
        let exts = ["mp3", "wav", "flac", "aac", "ogg"]
        return contents.contains { url in
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            return values?.isRegularFile == true && exts.contains(url.pathExtension.lowercased())
        }
    }

    /// 同梱サウンドの基準ディレクトリ候補。
    func bundledBaseCandidates() -> [URL] {
        if let bundledBaseURL { return [bundledBaseURL] }
        var candidates: [URL] = []
        if let resources = Bundle.main.resourceURL {
            candidates.append(resources.appendingPathComponent("assets/sounds", isDirectory: true))
        }
        let fm = FileManager.default
        let dev = URL(fileURLWithPath: fm.currentDirectoryPath, isDirectory: true)
            .appendingPathComponent("assets/sounds", isDirectory: true)
        candidates.append(dev)
        return candidates
    }

    /// 成功・失敗それぞれの選択肢を返す。上部に同梱サンプル、その後に指定フォルダのサウンド。
    /// 指定フォルダにファイルが無い場合は同梱サンプルだけが並び、選択もサンプルへ寄る。
    func listSounds(success: Bool, in folder: URL) -> [SoundOption] {
        let bundledFolder = success ? "success" : "error"
        return listBundled(folder: bundledFolder) + listUser(in: folder)
    }

    func listBundled(folder: String) -> [SoundOption] {
        for base in bundledBaseCandidates() {
            let dir = base.appendingPathComponent(folder, isDirectory: true)
            let files = listSoundFiles(in: dir)
            if !files.isEmpty {
                return files.map {
                    SoundOption(name: $0.lastPathComponent, isBundled: true)
                }.sorted { $0.name < $1.name }
            }
        }
        return []
    }

    func listUser(in folder: URL) -> [SoundOption] {
        listSoundFiles(in: folder).map {
            SoundOption(name: $0.lastPathComponent, isBundled: false)
        }.sorted { $0.name < $1.name }
    }

    /// 選択中のサウンドが一覧に無い場合は先頭で補正する。一覧が空なら現状維持。
    func resolveSelected(_ current: String, options: [SoundOption]) -> String {
        if options.isEmpty { return current }
        if options.contains(where: { $0.name == current }) { return current }
        return options[0].name
    }

    /// 変換終了時に再生するサウンドを決定する。ランダム有効時はユーザーサウンド
    /// のみから抽選する（Why not: 同梱サンプルを含めると仕様の「サンプルは非対象」に
    /// 反するため）。ユーザーサウンドが無い場合や選択中が存在しない場合は
    /// 同梱サンプルへフォールバックし、音が鳴らない事態を防ぐ。
    func resolvePlaybackOption(success: Bool, name: String, random: Bool, in folder: URL) -> SoundOption? {
        let options = listSounds(success: success, in: folder)
        if random, let chosen = options.filter({ !$0.isBundled }).randomElement() {
            return chosen
        }
        let resolved = resolveSelected(name, options: options)
        return options.first(where: { $0.name == resolved })
    }

    /// 再生用プレイヤーを作る。呼び出し元が保持して再生終了まで破棄しないこと。
    func makePlayer(for option: SoundOption, in folder: URL) -> AVAudioPlayer? {
        let url: URL
        if option.isBundled {
            guard let found = findBundled(name: option.name) else { return nil }
            url = found
        } else {
            let candidate = folder.appendingPathComponent(option.name, isDirectory: false)
            guard FileManager.default.fileExists(atPath: candidate.path) else { return nil }
            url = candidate
        }
        return try? AVAudioPlayer(contentsOf: url)
    }

    private func findBundled(name: String) -> URL? {
        for base in bundledBaseCandidates() {
            for folder in ["success", "error"] {
                let url = base.appendingPathComponent(folder, isDirectory: true)
                    .appendingPathComponent(name, isDirectory: false)
                if FileManager.default.fileExists(atPath: url.path) { return url }
            }
        }
        return nil
    }

    private func listSoundFiles(in dir: URL) -> [URL] {
        guard let contents = try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.isRegularFileKey]
        ) else {
            return []
        }
        let exts = ["mp3", "wav", "flac", "aac", "ogg"]
        return contents.filter { url in
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            return values?.isRegularFile == true && exts.contains(url.pathExtension.lowercased())
        }
    }
}
