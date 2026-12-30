import SwiftUI

extension View {
    /// Apply after .disabled() so the native help belongs to an enabled
    /// container even when the underlying action cannot be invoked.
    /// No gesture, tracking timer or overlay competes with the button.
    func iconHelp(_ title: String, disabledReason: String? = nil) -> some View {
        let tooltip = disabledReason.map { title + "\n" + $0 } ?? title
        return HStack(spacing: 0) {
            self.accessibilityLabel(Text(title)).help(Text(tooltip))
        }
        .contentShape(Rectangle())
        .help(Text(tooltip))
    }
}
