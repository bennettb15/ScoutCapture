import Foundation
import Supabase

struct SupabaseReportPackageRepository: ReportPackageRepository {
    let client: SupabaseClient

    private struct IDOnly: Decodable { let id: UUID }

    func packageCount(sessionID: UUID) async throws -> Int {
        let rows: [IDOnly] = try await client.from("report_packages")
            .select("id")
            .eq("session_id", value: sessionID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute().value
        return rows.count
    }

    func packageFileCount(sessionID: UUID) async throws -> Int {
        let rows: [IDOnly] = try await client.from("report_package_files")
            .select("id")
            .eq("session_id", value: sessionID.uuidString.lowercased())
            .is("deleted_at", value: nil)
            .execute().value
        return rows.count
    }

    func handoff(_ request: ReportHandoffRequest) async throws -> ReportHandoffResponse {
        do {
            return try await client.functions.invoke(
                "fast-lane-report-handoff", options: .init(body: request)
            )
        } catch let error as FunctionsError {
            switch error {
            case .relayError:
                throw ReportHandoffTransportError(status: "relay_error", message: error.localizedDescription)
            case let .httpError(code, data):
                let response = try? JSONDecoder().decode(ReportHandoffResponse.self, from: data)
                let body = String(data: data, encoding: .utf8)
                let message = response?.error.flatMap { $0.isEmpty ? nil : $0 }
                    ?? body.flatMap { $0.isEmpty ? nil : $0 }
                    ?? error.localizedDescription
                throw ReportHandoffTransportError(status: "http_\(code)", message: message)
            }
        }
    }
}
