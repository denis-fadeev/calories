import AVFAudio
import SwiftUI

struct DescribeMealView: View {
    var startsDictation = false
    let onAnalyze: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var description = ""
    @State private var descriptionBeforeDictation = ""
    @State private var acceptsDictationResults = false
    @State private var isSubmitting = false
    @State private var isPresented = false
    @State private var dictation = MealDictation()

    private var trimmedDescription: String {
        let text = acceptsDictationResults && !dictation.transcript.isEmpty
            ? descriptionBeforeDictation + dictation.transcript : description
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isTooLong: Bool { trimmedDescription.count > 4_000 || trimmedDescription.utf8.count > 20_000 }

    var body: some View {
        NavigationStack {
            MealComposerLayout(content: editor, action: analyzeButton) { isPresented = true }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .navigationTitle("Describe Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
            }
            .task {
                if startsDictation { startDictation() }
            }
            .onChange(of: dictation.transcript) { _, text in
                if acceptsDictationResults, !text.isEmpty { description = descriptionBeforeDictation + text }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { dictation.interrupt() }
            }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)
                .receive(on: RunLoop.main)) { event in
                if event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                    dictation.interrupt()
                }
            }
            .onDisappear { dictation.cancel() }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .trailing, spacing: 0) {
                    MealDescriptionEditor(text: $description, autofocus: isPresented && !startsDictation,
                                          isDictating: dictation.phase != .idle) {
                        acceptsDictationResults = false
                        dictation.cancel()
                    }
                    .frame(height: 116)
                    dictationControl
                }
                .padding(8)
                .glassEffect(.regular, in: .rect(cornerRadius: 24))
                if let error = dictation.error {
                    Text(error).font(.footnote).foregroundStyle(.red)
                }
                if isTooLong {
                    Text("Shorten your description to continue (up to 4,000 characters).")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var analyzeButton: some View {
        Button(action: analyze) {
            Text("Analyze").font(.body.weight(.semibold)).frame(maxWidth: .infinity)
        }
        .primaryActionStyle()
        .buttonSizing(.flexible)
        .controlSize(.large)
        .disabled(isSubmitting || trimmedDescription.isEmpty || isTooLong)
        .accessibilityIdentifier("analyzeDescription")
    }

    @ViewBuilder
    private var dictationControl: some View {
        switch dictation.phase {
        case .idle, .listening:
            let listening = dictation.phase == .listening
            Button {
                if listening { dictation.stop() }
                else { startDictation() }
            } label: {
                Image(systemName: listening ? "mic.fill" : "mic")
                    .font(.title3.weight(.medium))
            }
            .buttonStyle(DictationButtonStyle(isListening: listening))
            .accessibilityLabel(listening ? "Stop dictation" : "Start dictation")
            .accessibilityIdentifier("mealDictationToggle")
        case .requestingAccess, .finishing:
            ProgressView()
                .frame(width: 44, height: 44)
                .accessibilityLabel(dictation.phase == .requestingAccess ? "Waiting for access" : "Finishing dictation")
        }
    }

    private func analyze() {
        let text = trimmedDescription
        guard !isSubmitting, !text.isEmpty, !isTooLong else { return }
        isSubmitting = true
        acceptsDictationResults = false
        dictation.cancel()
        onAnalyze(text)
    }

    private func startDictation() {
        descriptionBeforeDictation = description
        if description.last?.isWhitespace == false { descriptionBeforeDictation += " " }
        acceptsDictationResults = true
        dictation.start()
    }
}

private struct MealComposerLayout<Content: View, Action: View>: UIViewControllerRepresentable {
    let content: Content
    let action: Action
    let onPresent: () -> Void

    func makeUIViewController(context: Context) -> Controller {
        Controller(content: content, action: action, onPresent: onPresent)
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.contentHost.rootView = content
        controller.actionHost.rootView = action
    }

    final class Controller: UIViewController {
        let contentHost: UIHostingController<Content>
        let actionHost: UIHostingController<Action>
        private let onPresent: () -> Void

        init(content: Content, action: Action, onPresent: @escaping () -> Void) {
            contentHost = UIHostingController(rootView: content)
            actionHost = UIHostingController(rootView: action)
            self.onPresent = onPresent
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) is unavailable") }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onPresent()
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .systemGroupedBackground
            actionHost.sizingOptions = [.intrinsicContentSize]
            let editor = embed(contentHost)
            let button = embed(actionHost)
            let safeArea = view.safeAreaLayoutGuide

            NSLayoutConstraint.activate([
                editor.topAnchor.constraint(equalTo: safeArea.topAnchor),
                editor.leadingAnchor.constraint(equalTo: safeArea.leadingAnchor),
                editor.trailingAnchor.constraint(equalTo: safeArea.trailingAnchor),
                button.topAnchor.constraint(equalToSystemSpacingBelow: editor.bottomAnchor, multiplier: 1),
                button.leadingAnchor.constraint(equalToSystemSpacingAfter: safeArea.leadingAnchor, multiplier: 2),
                safeArea.trailingAnchor.constraint(equalToSystemSpacingAfter: button.trailingAnchor, multiplier: 2),
                view.keyboardLayoutGuide.topAnchor.constraint(equalToSystemSpacingBelow: button.bottomAnchor, multiplier: 1)
            ])
        }

        private func embed(_ host: UIHostingController<some View>) -> UIView {
            // The container's keyboard guide handles movement for both hosted views.
            host.safeAreaRegions = []
            addChild(host)
            let child = host.view!
            child.translatesAutoresizingMaskIntoConstraints = false
            child.backgroundColor = .clear
            view.addSubview(child)
            host.didMove(toParent: self)
            return child
        }
    }
}

private struct DictationButtonStyle: ButtonStyle {
    let isListening: Bool

    func makeBody(configuration: Configuration) -> some View {
        let isActive = configuration.isPressed || isListening
        configuration.label
            .foregroundStyle(isActive ? Color.white : .primary)
            .frame(width: 44, height: 44)
            .background(isActive ? Color.black : .clear, in: .circle)
            .contentShape(.circle)
    }
}
