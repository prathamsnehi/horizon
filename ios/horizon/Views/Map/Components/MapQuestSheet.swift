import SwiftUI

struct MapQuestSheet: View {
    let model: MapScreenModel
    let height: CGFloat
    let complete: (MapQuest) -> Void
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var detailHeight: CGFloat = 190

    private var compact: Bool {
        !model.expanded && model.selected == nil && typeSize < .xxLarge
    }

    var body: some View {
        VStack(spacing: 8) {
            VStack(spacing: 4) {
                Capsule()
                    .fill(Color("AppSecondaryText").opacity(0.4))
                    .frame(width: 36, height: 4)
                    .accessibilityHidden(true)
                HStack(spacing: 8) {
                    header
                    if compact { shortcuts }
                }
            }
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                if drag.translation.height > 15 {
                    if model.selected != nil { model.select(nil, reducedMotion: reducedMotion) }
                    model.expanded = false
                } else if drag.translation.height < -15 && model.selected == nil {
                    model.expanded = true
                }
            })

            if let quest = model.selected {
                ScrollView {
                    detail(quest)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { detailHeight = $0 }
                }
                .frame(height: min(detailHeight, max(100, height - 150)))
                .scrollBounceBehavior(.basedOnSize)
            } else if !compact {
                shortcuts
            }
            if model.expanded {
                ScrollView {
                    log
                }
                .frame(height: min(364, max(100, height - 215)))
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
    }

    private var header: some View {
        Button {
            if model.selected != nil { model.select(nil, reducedMotion: reducedMotion) }
            else { model.expanded.toggle() }
        } label: {
            HStack(spacing: 8) {
                if model.showingReward && !model.expanded {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color("AppPrimary"))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.selected == nil {
                        Text("\(model.completed.count) of \(MapQuest.catalog.count) completed")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Color("AppSecondaryText"))
                    }
                }
                if !compact { Spacer(minLength: 0) }
                Image(systemName: model.expanded || model.selected != nil ? "chevron.down" : "chevron.up")
                    .font(.caption.bold())
                    .foregroundStyle(Color("AppSecondaryText"))
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(model.expanded || model.selected != nil ? "Collapse quest sheet" : "Show all quests")
    }

    private var statusTitle: String {
        if let quest = model.selected { return quest.title }
        if model.showingReward && !model.expanded, let last = model.completed.first {
            return last.place
        }
        return "Quests"
    }

    private var shortcuts: some View {
        HStack(spacing: 0) {
            ForEach(MapPerspective.allCases, id: \.self) { level in
                let selected = level == model.camera.perspective
                Button {
                    model.navigate(level, reducedMotion: reducedMotion)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: level.icon)
                        if !compact { Text(level.rawValue) }
                    }
                    .font(compact ? .body : .caption.weight(.semibold))
                    .foregroundStyle(selected ? Color.black : Color("AppPrimaryText"))
                    .frame(minWidth: 44, maxWidth: compact ? 48 : .infinity, minHeight: 36)
                    .background {
                        if selected { Capsule().fill(.primaryCTA) }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel(level.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 4)
        .background(Color("AppBackground"), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Map views")
    }

    private func detail(_ quest: MapQuest) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            MicroLabel(text: quest.district.rawValue)
            Text(quest.place)
                .font(.headline)
            Text(quest.clue).font(.subheadline).foregroundStyle(Color("AppSecondaryText"))
            Button {
                complete(quest)
            } label: {
                Text("Complete quest").primaryCapsule()
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.bottom, 4)
    }

    private var log: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            questSection("Available", quests: model.choices)
            questSection("Completed", quests: model.completed)
            Divider()
            Button("Reset demo exploration", systemImage: "arrow.counterclockwise") {
                model.reset(reducedMotion: reducedMotion)
            }
            .buttonStyle(.plain)
            Text("Demo progress resets when you close the app and stays separate from your Logbook.")
                .font(.caption).foregroundStyle(Color("AppSecondaryText"))
        }
        .font(.subheadline)
        .padding(.top, 10)
        .padding(.bottom, 14)
    }

    @ViewBuilder private func questSection(_ title: String, quests: [MapQuest]) -> some View {
        if !quests.isEmpty {
            HStack {
                Eyebrow(text: title)
                Spacer()
                Text(quests.count, format: .number).monospacedDigit()
            }
            .font(.caption.bold())
            .foregroundStyle(Color("AppSecondaryText"))
            ForEach(quests) { quest in
                let done = model.completed.contains(quest)
                Button {
                    model.select(quest, reducedMotion: reducedMotion)
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: done ? "checkmark.circle.fill" : "mappin")
                            .foregroundStyle(Color("AppPrimary"))
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(quest.title).font(.subheadline.bold())
                            Text(quest.place + " · " + quest.district.rawValue)
                                .font(.caption).foregroundStyle(Color("AppSecondaryText"))
                        }
                        Spacer()
                        if !done { Image(systemName: "chevron.right").font(.caption) }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(done)
            }
        }
    }
}
