//
//  SettingsScreen.swift
//  horizon
//
//  Streamlined preferences editor (Tastes · Boldness · Explore Area & Mobility · Note · Reset).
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
    @State private var saveError: String?

    init(profile: UserProfile, onRequestReset: @escaping () -> Void) {
        self.profile = profile
        self.onRequestReset = onRequestReset
        _model = State(initialValue: SettingsScreenModel(profile: profile))
    }

    var body: some View {
        ZStack {
            AmbientBackground()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 32) {
                    header

                    TastesSection(model: model)
                    BoldnessSection(model: model, currentState: worldStore.boldnessState)
                    ExploreGroundSection(model: model, onPickArea: { showAreaPicker = true })
                    DetailsSection(model: model)

                    DangerZone(onDelete: { showDeleteConfirm = true })
                        .padding(.top, 6)
                }
                .padding(.horizontal, 24)
                .padding(.top, 32)
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .sheet(isPresented: $showAreaPicker) {
            AreaPickerSheet(currentAreaName: model.selectedArea?.name ?? "") { picked in
                model.selectedArea = picked
            }
            .presentationDetents([.medium, .large])
        }
        .alert("Delete all data?", isPresented: $showDeleteConfirm) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) {
                onRequestReset()
                dismiss()
            }
        } message: {
            Text("This permanently deletes your profile, Sidequests, and Logbook memories, and starts you over at onboarding. This can't be undone.")
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let saveError {
                    SubtleInlineError(message: saveError)
                }
                SaveButton(isEnabled: model.canSave, action: saveAndDismiss)
            }
            .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 12)
                .background(
                    LinearGradient(
                        colors: [Color("AppBackground").opacity(0), Color("AppBackground")],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .ignoresSafeArea()
                )
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Settings", color: Color("AppPrimary"))

            Text("Tune your exploration.")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))

            Text("Updates shape your next curated batch — pinned and unlocked places stay put.")
                .font(.subheadline)
                .foregroundStyle(Color("AppSecondaryText"))
        }
    }

    private func saveAndDismiss() {
        saveError = nil
        model.save(to: profile)
        do {
            try modelContext.save()
            worldStore.refresh()
            dismiss()
        } catch {
            saveError = "Couldn't save your changes right now. Please try again."
        }
    }
}

private struct DangerZone: View {
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Rectangle()
                .fill(Color("AppSecondaryText").opacity(0.15))
                .frame(height: 1)

            Eyebrow(text: "Start Over")

            Button(action: onDelete) {
                Text("Delete all data")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
            }
            .buttonStyle(PressableButtonStyle())

            Text("Permanently removes your profile, Sidequests, and Logbook, and returns you to onboarding.")
                .font(.footnote)
                .foregroundStyle(Color("AppSecondaryText"))
        }
    }
}

private struct SaveButton: View {
    let isEnabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark")
                Text("Save changes")
            }
            .primaryCapsule(isEnabled: isEnabled)
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!isEnabled)
    }
}
