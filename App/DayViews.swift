import SwiftUI

/// Daftar hari terurut. Satu hari satu baris, detailnya layar sendiri.
struct DayListContent: View {
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    @State private var sortMode: DaySortMode = .biggestGB

    private var groups: [DayGroup] {
        service.sortedDayGroups(mode: sortMode)
    }

    var body: some View {
        List {
            Section {
                Picker("Urutkan hari", selection: $sortMode) {
                    ForEach(DaySortMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Urutkan")
            } footer: {
                Text("Paling boros menaruh hari dengan total GB terbesar di paling atas. Ketuk satu hari buat lihat isinya.")
            }

            if groups.isEmpty && !service.isLoading {
                ContentUnavailableView("Belum ada foto terbaca", systemImage: "photo.on.rectangle.angled")
            }

            ForEach(groups) { group in
                NavigationLink {
                    DayDetailView(group: group,
                                  service: service,
                                  settings: settings,
                                  selectedIDs: $selectedIDs)
                } label: {
                    DayRow(group: group,
                           settings: settings,
                           biggestBytes: groups.map(\.totalBytes).max() ?? 1)
                }
            }
        }
        .navigationTitle("Hari")
    }
}

private struct DayRow: View {
    let group: DayGroup
    let settings: ProtectionSettings
    let biggestBytes: Int64

    private var fraction: Double {
        Double(group.totalBytes) / Double(max(biggestBytes, 1))
    }

    private var reclaimable: [MediaItem] {
        group.reclaimableItems(protectFavorites: settings.protectFavorites,
                               filter: settings.mediaFilter,
                               protectYoungerThan: settings.protectRecentDays,
                               now: Date())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(Self.dayFormatter.string(from: group.dayStart))
                    .font(.headline)
                Spacer()
                Text(DaySorter.formatGB(group.totalBytes))
                    .font(.title3.bold())
                    .monospacedDigit()
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.secondary.opacity(0.15))
                    Capsule().fill(Color.accentColor)
                        .frame(width: geo.size.width * CGFloat(min(max(fraction, 0.02), 1)))
                }
            }
            .frame(height: 6)

            Text("\(group.videoCount) video (\(DaySorter.formatGB(group.videoBytes))) · \(group.photoCount) foto · bisa dibersihkan \(DaySorter.formatGB(reclaimable.reduce(0) { $0 + $1.byteSize }))")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "EEEE, d MMM yyyy"
        return formatter
    }()
}

/// Isi satu hari. Urutan bisa diganti antara waktu dan ukuran, default urutan waktu terbaru
/// supaya rangkaian foto spam dalam satu momen tampil berurutan sesuai kejadiannya.
struct DayDetailView: View {
    let group: DayGroup
    @ObservedObject var service: PhotoService
    let settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>

    @State private var sortMode: DayItemSortMode = .newest

    private var sortedItems: [MediaItem] {
        DayItemSorter.sort(group.items, mode: sortMode)
    }

    private var reclaimable: [MediaItem] {
        group.reclaimableItems(protectFavorites: settings.protectFavorites,
                               filter: settings.mediaFilter,
                               protectYoungerThan: settings.protectRecentDays,
                               now: Date())
    }

    private var allowedIDs: Set<String> {
        Set(reclaimable.map(\.id))
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("\(group.videoCount) video · \(group.photoCount) foto")
                        .font(.subheadline)
                    Text("\(reclaimable.count) item (\(DaySorter.formatGB(reclaimable.reduce(0) { $0 + $1.byteSize }))) bisa dipilih dari hari ini dengan aturan aman aktif.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("Pilih semua yang aman di hari ini") {
                        for item in reclaimable { selectedIDs.insert(item.id) }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(reclaimable.isEmpty)
                }
                .padding(.vertical, 4)
            } header: {
                Text(Self.dayFormatter.string(from: group.dayStart))
            } footer: {
                Text("Ketuk foto buat pilih atau batalkan. Tahan lama buat preview besar dan putar video. Item bergembok tidak ikut aturan aman dan tidak bisa dipilih.")
            }

            Section {
                Picker("Urutkan isi hari", selection: $sortMode) {
                    ForEach(DayItemSortMode.allCases) { mode in
                        Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Urutkan")
            } footer: {
                Text("Terbaru dan Terlama mengurutkan dari waktu pemotretan, paling enak buat melihat puluhan foto spam dalam satu momen berurutan lalu menyisakan satu keeper. Terbesar dan Terkecil mengurutkan dari ukuran file.")
            }

            Section(sortMode.sectionTitle) {
                ForEach(sortedItems) { item in
                    LargeItemRow(item: item,
                                 service: service,
                                 isSelected: selectedIDs.contains(item.id),
                                 isProtected: !allowedIDs.contains(item.id),
                                 onToggle: { toggle(item) },
                                 previewItems: sortedItems,
                                 isItemSelected: { selectedIDs.contains($0.id) },
                                 isItemProtected: { !allowedIDs.contains($0.id) },
                                 onToggleItem: { toggle($0) })
                }
            }
        }
        .navigationTitle("Isi Hari Ini")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func toggle(_ item: MediaItem) {
        guard allowedIDs.contains(item.id) else { return }
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "EEEE, d MMM yyyy"
        return formatter
    }()
}
