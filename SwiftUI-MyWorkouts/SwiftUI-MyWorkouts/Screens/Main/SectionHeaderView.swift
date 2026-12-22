import SwiftUI

/// Sticky-заголовок секции (паритет SectionHeader.kt): линия — подпись —
/// линия; фон не нужен — заголовок SwiftUI-списка непрозрачен сам.
struct SectionHeaderView: View {
    let title: String

    var body: some View {
        HStack(spacing: 12) {
            Rectangle()
                .fill(Color.secondary)
                .frame(height: 1)
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            Rectangle()
                .fill(Color.secondary)
                .frame(height: 1)
        }
        .padding(.vertical, 8)
    }
}
