import Foundation

/// Finds and checks speech model files in whisper.cpp's GGML format.
public enum ModelFile {
    /// whisper.cpp writes the number 0x67676d6c first, stored with the lowest byte in front.
    private static let magic = Data([0x6c, 0x6d, 0x67, 0x67])

    public static func isValid(_ url: URL) -> Bool {
        guard let file = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? file.close() }
        return (try? file.read(upToCount: magic.count)) == magic
    }

    /// The chosen file if it still works, otherwise a usable one in the folder, the suggested model first.
    public static func locate(chosen: URL?, folder: URL) -> URL? {
        if let chosen, isValid(chosen) { return chosen }
        if let known = ModelCatalog.all.first(where: { $0.isReady(in: folder) }) {
            return folder.appendingPathComponent(known.fileName)
        }
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "bin" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .first(where: isValid)
    }
}
