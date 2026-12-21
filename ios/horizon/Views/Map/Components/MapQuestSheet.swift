import SwiftUI

struct MapQuestSheet: View {
    let model: MapScreenModel
    let height: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reducedMotion

    var body: some View {
        VStack(spacing: 12) {
            Button {
                if model.selected != nil { model.select(nil, reducedMotion: reducedMotion) }
                else { model.expanded.toggle() }
            } label: {
                VStack(spacing: 9) {
                    Capsule().fill(.white.opacity(0.33)).frame(width: 38, height: 4)
                    HStack(spacing: 9) {
                        Image(systemName: model.showingReward ? "checkmark.circle.fill" : "square.stack.3d.up")
                            .foregroundStyle(Color.mapAccent)
                        Text(statusTitle)
                            .font(.headline)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if model.active != nil {
                            Text(model.reveal > 0 ? "Arrived" : "\(Int(ceil(model.remaining))) m")
                                .foregroundStyle(Color.mapAccent)
                                .monospacedDigit()
                                .accessibilityLabel(model.reveal > 0 ? "Arrived" : "\(Int(ceil(model.remaining))) meters left")
                        } else if model.selected == nil {
                            Text("\(model.completed.count) of \(MapQuest.catalog.count)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Image(systemName: model.expanded || model.selected != nil ? "chevron.down" : "chevron.up")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                if drag.translation.height > 15 {
                    if model.selected != nil { model.select(nil, reducedMotion: reducedMotion) }
                    model.expanded = false
                } else if drag.translation.height < -15 && model.selected == nil {
                    model.expanded = true
                }
            })

            if let active = model.active {
                ProgressView(value: 1 - model.remaining / active.route(from: model.last).length)
                    .accessibilityLabel("Simulated walk")
                    .padding(.horizontal, 10)
            }
            if let quest = model.selected {
                detail(quest)
            } else {
                shortcuts
            }
            if model.expanded {
                Divider()
                ScrollView {
                    log
                }
                .frame(height: min(364, max(100, height - 310)))
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(.horizontal, 12)
        .foregroundStyle(.white)
    }

    private var statusTitle: String {
        if let quest = model.active ?? model.selected { return quest.title }
        if model.showingReward && !model.expanded, let last = model.last {
            return last.place
        }
        return "Quests"
    }

    private var shortcuts: some View {
        HStack(spacing: 5) {
            ForEach(MapPerspective.allCases, id: \.self) { level in
                let selected = level == model.camera.pose.perspective
                Button {
                    model.navigate(level, reducedMotion: reducedMotion)
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: level.icon)
                            .font(.system(size: 19, weight: .medium))
                            .frame(height: 22)
                        Text(level.rawValue).font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(selected ? Color.mapAccent : .white)
                    .frame(maxWidth: .infinity, minHeight: 63)
                    .background(selected ? Color.mapAccent.opacity(0.17) : .clear, in: .rect(cornerRadius: 19))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func detail(_ quest: MapQuest) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(quest.place + " · " + quest.district.rawValue)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.mapAccent)
            if let requirement = quest.prerequisite, !model.completed.contains(requirement) {
                Label("Finish “\(requirement.title)” to unlock this quest.", systemImage: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
            } else {
                Text(quest.clue).font(.subheadline).foregroundStyle(.white.opacity(0.83))
                Button {
                    model.start(quest, reducedMotion: reducedMotion)
                } label: {
                    HStack {
                        Text("Start quest")
                        Spacer()
                        Label("\(Int(quest.route(from: model.last).length.rounded())) m", systemImage: "figure.walk")
                    }
                    .font(.headline)
                    .padding(.horizontal, 20)
                    .primaryCapsule()
                }
                .buttonStyle(PressableButtonStyle())
            }
        }
        .padding(.horizontal, 8)
    }

    private var log: some View {
        let completed = model.completed
        return LazyVStack(alignment: .leading, spacing: 18) {
            questSection("Available", quests: MapQuest.catalog.filter { $0.available(in: completed) })
            questSection("Locked", quests: MapQuest.catalog.filter { !completed.contains($0) && !$0.available(in: completed) })
            questSection("Completed", quests: MapQuest.catalog.filter { completed.contains($0) })
            Divider()
            Button("Reset demo exploration", systemImage: "arrow.counterclockwise") {
                model.reset(reducedMotion: reducedMotion)
            }
            Text("Simulated walks only. Demo progress resets when you close the app and stays separate from your Logbook.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.bottom, 14)
    }

    @ViewBuilder private func questSection(_ title: String, quests: [MapQuest]) -> some View {
        if !quests.isEmpty {
            HStack {
                Text(title)
                Spacer()
                Text(quests.count, format: .number).monospacedDigit()
            }
            .font(.caption.bold())
            .foregroundStyle(.secondary)
            ForEach(quests) { quest in
                let available = quest.available(in: model.completed)
                let done = model.completed.contains(quest)
                Button {
                    model.select(quest, reducedMotion: reducedMotion)
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: done ? "checkmark.circle.fill" : available ? "mappin" : "lock.fill")
                            .foregroundStyle(available || done ? Color.mapAccent : Color.gray)
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(quest.title).font(.subheadline.bold())
                            Text(quest.place + " · " + quest.district.rawValue)
                                .font(.caption).foregroundStyle(.secondary)
                            if !available && !done, let requirement = quest.prerequisite {
                                Text("Finish “\(requirement.title)” to unlock")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if !done { Image(systemName: "chevron.right").font(.caption) }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(done || model.active != nil)
            }
        }
    }
}
