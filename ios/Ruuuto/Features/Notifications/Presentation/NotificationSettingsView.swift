import SwiftUI
import UserNotifications

struct NotificationSettingsView: View {
    let viewModel: NotificationSettingsViewModel
    let close: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    permissionRow
                    feedback
                    example
                        .padding(.top, 28)
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(RuuutoPalette.ink)
        .background(RuuutoPalette.page.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        // Runs when the screen appears and each time the app returns from the Settings app.
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await viewModel.refreshAuthorization()
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: close) {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("notifications.settings.action.back", tableName: "Notifications"))
            .accessibilityIdentifier("notificationSettings.back")

            Text("notifications.settings.title", tableName: "Notifications")
                .font(RuuutoType.rounded(.title3))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    // MARK: - Permission

    /// The iOS permission only. APNs registration and device sync are reported separately.
    private enum Permission {
        case checking
        case notDetermined
        case denied
        case allowed
        case unknown

        init(_ status: UNAuthorizationStatus?) {
            self = switch status {
            case nil: .checking
            case .notDetermined: .notDetermined
            case .denied: .denied
            case .authorized, .provisional, .ephemeral: .allowed
            @unknown default: .unknown
            }
        }

        var caption: LocalizedStringKey {
            switch self {
            case .checking: "notifications.settings.status.checking"
            case .notDetermined: "notifications.settings.status.not_determined"
            case .denied: "notifications.settings.status.denied"
            case .allowed: "notifications.settings.status.allowed"
            case .unknown: "notifications.settings.status.unknown"
            }
        }
    }

    private var permission: Permission { Permission(viewModel.authorizationStatus) }

    private var permissionRow: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 14))

        return layout {
            HStack(spacing: 14) {
                Image(systemName: "bell")
                    .font(.title3)
                    .foregroundStyle(RuuutoPalette.soft)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("notifications.settings.topic_updates", tableName: "Notifications")
                        .font(RuuutoType.rounded(.headline))
                    Text(permission.caption, tableName: "Notifications")
                        .font(bodyFont)
                        .foregroundStyle(RuuutoPalette.sub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("notificationSettings.status")

            permissionAction
        }
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .padding(.vertical, 10)
        .overlay(alignment: .top) { rule }
        .overlay(alignment: .bottom) { rule }
    }

    private var rule: some View {
        Rectangle()
            .fill(RuuutoPalette.line)
            .frame(height: 1)
    }

    @ViewBuilder
    private var permissionAction: some View {
        if viewModel.isRequestingPermission {
            ProgressView()
                .tint(RuuutoPalette.sub)
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityLabel(Text("notifications.settings.requesting", tableName: "Notifications"))
        } else {
            switch permission {
            case .checking:
                ProgressView()
                    .tint(RuuutoPalette.sub)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityHidden(true)
            case .notDetermined:
                rowButton("notifications.settings.action.allow") {
                    Task { await viewModel.requestPermission() }
                }
                .accessibilityIdentifier("notificationSettings.allow")
            case .denied, .allowed, .unknown:
                rowButton("notifications.settings.action.open_settings", action: viewModel.openSystemSettings)
                    .accessibilityIdentifier("notificationSettings.openSettings")
            }
        }
    }

    private func rowButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title, tableName: "Notifications")
                .font(RuuutoType.rounded(.callout))
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Problems

    private enum Feedback: Equatable {
        case permissionRequestFailed
        case registering
        case registrationFailed
        case synchronizing
        case synchronizationFailed
    }

    private var currentFeedback: Feedback? {
        guard !viewModel.isRequestingPermission else { return nil }

        switch permission {
        case .checking, .unknown:
            return nil
        case .notDetermined where viewModel.permissionRequestFailed:
            return .permissionRequestFailed
        case .notDetermined, .denied:
            break
        case .allowed:
            // Device sync needs an APNs token, so its state is out of date until one arrives.
            switch viewModel.registration {
            case .idle: return nil
            case .registering: return .registering
            case .failed: return .registrationFailed
            case .registered: break
            }
        }

        return switch viewModel.deviceSyncState {
        case .idle, .synchronized: nil
        case .syncing: .synchronizing
        case .failed: .synchronizationFailed
        }
    }

    private var feedback: some View {
        Group {
            switch currentFeedback {
            case nil:
                EmptyView()
            case .registering:
                progress("notifications.settings.registering")
            case .synchronizing:
                progress("notifications.settings.synchronizing")
            case .permissionRequestFailed:
                failure("notifications.settings.request_failed") {
                    Task { await viewModel.requestPermission() }
                }
            case .registrationFailed:
                // Reading the permission again restarts APNs registration after a failure.
                failure("notifications.settings.registration_failed") {
                    Task { await viewModel.refreshAuthorization() }
                }
            case .synchronizationFailed:
                failure("notifications.settings.sync_failed", retry: viewModel.retryDeviceSynchronization)
            }
        }
    }

    private func progress(_ message: LocalizedStringKey) -> some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(RuuutoPalette.sub)
            Text(message, tableName: "Notifications")
                .font(bodyFont)
                .foregroundStyle(RuuutoPalette.sub)
        }
        .padding(.top, 18)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notificationSettings.progress")
    }

    private func failure(_ message: LocalizedStringKey, retry: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            Label {
                Text(message, tableName: "Notifications")
            } icon: {
                Image(systemName: "exclamationmark.circle")
            }
            .font(bodyFont)
            .accessibilityIdentifier("notificationSettings.error")

            Button(action: retry) {
                Label {
                    Text("notifications.settings.action.retry", tableName: "Notifications")
                } icon: {
                    Image(systemName: "arrow.clockwise")
                }
                .font(RuuutoType.rounded(.callout))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(RuuutoPalette.accent, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("notificationSettings.retry")
        }
        .padding(.top, 18)
    }

    // MARK: - Example

    /// Sample text in the format of `private.ruuuto_push_text` for a topic changed by a member.
    private var example: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("notifications.settings.example.caption", tableName: "Notifications")
                .font(RuuutoType.rounded(.caption))
                .foregroundStyle(RuuutoPalette.sub)

            VStack(alignment: .leading, spacing: 2) {
                Text("notifications.settings.example.title", tableName: "Notifications")
                    .font(RuuutoType.rounded(.callout))
                Text("notifications.settings.example.body", tableName: "Notifications")
                    .font(bodyFont)
                    .foregroundStyle(RuuutoPalette.sub)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 3)
            .padding(.leading, 13)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(RuuutoPalette.accent)
                    .frame(width: 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("notificationSettings.example")
    }

    private var bodyFont: Font {
        RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true)
    }
}

#Preview {
    NotificationSettingsView(
        viewModel: NotificationSettingsViewModel(
            notifications: NotificationAppDelegate(),
            decodeDestination: { _ in nil },
            synchronizeDevice: { _, _ in }
        ),
        close: {}
    )
}
