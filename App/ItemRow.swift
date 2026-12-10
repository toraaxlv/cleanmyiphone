import SwiftUI
import UIKit

/// Satu baris item. Preview besar di kiri, ukuran MB di kanan, status pilih jelas di bawah judul.
struct LargeItemRow: View {
    let item: MediaItem
    let service: PhotoService
    let isSelected: Bool
    let isProtected: Bool

    @State private var image: UIImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    Rectangle().fill(Color.secondary.opacity(0.15))
                        .overlay(ProgressView())
                }
            }
            .frame(width: 96, height: 96)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .bottomLeading) {
                if item.isVideo {
                    Label(Self.durationText(item.duration), systemImage: "play.fill")
                        .font(.caption2.bold())
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(.black.opacity(0.55), in: Capsule())
                        .foregroundStyle(.white)
                        .padding(4)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(Self.timeFormatter.string(from: item.date))
                    .font(.subheadline.bold())
                Text("\(item.pixelWidth) × \(item.pixelHeight) piksel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(badges.joined(separator: " · "))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(statusText)
                    .font(.caption2.bold())
                    .foregroundStyle(isSelected ? Color.green : Color.secondary)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text(DaySorter.formatMB(item.byteSize))
                    .font(.headline)
                    .monospacedDigit()
                Text(item.sizeIsExact ? "ukuran asli" : "estimasi")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else if isProtected {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 4)
        .task(id: item.id) {
            image = await service.thumbnail(for: item.id, size: 240)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityText)
    }

    private var badges: [String] {
        var parts: [String] = [item.isVideo ? "Video" : "Foto"]
        if item.isScreenshot { parts.append("Screenshot") }
        if item.isLivePhoto { parts.append("Live Photo") }
        if item.isFavorite { parts.append("Favorit") }
        return parts
    }

    private var statusText: String {
        if isSelected { return "Terpilih buat dihapus" }
        if isProtected { return "Terkunci oleh aturan aman" }
        return "Ketuk buat pilih"
    }

    private var accessibilityText: String {
        "\(badges.joined(separator: ", ")), \(DaySorter.formatMB(item.byteSize)), \(statusText)"
    }

    private static func durationText(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded())
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "d MMM yyyy, HH:mm"
        return formatter
    }()
}
