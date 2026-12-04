import Foundation

enum PropertyCreationRequirements {
    enum Field: Equatable {
        case primaryContact
        case name
        case street
        case city
        case state
        case zip
    }

    static func firstInvalidField(
        primaryContact: String,
        name: String,
        street: String,
        city: String,
        state: String,
        zip: String
    ) -> Field? {
        if primaryContact.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .primaryContact }
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .name }
        if street.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .street }
        if city.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .city }
        let trimmedState = state.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedState.count != 2 || !trimmedState.allSatisfy(\.isLetter) { return .state }
        let trimmedZip = zip.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedZip.count != 5 || !trimmedZip.allSatisfy(\.isNumber) { return .zip }
        return nil
    }
}
