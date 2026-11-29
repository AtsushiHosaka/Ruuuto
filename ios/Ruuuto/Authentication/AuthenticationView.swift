import SwiftUI

struct AuthenticationView: View {
    /// `nil` when the app's configuration is missing or invalid.
    let session: SessionModel?
    let invitationOrigin: URL?
    let notificationDelegate: NotificationAppDelegate

    @State private var pendingInvitation: InvitationLink?

    var body: some View {
        if let session {
            NavigationStack {
                switch session.state {
                case .restoring:
                    ProgressView {
                        Text("auth.session.restoring", tableName: "Authentication")
                    }
                case .signedOut:
                    LoginView(signIn: session.signIn, signUp: session.signUp)
                case .signedIn(let userID):
                    SignedInView(
                        session: session,
                        userID: userID,
                        invitationOrigin: invitationOrigin,
                        pendingInvitation: $pendingInvitation,
                        notificationDelegate: notificationDelegate
                    )
                        .id(userID)
                }
            }
            .task { await session.observe() }
            .task(id: session.userID) { await session.profile.refresh() }
            .onChange(of: session.state) {
                if case .signedOut = session.state {
                    notificationDelegate.pauseRemoteDelivery()
                }
            }
            .onOpenURL { url in
                guard let invitationOrigin,
                      let link = InvitationLink(url: url, allowedOrigin: invitationOrigin,
                                                pathPrefix: InvitationLink.pathPrefix) else { return }
                pendingInvitation = link
            }
        } else {
            ContentUnavailableView {
                Label {
                    Text("auth.configuration.missing.title", tableName: "Authentication")
                } icon: {
                    Image(systemName: "gear")
                }
            } description: {
                Text("auth.configuration.missing.help", tableName: "Authentication")
            }
        }
    }
}
