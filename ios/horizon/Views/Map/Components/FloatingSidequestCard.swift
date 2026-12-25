//
//  FloatingSidequestCard.swift
//  horizon
//
//  Compact, content-hugging non-modal floating card docked cleanly above the
//  Tab Bar on MapScreen. Five crisp blocks, zero dead space, 1-tap Directions
//  and Place Info, and direct inline photo upload -> fog-reveal wave.
//

import PhotosUI
import SwiftUI

struct FloatingSidequestCard: View {
    enum Mode {
        case activeOrLive(Quest)
        case spotPreview(Quest)
    }

    let mode: Mode
    let maxCardHeight: CGFloat
    @Bindable var completion: CompletionFlowModel
    let onOpenPlaceInfo: (Quest) -> Void
    let onOpenDirections: (Quest) -> Void
    let onOpenCamera: () -> Void
    let onPinSpot: (Quest) -> Void
    let onComplete: (Quest) -> Void
    let onRemoveFromMap: (Quest) -> Void
    let onDismiss: () -> Void

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var dragY: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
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
            headerDragBar

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    placeAndDirectionsRow
                    metadataBlock

                    Text(quest.actionDescription)
                        .font(.subheadline)
                        .foregroundStyle(Color("AppPrimaryText").opacity(0.92))
                        .fixedSize(horizontal: false, vertical: true)

                    if isSpotPreview {
                        spotPreviewActions
                    } else if quest.isExpired {
                        expiredBanner
                    } else {
                        inlineCompletionSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 16)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    contentHeight = height
                }
            }
            .frame(height: contentHeight > 0 ? min(contentHeight, maxCardHeight) : nil)
            .scrollBounceBehavior(.basedOnSize)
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

    // MARK: 1. Header & Grabber

    private var headerDragBar: some View {
        VStack(spacing: 8) {
            Capsule()
                .fill(Color("AppSecondaryText").opacity(0.32))
                .frame(width: 36, height: 4)
                .padding(.top, 10)

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    conditionalEyebrow

                    Text(quest.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(2)
                }

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    if !isSpotPreview {
                        Menu {
                            Button {
                                noteFocused = false
                                onOpenDirections(quest)
                            } label: {
                                Label("Directions in Maps", systemImage: "arrow.triangle.turn.up.right.diamond")
                            }

                            Button {
                                noteFocused = false
                                onOpenPlaceInfo(quest)
                            } label: {
                                Label("Place Info", systemImage: "info.circle")
                            }

                            Divider()

                            Button(role: .destructive) {
                                noteFocused = false
                                onRemoveFromMap(quest)
                            } label: {
                                Label(
                                    quest.isLiveDrop ? "Hide Live Drop" : "Remove from Map",
                                    systemImage: "trash"
                                )
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color("AppSecondaryText"))
                                .frame(width: 30, height: 30)
                                .background(Color("AppBackground").opacity(0.9), in: Circle())
                        }
                        .accessibilityLabel("More options")
                    }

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

    @ViewBuilder
    private var conditionalEyebrow: some View {
        if quest.isLiveDrop {
            HStack(spacing: 5) {
                Image(systemName: "bolt.fill")
                    .font(.caption2)
                    .foregroundStyle(Color("AppPrimary"))
                Text("LIVE DROP")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
                    .foregroundStyle(Color("AppPrimary"))
                if let expiresAt = quest.expiresAt {
                    Text("·")
                        .foregroundStyle(Color("AppSecondaryText"))
                    LiveCountdownLabel(expiresAt: expiresAt)
                }
            }
        } else if isSpotPreview {
            Text("SPOT PREVIEW")
                .font(.caption2.weight(.bold))
                .tracking(1.0)
                .foregroundStyle(Color("AppPrimary"))
        } else if quest.discoveryKind == .iconic {
            HStack(spacing: 4) {
                Image(systemName: "star.fill")
                    .font(.caption2)
                Text("MUST-SEE")
                    .font(.caption2.weight(.bold))
                    .tracking(1.0)
            }
            .foregroundStyle(Color("AppPrimary"))
        }
    }

    // MARK: 2. Place + Quick Directions Row

    private var placeAndDirectionsRow: some View {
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

            Button {
                noteFocused = false
                onOpenDirections(quest)
            } label: {
                Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color("AppPrimary"))
                    .frame(width: 34, height: 34)
                    .background(Color("AppBackground"), in: Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("Directions to \(quest.placeDisplayName)")
        }
    }

    // MARK: 3. Quiet Metadata Line (+ Optional Live Drop Reason)

    private var metadataBlock: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(quest.boldnessTier.displayName)
                    .foregroundStyle(quest.boldnessTier.displayColor)
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedActivityTime)
                    .foregroundStyle(Color("AppSecondaryText"))
                Text("·")
                    .foregroundStyle(Color("AppSecondaryText"))
                Text(quest.formattedUnlockRadius)
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .font(.caption.weight(.medium))

            if quest.isLiveDrop, let reason = quest.formattedLiveReason, !reason.isEmpty {
                Text(reason)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color("AppPrimary"))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 5. Inline Photo Upload -> Unlock & Complete

    private var inlineCompletionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if completion.pickedImages.isEmpty {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    HStack(spacing: 10) {
                        Button {
                            noteFocused = false
                            onOpenCamera()
                        } label: {
                            Label("Take Photo to Unlock", systemImage: "camera.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color("AppOnPrimary"))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color("AppPrimary"), in: Capsule())
                        }
                        .buttonStyle(PressableButtonStyle())

                        PhotosPicker(
                            selection: $pickerItems,
                            maxSelectionCount: 5,
                            matching: .images
                        ) {
                            Image(systemName: "photo.on.rectangle.angled")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(Color("AppPrimaryText"))
                                .frame(width: 46, height: 46)
                                .background(Color("AppBackground"), in: Circle())
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityLabel("Choose photo from library")
                    }
                } else {
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: 5,
                        matching: .images
                    ) {
                        Label("Choose Photo to Unlock", systemImage: "photo.on.rectangle.angled")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color("AppOnPrimary"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color("AppPrimary"), in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(completion.pickedImages.enumerated()), id: \.offset) { index, img in
                            ZStack(alignment: .topTrailing) {
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 64, height: 64)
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

                        if completion.pickedImages.count < 5 {
                            PhotosPicker(
                                selection: $pickerItems,
                                maxSelectionCount: max(1, 5 - completion.pickedImages.count),
                                matching: .images
                            ) {
                                Image(systemName: "plus")
                                    .font(.title3.weight(.medium))
                                    .foregroundStyle(Color("AppSecondaryText"))
                                    .frame(width: 64, height: 64)
                                    .background(Color("AppBackground"), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(PressableButtonStyle())
                            .padding(.top, 4)
                            .accessibilityLabel("Add more photos")
                        }
                    }
                }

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
                        Label("Add a note", systemImage: "square.and.pencil")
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
                                .foregroundStyle(selected ? Color("AppOnPrimary") : Color("AppPrimaryText"))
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

                if let error = completion.errorMessage {
                    SubtleInlineError(message: error)
                }

                Button {
                    noteFocused = false
                    onComplete(quest)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                        Text("Unlock & Complete")
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color("AppOnPrimary"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color("AppPrimary"), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(!completion.canComplete)
            }
        }
        .padding(.top, 2)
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
                .foregroundStyle(Color("AppOnPrimary"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(Color("AppPrimary"), in: Capsule())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.top, 2)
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
