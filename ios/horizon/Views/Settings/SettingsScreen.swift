//
//  SettingsScreen.swift
//  horizon
//
//  Native iOS inset-grouped Form preferences sheet with single Done button
//  and automatic commit on Done or swipe-down when changes exist.
//

import SwiftData
import SwiftUI

struct SettingsScreen: View {
    let profile: UserProfile
    let onRequestReset: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(WorldStore.self) private var worldStore

    @State private var model: SettingsScreenModel
    @State private var showDeleteConfirm = false
    @State private var newInterest = ""
    @State private var didCommit = false
    @State private var didRequestReset = false

    init(profile: UserProfile, onRequestReset: @escaping () -> Void) {
        self.profile = profile
        self.onRequestReset = onRequestReset
        _model = State(initialValue: SettingsScreenModel(profile: profile))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PacePicker(level: $model.boldnessBaseline)
                } header: {
                    Text("Adventure Pace")
                } footer: {
                    Text(paceFooterText)
                }

                PreferenceSection(label: "How you get around", selected: model.transportation,
                                  onToggle: model.toggleTransportationGuarded)
                PreferenceSection(label: "Typical spend", selected: model.budget,
                                  onToggle: model.toggleBudgetGuarded)

                Section("Interests") {
                    InterestOptions(selected: model.interests, onToggle: model.toggleInterest)
                    HStack {
                        TextField("Add an interest", text: $newInterest)
                            .characterLimit(ValidationLimits.profileStringChars, $newInterest)
                            .onSubmit(addInterest)
                        Button("Add", action: addInterest)
                            .buttonStyle(.borderless)
                            .disabled(newInterest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                Section {
                    TextField(
                        "Dietary notes, schedule quirks…",
                        text: $model.additionalContext,
                        axis: .vertical
                    )
                    .lineLimit(3...6)
                    .characterLimit(ValidationLimits.additionalContextChars, $model.additionalContext)
                } header: {
                    Text("Personal Note")
                } footer: {
                    if model.additionalContext.count >= Int(Double(ValidationLimits.additionalContextChars) * 0.75) {
                        CharacterCounter(
                            count: model.additionalContext.count,
                            limit: ValidationLimits.additionalContextChars
                        )
                    } else {
                        Text("Optional details to sharpen future picks.")
                    }
                }

                Section {
                    Button("Delete All Data", role: .destructive) {
                        showDeleteConfirm = true
                    }
                } footer: {
                    Text("Permanently removes your profile, Sidequests, and Logbook, and restarts onboarding.")
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        commitIfNeeded()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDragIndicator(.visible)
        .tint(.primary)
        .alert("Delete all data?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                didRequestReset = true
                onRequestReset()
                dismiss()
            }
        } message: {
            Text("This permanently deletes your profile, Sidequests, and Logbook memories, and starts you over at onboarding. This can't be undone.")
        }
        .onDisappear {
            commitIfNeeded()
        }
    }

    private func addInterest() {
        model.addCustomInterest(newInterest)
        newInterest = ""
    }

    private var paceFooterText: String {
        if worldStore.completedQuests.isEmpty {
            return "Your starting pace. As you unlock places, bolder options mix in naturally."
        }
        return "Currently \(worldStore.boldnessState.roundedTier.displayName). As you unlock places, bolder options mix in naturally."
    }

    private func commitIfNeeded() {
        guard !didRequestReset, !didCommit else { return }
        didCommit = true
        if model.commitIfChanged(to: profile) {
            try? modelContext.save()
            worldStore.refresh()
        }
    }
}
