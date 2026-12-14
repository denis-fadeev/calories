import SwiftUI
import ActivityKit

struct SettingsView: View {
    let store: MealStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var fields = NutritionFields(Nutrition())
    @State private var fiber = NutritionInput.text(DailyTargets.defaultFiber)
    @State private var loaded = false
    @State private var error: String?
    @State private var liveActivitiesEnabled = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NutritionFieldRows(fields: $fields)
                    HStack {
                        Text("Fiber")
                        Spacer()
                        TextField("Fiber", text: $fiber).keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing).frame(maxWidth: 120)
                            .accessibilityIdentifier("fiberTargetField")
                        Text("g").foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Your Daily Targets").font(.headline).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Set the goals that work for you. You can change them anytime. Each day starts at 4:00 AM.")
                }
                ChatGPTSettingsSection()
                PendingMealsSection(store: store)
                AppleHealthSection(store: store)
                Section {
                    NavigationLink("Set Up Camera Automation") { SetupView() }
                        .accessibilityIdentifier("setupAutomation")
                    Button(liveActivitiesEnabled ? "Live Activity Settings" : "Enable Live Activities") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            Task { await UIApplication.shared.open(url) }
                        }
                    }
                } header: {
                    Text("Logging").font(.headline).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("Calories sends meal photos and descriptions to ChatGPT for analysis. Your diary is stored on this iPhone.")
                }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        do {
                            guard let value = NutritionInput.number(fiber) else {
                                throw MealImportError.invalid("Enter your fiber target in grams.")
                            }
                            try store.updateTargets(fields.value(), fiber: value)
                            dismiss()
                        }
                        catch { self.error = error.localizedDescription }
                    }
                    .primaryActionStyle()
                    .disabled(!loaded)
                    .accessibilityIdentifier("saveTargets")
                }
            }
            .task {
                do {
                    let goals = try store.targets()
                    fields = NutritionFields(goals.nutrition)
                    fiber = NutritionInput.text(goals.fiber)
                    loaded = true
                }
                catch { self.error = error.localizedDescription }
                refreshLiveActivities()
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshLiveActivities() }
            }
        }
    }
    private func refreshLiveActivities() {
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
    }
}
