import AVKit
import SwiftUI
import UIKit

/// Satu baris item. Preview besar di kiri, ukuran MB di kanan, status pilih jelas di bawah judul.
/// Ketuk buat pilih atau batalkan, tahan lama buat preview besar yang bisa digeser antar item.
struct LargeItemRow: View {
    let item: MediaItem
    let service: PhotoService
    let isSelected: Bool
    let isProtected: Bool
    var onToggle: (() -> Void)?
    var previewItems: [MediaItem] = []
    var isItemSelected: (MediaItem) -> Bool = { _ in false }
    var isItemProtected: (MediaItem) -> Bool = { _ in false }
    var onToggleItem: (MediaItem) -> Void = { _ in }

    @State private var image: UIImage?
    @State private var showPreview = false

    private var pagerItems: [MediaItem] {
        previewItems.isEmpty ? [item] : previewItems
    }

    private var pagerStartIndex: Int {
        pagerItems.firstIndex(where: { $0.id == item.id }) ?? 0
    }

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
        .contentShape(Rectangle())
        .task(id: item.id) {
            image = await service.thumbnail(for: item.id, size: 240)
        }
        .gesture(
            LongPressGesture(minimumDuration: 0.45)
                .exclusively(before: TapGesture())
                .onEnded { value in
                    switch value {
                    case .first:
                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                        showPreview = true
                    case .second:
                        onToggle?()
                    }
                }
        )
        .sheet(isPresented: $showPreview) {
            MediaPreviewView(items: pagerItems,
                             startIndex: pagerStartIndex,
                             service: service,
                             isSelected: isItemSelected,
                             isProtected: isItemProtected,
                             onToggle: onToggleItem)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(accessibilityText)
        .accessibilityHint("Ketuk buat pilih. Tahan lama buat preview besar yang bisa digeser.")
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

/// Preview layar penuh dari tahan lama, bisa digeser kiri kanan buat compare antar item
/// dalam daftar yang sama. Panel metadata dan tombol pilih selalu mengikuti item aktif.
struct MediaPreviewView: View {
    let items: [MediaItem]
    @ObservedObject var service: PhotoService
    let isSelected: (MediaItem) -> Bool
    let isProtected: (MediaItem) -> Bool
    let onToggle: (MediaItem) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var index: Int

    init(items: [MediaItem],
         startIndex: Int,
         service: PhotoService,
         isSelected: @escaping (MediaItem) -> Bool,
         isProtected: @escaping (MediaItem) -> Bool,
         onToggle: @escaping (MediaItem) -> Void) {
        self.items = items
        self.service = service
        self.isSelected = isSelected
        self.isProtected = isProtected
        self.onToggle = onToggle
        _index = State(initialValue: PreviewPager.clampedIndex(startIndex, count: items.count))
    }

    private var currentItem: MediaItem {
        items[PreviewPager.clampedIndex(index, count: items.count)]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $index) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { pageIndex, pageItem in
                        MediaPreviewPage(item: pageItem,
                                         service: service,
                                         isCurrent: pageIndex == index)
                            .tag(pageIndex)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .always))
                .background(Color.black)
                .task(id: index) {
                    await prefetchNeighbors()
                }

                bottomPanel(for: currentItem)
            }
            .navigationTitle("Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
    }

    /// Hangatkan cache gambar halaman tetangga supaya swipe berikutnya tidak menunggu decode lagi.
    private func prefetchNeighbors() async {
        for neighbor in [index - 1, index + 1] where neighbor >= 0 && neighbor < items.count {
            _ = await service.previewImage(for: items[neighbor].id)
        }
    }

    private func bottomPanel(for item: MediaItem) -> some View {
        let protected = isProtected(item)
        let selected = isSelected(item)
        return VStack(alignment: .leading, spacing: 10) {
            Text(Self.timeFormatter.string(from: item.date))
                .font(.headline)
            Text("\(item.pixelWidth) × \(item.pixelHeight) piksel · \(DaySorter.formatMB(item.byteSize)) (\(item.sizeIsExact ? "ukuran asli" : "estimasi"))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(Self.badges(for: item))
                .font(.footnote)
                .foregroundStyle(.secondary)

            if protected {
                Label("Terkunci oleh Aturan Aman", systemImage: "lock.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            } else {
                Button {
                    onToggle(item)
                    dismiss()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle.fill")
                        Text(Self.selectButtonText(for: item, isSelected: selected))
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(selected ? Color.orange : Color.green)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial)
    }

    private static func badges(for item: MediaItem) -> String {
        var parts: [String] = [item.isVideo ? "Video" : "Foto"]
        if item.isVideo {
            let total = Int(item.duration.rounded())
            parts.append("Durasi \(total / 60):\(String(format: "%02d", total % 60))")
        }
        if item.isScreenshot { parts.append("Screenshot") }
        if item.isLivePhoto { parts.append("Live Photo") }
        if item.isFavorite { parts.append("Favorit") }
        return parts.joined(separator: " · ")
    }

    private static func selectButtonText(for item: MediaItem, isSelected: Bool) -> String {
        if isSelected { return "Terpilih, ketuk buat batalkan" }
        return item.isVideo ? "Pilih video ini" : "Pilih foto ini"
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "EEEE, d MMM yyyy, HH:mm:ss"
        return formatter
    }()
}

/// Satu halaman pager. Foto tampil besar, video bisa diputar, halaman yang tidak
/// sedang aktif selalu berhenti supaya swipe tidak menumpuk player yang jalan.
private struct MediaPreviewPage: View {
    let item: MediaItem
    @ObservedObject var service: PhotoService
    let isCurrent: Bool

    @State private var image: UIImage?
    @State private var player: AVPlayer?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            content
        }
        .task(id: item.id) {
            await load()
        }
        .onChange(of: isCurrent) { _, current in
            if current {
                player?.play()
            } else {
                player?.pause()
            }
        }
        .onDisappear {
            player?.pause()
        }
    }

    @ViewBuilder
    private var content: some View {
        if item.isVideo, let player {
            VideoPlayer(player: player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(8)
        } else {
            VStack(spacing: 12) {
                ProgressView().tint(.white)
                Text("Memuat preview...")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private func load() async {
        image = await service.previewImage(for: item.id)
        if item.isVideo, let url = await service.videoURL(for: item.id) {
            player = AVPlayer(url: url)
            if isCurrent {
                player?.play()
            }
        }
    }
}
