import Foundation

extension SignedInWorkspace {
    func receiveInvitation(_ url: URL) {
        guard isCurrentSession, let invitation else { return }
        invitation.setSignedInUser(userID)
        invitation.receive(url)
        clearInvitationAcceptance()
        guard invitation.state == .ready else { return }
        navigate(to: .invitation)
    }

    func acceptInvitation() async {
        guard isCurrentSession, case .invitation = destination, let invitation else { return }
        await invitation.accept()
        guard isCurrentSession, !Task.isCancelled, case .invitation = destination,
              let acceptance = invitation.takeAcceptance() else { return }
        openAcceptedInvitation(acceptance)
        await groups.refresh()
    }

    var invitationJoin: InvitationJoinViewModel? {
        guard case .joinInvitation(_, let model) = destination else { return nil }
        return model
    }

    /// Opens manual invitation entry from the home "+" menu. Works with a token alone even
    /// when no invitation host is configured; links are read only when the host is set.
    func showInvitationEntry() {
        guard isCurrentSession else { return }
        let joinID = UUID()
        let api = InvitationAPI(client: session.client)
        let model = InvitationJoinViewModel(
            origin: invitationShare.origin,
            loadPreview: { try await api.preview(token: $0) },
            accept: { try await api.accept(token: $0) },
            openGroup: { [weak self] acceptance, preview in
                guard let self, self.isCurrentSession,
                      case .joinInvitation(joinID, _) = self.destination else { return }
                if acceptance.groupID == preview.groupID {
                    self.groups.selectGroup(BoardGroup(id: preview.groupID, name: preview.name))
                }
                self.openAcceptedInvitation(acceptance)
                await self.groups.refresh()
            }
        )
        clearInvitationAcceptance()
        navigate(to: .joinInvitation(id: joinID, model: model))
    }

    func closeInvitationEntry() {
        guard case .joinInvitation = destination else { return }
        returnToSelectedBoard()
    }

    func showInvitationSharing() {
        guard isCurrentSession, let groupID = groups.selectedID,
              groups.groups.contains(where: { $0.id == groupID }) else { return }
        invitationShare.selectGroup(groupID)
        navigate(to: .inviteSharing)
    }

    func shareInvitation() {
        guard isCurrentSession, case .inviteSharing = destination, let url = invitationShare.shareURL else { return }
        sharedInvitation = SharedInvitation(url: url)
    }

    func closeInvitation() {
        switch destination {
        case .invitation, .inviteSharing:
            returnToSelectedBoard()
        default:
            break
        }
    }
}
