import SwiftUI

/// Layar review sebelum hapus. User selalu melihat daftar finalnya dulu di sini.
struct ReviewView: View {
    @ObservedObject var service: PhotoService
    @Binding var selectedIDs: Set<String>
    let settings: ProtectionSettings
    let onDelete: () async -> Bool
    let onBrowseDays: () -> Void

    @State private var showDeleteConfirm = false
    @State private var isDeleting = false

    private var selectedItems: [MediaItem] {
        service.items.filter { selectedIDs.contains($0.id) }.sorted { $0.byteSize > $1.byteSize }
    }

    private var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        Group {
            if selectedItems.isEmpty {
                emptyState
            } else {
                filledState
            }
        }
        .navigationTitle("Terpilih")
        .alert("Hapus item terpilih?", isPresented: $showDeleteConfirm) {
            Button("Batal", role: .cancel) {}
            Button("Hapus", role: .destructive) { performDelete() }
        } message: {
            Text("\(selectedItems.count) item (\(DaySorter.formatGB(selectedBytes))) akan dihapus dari library. iOS memindahkannya ke Recently Deleted dulu, jadi storage baru benar benar bebas setelah kamu kosongkan Recently Deleted di app Foto. Di sana masih bisa dibatalkan selama 30 hari.")
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("Belum ada yang dipilih", systemImage: "tray")
        } description: {
            Text("Mulai dari tab Hari, ketuk hari paling boros, lalu ketuk foto yang mau dibersihkan. Semua pilihanmu berkumpul di sini buat dicek sebelum hapus.")
        } actions: {
            Button("Lihat hari paling boros") { onBrowseDays() }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private var filledState: some View {
        List {
            Section {
                LabeledContent("Item terpilih", value: "\(selectedItems.count)")
                LabeledContent("Perkiraan ruang kembali", value: DaySorter.formatGB(selectedBytes))
                    .font(.headline)
                Text("Ketuk item buat membatalkannya. Tidak ada yang terhapus sampai kamu tekan Hapus dan setuju di dialog sistem iOS.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Cek sebelum hapus")
            }

            Section("Siap dihapus") {
                ForEach(selectedItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: true,
                                 isProtected: false,
                                 onToggle: { selectedIDs.remove(item.id) },
                                 previewItems: selectedItems,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { _ in false },
                                 onToggleItem: { selectedIDs.remove($0.id) })
                }
            }

            Section {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    if isDeleting {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Menghapus...")
                        }
                    } else {
                        Text("Hapus \(selectedItems.count) item")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(isDeleting)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func performDelete() {
        isDeleting = true
        Task {
            _ = await onDelete()
            isDeleting = false
        }
    }
}
