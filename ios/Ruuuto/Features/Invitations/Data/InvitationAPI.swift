import Foundation
import Supabase

struct InvitationAPI: Sendable {
    let client: SupabaseClient

    func issue(groupID: UUID) async throws -> String {
        _ = try await client.auth.session
        try Task.checkCancellation()
        let response: IssuedInvitation = try await client
            .rpc("ruuuto_issue_invitation", params: IssueParameters(groupID: groupID))
            .execute()
            .value
        return response.token
    }

    func accept(token: String) async throws -> InvitationAcceptance {
        _ = try await client.auth.session
        try Task.checkCancellation()
        do {
            let response: AcceptedInvitation = try await client
                .rpc("ruuuto_accept_invitation", params: AcceptParameters(token: token))
                .execute()
                .value
            return InvitationAcceptance(
                groupID: response.groupID,
                membership: response.joined ? .joined : .alreadyMember
            )
        } catch let error as PostgrestError {
            switch error.code {
            case "RC003": throw InvitationJoinError.invalid
            case "RC004": throw InvitationJoinError.expired
            default: throw error
            }
        }
    }

    func preview(token: String) async throws -> InvitationPreview {
        _ = try await client.auth.session
        try Task.checkCancellation()
        do {
            let response: PreviewedInvitation = try await client
                .rpc("ruuuto_preview_invitation", params: AcceptParameters(token: token))
                .execute()
                .value
            return response.model
        } catch let error as PostgrestError {
            switch error.code {
            case "RC003": throw InvitationJoinError.invalid
            case "RC004": throw InvitationJoinError.expired
            default: throw error
            }
        }
    }

    private struct IssueParameters: Encodable {
        let groupID: UUID

        enum CodingKeys: String, CodingKey {
            case groupID = "p_group_id"
        }
    }

    private struct AcceptParameters: Encodable {
        let token: String

        enum CodingKeys: String, CodingKey {
            case token = "p_token"
        }
    }

    private struct IssuedInvitation: Decodable {
        let token: String
    }

    private struct PreviewedInvitation: Decodable {
        struct Member: Decodable {
            let displayName: String

            enum CodingKeys: String, CodingKey {
                case displayName = "display_name"
            }
        }

        let groupID: UUID
        let name: String
        let memberCount: Int
        let members: [Member]
        let alreadyMember: Bool
        let expiresAt: InvitationTimestamp?

        enum CodingKeys: String, CodingKey {
            case groupID = "group_id"
            case name
            case memberCount = "member_count"
            case members
            case alreadyMember = "already_member"
            case expiresAt = "expires_at"
        }

        var model: InvitationPreview {
            InvitationPreview(
                groupID: groupID,
                name: name,
                memberCount: memberCount,
                members: members.prefix(InvitationPreview.maximumMembers).map {
                    InvitationPreview.Member(displayName: $0.displayName)
                },
                alreadyMember: alreadyMember,
                expiresAt: expiresAt?.value
            )
        }
    }

    /// Reads `expires_at` as an ISO 8601 string with an offset, such as `2026-11-30T12:00:00Z`.
    private struct InvitationTimestamp: Decodable {
        private static let wholeSeconds = Date.ISO8601FormatStyle()
        private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

        let value: Date

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let timestamp = try container.decode(String.self)
            guard let date = (try? Self.wholeSeconds.parse(timestamp)) ?? (try? Self.fractional.parse(timestamp)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Expected an ISO 8601 timestamp.")
            }
            value = date
        }
    }

    private struct AcceptedInvitation: Decodable {
        let groupID: UUID
        let joined: Bool

        enum CodingKeys: String, CodingKey {
            case groupID = "group_id"
            case joined
        }
    }
}
