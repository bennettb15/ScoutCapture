import Foundation

struct FastRuntimeDraftCandidate {
    let root: URL
    let context: ActiveCaptureContext
    let shots: [FastRuntimeShotRecord]
    let metadataURL: URL
}

/// Finds complete local draft folders after an interrupted index write.
protocol FastRuntimeDraftCandidateReading {
    func readCandidates(at propertyRoot: URL) -> [FastRuntimeDraftCandidate]
}

struct FileFastRuntimeDraftCandidateReader: FastRuntimeDraftCandidateReading {
    func readCandidates(at propertyRoot: URL) -> [FastRuntimeDraftCandidate] {
        let fileManager = FileManager.default
        let roots = (try? fileManager.contentsOfDirectory(
            at: propertyRoot, includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )) ?? []
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return roots.compactMap { root in
            let contextURL = root.appendingPathComponent("Metadata/active-capture-context.json")
            let metadataURL = root.appendingPathComponent("Metadata/fast-lane-shots.json")
            guard let contextData = try? Data(contentsOf: contextURL),
                  let context = try? decoder.decode(ActiveCaptureContext.self, from: contextData),
                  let shotData = try? Data(contentsOf: metadataURL),
                  let shots = try? decoder.decode([FastRuntimeShotRecord].self, from: shotData),
                  !shots.isEmpty,
                  shots.allSatisfy({ shot in
                      fileManager.fileExists(atPath: root.appendingPathComponent(shot.originalRelativePath).path)
                  }) else { return nil }
            return FastRuntimeDraftCandidate(
                root: root, context: context, shots: shots, metadataURL: metadataURL
            )
        }
    }
}
