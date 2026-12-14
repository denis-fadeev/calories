import SwiftUI

private struct PrimaryActionStyle: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .tint(colorScheme == .dark ? Color(white: 0.94) : Color.black.opacity(0.8))
    }
}

extension View {
    func primaryActionStyle() -> some View {
        modifier(PrimaryActionStyle())
    }
}
