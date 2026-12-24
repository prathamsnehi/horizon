//
//  FloatingSidequestCard.swift
//  horizon
//
//  Non-modal floating card docked cleanly above the Tab Bar on MapScreen.
//  - Active Sidequests & Live Drops: shows essential place/mission info,
//    1-tap Apple Place Info, and inline photo upload + Unlock & Complete
//    right near the top (no full-page detour!).
//  - Dim-Fog Spot Previews: 1-tap Pin to Map or Dismiss.
//  Drag-to-dismiss attaches strictly to the top grabber/header bar so it
//  never fights the inner ScrollView.
//

import PhotosUI
import SwiftUI

struct FloatingSidequestCard: View {
    enum Mode {
        case activeOrLive(Quest)
        case spotPreview(Quest)
    }

    let mode: Mode
    @Bindable var completion: CompletionFlowModel
    let onOpenPlaceInfo: (Quest) -> Void
    let onOpenCamera: () -> Void
    let onPinSpot: (Quest) -> Void
    let onComplete: (Quest) -> Void
    let onRemoveFromMap: (Quest) -> Void
    let onDismiss: () -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var dragY: CGFloat = 0
    @State private var showNoteField = false
    @FocusState private var noteFocused: Bool

    private var quest: Quest {
        switch mode {
        case .activeOrLive(let q), .spotPreview(let q): q
        }
    }

    private var isSpotPreview: Bool {
        if case .spotPreview = mode { return true }
        return false
    }

    var body: some View {
        VStack(spacing: 0) {
            // Grabber + Header Bar (ONLY this zone owns drag-to-dismiss!)
            headerDragBar

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Place + metadata row + 1-tap Apple Place Info
                    placeAndMetaRow

                    // Action mission + why here
                    VStack(alignment: .leading, spacing: 6) {
                        Text(quest.actionDescription)
                            .font(.subheadline)
                            .foregroundStyle(Color("AppPrimaryText"))
                            .fixedSize(horizontal: false, vertical: true)

                        if !quest.whyHere.isEmpty {
                            Text(quest.whyHere)
                                .font(.caption)
                                .foregroundStyle(Color("AppSecondaryText"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if isSpotPreview {
                        spotPreviewActions
                    } else if quest.isExpired {
                        expiredBanner
                    } else {
                        inlineCompletionSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
            }
            .frame(maxHeight: UIScreen.main.bounds.height * 0.54)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color("AppSurface"))
                .shadow(color: .black.opacity(0.24), radius: 22, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color("AppSecondaryText").opacity(0.14), lineWidth: 0.75)
        )
        .offset(y: max(0, dragY))
        .accessibilityAction(.escape) { onDismiss() }
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                await completion.loadPickedItems(newItems)
                pickerItems = []
            }
        }
        .task(id: quest.id) {
            MKMapItemHydrator.shared.prewarm(identifierRaw: quest.mkMapItemIdentifier)
        }
    }

    // MARK: Header & Grabber

    private var headerDragBar: some View {
        VStack(spacing: 10) {
            Capsule()
                .fill(Color("AppSecondaryText").opacity(0.32))
                .frame(width: 38, height: 4)
                .padding(.top, 10)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(quest.discoveryKind.badgeText)
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(Color("AppPrimary"))

                        if quest.isLiveDrop, let expiresAt = quest.expiresAt {
                            Text("·")
                                .foregroundStyle(Color("AppSecondaryText"))
                            LiveCountdownLabel(expiresAt: expiresAt)
                        }
                    }

                    Text(quest.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                Button {
                    noteFocused = false
                    onDismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
                        .frame(width: 30, height: 30)
                        .background(Color("AppBackground").opacity(0.9), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Dismiss")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 10)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    dragY = max(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height > 70 || value.predictedEndTranslation.height > 150 {
                        noteFocused = false
                        onDismiss()
                    } else {
                        withAnimation(.snappy(duration: 0.22)) { dragY = 0 }
                    }
                }
        )
    }

    // MARK: Place + Metadata Row

    private var placeAndMetaRow: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    noteFocused = false
                    onOpenPlaceInfo(quest)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(Color("AppPrimary"))
                        Text(quest.placeLine)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color("AppSecondaryText"))
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Color("AppBackground"), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Place Info for \(quest.placeDisplayName)")

                Spacer(minLength: 4)

