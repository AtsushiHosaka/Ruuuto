import SwiftUI

/// Manual invitation entry and the "Join this group?" confirmation.
struct InvitationJoinView: View {
    @Bindable var viewModel: InvitationJoinViewModel
    let close: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            InvitationTopBar(title: viewModel.confirmation == nil ? titleEntry : titleConfirm) {
                if viewModel.confirmation == nil {
                    close()
                } else {
                    viewModel.editInput()
                }
            }
            ScrollView {
                Group {
                    if let confirmation = viewModel.confirmation {
                        InvitationConfirmationContent(viewModel: viewModel, confirmation: confirmation)
                    } else {
                        InvitationEntryContent(viewModel: viewModel)
                    }
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(RuuutoPalette.ink)
        .background(RuuutoPalette.page.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
    }

    private var titleEntry: Text { Text("invitations.join.title", tableName: "Invitations") }
    private var titleConfirm: Text { Text("invitations.confirm.title", tableName: "Invitations") }
}

private struct InvitationTopBar: View {
    let title: Text
    let back: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: back) {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("invitations.action.back", tableName: "Invitations"))

            title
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
}

// MARK: - Entry

private struct InvitationEntryContent: View {
    @Bindable var viewModel: InvitationJoinViewModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(labelKey, tableName: "Invitations")
                .font(RuuutoType.rounded(.footnote))
                .foregroundStyle(RuuutoPalette.sub)
                .accessibilityHidden(true)

            TextField(
                text: $viewModel.input,
                prompt: Text(placeholderKey, tableName: "Invitations")
                    .foregroundStyle(RuuutoPalette.sub.opacity(0.8))
            ) {
                Text(labelKey, tableName: "Invitations")
            }
            .font(RuuutoType.rounded(.title3))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .focused($isFocused)
            .onSubmit(submit)
            .padding(.vertical, 10)
            .frame(minHeight: 54)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(viewModel.inputError == nil ? RuuutoPalette.line : RuuutoPalette.accent)
                    .frame(height: viewModel.inputError == nil ? 1 : 2)
            }
            .padding(.top, 3)
            .accessibilityIdentifier("invitationJoin.input")

            if let error = viewModel.inputError {
                Label {
                    Text(errorKey(error), tableName: "Invitations")
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
                .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                .foregroundStyle(RuuutoPalette.ink)
                .padding(.top, 10)
                .accessibilityIdentifier("invitationJoin.inputError")
            } else {
                Text(helpKey, tableName: "Invitations")
                    .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                    .foregroundStyle(RuuutoPalette.sub)
                    .padding(.top, 10)
            }

            PasteButton(payloadType: String.self) { strings in
                guard let text = strings.first else { return }
                Task { @MainActor in
                    isFocused = false
                    await viewModel.paste(text)
                }
            }
            .buttonBorderShape(.roundedRectangle(radius: 8))
            .tint(RuuutoPalette.soft)
            .padding(.top, 22)
            .accessibilityIdentifier("invitationJoin.paste")

            // Stays tappable while the input looks empty: the tap can arrive before SwiftUI has
            // re-rendered the button with the text just typed, and a disabled button drops it.
            PrimaryButton(isEnabled: viewModel.canSubmitInput, isInteractive: true, action: submit) {
                Text("invitations.join.action.next", tableName: "Invitations")
                Image(systemName: "arrow.right")
            }
            .padding(.top, 16)
            .accessibilityIdentifier("invitationJoin.next")
        }
        .onAppear { isFocused = true }
    }

    private var labelKey: LocalizedStringKey {
        viewModel.acceptsLinks ? "invitations.join.input.label" : "invitations.join.input.label.code"
    }

    private var placeholderKey: LocalizedStringKey {
        viewModel.acceptsLinks ? "invitations.join.input.placeholder" : "invitations.join.input.placeholder.code"
    }

    private var helpKey: LocalizedStringKey {
        viewModel.acceptsLinks ? "invitations.join.input.help" : "invitations.join.input.help.code"
    }

    private func errorKey(_ error: InvitationInput.Failure) -> LocalizedStringKey {
        switch error {
        case .empty:
            viewModel.acceptsLinks ? "invitations.join.input.empty" : "invitations.join.input.empty.code"
        case .malformed:
            viewModel.acceptsLinks ? "invitations.join.input.malformed" : "invitations.join.input.malformed.code"
        case .linkUnavailable:
            "invitations.join.input.link_unavailable"
        }
    }

    private func submit() {
        isFocused = false
        Task { await viewModel.submitInput() }
    }
}

