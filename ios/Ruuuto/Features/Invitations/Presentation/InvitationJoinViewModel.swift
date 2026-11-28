import Foundation
import Observation

/// Manual invitation entry from the home "+" menu: read a pasted link or token,
/// show the group before joining, and hand the result to the shared group selection.
@MainActor
@Observable
final class InvitationJoinViewModel {
    enum Confirmation: Equatable {
        case loading
        case ready(InvitationPreview)
        case joining(InvitationPreview)
        /// Joining failed for a reason other than an invalid or expired invitation.
        case joinFailed(InvitationPreview)
        case invalid
        case expired
        /// The preview could not be loaded, usually because of the network.
        case loadFailed
    }

    var input = "" {
        didSet { if input != oldValue { inputError = nil } }
    }

    private(set) var inputError: InvitationInput.Failure?
    /// Nil while the user is entering the invitation; set once a token has been read.
    private(set) var confirmation: Confirmation?

    let acceptsLinks: Bool

    private let origin: URL?
    private let loadPreview: @MainActor (String) async throws -> InvitationPreview
    private let accept: @MainActor (String) async throws -> InvitationAcceptance
    private let openGroup: @MainActor (InvitationAcceptance, InvitationPreview) async -> Void
    @ObservationIgnored private var token: String?
    @ObservationIgnored private var attemptID: UUID?

    init(
        origin: URL?,
        loadPreview: @escaping @MainActor (String) async throws -> InvitationPreview,
        accept: @escaping @MainActor (String) async throws -> InvitationAcceptance,
        openGroup: @escaping @MainActor (InvitationAcceptance, InvitationPreview) async -> Void
    ) {
        self.origin = InvitationLink.allowedHTTPSOrigin(origin)
        acceptsLinks = self.origin != nil
        self.loadPreview = loadPreview
        self.accept = accept
        self.openGroup = openGroup
    }

    var canSubmitInput: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && confirmation == nil
    }

    func paste(_ text: String) async {
        input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        await submitInput()
    }

    /// Validates the input on the spot. A valid token moves on to the confirmation and loads the preview.
    func submitInput() async {
        guard confirmation == nil else { return }
        switch InvitationInput.token(from: input, origin: origin) {
        case .failure(let failure):
            inputError = failure
        case .success(let token):
            inputError = nil
            self.token = token
            await reloadPreview()
        }
    }

    func reloadPreview() async {
        guard let token, !Task.isCancelled else { return }
        let attempt = UUID()
        attemptID = attempt
        confirmation = .loading

        do {
            let preview = try await loadPreview(token)
            guard attemptID == attempt else { return }
            confirmation = .ready(preview)
        } catch {
            guard attemptID == attempt else { return }
            switch error {
            case InvitationJoinError.invalid: confirmation = .invalid
            case InvitationJoinError.expired: confirmation = .expired
            default: confirmation = .loadFailed
            }
        }
        if attemptID == attempt { attemptID = nil }
    }

    /// Joins the previewed group, or opens it when the user already belongs to it.
    func join() async {
        guard let token, !Task.isCancelled else { return }
        let preview: InvitationPreview
        switch confirmation {
        case .ready(let ready), .joinFailed(let ready):
            preview = ready
        default:
            return
        }

        if preview.alreadyMember {
            await openGroup(InvitationAcceptance(groupID: preview.groupID, membership: .alreadyMember), preview)
            return
        }

        let attempt = UUID()
        attemptID = attempt
        confirmation = .joining(preview)

        do {
            let acceptance = try await accept(token)
            guard attemptID == attempt else { return }
            attemptID = nil
            await openGroup(acceptance, preview)
        } catch {
            guard attemptID == attempt else { return }
            attemptID = nil
            switch error {
            case InvitationJoinError.invalid: confirmation = .invalid
            case InvitationJoinError.expired: confirmation = .expired
            case is CancellationError: confirmation = .ready(preview)
            default: confirmation = .joinFailed(preview)
            }
        }
    }

    /// Returns from the confirmation to the input field, keeping the pasted text.
    func editInput() {
        attemptID = nil
        token = nil
        confirmation = nil
    }
}
