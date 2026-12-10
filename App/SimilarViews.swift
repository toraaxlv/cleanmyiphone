import SwiftUI

/// Kelompok mirip. Duplikat disiapkan simpan 1, burst disiapkan simpan 2.
struct SimilarListContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    private var duplicateGroups: [SimilarGroup] {
        SimilarDetector.likelyDuplicates(service.items)
    }

    private var burstGroups: [SimilarGroup] {
        SimilarDetector.bursts(service.items)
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
                Text(group.kind.rawValue)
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
                Text(group.kind.rawValue)
            }

            Section("Semua item di kelompok ini") {
                ForEach(orderedItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item))
                        .onTapGesture {
                            toggle(item)
                        }
                }
            }
        }
        .navigationTitle(group.kind.rawValue)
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
        Array(service.items.sorted { $0.byteSize > $1.byteSize }.prefix(50))
    }

    var body: some View {
        List {
            Section {
                ForEach(largestItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !settings.allows(item))
                        .onTapGesture {
                            toggle(item)
                        }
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
        service.items.filter(\.isScreenshot).sorted { $0.byteSize > $1.byteSize }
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
                                 isProtected: !settings.allows(item))
                        .onTapGesture {
                            toggle(item)
                        }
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
