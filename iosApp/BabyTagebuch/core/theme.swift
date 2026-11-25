import SwiftUI

/// "Warm & ruhig" look: cream background, white cards.
extension Color {
    static let appBackground = Color("AppBackground")
    static let cardBackground = Color("CardBackground")
    static let accentSoft = Color("AccentSoft")
}

extension View {
    /// Cream background behind lists, forms and scroll views.
    func appBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.appBackground)
    }

    /// Section title like "Monat 7" instead of the small uppercase list header.
    func sectionTitleStyle() -> some View {
        font(.title3.weight(.semibold))
            .foregroundStyle(.primary)
            .textCase(nil)
    }
}
