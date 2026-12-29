import SwiftUI

struct StoreFailureScreen: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let palette = Palette.forScheme(colorScheme)
        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: 10) {
                Text("SharkyAI can't open your chats")
                    .font(SharkyAIFont.title)
                    .foregroundStyle(palette.text)
                Text("Restart your iPhone and make sure that it has free storage. Then open SharkyAI again. The keyboard still works.")
                    .font(SharkyAIFont.subheadline)
                    .foregroundStyle(palette.text2)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
        }
    }
}
