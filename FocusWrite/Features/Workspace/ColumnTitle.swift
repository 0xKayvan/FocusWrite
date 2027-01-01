#if os(macOS)
import SwiftUI

struct ColumnTitle: View {
    let title: String
    var icon: String?

    var body: some View {
        HStack(spacing: 6) {
            if let icon { Lucide.image(icon).accessibilityHidden(true) }
            Text(title)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
        .font(.title3.weight(.semibold))
        .help(title)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
    }
}
#endif
