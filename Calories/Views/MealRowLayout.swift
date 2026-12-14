import SwiftUI

/// Shared geometry keeps queued, failed and completed meals aligned in the diary.
struct MealRowLayout<Title: View, Subtitle: View>: View {
    let photo: Data?
    let capturedAt: Date?
    var needsReview = false
    var showsDisclosure = true
    var subtitleLines = 1
    @ViewBuilder var title: () -> Title
    @ViewBuilder var subtitle: () -> Subtitle

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            MealPhoto(data: photo)
                .frame(width: 62, height: 62)
                .clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 5) {
                title()
                    .font(.body.weight(.medium))
                    .lineLimit(1).truncationMode(.tail)
                subtitle()
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(subtitleLines)
                if capturedAt != nil || needsReview {
                    HStack(spacing: 8) {
                        if let capturedAt { Text(capturedAt, style: .time) }
                        if needsReview { Text("Quick question").foregroundStyle(.red) }
                    }
                    .font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                .opacity(showsDisclosure ? 1 : 0)
                .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .contentShape(.rect)
    }
}
