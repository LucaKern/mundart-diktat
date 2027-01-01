import Foundation

/// A speech model the app offers by name.
public struct CatalogModel: Equatable, Sendable {
    public let name: Message
    public let fileName: String
    public let size: Int64
    public let sha256: String

    public init(name: Message, fileName: String, size: Int64, sha256: String) {
        self.name = name
        self.fileName = fileName
        self.size = size
        self.sha256 = sha256
    }

    /// Looks at size and format only. Reading the whole file for its checksum takes too long for a menu.
    public func isReady(in folder: URL) -> Bool {
        let file = folder.appendingPathComponent(fileName)
        let attributes = try? FileManager.default.attributesOfItem(atPath: file.path)
        return (attributes?[.size] as? NSNumber)?.int64Value == size && ModelFile.isValid(file)
    }

    /// Like Finder: 1 MB is a million bytes.
    public var sizeText: String {
        size < 1_000_000_000
            ? "\(Int((Double(size) / 1e6).rounded())) MB"
            : String(format: "%.1f GB", Double(size) / 1e9)
    }
}

public enum ModelCatalog {
    /// WHERE THE MODELS ARE DOWNLOADED FROM. The file name is added to this address.
    public static let downloadBase = URL(string: "https://github.com/LucaKern/mundart-diktat/releases/download/models-v1/")!

    public static let turbo = CatalogModel(
        name: .turboName, fileName: "swiss-german-turbo-q8_0.bin", size: 874_188_075,
        sha256: "89ec3580295d070428ba28e9bbeb973281186e740dae3eda5cd28b7942013bbf")
    public static let gschribe = CatalogModel(
        name: .gschribeName, fileName: "swiss-german-gschribe-q8_0.bin", size: 1_656_538_283,
        sha256: "4b46c2867b2776247faf69064f7a78885bab2d2e2b2ce78c65ee06aee3f04976")

    /// The app suggests the first one.
    public static let all = [turbo, gschribe]
}

/// What the menu shows for one model of the catalog.
public enum ModelState: Equatable, Sendable {
    case inUse, ready, missing
    case downloading(percent: Int)

    /// `percent` is nil unless this model is being downloaded.
    public init(isInUse: Bool, isReady: Bool, percent: Int?) {
        if isInUse {
            self = .inUse
        } else if let percent {
            self = .downloading(percent: percent)
        } else {
            self = isReady ? .ready : .missing
        }
    }

    public func title(of model: CatalogModel, _ language: AppLanguage) -> String {
        let name = model.name.text(language)
        switch self {
        case .inUse: return name
        case .ready: return "\(name) – \(Message.onThisMac.text(language))"
        case .downloading(let percent): return "\(name) – \(percent) %, \(Message.clickToCancel.text(language))"
        case .missing: return "\(name) – \(Message.download.text(language)), \(model.sizeText)"
        }
    }
}
