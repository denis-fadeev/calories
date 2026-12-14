import SwiftUI

struct AppleHealthSection: View {
    let store: MealStore
    @State private var confirmingHistory = false
    @State private var isRequestingAccess = false
    @State private var error: String?

    var body: some View {
        if let sync = store.healthSync, sync.isAvailable {
            Section("Apple Health") {
                if sync.isEnabled {
                    Button("Sync Past Meals") { confirmingHistory = true }
                        .disabled(sync.isSyncing)
                    if sync.needsWriteAccess {
                        Text("To share more nutrients, review write access for Calories in Apple Health.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if sync.isSyncing {
                        ProgressView("Syncing meals…")
                    } else if sync.hasFailedWrites {
                        Button("Retry Sync") { Task { await store.syncHealth() } }
                    }
                    Button("Pause Sync") { sync.pause() }
                } else {
                    Button("Enable Nutrition Sync") {
                        isRequestingAccess = true
                        Task {
                            defer { isRequestingAccess = false }
                            do {
                                try await sync.enable()
                                await store.syncHealth()
                            } catch {
                                self.error = error.localizedDescription
                            }
                        }
                    }
                    .disabled(isRequestingAccess)
                    Text("New meals and edits sync to Apple Health. Past meals sync when you choose to send them.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .confirmationDialog("Sync past meals to Apple Health?", isPresented: $confirmingHistory, titleVisibility: .visible) {
                Button("Sync Past Meals") {
                    Task {
                        do { try await store.syncPastMealsToHealth() }
                        catch { self.error = error.localizedDescription }
                    }
                }
            } message: {
                Text("Calories sends each unsynced meal with its original date. If a Shortcut already logged meals in Health, check for those records before syncing.")
            }
            .alert("Couldn't Sync Meals", isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )) {
                Button("OK", role: .cancel) { error = nil }
            } message: {
                Text(error ?? "")
            }
        }
    }
}
