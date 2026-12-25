//
//  ActiveQuestsTray.swift
//  horizon
//
//  Compact, content-hugging non-modal tray docked above the Tab Bar on MapScreen
//  so users can immediately see and jump to their Pinned Sidequests vs. Today's
//  Live Drop without mixing the two together.
//

import SwiftUI

struct ActiveQuestsTray: View {
    let pinnedQuests: [Quest]
    let liveDrops: [Quest]
    let maxTrayHeight: CGFloat
    let onSelectQuest: (Quest) -> Void
    let onDismiss: () -> Void

    @State private var dragY: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    private var headerTitle: String {
        if pinnedQuests.isEmpty {
            return "Live Drop"
        }
        if liveDrops.isEmpty {
            return pinnedQuests.count == 1 ? "Pinned Sidequest" : "Pinned Sidequests"
        }
        return "On Your Map"
    }

    var body: some View {
        VStack(spacing: 0) {
            headerDragBar

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    if !pinnedQuests.isEmpty {
                        if !liveDrops.isEmpty {
                            sectionLabel("Pinned", color: Color("AppSecondaryText"))
                        }
                        ForEach(Array(pinnedQuests.enumerated()), id: \.element.id) { index, quest in
                            pinnedRow(for: quest)
                            if index < pinnedQuests.count - 1 {
                                Divider().padding(.leading, 44).opacity(0.6)
                            }
                        }
                    }

                    if !liveDrops.isEmpty {
                        if !pinnedQuests.isEmpty {
                            Divider()
                                .padding(.vertical, 8)
                                .opacity(0.6)
                        }
                        sectionLabel("Today's Live Drop", color: Color("AppPrimary"))
                        ForEach(Array(liveDrops.enumerated()), id: \.element.id) { index, quest in
                            liveDropRow(for: quest)
                            if index < liveDrops.count - 1 {
                                Divider().padding(.leading, 44).opacity(0.6)
                            }
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                    contentHeight = height
                }
            }
            .frame(height: contentHeight > 0 ? min(contentHeight, maxTrayHeight) : nil)
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color("AppSurface"))
                .shadow(color: .black.opacity(0.22), radius: 20, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color("AppSecondaryText").opacity(0.14), lineWidth: 0.75)
        )
        .offset(y: max(0, dragY))
        .accessibilityAction(.escape) { onDismiss() }
    }

    private var headerDragBar: some View {
        VStack(spacing: 8) {
            Capsule()
                .fill(Color("AppSecondaryText").opacity(0.32))
                .frame(width: 36, height: 4)
                .padding(.top, 10)

            HStack {
                Text(headerTitle)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Color("AppPrimaryText"))

                Spacer(minLength: 8)

                Button(action: onDismiss) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("AppSecondaryText"))
                        .frame(width: 30, height: 30)
                        .background(Color("AppBackground").opacity(0.9), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 8)
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 8)
                .onChanged { value in
                    dragY = max(0, value.translation.height)
                }
                .onEnded { value in
                    if value.translation.height > 70 || value.predictedEndTranslation.height > 150 {
                        onDismiss()
                    } else {
                        withAnimation(.snappy(duration: 0.22)) { dragY = 0 }
                    }
                }
        )
    }

    private func sectionLabel(_ title: String, color: Color) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(color)
            .padding(.top, 4)
            .padding(.bottom, 6)
    }

    private func pinnedRow(for quest: Quest) -> some View {
        Button {
            onSelectQuest(quest)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "flag.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("AppOnPrimary"))
                    .frame(width: 30, height: 30)
                    .background(Color("AppPrimary"), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(quest.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    Text(quest.placeLine)
                        .font(.caption)
                        .foregroundStyle(Color("AppSecondaryText"))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText").opacity(0.6))
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func liveDropRow(for quest: Quest) -> some View {
        Button {
            onSelectQuest(quest)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "bolt.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("AppPrimary"))
                    .frame(width: 30, height: 30)
                    .background(Color("AppPrimary").opacity(0.15), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(quest.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .lineLimit(1)
                    HStack(spacing: 5) {
                        Text(quest.placeDisplayName)
                            .lineLimit(1)
                        if let countdown = quest.liveCountdownText {
                            Text("·")
                            Text(countdown)
                                .monospacedDigit()
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(Color("AppSecondaryText"))
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText").opacity(0.6))
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
