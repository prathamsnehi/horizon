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
    @State private var showAreaPicker = false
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
                Section("Explore Area") {
                    Button {
                        showAreaPicker = true
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(Color("AppPrimary"))
                            Text(model.selectedArea?.name ?? "Choose an area")
                                .foregroundStyle(Color("AppPrimaryText"))
                                .lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("AppSecondaryText"))
                        }
                    }

                    EnumPillField(
                        label: "How you get around",
                        selected: model.transportation,
                        onToggle: { model.toggleTransportationGuarded($0) }
                    )
                    .padding(.vertical, 4)

                    EnumPillField(
                        label: "Typical spend",
                        selected: model.budget,
                        onToggle: { model.toggleBudgetGuarded($0) }
                    )
                    .padding(.vertical, 4)
                }

                Section {
                    BoldnessDial(level: $model.boldnessBaseline)
                        .padding(.vertical, 4)
                } header: {
                    Text("Adventure Pace")
                } footer: {
                    Text(paceFooterText)
                }

                Section("Tastes") {
                    VStack(alignment: .leading, spacing: 12) {
                        SelectablePillGrid(
                            options: ProfileVocabulary.pillOptions(
                                presets: ProfileVocabulary.interests,
                                selected: model.interests
                            ),
                            isSelected: { model.interests.contains($0) },
                            onToggle: { model.toggleInterest($0) }
                        )

                        CustomPillInput(
                            placeholder: "Add your own…",
                            onAdd: { model.addCustomInterest($0) }
                        )
                    }
                    .padding(.vertical, 4)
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
        .sheet(isPresented: $showAreaPicker) {
            AreaPickerSheet(currentAreaName: model.selectedArea?.name ?? "") { picked in
                model.selectedArea = picked
            }
            .presentationDetents([.medium, .large])
        }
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
