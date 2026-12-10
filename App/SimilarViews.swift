import SwiftUI
import UIKit

/// Kelompok mirip. Duplikat disiapkan simpan 1, burst disiapkan simpan 2.
struct SimilarListContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var duplicateGroups: [SimilarGroup] {
        service.duplicateGroups
    }

    private var burstGroups: [SimilarGroup] {
        service.burstGroups
    }

    var body: some View {
        List {
            if duplicateGroups.isEmpty && burstGroups.isEmpty {
                Section {
                    ContentUnavailableView("Tidak ada kelompok mirip", systemImage: "square.stack.2.viewfinder")
                }
            }

            if !duplicateGroups.isEmpty {
                Section("Kemungkinan duplikat") {
                    ForEach(duplicateGroups) { group in
                        NavigationLink {
                            SimilarDetailView(group: group,
                                              keepCount: 1,
                                              service: service,
                                              settings: settings,
                                              selectedIDs: $selectedIDs)
                        } label: {
                            SimilarRow(group: group, keepCount: 1, systemImage: "doc.on.doc")
                        }
                    }
                }
            }

            if !burstGroups.isEmpty {
                Section("Burst mirip") {
                    ForEach(burstGroups) { group in
                        NavigationLink {
                            SimilarDetailView(group: group,
                                              keepCount: 2,
                                              service: service,
                                              settings: settings,
                                              selectedIDs: $selectedIDs)
                        } label: {
                            SimilarRow(group: group, keepCount: 2, systemImage: "camera.on.rectangle")
                        }
                    }
                }
            }

            Section {
                Text("Deteksi ini membaca waktu pemotretan, dimensi, dan ukuran file langsung di iPhone kamu. Hasilnya selalu perkiraan, jadi preview besar tetap alat utama buat memutuskan. Album Duplicates bawaan iOS tetap rujukan terutama buat duplikat persis.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Mirip")
    }
}

private struct SimilarRow: View {
    let group: SimilarGroup
    let keepCount: Int
    let systemImage: String

    private var spareBytes: Int64 {
        group.reclaimableKeeping(keepCount).reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(group.kind.rawValue))
                    .font(.headline)
                Text("\(group.items.count) item · total \(DaySorter.formatGB(group.totalBytes))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("Simpan \(keepCount) terbaik, sisanya \(DaySorter.formatGB(spareBytes))")
                    .font(.footnote.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Detail satu kelompok. Urutan terbaik tampil duluan, sisa bisa dicentang manual.
struct SimilarDetailView: View {
    let group: SimilarGroup
    let keepCount: Int
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var orderedItems: [MediaItem] {
        SimilarDetector.bestFirst(group.items)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Urutan tampil adalah kandidat simpan terbaik duluan. Favorit selalu di depan, lalu resolusi terbesar.")
                        .font(.subheadline)
                    Text("Kamu tetap bisa memilih bebas per item. Tombol di bawah hanya menyiapkan pilihan, belum menghapus apa pun.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Siapkan pilihan, simpan \(keepCount) terbaik") {
                        for item in group.reclaimableKeeping(keepCount) where settings.allows(item) {
                            selectedIDs.insert(item.id)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(.vertical, 4)
            } header: {
                Text(LocalizedStringKey(group.kind.rawValue))
            }

            Section("Semua item di kelompok ini") {
                ForEach(orderedItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item),
                                 onToggle: { toggle(item) },
                                 previewItems: orderedItems,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { !settings.allows($0) },
                                 onToggleItem: { toggle($0) })
                }
            }
        }
        .navigationTitle(LocalizedStringKey(group.kind.rawValue))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ item: MediaItem) {
        guard settings.allows(item) else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }
}

/// Daftar item terbesar se-library buat yang mau berburu satu per satu.
struct LargestListContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var largestItems: [MediaItem] {
        service.largestItems
    }

    var body: some View {
        List {
            Section {
                ForEach(largestItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item),
                                 onToggle: { toggle(item) },
                                 previewItems: largestItems,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { !settings.allows($0) },
                                 onToggleItem: { toggle($0) })
                }
            } footer: {
                Text("Menampilkan 50 item terbesar. Ketuk baris buat pilih atau batalkan.")
            }
        }
        .navigationTitle("Item Terbesar")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ item: MediaItem) {
        guard settings.allows(item) else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }
}

