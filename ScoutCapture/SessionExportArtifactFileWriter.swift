import Foundation

/// Writes the validated session metadata and CSV files into an export staging folder.
protocol SessionExportArtifactFileWriting {
    func write(
        sessionData: Data,
        validationData: Data,
        csvFiles: [(filename: String, data: Data)],
        in exportRoot: URL
    ) throws
}

struct LocalSessionExportArtifactFileWriter: SessionExportArtifactFileWriting {
    func write(
        sessionData: Data,
        validationData: Data,
        csvFiles: [(filename: String, data: Data)],
        in exportRoot: URL
    ) throws {
        try sessionData.write(to: exportRoot.appendingPathComponent("session.json"), options: .atomic)
        try validationData.write(to: exportRoot.appendingPathComponent("validation.txt"), options: .atomic)
        for csvFile in csvFiles {
            try csvFile.data.write(to: exportRoot.appendingPathComponent(csvFile.filename), options: .atomic)
        }
    }
}
