import Foundation

enum FastLaneMetadataOptions {
    nonisolated static let defaultBuildingOptions = ["B1", "B2", "B3", "B4", "B5", "Add"]
    nonisolated static let defaultTradeOptions = [
        "Masonry", "Roofing", "Siding", "Windows", "Doors", "Stucco", "Foundation",
        "Framing", "Electrical", "Plumbing", "HVAC", "Landscaping", "Interior Finish"
    ]

    nonisolated static func buildingCode(from option: String) -> String {
        let trimmed = option.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let rawCode: String
        if let dashRange = trimmed.range(of: "-") {
            rawCode = String(trimmed[..<dashRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            rawCode = trimmed
        }
        if rawCode.compare("add", options: .caseInsensitive) == .orderedSame {
            return "Add"
        }
        return rawCode.uppercased()
    }

    nonisolated static func buildingDisplayName(for option: String) -> String {
        let trimmed = option.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains(" - ") { return trimmed }
        let code = buildingCode(from: trimmed)
        if code == "Add" { return "Add - Additional" }
        if code.hasPrefix("B") {
            let suffix = code.dropFirst()
            if !suffix.isEmpty, suffix.allSatisfy(\.isNumber) {
                return "\(code) - Building \(suffix)"
            }
        }
        return code
    }

    static func loadBuildingOptions(store: any FastLaneBuildingOptionStoring) -> [String] {
        guard let decoded = store.load() else {
            return defaultBuildingOptions
        }
        let cleaned = decoded.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return cleaned.isEmpty ? defaultBuildingOptions : cleaned
    }

    static func persistBuildingOptions(
        _ options: [String],
        selectedBuilding: inout String,
        store: any FastLaneBuildingOptionStoring
    ) {
        let cleaned = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let final = cleaned.isEmpty ? defaultBuildingOptions : cleaned
        let selectedCode = buildingCode(from: selectedBuilding)
        selectedBuilding = final.contains(where: { buildingCode(from: $0) == selectedCode })
            ? selectedCode
            : buildingCode(from: final[0])
        store.save(final)
    }

    nonisolated static func tradeKey(_ value: String?) -> String {
        (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .lowercased()
    }

    nonisolated static func canonicalTradeLabel(_ value: String?, preferredOptions: [String] = []) -> String {
        let trimmed = (value ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let key = tradeKey(trimmed)
        guard !key.isEmpty else { return "" }
        if let builtIn = defaultTradeOptions.first(where: { tradeKey($0) == key }) { return builtIn }
        if let preferred = preferredOptions.first(where: { tradeKey($0) == key }) {
            return preferred.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    nonisolated static func canonicalTradeOptions(_ values: [String], selectedTrade: String? = nil) -> [String] {
        var output: [String] = []
        var seen: Set<String> = []
        func append(_ raw: String?) {
            let canonical = canonicalTradeLabel(raw, preferredOptions: output)
            let key = tradeKey(canonical)
            guard !key.isEmpty, seen.insert(key).inserted else { return }
            output.append(canonical)
        }
        values.forEach { append($0) }
        append(selectedTrade)
        return output
    }

    static func loadTradeOptions(selectedTrade: String?, store: any FastLaneTradeOptionStoring) -> [String] {
        guard let decoded = store.load() else {
            return canonicalTradeOptions(defaultTradeOptions, selectedTrade: selectedTrade)
        }
        let cleaned = canonicalTradeOptions(decoded, selectedTrade: selectedTrade)
        return cleaned.isEmpty ? defaultTradeOptions : cleaned
    }

    static func persistTradeOptions(
        _ options: inout [String],
        selectedTrade: inout String,
        store: any FastLaneTradeOptionStoring
    ) {
        let cleaned = canonicalTradeOptions(options, selectedTrade: selectedTrade)
        options = cleaned.isEmpty ? defaultTradeOptions : cleaned
        selectedTrade = canonicalTradeLabel(selectedTrade, preferredOptions: options)
        if !selectedTrade.isEmpty,
           options.contains(where: { tradeKey($0) == tradeKey(selectedTrade) }) == false {
            selectedTrade = ""
        }
        store.save(options)
    }
}