// MARK: - Confirmation

private struct InvitationConfirmationContent: View {
    let viewModel: InvitationJoinViewModel
    let confirmation: InvitationJoinViewModel.Confirmation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            switch confirmation {
            case .loading:
                ProgressView {
                    Text("invitations.confirm.loading", tableName: "Invitations")
                        .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                        .foregroundStyle(RuuutoPalette.sub)
                }
                .tint(RuuutoPalette.sub)
                .frame(maxWidth: .infinity, minHeight: 240)
                .accessibilityIdentifier("invitationJoin.loading")
            case .ready(let preview):
                details(preview)
                joinButton(preview, isJoining: false)
            case .joining(let preview):
                details(preview)
                joinButton(preview, isJoining: true)
            case .joinFailed(let preview):
                details(preview)
                feedback("invitations.confirm.join_failed")
                joinButton(preview, isJoining: false, isRetry: true)
            case .invalid:
                unavailable(title: "invitations.confirm.invalid.title", message: "invitations.confirm.invalid.message")
                    .accessibilityIdentifier("invitationJoin.invalid")
            case .expired:
                unavailable(title: "invitations.confirm.expired.title", message: "invitations.confirm.expired.message")
                    .accessibilityIdentifier("invitationJoin.expired")
            case .loadFailed:
                Postcards()
                feedback("invitations.confirm.load_failed")
                PrimaryButton(isEnabled: true) {
                    Task { await viewModel.reloadPreview() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                    Text("invitations.confirm.action.retry", tableName: "Invitations")
                }
                .padding(.top, 23)
                .accessibilityIdentifier("invitationJoin.retry")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func details(_ preview: InvitationPreview) -> some View {
        VStack(spacing: 0) {
            Postcards()
            if !preview.alreadyMember {
                Text("invitations.confirm.question", tableName: "Invitations")
                    .font(RuuutoType.rounded(.subheadline))
                    .foregroundStyle(RuuutoPalette.sub)
            }
            Text(verbatim: preview.name)
                .font(RuuutoType.rounded(.title2))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("invitationJoin.groupName")
            MemberAvatars(members: preview.members, memberCount: preview.memberCount)
                .padding(.top, 8)
            Text("invitations.confirm.members \(preview.memberCount)", tableName: "Invitations")
                .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                .foregroundStyle(RuuutoPalette.sub)
                .padding(.top, 6)
                .accessibilityHidden(true)
            if let expiresAt = preview.expiresAt, !preview.alreadyMember {
                Text("invitations.confirm.expires \(expiresAt.formatted(date: .abbreviated, time: .shortened))",
                     tableName: "Invitations")
                    .font(RuuutoType.body(.caption, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                    .foregroundStyle(RuuutoPalette.sub)
                    .padding(.top, 2)
            }
            if preview.alreadyMember {
                Label {
                    Text("invitations.confirm.already_member", tableName: "Invitations")
                } icon: {
                    Image(systemName: "checkmark.circle")
                }
                .font(RuuutoType.rounded(.callout))
                .padding(.top, 16)
                .accessibilityIdentifier("invitationJoin.alreadyMember")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func joinButton(_ preview: InvitationPreview, isJoining: Bool, isRetry: Bool = false) -> some View {
        PrimaryButton(isEnabled: !isJoining) {
            Task { await viewModel.join() }
        } label: {
            if isJoining {
                ProgressView()
                    .tint(RuuutoPalette.ink)
                    .accessibilityLabel(Text("invitations.confirm.joining", tableName: "Invitations"))
            } else if preview.alreadyMember {
                Text("invitations.confirm.action.open", tableName: "Invitations")
                Image(systemName: "arrow.right")
            } else if isRetry {
                Image(systemName: "arrow.clockwise")
                Text("invitations.confirm.action.retry", tableName: "Invitations")
            } else {
                Text("invitations.confirm.action.join", tableName: "Invitations")
                Image(systemName: "arrow.right")
            }
        }
        .padding(.top, 23)
        .accessibilityIdentifier("invitationJoin.join")
    }

    private func feedback(_ key: LocalizedStringKey) -> some View {
        Text(key, tableName: "Invitations")
            .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
            .foregroundStyle(RuuutoPalette.sub)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 18)
            .accessibilityIdentifier("invitationJoin.error")
    }

    private func unavailable(title: LocalizedStringKey, message: LocalizedStringKey) -> some View {
        VStack(spacing: 0) {
            Postcards()
            Text(title, tableName: "Invitations")
                .font(RuuutoType.rounded(.title3))
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(message, tableName: "Invitations")
                .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                .foregroundStyle(RuuutoPalette.sub)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            PrimaryButton(isEnabled: true, action: viewModel.editInput) {
                Text("invitations.confirm.action.edit", tableName: "Invitations")
            }
            .padding(.top, 23)
            .accessibilityIdentifier("invitationJoin.edit")
        }
        .frame(maxWidth: .infinity)
    }
}

/// Initial avatars for up to six members, as in the approved invitation screen.
private struct MemberAvatars: View {
    let members: [InvitationPreview.Member]
    let memberCount: Int

    var body: some View {
        HStack(spacing: -5) {
            ForEach(Array(members.prefix(InvitationPreview.maximumMembers).enumerated()), id: \.offset) { _, member in
                Group {
                    if let initial = member.initial {
                        Text(verbatim: initial)
                            .font(.system(size: 10, weight: .bold))
                    } else {
                        Image(systemName: "person.fill")
                            .font(.system(size: 10, weight: .bold))
                    }
                }
                .frame(width: 24, height: 24)
                .background(RuuutoPalette.line.opacity(0.45), in: Circle())
                .background(RuuutoPalette.page, in: Circle())
                .overlay(Circle().stroke(RuuutoPalette.page, lineWidth: 2))
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("invitations.confirm.members \(memberCount)", tableName: "Invitations"))
    }
}

/// The two tilted postcards above the group name in the approved invitation screen.
private struct Postcards: View {
    var body: some View {
        ZStack {
            Postcard(top: RuuutoPalette.soft.opacity(0.75), bottom: RuuutoPalette.line)
                .rotationEffect(.degrees(-10))
                .offset(x: -42, y: -4)
            Postcard(top: RuuutoPalette.line, bottom: RuuutoPalette.accent.opacity(0.7))
                .rotationEffect(.degrees(9))
                .offset(x: 42, y: 6)
        }
        .frame(width: 220, height: 158)
        .padding(.bottom, 12)
        .accessibilityHidden(true)
    }
}

private struct Postcard: View {
    let top: Color
    let bottom: Color

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [top, bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                .frame(height: 93)
                .clipShape(RoundedRectangle(cornerRadius: 3))
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 5, leading: 5, bottom: 6, trailing: 5))
        .frame(width: 107, height: 122)
        .background(.white, in: RoundedRectangle(cornerRadius: 6))
        .shadow(color: RuuutoPalette.ink.opacity(0.16), radius: 6, y: 6)
    }
}

private struct PrimaryButton<Label: View>: View {
    let isEnabled: Bool
    /// When true, the button takes taps even while it looks disabled.
    var isInteractive = false
    let action: () -> Void
    @ViewBuilder let label: () -> Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { label() }
                .font(RuuutoType.rounded(.callout))
                .foregroundStyle(isEnabled ? RuuutoPalette.ink : RuuutoPalette.sub)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    isEnabled ? RuuutoPalette.accent : RuuutoPalette.line.opacity(0.45),
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .contentShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled && !isInteractive)
    }
}

#Preview("入力") {
    InvitationJoinView(
        viewModel: InvitationJoinViewModel(
            origin: nil,
            loadPreview: { _ in throw URLError(.notConnectedToInternet) },
            accept: { _ in throw URLError(.notConnectedToInternet) },
            openGroup: { _, _ in }
        ),
        close: {}
    )
}

#Preview("確認") {
    let viewModel = InvitationJoinViewModel(
        origin: nil,
        loadPreview: { _ in
            InvitationPreview(
                groupID: UUID(),
                name: "テスト班",
                memberCount: 8,
                members: ["A", "K", "M", "R", "S", "T"].map { InvitationPreview.Member(displayName: $0) },
                alreadyMember: false,
                expiresAt: Date(timeIntervalSinceNow: 86_400)
            )
        },
        accept: { _ in throw URLError(.notConnectedToInternet) },
        openGroup: { _, _ in }
    )
    viewModel.input = "preview-token"
    return InvitationJoinView(viewModel: viewModel, close: {})
        .task { await viewModel.submitInput() }
}
