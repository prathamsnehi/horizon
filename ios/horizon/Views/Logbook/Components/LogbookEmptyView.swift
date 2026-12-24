//
//  LogbookEmptyView.swift
//  horizon
//

import SwiftUI

struct LogbookEmptyView: View {
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "book.closed.fill")
                .font(.largeTitle)
                .foregroundStyle(Color("AppPrimary"))

            Text("Your map is waiting.")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color("AppPrimaryText"))

            Text("Complete your first Sidequest with a photo and it will live here forever.")
                .font(.subheadline)
                .foregroundStyle(Color("AppSecondaryText"))
                .multilineTextAlignment(.center)
        }
        .padding(40)
    }
}