/// Daftar screenshot. Jalur bersih bersih paling aman buat first timer.
struct ScreenshotListContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var screenshotItems: [MediaItem] {
        service.screenshotItems
    }

    private var allowedItems: [MediaItem] {
        screenshotItems.filter { settings.allows($0) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(screenshotItems.count) screenshot · \(DaySorter.formatGB(screenshotItems.reduce(0) { $0 + $1.byteSize }))")
                        .font(.headline)
                    Text("Screenshot biasanya bukti transfer, chat, resep, dan hal sekali pakai lain. Tetap cek preview besar sebelum hapus.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Pilih semua screenshot yang aman") {
                        for item in allowedItems { selectedIDs.insert(item.id) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(allowedItems.isEmpty)
                }
                .padding(.vertical, 4)
            }

            Section("Semua screenshot") {
                if screenshotItems.isEmpty {
                    Text("Tidak ada screenshot terbaca di library ini.")
                        .foregroundStyle(.secondary)
                }
                ForEach(screenshotItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item),
                                 onToggle: { toggle(item) },
                                 previewItems: screenshotItems,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { !settings.allows($0) },
                                 onToggleItem: { toggle($0) })
                }
            }
        }
        .navigationTitle("Screenshot")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ item: MediaItem) {
        guard settings.allows(item) else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }
}

/// Daftar video terbesar se-library, jalur cepat buat video yang mendominasi storage.
struct LargestVideosContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var videos: [MediaItem] {
        Array(service.largestVideos.prefix(50))
    }

    var body: some View {
        List {
            Section {
                ForEach(videos) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item),
                                 onToggle: { toggle(item) },
                                 previewItems: videos,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { !settings.allows($0) },
                                 onToggleItem: { toggle($0) })
                }
            } footer: {
                Text("Menampilkan 50 video terbesar. Ketuk baris buat pilih atau batalkan, tahan lama buat preview dan putar video.")
            }
        }
        .navigationTitle("Video Terbesar")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ item: MediaItem) {
        guard settings.allows(item) else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }
}

private enum TriageSortMode: String, CaseIterable, Identifiable {
    case largest = "Terbesar"
    case newest = "Terbaru"
    case oldest = "Terlama"

    var id: String { rawValue }
}

