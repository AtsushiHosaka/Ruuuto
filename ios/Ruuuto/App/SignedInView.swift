import SwiftUI

struct SignedInView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var workspace: SignedInWorkspace
    @State private var signOutError = false

    @Binding var pendingInvitation: InvitationLink?

    init(
        session: SessionModel,
        userID: UUID,
        invitationOrigin: URL?,
        pendingInvitation: Binding<InvitationLink?>,
        notificationDelegate: NotificationAppDelegate
    ) {
        _pendingInvitation = pendingInvitation
        _workspace = State(initialValue: SignedInWorkspace(
            session: session,
            userID: userID,
            invitationOrigin: invitationOrigin,
            notificationDelegate: notificationDelegate
        ))
    }

    var body: some View {
        @Bindable var workspace = workspace
        Group {
            if let groupCreation = workspace.groupCreation {
                CreateGroupView(
                    viewModel: groupCreation,
                    creatorInitial: creatorInitial,
                    close: workspace.showGroups
                )
            } else if let invitationJoin = workspace.invitationJoin {
                InvitationJoinView(viewModel: invitationJoin, close: workspace.closeInvitationEntry)
            } else if let topicEditor = workspace.topicEditor {
                TopicEditorView(
                    viewModel: topicEditor,
                    groupName: workspace.groups.groups.first { $0.id == topicEditor.board.groupID }?.name,
                    save: workspace.saveTopic,
                    close: workspace.closeTopicEditor
                )
            } else if case .notifications = workspace.destination {
                NotificationSettingsView(
                    viewModel: workspace.notifications,
                    close: workspace.closeNotificationSettings
                )
            } else {
                signedInHome
            }
        }
        .environment(workspace)
        .onChange(of: pendingInvitation, initial: true) {
            guard let pendingInvitation else { return }
            workspace.receiveInvitation(pendingInvitation.url)
            self.pendingInvitation = nil
        }
        .sheet(item: $workspace.sharedInvitation) { invitation in
            SystemShareSheet(url: invitation.url)
        }
        .task { await workspace.start() }
        .task(id: scenePhase == .active ? workspace.notifications.pendingTap?.id : nil) {
            guard scenePhase == .active else { return }
            await workspace.openPendingNotification()
        }
        .task(id: workspace.boardLoadRequestID) { [groupID = workspace.groups.selectedID] in
            await workspace.loadSelectedBoard(groupID)
        }
        .alert(Text("auth.sign_out.failure.title", tableName: "Authentication"), isPresented: $signOutError) {
            Button(role: .cancel) {} label: {
                Text("auth.action.close", tableName: "Authentication")
            }
        } message: {
            Text("auth.sign_out.failure.retry", tableName: "Authentication")
        }
    }

    private var signedInHome: some View {
        ContentView()
            .navigationTitle(Text(verbatim: "Ruuuto"))
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button(action: workspace.showGroupCreation) {
                            Label {
                                Text("groups.create.action.open", tableName: "Groups")
                            } icon: {
                                Image(systemName: "person.3")
                            }
                        }
                        Button(action: workspace.showInvitationEntry) {
                            Label {
                                Text("invitations.join.action.open", tableName: "Invitations")
                            } icon: {
                                Image(systemName: "envelope.open")
                            }
                        }
                        .accessibilityIdentifier("home.add.joinInvitation")
                    } label: {
                        Label {
                            Text("groups.home.action.add", tableName: "Groups")
                        } icon: {
                            Image(systemName: "plus")
                        }
                    }
                    .disabled(workspace.isSigningOut)
                    .accessibilityIdentifier("home.add")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        // Moves to the board once the board screen exists (PR #47).
                        if workspace.canEditTopic {
                            Button(action: workspace.showTopicEditor) {
                                Label {
                                    Text("boards.topic_editor.title", tableName: "Boards")
                                } icon: {
                                    Image(systemName: "pencil")
                                }
                            }
                            .accessibilityIdentifier("home.menu.editTopic")
                        }
                        Button(action: workspace.showNotificationSettings) {
                            Label {
                                Text("notifications.settings.title", tableName: "Notifications")
                            } icon: {
                                Image(systemName: "bell")
                            }
                        }
                        .accessibilityIdentifier("home.menu.notifications")
                        Divider()
                        Button(action: signOut) {
                            Label {
                                Text("auth.action.sign_out", tableName: "Authentication")
                            } icon: {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                            }
                        }
                        .accessibilityIdentifier("home.menu.signOut")
                    } label: {
                        Label {
                            Text("boards.home.action.menu", tableName: "Boards")
                        } icon: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                    .accessibilityIdentifier("home.menu")
                    .disabled(workspace.isSigningOut)
                }
            }
    }

    private func signOut() {
        Task {
            do {
                try await workspace.signOut()
            } catch {
                signOutError = true
            }
        }
    }

    private var creatorInitial: String? {
        guard case .loaded(let profile) = workspace.profile.state else { return nil }
        let name = profile.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.first.map { String($0).uppercased() }
    }
}
