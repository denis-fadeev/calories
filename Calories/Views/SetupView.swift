import SwiftUI

enum AutomationCopy {
    static let explanation = "Connect ChatGPT in Calories Settings. In Shortcuts, create a shortcut that passes a recent photo and its capture date to Calories → Analyze Camera Food. Set a Camera → Is Closed automation to run it."
}

struct SetupView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Log meals from Camera.")
                .font(.title2.weight(.semibold))
            Text(AutomationCopy.explanation)
                .font(.body).foregroundStyle(.secondary)
            Spacer()
        }
        .padding(24).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .systemBackground))
        .navigationTitle("Setup Automation").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
                    .primaryActionStyle()
                    .accessibilityIdentifier("dismissShortcutSetup")
            }
        }
    }
}
