import Foundation

/// Writes the local diagnostic trace for snapshot cloud-status changes.
protocol SnapshotStatusTraceRecording {
    func append(_ line: String) throws
}

struct LocalSnapshotStatusTraceRecorder: SnapshotStatusTraceRecording {
    var fileManager: FileManager = .default

    func append(_ line: String) throws {
        guard let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        let logURL = documentsURL.appendingPathComponent(
            "session-snapshot-upload-status-events.log",
            isDirectory: false
        )
        if !fileManager.fileExists(atPath: logURL.path) {
            try Data().write(to: logURL, options: .atomic)
        }
        let handle = try FileHandle(forWritingTo: logURL)
        defer { try? handle.close() }
        try handle.seekToEnd()
        handle.write(Data((line + "\n").utf8))
    }
}
