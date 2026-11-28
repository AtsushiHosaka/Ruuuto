import Foundation

/// What the invitee sees before joining. Returned by the server for a valid, unexpired invitation.
struct InvitationPreview: Equatable, Sendable {
    struct Member: Equatable, Sendable {
        let displayName: String

        /// The first letter of the display name, or nil when the name is blank.
        var initial: String? {
            displayName.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() }
        }
    }

    /// The server returns at most this many members for the avatar row.
    static let maximumMembers = 6

    let groupID: UUID
    let name: String
    let memberCount: Int
    let members: [Member]
    let alreadyMember: Bool
    let expiresAt: Date?
}

/// Reads an invitation token from text the user pasted: a full invitation link or the token alone.
enum InvitationInput {
    enum Failure: Error, Equatable {
        /// Nothing was entered.
        case empty
        /// The text is neither an invitation link for the configured host nor a token.
        case malformed
        /// The text is a link, but this build has no invitation host to check it against.
        case linkUnavailable
    }

    static func token(from text: String, origin: URL?) -> Result<String, Failure> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.empty) }

        if trimmed.contains("://") || trimmed.lowercased().hasPrefix("http") {
            guard let origin = InvitationLink.allowedHTTPSOrigin(origin) else { return .failure(.linkUnavailable) }
            guard let url = URL(string: trimmed),
                  let link = InvitationLink(url: url, allowedOrigin: origin, pathPrefix: InvitationLink.pathPrefix)
            else { return .failure(.malformed) }
            return .success(link.token)
        }

        guard InvitationLink.isAllowedToken(trimmed) else { return .failure(.malformed) }
        return .success(trimmed)
    }
}
