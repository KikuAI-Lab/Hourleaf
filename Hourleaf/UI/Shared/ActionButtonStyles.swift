import SwiftUI

extension View {
    @ViewBuilder
    func hourleafPrimaryAction() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent)
                .buttonBorderShape(.capsule)
        } else {
            buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder
    func hourleafSecondaryAction() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass)
                .buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder
    func hourleafIconAction() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .tint(.primary)
        } else {
            buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .tint(.primary)
        }
    }
}
