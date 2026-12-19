import Foundation
import CryptoKit
import Supabase

nonisolated struct GalleryOriginal: Equatable, Encodable, Sendable {
    let id: String
    let capturedAt: String
    let size: Int
    let sha256: String
    let building: String?
    let elevation: String?
    let detailType: String?
    let angleIndex: Int?
    let locationMode: String?
    let lens: String?
    let latitude: Double?
    let longitude: Double?
    let isFlagged: Bool?
    let detailNote: String?
    let priority: String?
    let trade: String?

    nonisolated static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    nonisolated init(record: FastRuntimeShotRecord, data: Data) throws {
        guard data.starts(with: [255,216,255]) else { throw CocoaError(.fileReadCorruptFile) }
        id = record.id.uuidString.lowercased()
        capturedAt = ISO8601DateFormatter().string(from: record.capturedAt)
        size = data.count
        sha256 = Self.hash(data)
        let m = record.metadataContext
        building = m?.building
        elevation = m?.elevation
        detailType = m?.detailType
        angleIndex = m?.angleIndex
        locationMode = m?.locationMode
        lens = m?.lens
        latitude = m?.latitude
        longitude = m?.longitude
        isFlagged = m?.isFlagged
        detailNote = m?.detailNote
        priority = m?.priority
        trade = m?.trade
    }
}

protocol GalleryRecoveryServing {
    func preservedOriginals(_ key: DraftIdentity, device: String) async throws -> [String: String]
    func galleryRecovery(_ key: DraftIdentity, device: String, action: String,
                         photos: [GalleryOriginal]?) async throws -> String
}

extension GalleryRecoveryServing {
    func galleryRecovery(_ key: DraftIdentity, device: String, action: String) async throws -> String {
        try await galleryRecovery(key, device: device, action: action, photos: nil)
    }
}

extension SupabasePropertyStatusRepository: GalleryRecoveryServing {
    func preservedOriginals(_ key: DraftIdentity, device: String) async throws -> [String: String] {
        try await client.rpc("recovery_originals", params: [
            "pid": key.propertyID.uuidString, "sid": key.sessionID.uuidString, "device": device
        ]).execute().value
    }

    private struct Request: Encodable {
        let pid: UUID
        let sid: UUID
        let device: String
        let action: String
        let photos: [GalleryOriginal]?
    }

    func galleryRecovery(_ key: DraftIdentity, device: String, action: String,
                         photos: [GalleryOriginal]? = nil) async throws -> String {
        let request = Request(pid: key.propertyID, sid: key.sessionID, device: device, action: action, photos: photos)
        return try await client.rpc("gallery_recovery", params: request).execute().value
    }
}

enum GalleryRecovery {
    static let bucket = "scoutcapture-recovered"

    // Re-read the exact files, including on a retry after an ambiguous finish.
    // Never retire a folder with an unaccounted original.
    nonisolated static func inventory(folder: URL, key: DraftIdentity, expected: Int) throws -> [(URL, GalleryOriginal)] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let data = try Data(contentsOf: folder.appendingPathComponent("Metadata/fast-lane-shots.json"))
        let shots = try decoder.decode([FastRuntimeShotRecord].self, from: data)
        let originals = folder.appendingPathComponent("Originals", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: originals.path)
        guard expected > 0, shots.count == expected, names.count == expected,
              Set(shots.map(\.id)).count == expected,
              Set(shots.map { URL(fileURLWithPath: $0.originalRelativePath).lastPathComponent }) == Set(names)
        else { throw CocoaError(.fileReadCorruptFile) }
        return try shots.sorted { $0.id.uuidString < $1.id.uuidString }.map { shot in
            let url = folder.appendingPathComponent(shot.originalRelativePath)
            guard shot.propertyID == key.propertyID, shot.sessionID == key.sessionID,
                  url.resolvingSymlinksInPath().deletingLastPathComponent().path == originals.resolvingSymlinksInPath().path,
                  originals.resolvingSymlinksInPath().deletingLastPathComponent().path == folder.resolvingSymlinksInPath().path
            else { throw CocoaError(.fileReadCorruptFile) }
            return (url, try GalleryOriginal(record: shot, data: Data(contentsOf: url)))
        }
    }

    static func archive(folder: URL, key: DraftIdentity, count: Int,
                        preserved: [String: String] = [:],
                        request: (String, [GalleryOriginal]) async throws -> String,
                        upload: (String, URL) async throws -> Void,
                        download: (String) async throws -> Data) async throws {
        let files = try await Task.detached(priority: .utility) {
            try inventory(folder: folder, key: key, expected: count)
        }.value
        let photos = files.map { $0.1 }
        let result = try await request("stage", photos)
        guard result == "staged" || result == "stored" else { throw CocoaError(.fileWriteUnknown) }
        for (url, photo) in files {
            try Task.checkCancellation()
            let sid = key.sessionID.uuidString.lowercased()
            let identity = "\(photo.id)-\(photo.sha256)"
            let existing = preserved[identity]
            if let existing {
                guard existing.hasPrefix("sessions/\(sid)/shots/\(photo.id)/"),
                      !existing.split(separator: "/").contains("..") else { throw CocoaError(.fileReadCorruptFile) }
            }
            let path = existing ?? "\(sid)/\(identity).jpg"
            if existing == nil && result == "staged" {
                // Immutable object. A retry may find the previous upload already there.
                do { try await upload(path, url) } catch { try Task.checkCancellation() }
            }
            let bytes = try await download(path)
            guard bytes.count == photo.size, await Task.detached(priority: .utility, operation: {
                GalleryOriginal.hash(bytes)
            }).value == photo.sha256 else { throw CocoaError(.fileReadCorruptFile) }
        }
        let unchanged = try await Task.detached(priority: .utility) {
            try inventory(folder: folder, key: key, expected: count).map { $0.1 } == photos
        }.value
        guard unchanged, try await request("finish", photos) == "stored" else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
