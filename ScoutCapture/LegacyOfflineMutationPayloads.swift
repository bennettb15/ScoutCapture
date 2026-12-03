import Foundation

// Keep these Codable shapes stable for queued mutations saved by earlier app builds.

struct QueuedPropertyMutationPayload: Codable {
    let property: SupabasePropertyPayload
}

struct QueuedSessionMutationPayload: Codable {
    let property: SupabasePropertyPayload
    let session: SupabaseSessionPayload
}

struct SupabasePropertyPayload: Codable {
    let id: UUID
    let orgID: UUID
    let captureProfile: String?
    let clientName: String?
    let clientEmail: String?
    let clientPhone: String?
    let name: String
    let addressLine1: String?
    let city: String?
    let state: String?
    let postalCode: String?
    let isArchived: Bool
    let updatedBy: UUID?

    init(
        id: UUID,
        orgID: UUID,
        captureProfile: String? = nil,
        clientName: String?,
        clientEmail: String?,
        clientPhone: String?,
        name: String,
        addressLine1: String?,
        city: String?,
        state: String?,
        postalCode: String?,
        isArchived: Bool = false,
        updatedBy: UUID? = nil
    ) {
        self.id = id
        self.orgID = orgID
        self.captureProfile = captureProfile
        self.clientName = clientName
        self.clientEmail = clientEmail
        self.clientPhone = clientPhone
        self.name = name
        self.addressLine1 = addressLine1
        self.city = city
        self.state = state
        self.postalCode = postalCode
        self.isArchived = isArchived
        self.updatedBy = updatedBy
    }

    var propertyWriteRecord: PropertyWriteRecord {
        PropertyWriteRecord(
            id: id,
            organizationID: orgID,
            captureProfile: captureProfile,
            clientName: clientName,
            clientEmail: clientEmail,
            clientPhone: clientPhone,
            name: name,
            addressLine1: addressLine1,
            city: city,
            state: state,
            postalCode: postalCode,
            isArchived: isArchived,
            updatedBy: updatedBy
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case captureProfile = "capture_profile"
        case clientName = "client_name"
        case clientEmail = "client_email"
        case clientPhone = "client_phone"
        case name
        case addressLine1 = "address_line1"
        case city
        case state
        case postalCode = "postal_code"
        case isArchived = "is_archived"
        case updatedBy = "updated_by"
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        orgID = try values.decode(UUID.self, forKey: .orgID)
        captureProfile = try values.decodeIfPresent(String.self, forKey: .captureProfile)
        clientName = try values.decodeIfPresent(String.self, forKey: .clientName)
        clientEmail = try values.decodeIfPresent(String.self, forKey: .clientEmail)
        clientPhone = try values.decodeIfPresent(String.self, forKey: .clientPhone)
        name = try values.decode(String.self, forKey: .name)
        addressLine1 = try values.decodeIfPresent(String.self, forKey: .addressLine1)
        city = try values.decodeIfPresent(String.self, forKey: .city)
        state = try values.decodeIfPresent(String.self, forKey: .state)
        postalCode = try values.decodeIfPresent(String.self, forKey: .postalCode)
        isArchived = try values.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        updatedBy = try values.decodeIfPresent(UUID.self, forKey: .updatedBy)
    }
}






struct SupabaseSessionPayload: Codable {
    let id: UUID
    let orgID: UUID
    let propertyID: UUID
    let title: String?
    let status: String
    let startedAt: String
    let completedAt: String?
    let exportedAt: String?
    let isSealed: Bool?
    let firstDeliveredAt: String?
    let reExportExpiresAt: String?
    let captureProfile: String?
    let updatedBy: UUID?
    let lockedByUserID: UUID?
    let lockedByDeviceID: String?
    let lockedAt: String?
    let coordinationTier1Snapshot: String?

    var sessionWriteRecord: SessionWriteRecord {
        SessionWriteRecord(
            id: id,
            organizationID: orgID,
            propertyID: propertyID,
            title: title,
            status: status,
            startedAt: startedAt,
            completedAt: completedAt,
            exportedAt: exportedAt,
            isSealed: isSealed,
            firstDeliveredAt: firstDeliveredAt,
            reExportExpiresAt: reExportExpiresAt,
            captureProfile: captureProfile,
            updatedBy: updatedBy,
            lockedByUserID: lockedByUserID,
            lockedByDeviceID: lockedByDeviceID,
            lockedAt: lockedAt,
            coordinationTier1Snapshot: coordinationTier1Snapshot
        )
    }

    enum CodingKeys: String, CodingKey {
        case id
        case orgID = "org_id"
        case propertyID = "property_id"
        case title
        case status
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case exportedAt = "exported_at"
        case isSealed = "is_sealed"
        case firstDeliveredAt = "first_delivered_at"
        case reExportExpiresAt = "re_export_expires_at"
        case captureProfile = "capture_profile"
        case updatedBy = "updated_by"
        case lockedByUserID = "locked_by_user_id"
        case lockedByDeviceID = "locked_by_device_id"
        case lockedAt = "locked_at"
        case coordinationTier1Snapshot = "coordination_tier1_snapshot"
    }
}
