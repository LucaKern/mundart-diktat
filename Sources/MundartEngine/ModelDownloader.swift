import Foundation
import MundartCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(CryptoKit)
import CryptoKit
#endif

/// Downloads a model of the catalog. This is the only part of the app that goes online.
public enum ModelDownloader {
    public enum Problem: Error { case badResponse, wrongFile, cannotCheck, cannotSave }

    /// Returns the finished file in `folder`. It only gets there complete and with the right checksum.
    /// Until then it is kept next to `folder`, where the app does not look for models.
    /// Cancel the surrounding task to stop the download.
    public static func download(
        _ model: CatalogModel, from base: URL, to folder: URL,
        progress: @escaping @Sendable (_ percent: Int) -> Void
    ) async throws -> URL {
        let unchecked = uncheckedFile(of: model, for: folder)
        defer { try? FileManager.default.removeItem(at: unchecked) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        try await fetch(base.appendingPathComponent(model.fileName), to: unchecked, size: model.size, progress: progress)
        try check(unchecked, against: model)

        // Unlike FileManager's move, rename replaces an old broken file in one step.
        let file = folder.appendingPathComponent(model.fileName)
        guard rename(unchecked.path, file.path) == 0 else { throw Problem.cannotSave }
        return file
    }

    /// Removes what a download left behind when the app was killed.
    public static func removeLeftovers(for folder: URL) {
        for model in ModelCatalog.all { try? FileManager.default.removeItem(at: uncheckedFile(of: model, for: folder)) }
    }

    private static func uncheckedFile(of model: CatalogModel, for folder: URL) -> URL {
        folder.deletingLastPathComponent().appendingPathComponent(model.fileName + ".download")
    }

    private static func fetch(
        _ address: URL, to file: URL, size: Int64, progress: @escaping @Sendable (Int) -> Void
    ) async throws {
        try Task.checkCancellation()
        let receiver = Receiver(file: file, size: size, progress: progress)
        let session = URLSession(configuration: .ephemeral, delegate: receiver, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let task = session.downloadTask(with: address)
        do {
            try await withTaskCancellationHandler {
                task.resume()
                try await receiver.wait()
            } onCancel: {
                task.cancel()
            }
        } catch {
            try Task.checkCancellation() // URLSession has its own error for this
            throw error
        }
    }

    private static func check(_ file: URL, against model: CatalogModel) throws {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        guard (attributes[.size] as? NSNumber)?.int64Value == model.size else { throw Problem.wrongFile }
        #if canImport(CryptoKit)
        guard let input = InputStream(url: file) else { throw Problem.cannotCheck }
        input.open()
        defer { input.close() }
        var hash = SHA256()
        var buffer = [UInt8](repeating: 0, count: 1 << 20)
        while true {
            try Task.checkCancellation()
            let count = input.read(&buffer, maxLength: buffer.count)
            guard count >= 0 else { throw Problem.cannotCheck }
            if count == 0 { break }
            buffer.withUnsafeBytes { hash.update(bufferPointer: UnsafeRawBufferPointer(rebasing: $0[..<count])) }
        }
        let sum = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard sum == model.sha256 else { throw Problem.wrongFile }
        #else
        throw Problem.cannotCheck
        #endif
    }
}

/// URLSession calls this from one queue, one call after the other.
final class Receiver: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let file: URL
    private let size: Int64
    private let progress: @Sendable (Int) -> Void
    private var lastPercent = -1
    private var problem: Error?

    // The end can come before or after `wait`, for example when the download is cancelled at once.
    private let lock = NSLock()
    private var result: Result<Void, Error>?
    private var continuation: CheckedContinuation<Void, Error>?

    init(file: URL, size: Int64, progress: @escaping @Sendable (Int) -> Void) {
        self.file = file
        self.size = size
        self.progress = progress
    }

    /// Returns when the download has ended. Call it once.
    func wait() async throws {
        try await withCheckedThrowingContinuation { continuation in
            lock.lock()
            defer { lock.unlock() }
            if let result { continuation.resume(with: result) } else { self.continuation = continuation }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let percent = min(100, Int(totalBytesWritten * 100 / size))
        guard percent != lastPercent else { return }
        lastPercent = percent
        progress(percent)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        // An error page also counts as a finished download. Files on disk have no status.
        if let response = downloadTask.response as? HTTPURLResponse, response.statusCode != 200 {
            problem = ModelDownloader.Problem.badResponse
            return
        }
        do {
            // URLSession deletes its own file as soon as this function returns.
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.moveItem(at: location, to: file)
        } catch {
            problem = error
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let result: Result<Void, Error> = (error ?? problem).map { .failure($0) } ?? .success(())
        lock.lock()
        defer { lock.unlock() }
        if let continuation { continuation.resume(with: result) } else { self.result = result }
    }
}
