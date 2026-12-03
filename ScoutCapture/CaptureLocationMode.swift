import Foundation

enum CaptureLocationMode: String, CaseIterable, Identifiable {
    case interior = "Interior"
    case exterior = "Exterior"

    var id: String { rawValue }
}
