import Foundation

protocol AudioFileCreationAuditing: AnyObject {
    func beginSession()
    func endSession() -> [URL]
}

final class DevelopmentAudioFileCreationAudit: AudioFileCreationAuditing {
    private static let audioExtensions: Set<String> = [
        "aac", "aiff", "caf", "flac", "m4a", "mp3", "ogg", "pcm", "wav",
    ]

    private let roots: [URL]
    private var baseline: Set<String> = []
    private let fileManager: FileManager

    init(
        roots: [URL] = DevelopmentAudioFileCreationAudit.applicationOwnedRoots(),
        fileManager: FileManager = .default
    ) {
        self.roots = roots
        self.fileManager = fileManager
    }

    func beginSession() {
        baseline = audioFiles().map(\.path).reduce(into: Set<String>()) { $0.insert($1) }
    }

    func endSession() -> [URL] {
        defer { baseline.removeAll(keepingCapacity: false) }
        return audioFiles().filter { !baseline.contains($0.path) }
    }

    private func audioFiles() -> [URL] {
        roots.flatMap { root -> [URL] in
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) else { return [] }
            return enumerator.compactMap { item -> URL? in
                guard let url = item as? URL,
                      Self.audioExtensions.contains(url.pathExtension.lowercased()),
                      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
                else { return nil }
                return url
            }
        }
    }

    private static func applicationOwnedRoots() -> [URL] {
        let manager = FileManager.default
        var roots = [
            manager.temporaryDirectory.appending(path: "ScamTriage", directoryHint: .isDirectory),
        ]
        if let support = manager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            roots.append(support.appending(path: "ScamTriage", directoryHint: .isDirectory))
        }
        return roots
    }
}

final class DisabledAudioFileCreationAudit: AudioFileCreationAuditing {
    func beginSession() {}
    func endSession() -> [URL] { [] }
}

enum AudioFileCreationAuditFactory {
    static func makeDefault() -> any AudioFileCreationAuditing {
#if DEBUG
        DevelopmentAudioFileCreationAudit()
#else
        DisabledAudioFileCreationAudit()
#endif
    }
}
