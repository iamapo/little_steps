import SwiftUI

/// "Warm & ruhig" look: cream background, white cards.
extension Color {
    static let appBackground = Color("AppBackground")
    static let cardBackground = Color("CardBackground")
    static let accentSoft = Color("AccentSoft")
    /// Marks what the other person in a shared diary added; teal next to the clay accent.
    static let partnerAccent = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.47, green: 0.76, blue: 0.80, alpha: 1)
            : UIColor(red: 0.18, green: 0.43, blue: 0.47, alpha: 1)
    })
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
