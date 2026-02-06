import Foundation
import MyMeBotCore
import Observation

@Observable
final class ModelDownloadService: NSObject, @unchecked Sendable {
    var state: ModelDownloadState = .notStarted

    private let modelInfo: ModelInfo
    private let documentsDir: URL
    private var downloadTask: URLSessionDownloadTask?
    private var resumeData: Data?
    private var urlSession: URLSession!

    init(
        modelInfo: ModelInfo = defaultModelInfo(),
        documentsDir: URL? = nil
    ) {
        self.modelInfo = modelInfo
        self.documentsDir = documentsDir
            ?? FileManager.default.urls(
                for: .documentDirectory, in: .userDomainMask
            )[0]
        super.init()
        let config = URLSessionConfiguration.default
        config.allowsCellularAccess = true
        self.urlSession = URLSession(
            configuration: config,
            delegate: self,
            delegateQueue: .main
        )
    }

    var modelPath: URL {
        modelFilePath(
            filename: modelInfo.filename,
            in: documentsDir
        )
    }

    var isDownloaded: Bool {
        guard FileManager.default.fileExists(
            atPath: modelPath.path
        ) else {
            return false
        }
        let size = (try? FileManager.default.attributesOfItem(
            atPath: modelPath.path
        )[.size] as? Int64) ?? 0
        return size > 1_000_000
    }

    func checkExistingModel() {
        if isDownloaded {
            state = .ready
        }
    }

    func startDownload() {
        if let resumeData {
            downloadTask = urlSession.downloadTask(
                withResumeData: resumeData
            )
        } else {
            print("[Download] Starting: \(modelInfo.downloadURL)")
            downloadTask = urlSession.downloadTask(
                with: modelInfo.downloadURL
            )
        }
        state = .downloading(progress: 0.0)
        downloadTask?.resume()
        print("[Download] Task resumed")
    }

    func cancelDownload() {
        downloadTask?.cancel { [weak self] data in
            self?.resumeData = data
        }
        state = .notStarted
    }
}

// MARK: - URLSessionDownloadDelegate

extension ModelDownloadService: URLSessionDownloadDelegate {
    func urlSession(
        _: URLSession,
        downloadTask _: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        print("[Download] Finished downloading to: \(location)")
        state = .verifying
        do {
            try? FileManager.default.removeItem(at: modelPath)
            try FileManager.default.moveItem(
                at: location, to: modelPath
            )
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func urlSession(
        _: URLSession,
        downloadTask _: URLSessionDownloadTask,
        didWriteData _: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = Double(totalBytesWritten)
            / Double(totalBytesExpectedToWrite)
        print("[Download] \(totalBytesWritten)/\(totalBytesExpectedToWrite)")
        state = .downloading(progress: progress)
    }

    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        didCompleteWithError error: (any Error)?
    ) {
        if let error {
            print("[Download] Error: \(error)")
            let nsError = error as NSError
            if nsError.code == NSURLErrorCancelled {
                return
            }
            if let data = nsError.userInfo[
                NSURLSessionDownloadTaskResumeData
            ] as? Data {
                resumeData = data
            }
            state = .failed(error.localizedDescription)
        }
    }
}