                Label(quest.formattedUnlockRadius, systemImage: "rays")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppPrimary"))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Color("AppPrimary").opacity(0.14), in: Capsule())
            }

            HStack(spacing: 8) {
                BoldnessPips(tier: quest.boldnessTier)
                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Image(systemName: "clock")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedActivityTime)
                    .foregroundStyle(Color("AppPrimaryText"))

                if let reason = quest.liveReason, !reason.isEmpty {
                    Text("·")
                        .foregroundStyle(Color("AppSecondaryText"))
                    Text(reason)
                        .foregroundStyle(Color("AppSecondaryText"))
                        .lineLimit(1)
                }
            }
            .font(.caption.weight(.medium))
        }
    }

    // MARK: Inline Photo Upload + Unlock & Complete (Zero Full-Page Detour!)

    private var inlineCompletionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider().opacity(0.5)

            // Photo picker controls right at top of completion block
            HStack(spacing: 10) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button {
                        noteFocused = false
                        onOpenCamera()
                    } label: {
                        Label("Take Photo", systemImage: "camera.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color("AppPrimaryText"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Color("AppBackground"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(PressableButtonStyle())
                }

                let hasPhotos = !completion.pickedImages.isEmpty
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: 5,
                    matching: .images
                ) {
                    Label(hasPhotos ? "Add More" : "Add Photo", systemImage: "photo.on.rectangle.angled")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Color("AppBackground"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(PressableButtonStyle())
            }

            // Inline selected photo thumbnails
            if !completion.pickedImages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(completion.pickedImages.enumerated()), id: \.offset) { index, img in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 68, height: 68)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                                Button {
                                    completion.removeImage(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(.white, .black.opacity(0.65))
                                }
                                .offset(x: 4, y: -4)
                                .accessibilityLabel("Remove photo")
                            }
                            .padding(.top, 4)
                            .padding(.trailing, 4)
                        }
                    }
                }

                // Optional 1-line note + 1-tap perceived boldness reaction
                if showNoteField || !completion.journalText.isEmpty {
                    TextField("Add a quick memory note (optional)", text: $completion.journalText, axis: .vertical)
                        .lineLimit(1...3)
                        .font(.subheadline)
                        .focused($noteFocused)
                        .padding(11)
                        .background(Color("AppBackground"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Button {
                        showNoteField = true
                        noteFocused = true
                    } label: {
                        Label("Add an optional note", systemImage: "square.and.pencil")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color("AppSecondaryText"))
                    }
                    .buttonStyle(.plain)
                }

                HStack(spacing: 6) {
                    Text("Felt:")
                        .font(.caption)
                        .foregroundStyle(Color("AppSecondaryText"))
                    ForEach(PerceivedBoldness.allCases, id: \.self) { option in
                        let selected = completion.perceivedBoldness == option
                        Button {
                            completion.perceivedBoldness = selected ? nil : option
                        } label: {
                            Text(option.displayName)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(selected ? .black : Color("AppPrimaryText"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    selected ? Color("AppPrimary") : Color("AppBackground"),
                                    in: Capsule()
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let error = completion.errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            // Primary Unlock CTA
            Button {
                noteFocused = false
                onComplete(quest)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                    Text(completion.canComplete ? "Unlock & Complete" : "Add a photo to unlock")
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(completion.canComplete ? .black : Color("AppSecondaryText"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    completion.canComplete ? Color("AppPrimary") : Color("AppBackground"),
                    in: Capsule()
                )
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(!completion.canComplete)

            if !quest.isLiveDrop {
                Button {
                    noteFocused = false
                    onRemoveFromMap(quest)
                } label: {
                    Text("Remove from map")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Color("AppSecondaryText"))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 2)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Spot Preview & Expired States

    private var spotPreviewActions: some View {
        HStack(spacing: 10) {
            Button {
                onDismiss()
            } label: {
                Text("Not now")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimaryText"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color("AppBackground"), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())

            Button {
                onPinSpot(quest)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "mappin.and.ellipse")
                    Text("Pin to Map")
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color("AppPrimary"), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.top, 4)
    }

    private var expiredBanner: some View {
        Text("This Live Drop has ended.")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Color("AppSecondaryText"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color("AppBackground"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct LiveCountdownLabel: View {
    let expiresAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let remaining = expiresAt.timeIntervalSince(context.date)
            if remaining <= 0 {
                Text("Ended")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText"))
            } else if remaining < 3600 {
                Text(expiresAt, style: .timer)
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color("AppPrimary"))
            } else {
                let hours = Int(remaining / 3600)
                let mins = Int(remaining.truncatingRemainder(dividingBy: 3600) / 60)
                Text("\(hours)h \(mins)m left")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color("AppPrimary"))
            }
        }
    }
}
