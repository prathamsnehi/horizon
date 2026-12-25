//
//  TasteDeckStep.swift
//  horizon
//
//  Screen 2 — Fast single-screen 2-column SF Symbol taste grid.
//  All 8 tastes sit cleanly above the fold so onboarding takes seconds.
//

import SwiftUI

struct TasteDeckStep: View {
    @Bindable var model: OnboardingFlowScreenModel
    let onBack: () -> Void
    let onContinue: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color("AppPrimaryText"))
                        .frame(width: 38, height: 38)
                        .background(Color("AppSurface"), in: Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("Back")

                OnboardingProgressBar(currentStep: 1)

                Button("Skip") { onContinue() }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color("AppSecondaryText"))
                    .frame(minWidth: 38, alignment: .trailing)
            }
            .padding(.horizontal, 24)
            .padding(.top, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What draws you out?")
                            .font(.title.weight(.bold))
                            .foregroundStyle(Color("AppPrimaryText"))
                        Text("Pick a few to shape your first Sidequests.")
                            .font(.subheadline)
                            .foregroundStyle(Color("AppSecondaryText"))
                    }

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(TasteCard.presets) { card in
                            let selected = model.interests.contains(card.label)
                            Button {
                                model.toggleInterest(card.label)
                            } label: {
                                VStack(alignment: .leading, spacing: 12) {
                                    HStack {
                                        Image(systemName: card.icon)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(selected ? Color("AppPrimary") : Color("AppSecondaryText"))
                                        Spacer()
                                        if selected {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.subheadline)
                                                .foregroundStyle(Color("AppPrimary"))
                                        }
                                    }

                                    Text(card.label)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Color("AppPrimaryText"))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(selected ? Color("AppPrimary").opacity(0.12) : Color("AppSurface"))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .strokeBorder(
                                            selected ? Color("AppPrimary") : Color("AppSecondaryText").opacity(0.18),
                                            lineWidth: selected ? 1.5 : 0.5
                                        )
                                )
                            }
                            .buttonStyle(PressableButtonStyle())
                            .sensoryFeedback(.selection, trigger: selected)
                        }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 20)
                .padding(.bottom, 20)
            }

            Button(action: onContinue) {
                HStack(spacing: 8) {
                    Text("Continue")
                    Image(systemName: "arrow.right")
                }
                .primaryCapsule(isEnabled: !model.interests.isEmpty)
            }
            .buttonStyle(PressableButtonStyle())
            .disabled(model.interests.isEmpty)
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 24)
        }
    }
}
