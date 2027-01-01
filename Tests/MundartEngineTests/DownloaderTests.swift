#if canImport(CryptoKit) && canImport(Network)
import CryptoKit
import Foundation
import MundartCore
import Network
import Testing
@testable import MundartEngine

struct DownloaderTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var models: URL { root.appendingPathComponent("app/models") }
    private let content = Data((0..<2_000_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })

    init() throws {
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
    }

    private func model(sha256: String? = nil) -> CatalogModel {
        let sum = SHA256.hash(data: content).map { String(format: "%02x", $0) }.joined()
        return CatalogModel(name: .turboName, fileName: "model.bin", size: Int64(content.count), sha256: sha256 ?? sum)
    }

    /// Everything in the app's folder, so also a half finished download next to the models.
    private func leftovers() throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: root.appendingPathComponent("app").path).filter { $0 != "models" }
    }

    @Test func downloadsFromAServer() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let server = try await Server(status: "200 OK", body: content)
        defer { server.stop() }
        let (percents, report) = AsyncStream.makeStream(of: Int.self)

        let file = try await ModelDownloader.download(model(), from: server.address, to: models) { report.yield($0) }
        report.finish()

        #expect(try Data(contentsOf: file) == content)
        #expect(try leftovers() == ["models/model.bin"])
        #expect(server.requestLine == "GET /files/model.bin HTTP/1.1")
        let seen = await percents.reduce(into: [Int]()) { $0.append($1) }
        #expect(seen.last == 100)
        #expect(seen == seen.sorted())
    }

    @Test func removesWhatAKilledAppLeftBehind() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let ready = models.appendingPathComponent(ModelCatalog.turbo.fileName)
        try content.write(to: ready)
        try content.write(to: root.appendingPathComponent("app/\(ModelCatalog.turbo.fileName).download"))
        ModelDownloader.removeLeftovers(for: models)
        #expect(try leftovers() == ["models/\(ModelCatalog.turbo.fileName)"])
    }

    @Test func replacesABrokenFile() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try content.write(to: root.appendingPathComponent("model.bin"))
        try Data("kaputt".utf8).write(to: models.appendingPathComponent("model.bin"))
        let file = try await ModelDownloader.download(model(), from: root, to: models) { _ in }
        #expect(try Data(contentsOf: file) == content)
    }

    @Test func refusesAWrongChecksum() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try content.write(to: root.appendingPathComponent("model.bin"))
        await #expect(throws: ModelDownloader.Problem.wrongFile) {
            try await ModelDownloader.download(model(sha256: "0123"), from: root, to: models) { _ in }
        }
        #expect(try leftovers().isEmpty)
    }

    @Test func refusesAWrongSize() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try content.dropLast().write(to: root.appendingPathComponent("model.bin"))
        await #expect(throws: ModelDownloader.Problem.wrongFile) {
            try await ModelDownloader.download(model(), from: root, to: models) { _ in }
        }
        #expect(try leftovers().isEmpty)
    }

    /// The error page has the right content here, so only the status can give it away.
    @Test func refusesAnErrorPage() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let server = try await Server(status: "404 Not Found", body: content)
        defer { server.stop() }
        await #expect(throws: ModelDownloader.Problem.badResponse) {
            try await ModelDownloader.download(model(), from: server.address, to: models) { _ in }
        }
        #expect(try leftovers().isEmpty)
    }

    @Test func reportsAMissingFile() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        await #expect(throws: (any Error).self) {
            try await ModelDownloader.download(model(), from: root, to: models) { _ in }
        }
        #expect(try leftovers().isEmpty)
    }

    /// The server sends half of the file and then waits, so the download is running when it is cancelled.
    @Test func cancelLeavesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let server = try await Server(status: "200 OK", body: content, sending: content.count / 2)
        defer { server.stop() }
        let (percents, report) = AsyncStream.makeStream(of: Int.self)
        let (wanted, models) = (model(), models)
        let download = Task { try await ModelDownloader.download(wanted, from: server.address, to: models) { report.yield($0) } }

        for await _ in percents { break }
        download.cancel()
        await #expect(throws: CancellationError.self) { try await download.value }
        #expect(try leftovers().isEmpty)
    }

    @Test func cancelAtOnceLeavesNothing() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try content.write(to: root.appendingPathComponent("model.bin"))
        let (wanted, root, models) = (model(), root, models)
        let download = Task { try await ModelDownloader.download(wanted, from: root, to: models) { _ in } }
        download.cancel()
        await #expect(throws: CancellationError.self) { try await download.value }
        #expect(try leftovers().isEmpty)
    }

    /// A cancelled download can end before anyone waits for it. This must not wait forever.
    @Test(.timeLimit(.minutes(1))) func rememberAnEarlyEnd() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let receiver = Receiver(file: root, size: 1) { _ in }
        let session = URLSession(configuration: .ephemeral)
        receiver.urlSession(session, task: session.downloadTask(with: root), didCompleteWithError: URLError(.cancelled))
        await #expect(throws: URLError.self) { try await receiver.wait() }
    }
}

/// Answers every request on 127.0.0.1 in the same way.
private final class Server: @unchecked Sendable {
    private let listener: NWListener
    private let queue = DispatchQueue(label: "test server")
    private var request = ""

    var address: URL { URL(string: "http://127.0.0.1:\(listener.port!.rawValue)/files")! }
    var requestLine: String? { queue.sync { request.components(separatedBy: "\r\n").first } }

    init(status: String, body: Data, sending count: Int? = nil) async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        let head = Data("HTTP/1.1 \(status)\r\nContent-Length: \(body.count)\r\nConnection: close\r\n\r\n".utf8)
        let answer = head + body.prefix(count ?? body.count)
        listener.newConnectionHandler = { [weak self] connection in
            guard let self else { return }
            connection.start(queue: queue)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                self.request = String(decoding: data ?? Data(), as: UTF8.self)
                connection.send(content: answer, completion: .contentProcessed { _ in
                    if count == nil { connection.cancel() }
                })
            }
        }
        try await withCheckedThrowingContinuation { (ready: CheckedContinuation<Void, Error>) in
            listener.stateUpdateHandler = { [listener] state in
                switch state {
                case .ready: ready.resume()
                case .failed(let error): ready.resume(throwing: error)
                default: return
                }
                listener.stateUpdateHandler = nil
            }
            listener.start(queue: queue)
        }
    }

    func stop() { listener.cancel() }
}
#endif