/// Mode tinjau satu per satu ala app swipe di App Store. Geser kiri atau tombol
/// Tandai hapus buat menyiapkan item, geser kanan atau Lewati buat menyimpan tanpa menandai,
/// tahan lama atau tombol Preview buat membuka pager pembanding. Urungkan selalu tersedia.
struct TriageContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    @State private var sortMode: TriageSortMode = .largest
    @State private var reviewedIDs: Set<String> = []
    @State private var history: [(id: String, wasDelete: Bool)] = []
    @State private var image: UIImage?
    @State private var showPreview = false

    private var queueItems: [MediaItem] {
        let allowed = service.items.filter {
            settings.allows($0) && !selectedIDs.contains($0.id) && !reviewedIDs.contains($0.id)
        }
        switch sortMode {
        case .largest:
            return allowed.sorted { $0.byteSize > $1.byteSize }
        case .newest:
            return allowed.sorted { $0.date > $1.date }
        case .oldest:
            return allowed.sorted { $0.date < $1.date }
        }
    }

    private var currentItem: MediaItem? {
        queueItems.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Urutan tinjau", selection: $sortMode) {
                    ForEach(TriageSortMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if service.isLoading && service.items.isEmpty {
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Membaca library...")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else if let item = currentItem {
                    triageCard(item)
                    metadataBlock(item)
                    actionButtons(item)
                    Text("\(history.count) ditinjau · \(queueItems.count) tersisa · \(selectedIDs.count) terpilih")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("Geser kiri buat tandai hapus, geser kanan buat lewati. Tahan lama buat preview besar yang bisa digeser.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ContentUnavailableView("Semua sudah ditinjau",
                                           systemImage: "checkmark.circle",
                                           description: Text("Tidak ada item tersisa di urutan ini. Buka tab Terpilih buat cek semua yang sudah ditandai sebelum hapus."))
                    if !history.isEmpty {
                        Button {
                            undoLast()
                        } label: {
                            Label("Urungkan tinjauan terakhir", systemImage: "arrow.uturn.backward")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Tinjau")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPreview) {
            if let first = currentItem {
                MediaPreviewView(items: queueItems,
                                 startIndex: queueItems.firstIndex(where: { $0.id == first.id }) ?? 0,
                                 service: service,
                                 isSelected: { selectedIDs.contains($0.id) },
                                 isProtected: { !settings.allows($0) },
                                 onToggle: { markDelete($0) })
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    private func triageCard(_ item: MediaItem) -> some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Rectangle()
                    .fill(Color.secondary.opacity(0.15))
                    .overlay(ProgressView())
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 380)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(alignment: .bottomLeading) {
            if item.isVideo {
                Label(item.durationString, systemImage: "play.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.black.opacity(0.55), in: Capsule())
                    .foregroundStyle(.white)
                    .padding(10)
            }
        }
        .task(id: item.id) {
            image = await service.previewImage(for: item.id)
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            showPreview = true
        }
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    if value.translation.width < -70 {
                        markDelete(item)
                    } else if value.translation.width > 70 {
                        skip(item)
                    }
                }
        )
        .accessibilityLabel("Item tinjauan, geser kiri buat tandai hapus, geser kanan buat lewati")
    }

    private func metadataBlock(_ item: MediaItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(item.date.formatted(date: .abbreviated, time: .shortened))
                .font(.headline)
            Text("\(item.pixelWidth) × \(item.pixelHeight) piksel")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Text(item.isVideo ? "Video" : "Foto")
                if item.isScreenshot { Text("· Screenshot") }
                if item.isLivePhoto { Text("· Live Photo") }
                if item.isFavorite { Text("· Favorit") }
                Text("· \(DaySorter.formatMB(item.byteSize))")
                Text(item.sizeIsExact ? "(ukuran asli)" : "(estimasi)")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
    }

    private func actionButtons(_ item: MediaItem) -> some View {
        HStack(spacing: 10) {
            Button {
                undoLast()
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "arrow.uturn.backward")
                    Text("Urungkan").font(.caption)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(history.isEmpty)

            Button {
                skip(item)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "forward.end.fill")
                    Text("Lewati").font(.caption)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                showPreview = true
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "eye.fill")
                    Text("Preview").font(.caption)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)

            Button {
                markDelete(item)
            } label: {
                VStack(spacing: 4) {
                    Image(systemName: "trash.fill")
                    Text("Tandai hapus").font(.caption)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
        }
    }

    private func markDelete(_ item: MediaItem) {
        guard settings.allows(item), !reviewedIDs.contains(item.id) else { return }
        selectedIDs.insert(item.id)
        reviewedIDs.insert(item.id)
        history.append((id: item.id, wasDelete: true))
    }

    private func skip(_ item: MediaItem) {
        guard !reviewedIDs.contains(item.id) else { return }
        reviewedIDs.insert(item.id)
        history.append((id: item.id, wasDelete: false))
    }

    private func undoLast() {
        guard let last = history.popLast() else { return }
        reviewedIDs.remove(last.id)
        if last.wasDelete {
            selectedIDs.remove(last.id)
        }
    }
}

private extension MediaItem {
    var durationString: String {
        let total = Int(duration.rounded())
        return "\(total / 60):\(String(format: "%02d", total % 60))"
    }
}
