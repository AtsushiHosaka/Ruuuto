import SwiftUI

@main
struct RuuutoApp: App {
    // Built once per process. SwiftUI can re-run view initializers, and a Supabase client that is
    // created and then discarded can crash while its token refresh is still running.
    private static let configuration = AppConfiguration()
    private static let session = configuration.map { SessionModel(configuration: $0) }

    @UIApplicationDelegateAdaptor private var notifications: NotificationAppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            AuthenticationView(
                session: Self.session,
                invitationOrigin: Self.configuration?.invitationOrigin,
                notificationDelegate: notifications
            )
                .onChange(of: scenePhase) {
                    if scenePhase == .active {
                        Task { await notifications.refreshAuthorization() }
                    }
                }
        }
    }
}
