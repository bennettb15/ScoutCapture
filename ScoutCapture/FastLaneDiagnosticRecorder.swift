import Foundation

/// Records fast-camera timing traces without exposing file writes to the view.
protocol FastLaneDiagnosticRecording: Sendable {
    func recordReady(propertyID: UUID, event: String)
    func recordOpen(_ line: String)
}

final class LocalFastLaneDiagnosticRecorder: FastLaneDiagnosticRecording, @unchecked Sendable {
    private let queue = DispatchQueue(label: "ScoutCapture.FastLaneDiagnostics", qos: .utility)
    private let readyURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("fast-lane-ready-interaction.txt", isDirectory: false)
    private let openURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("fast-lane-open-diagnostic.txt", isDirectory: false)

    func recordReady(propertyID: UUID, event: String) {
        #if DEBUG
        let timestamp = Int(Date().timeIntervalSince1970 * 1_000)
        let line = "time=\(timestamp) property=\(propertyID.uuidString) event=\(event)\n"
        queue.async { [readyURL] in
            if !FileManager.default.fileExists(atPath: readyURL.path) {
                FileManager.default.createFile(atPath: readyURL.path, contents: nil)
            }
            guard let handle = try? FileHandle(forWritingTo: readyURL) else { return }
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            handle.closeFile()
        }
        #endif
    }

    func recordOpen(_ line: String) {
        #if DEBUG
        queue.async { [openURL] in
            try? Data(line.utf8).write(to: openURL, options: .atomic)
        }
        #endif
    }
}
