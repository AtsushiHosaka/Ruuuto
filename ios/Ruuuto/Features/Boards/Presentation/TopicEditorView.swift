import SwiftUI

struct TopicEditorView: View {
    @Bindable var viewModel: TopicEditorViewModel
    /// `nil` while the group list has not been loaded.
    let groupName: String?
    let save: () async -> Void
    let close: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @FocusState private var isTopicFocused: Bool
    /// Why a tap on Save did nothing.
    @State private var hint: String?

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    boardContext
                    topicField
                        .padding(.top, 24)
                    feedback
                }
                .frame(maxWidth: 480, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 30)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .foregroundStyle(.white)
        .background { LoginBackground().ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.dark)
        .onAppear { isTopicFocused = true }
        .onChange(of: viewModel.topic) { hint = nil }
        .onChange(of: viewModel.errorMessage) { _, message in
            guard let message else { return }
            AccessibilityNotification.Announcement(message).post()
        }
    }

    /// Covers the board reload that follows a successful save, until the screen closes.
    private var isBusy: Bool {
        viewModel.isSaving || viewModel.state == .saved
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Button(action: close) {
                Image(systemName: "chevron.left")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(viewModel.isSaving ? RuuutoPalette.line.opacity(0.65) : .white)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Leaving now would hide whether the save succeeded. Once saved, only the reload is left.
            .disabled(viewModel.isSaving)
            .accessibilityLabel(Text("boards.topic_editor.action.back", tableName: "Boards"))
            .accessibilityIdentifier("topicEditor.back")

            Text("boards.topic_editor.title", tableName: "Boards")
                .font(RuuutoType.rounded(.title3))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)

            // Stays tappable while the topic looks unchanged: the tap can arrive before SwiftUI has
            // re-rendered the button with the text just typed, and a disabled button drops it.
            Button(action: submit) {
                Group {
                    if isBusy {
                        ProgressView()
                            .tint(RuuutoPalette.line)
                            .accessibilityLabel(Text("boards.topic_editor.saving", tableName: "Boards"))
                    } else {
                        Text("boards.topic_editor.action.save", tableName: "Boards")
                            .font(RuuutoType.rounded(.callout))
                            .foregroundStyle(RuuutoPalette.line.opacity(viewModel.canSave ? 1 : 0.5))
                    }
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier("topicEditor.save")
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    private var boardContext: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                groupLabel
                Spacer(minLength: 0)
                deadline
            }
            VStack(alignment: .leading, spacing: 6) {
                groupLabel
                deadline
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 11)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(RuuutoPalette.soft)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var groupLabel: some View {
        if let groupName {
            Text(verbatim: groupName)
                .font(RuuutoType.rounded(.subheadline))
                .accessibilityIdentifier("topicEditor.groupName")
        }
    }

    private var deadline: some View {
        let closesAt = viewModel.board.closesAt
            .formatted(.dateTime.month().day().weekday().hour().minute())
        return HStack(spacing: 5) {
            Image(systemName: "clock")
            Text(verbatim: closesAt)
        }
        .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
        .foregroundStyle(RuuutoPalette.line)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("boards.topic_editor.deadline \(closesAt)", tableName: "Boards"))
        .accessibilityIdentifier("topicEditor.deadline")
    }

    private var topicField: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("boards.topic_editor.topic.label", tableName: "Boards")
                .font(RuuutoType.rounded(.footnote))
                .foregroundStyle(RuuutoPalette.line)
                .accessibilityHidden(true)

            TextField(
                text: $viewModel.topic,
                prompt: Text("boards.topic_editor.topic.label", tableName: "Boards")
                    .foregroundStyle(RuuutoPalette.line.opacity(0.6)),
                axis: .vertical
            ) {
                Text("boards.topic_editor.topic.label", tableName: "Boards")
            }
            .font(RuuutoType.rounded(.title))
            .lineLimit(2...)
            .tint(RuuutoPalette.accent)
            .focused($isTopicFocused)
            .disabled(isBusy)
            .padding(.vertical, 10)
            .frame(minHeight: 104, alignment: .top)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(isTopicFocused ? RuuutoPalette.accent : RuuutoPalette.line.opacity(0.45))
                    .frame(height: isTopicFocused ? 2 : 1)
            }
            .accessibilityIdentifier("topicEditor.topic")
        }
    }

    @ViewBuilder
    private var feedback: some View {
        if let hint {
            Text(verbatim: hint)
                .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                .foregroundStyle(RuuutoPalette.line)
                .padding(.top, 18)
                .accessibilityIdentifier("topicEditor.hint")
        } else if let message = viewModel.errorMessage {
            VStack(alignment: .leading, spacing: 22) {
                Label {
                    Text(verbatim: message)
                } icon: {
                    Image(systemName: "exclamationmark.circle")
                }
                .font(RuuutoType.body(.footnote, dynamicTypeSize: dynamicTypeSize, halfWidthPunctuation: true))
                .foregroundStyle(.white)
                .accessibilityIdentifier("topicEditor.error")

                Button(action: submit) {
                    Label {
                        Text("boards.topic_editor.action.retry", tableName: "Boards")
                    } icon: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .font(RuuutoType.rounded(.callout))
                    .foregroundStyle(RuuutoPalette.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(
                        viewModel.canSave ? RuuutoPalette.accent : RuuutoPalette.line.opacity(0.65),
                        in: RoundedRectangle(cornerRadius: 8)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("topicEditor.retry")
            }
            .padding(.top, 18)
        }
    }

    private func submit() {
        isTopicFocused = false
        // Reads the topic in a new task so that text just committed by the keyboard is included.
        Task {
            guard !isBusy else { return }
            guard viewModel.canSave else {
                let isEmpty = viewModel.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let message = isEmpty
                    ? String(localized: "boards.topic_editor.hint.empty", table: "Boards")
                    : String(localized: "boards.topic_editor.hint.unchanged", table: "Boards")
                hint = message
                AccessibilityNotification.Announcement(message).post()
                return
            }
            hint = nil
            await save()
        }
    }
}

#Preview("編集") {
    let viewModel = TopicEditorViewModel(
        board: CurrentBoard(
            id: UUID(),
            groupID: UUID(),
            topic: "窓の外",
            opensAt: .now,
            closesAt: Date(timeIntervalSinceNow: 432_000)
        ),
        saveTopic: { _, _ in },
        reloadBoard: { _ in }
    )
    TopicEditorView(
        viewModel: viewModel,
        groupName: "テスト班",
        save: { await viewModel.saveChanges() },
        close: {}
    )
}

#Preview("失敗") {
    let viewModel = TopicEditorViewModel(
        board: CurrentBoard(
            id: UUID(),
            groupID: UUID(),
            topic: "窓の外",
            opensAt: .now,
            closesAt: Date(timeIntervalSinceNow: 432_000)
        ),
        saveTopic: { _, _ in throw TopicSaveError.closedBoard },
        reloadBoard: { _ in }
    )
    viewModel.topic = "今日の空"
    return TopicEditorView(
        viewModel: viewModel,
        groupName: "テスト班",
        save: { await viewModel.saveChanges() },
        close: {}
    )
    .task { await viewModel.saveChanges() }
}
