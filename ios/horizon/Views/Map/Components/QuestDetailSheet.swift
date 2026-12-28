import MapKit
import PhotosUI
import SwiftData
import SwiftUI

/// Each quest owns its draft. Changing the selected pin creates a new sheet identity.
struct QuestDetailSheet: View {
    let quest: Quest
    let preview: Bool
    @Binding var detent: PresentationDetent
    let onPin: (Bool) -> Bool
    let onComplete: () -> Void
    let onRemove: () -> Void

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CompletionFlowModel()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var showPlaceInfo = false
    @State private var place: MKMapItem?
    @State private var confirmDiscard = false
    @State private var showNotes = false

    private var editing: Bool {
        !pickerItems.isEmpty || !draft.pickedImages.isEmpty ||
            !draft.journalText.isEmpty || draft.perceivedBoldness != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(quest.title).font(.title2.bold())
                    Button {
                        showPlaceInfo = true
                    } label: {
                        Label(quest.placeDisplayName, systemImage: "info.circle")
                            .multilineTextAlignment(.leading)
                    }
                    .disabled(place == nil)
                    .accessibilityHint("Shows place information")
                    Text(quest.actionDescription)
                    if quest.isLiveDrop {
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            Text("\(quest.formattedActivityTime) · \(quest.liveCountdownText ?? "Live Drop")")
                                .font(.subheadline.monospacedDigit())
                        }
                    } else {
                        Text("\(quest.formattedActivityTime) · \(quest.boldnessTier.displayName)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    if preview {
                        HStack {
                            Button("Pin for Later") { pin(open: false) }
                                .buttonStyle(.bordered)
                            Button("Let’s Go") { pin(open: true) }
                                .buttonStyle(.borderedProminent)
                                .tint(Color("AppPrimary"))
                                .foregroundStyle(Color("AppOnPrimary"))
                        }
                    } else {
                        Button("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill") {
                            place?.openInMaps(launchOptions: [
                                MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDefault
                            ])
                        }
                        .disabled(place == nil)
                        .buttonStyle(.bordered)
                        Divider()
                        completion
                    }

                    if let error = draft.errorMessage {
                        SubtleInlineError(message: error)
                    }
                    DisclosureGroup("About this Sidequest") {
                        VStack(alignment: .leading, spacing: 8) {
                            if quest.isLiveDrop, let reason = quest.formattedLiveReason { Text(reason) }
                            if !quest.whyHere.isEmpty { Text(quest.whyHere) }
                            Label(quest.formattedUnlockRadius, systemImage: "rays")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .safeAreaInset(edge: .bottom) {
                if draft.canComplete && !quest.isExpired {
                    Button {
                        if draft.complete(quest: quest, in: modelContext) { onComplete() }
                    } label: {
                        Label("Unlock & Complete", systemImage: "sparkles")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color("AppPrimary"))
                    .foregroundStyle(Color("AppOnPrimary"))
                    .controlSize(.large)
                    .disabled(!pickerItems.isEmpty)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .background(.bar)
                }
            }
            .navigationTitle(quest.isLiveDrop ? "Live Drop" : "Sidequest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") {
                        if editing { confirmDiscard = true } else { dismiss() }
                    }
                    .alert("Discard this memory?", isPresented: $confirmDiscard) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep Editing", role: .cancel) {}
                    }
                }
                if !preview && !editing {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("More", systemImage: "ellipsis") {
                            Button(quest.isLiveDrop ? "Hide Live Drop" : "Remove from Map",
                                   systemImage: "trash", role: .destructive, action: onRemove)
                        }
                    }
                }
            }
        }
        .tint(.primary)
        .onChange(of: draft.canComplete) { _, ready in
            if ready { detent = .large }
        }
        .onChange(of: draft.errorMessage) { _, error in
            if error != nil { detent = .large }
        }
        .interactiveDismissDisabled(editing)
        .presentationBackgroundInteraction(editing ? .disabled : .enabled(upThrough: .medium))
        .mapItemDetailSheet(isPresented: $showPlaceInfo, item: place, displaysMap: false)
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in draft.add(image) }.ignoresSafeArea()
        }
        .task(id: pickerItems) {
            guard !pickerItems.isEmpty else { return }
            await draft.loadPickedItems(pickerItems)
            if !Task.isCancelled { pickerItems = [] }
        }
        .task(id: quest.id) {
            place = await MKMapItemHydrator.shared.resolve(
                identifierRaw: quest.mkMapItemIdentifier,
                fallbackCoordinate: quest.coordinate,
                fallbackName: quest.placeDisplayName,
                onIdentifierRotated: { latest in
                    quest.mkMapItemIdentifier = latest
                    quest.updatedAt = .now
                    try? modelContext.save()
                }
            )
        }
    }

    private func pin(open: Bool) {
        if !onPin(open) { draft.errorMessage = "Couldn’t pin this Sidequest. Try again." }
    }

    @ViewBuilder
    private var completion: some View {
        if quest.isExpired {
            Text("This Live Drop has ended.")
        } else {
            if draft.pickedImages.isEmpty {
                Text("Add a photo from your visit to unlock this place.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(Array(draft.pickedImages.enumerated()), id: \.offset) { index, image in
                            RemovablePhotoThumbnail(image: image, onRemove: { draft.removeImage(at: index) })
                                .frame(width: 88, height: 88)
                        }
                    }
                }
            }
            if !pickerItems.isEmpty {
                ProgressView("Loading photos…")
            } else if draft.pickedImages.count < 5 {
                ViewThatFits(in: .horizontal) {
                    HStack { photoActions }.fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading) { photoActions }
                }
                .buttonStyle(.bordered)
            }
            if editing || showNotes {
                DisclosureGroup("Add a note or reaction", isExpanded: $showNotes) {
                    TextField("What do you want to remember?", text: $draft.journalText, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .padding(.vertical, 8)
                    Picker("How did it feel?", selection: $draft.perceivedBoldness) {
                        Text("No reaction").tag(PerceivedBoldness?.none)
                        ForEach(PerceivedBoldness.allCases, id: \.self) { choice in
                            Text(choice.displayName).tag(Optional(choice))
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
    }

    @ViewBuilder
    private var photoActions: some View {
        if CameraPicker.isAvailable {
            Button("Take Photo", systemImage: "camera") { showCamera = true }
        }
        PhotosPicker(selection: $pickerItems, maxSelectionCount: 5 - draft.pickedImages.count, matching: .images) {
            Label("Choose Photo", systemImage: "photo")
        }
    }
}
