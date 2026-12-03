import Foundation
import MapKit
import SwiftUI
import UIKit

enum HubPhoneAction {
    case call
    case message
}

/// Platform boundary for Session View's Maps, call, and message actions.
protocol HubExternalActionServing {
    @MainActor func openMaps(address: String) async -> Bool
    @MainActor func openPhone(_ action: HubPhoneAction, number: String) -> Bool
}

struct LiveHubExternalActionService: HubExternalActionServing {
    static func addressQuery(_ raw: String?) -> String? {
        let address = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleaned = address
            .replacingOccurrences(of: ", United States", with: "", options: [.caseInsensitive, .anchored, .backwards], range: nil)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }

    static func phoneDigits(_ raw: String?) -> String? {
        let digits = (raw ?? "").filter(\.isNumber)
        return digits.count >= 7 ? digits : nil
    }

    static func mapsURL(address: String) -> URL? {
        let query = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return encoded.isEmpty ? nil : URL(string: "http://maps.apple.com/?q=\(encoded)")
    }

    static func phoneURL(_ action: HubPhoneAction, number: String) -> URL? {
        guard let digits = phoneDigits(number) else { return nil }
        switch action {
        case .call: return URL(string: "tel://\(digits)")
        case .message: return URL(string: "sms://\(digits)")
        }
    }

    @MainActor
    func openMaps(address: String) async -> Bool {
        do {
            if #available(iOS 26.0, *) {
                guard let request = MKGeocodingRequest(addressString: address) else { return false }
                let items = try await request.mapItems
                guard !items.isEmpty else { return false }
            } else {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = address
                let response = try await MKLocalSearch(request: request).start()
                guard !response.mapItems.isEmpty else { return false }
            }
            guard let url = Self.mapsURL(address: address) else { return false }
            _ = await UIApplication.shared.open(url)
            return true
        } catch {
            return false
        }
    }

    @MainActor
    func openPhone(_ action: HubPhoneAction, number: String) -> Bool {
        guard let url = Self.phoneURL(action, number: number),
              UIApplication.shared.canOpenURL(url) else { return false }
        UIApplication.shared.open(url)
        return true
    }
}

private struct HubExternalActionServiceKey: EnvironmentKey {
    static let defaultValue: any HubExternalActionServing = LiveHubExternalActionService()
}

extension EnvironmentValues {
    var hubExternalActionService: any HubExternalActionServing {
        get { self[HubExternalActionServiceKey.self] }
        set { self[HubExternalActionServiceKey.self] = newValue }
    }
}
