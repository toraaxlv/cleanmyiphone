import SwiftUI

/// Beranda buat first timer. Satu layar jawab tiga hal, storage habis ke mana, langkah berikutnya apa, dan aturan aman aktif apa.
struct HomeView: View {
    @ObservedObject var service: PhotoService
    @Binding var settings: ProtectionSettings
    @Binding var selectedIDs: Set<String>
    let onOpenReview: () -> Void

    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false

    private var totalBytes: Int64 {
        service.items.reduce(0) { $0 + $1.byteSize }
    }

    private var photoBytes: Int64 {
        service.items.filter { !$0.isVideo }.reduce(0) { $0 + $1.byteSize }
    }

    private var videoBytes: Int64 {
        service.items.filter(\.isVideo).reduce(0) { $0 + $1.byteSize }
    }

    private var videoCount: Int {
        service.items.filter(\.isVideo).count
    }

    private var photoCount: Int {
        service.items.filter { !$0.isVideo }.count
    }

    private var groups: [DayGroup] {
        DaySorter.groupByDay(service.items)
    }

    private var reclaimableBytes: Int64 {
        groups.reduce(0) {
            $0 + $1.reclaimableBytes(protectFavorites: settings.protectFavorites,
                                     filter: settings.mediaFilter,
                                     protectYoungerThan: settings.protectRecentDays,
                                     now: Date())
        }
    }

    private var biggestDay: DayGroup? {
        groups.max { $0.totalBytes < $1.totalBytes }
    }

    private var duplicateGroups: [SimilarGroup] {
        SimilarDetector.likelyDuplicates(service.items)
    }

    private var burstGroups: [SimilarGroup] {
        SimilarDetector.bursts(service.items)
    }

    private var similarPotentialBytes: Int64 {
        let duplicateBytes = duplicateGroups.reduce(0) { partial, group in
            partial + group.reclaimableKeeping(1).reduce(0) { $0 + $1.byteSize }
        }
        let burstBytes = burstGroups.reduce(0) { partial, group in
            partial + group.reclaimableKeeping(2).reduce(0) { $0 + $1.byteSize }
        }
        return duplicateBytes + burstBytes
    }

    private var screenshotItems: [MediaItem] {
        service.items.filter(\.isScreenshot)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if service.isLoading && service.items.isEmpty {
                    card {
                        HStack(spacing: 12) {
                            ProgressView()
                            Text("Membaca library dan menghitung ukuran tiap item...")
                                .font(.subheadline)
                        }
                    }
                }

                if !hasSeenWelcome {
                    welcomeCard
                }

                summaryCard

                if !selectedIDs.isEmpty {
                    selectionCTA
                }

                startSection

                protectionCard

                tipCard
            }
            .padding(16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Bersihin Foto")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Muat ulang") {
                    Task { await service.loadAll() }
                }
            }
        }
    }

    // MARK: - Kartu sambutan

    private var welcomeCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                Label("Mulai dari sini", systemImage: "hand.wave.fill")
                    .font(.headline)
                stepRow(number: "1", text: "Izin foto aktif, jadi semua hitungan terjadi langsung di iPhone kamu.")
                stepRow(number: "2", text: "Buka Hari buat lihat hari paling boros storage di paling atas.")
                stepRow(number: "3", text: "Ketuk foto yang mau dibersihkan. Yang bergembok artinya dilindungi aturan aman.")
                stepRow(number: "4", text: "Cek semua pilihan di tab Terpilih, baru tekan Hapus.")
                Button("Mengerti, mulai jelajah") {
                    hasSeenWelcome = true
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    private func stepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.bold())
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Color.accentColor, in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Ringkasan

    private var summaryCard: some View {
        card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Library kamu sekarang")
                    .font(.headline)
                HStack(alignment: .firstTextBaseline) {
                    Text(DaySorter.formatGB(totalBytes))
                        .font(.system(size: 34, weight: .bold))
                        .monospacedDigit()
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Bisa dibersihkan")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(DaySorter.formatGB(reclaimableBytes))
                            .font(.title3.bold())
                            .foregroundStyle(.green)
                            .monospacedDigit()
                    }
                }

                breakdownBar

                HStack(spacing: 16) {
                    Label("\(photoCount) foto · \(DaySorter.formatGB(photoBytes))", systemImage: "photo")
                    Label("\(videoCount) video · \(DaySorter.formatGB(videoBytes))", systemImage: "play.rectangle")
                }
                .font(.caption)
                .foregroundStyle(.secondary)

                Text("\(service.items.count) item tersebar di \(groups.count) hari. Angka ini menjawab yang makan storage, bukan tebakan dari ringkasan sistem.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var breakdownBar: some View {
        let total = max(Double(totalBytes), 1)
        let photoFraction = Double(photoBytes) / total
        return GeometryReader { geo in
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: geo.size.width * CGFloat(photoFraction))
                Rectangle()
                    .fill(Color.orange)
                    .frame(width: geo.size.width * CGFloat(1 - photoFraction))
            }
        }
        .frame(height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 5))
        .accessibilityLabel("Foto \(DaySorter.formatGB(photoBytes)), video \(DaySorter.formatGB(videoBytes))")
    }

    private var selectionCTA: some View {
        Button {
            onOpenReview()
        } label: {
            HStack {
                Image(systemName: "checkmark.circle.fill")
                Text("\(selectedIDs.count) item terpilih, cek sebelum hapus")
                    .font(.headline)
                Spacer()
                Image(systemName: "chevron.right")
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(Color.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Langkah berikutnya

    private var startSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Mulai bersih bersih")
                .font(.title3.bold())

            NavigationLink {
                DayListContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            } label: {
                actionCard(icon: "calendar.badge.exclamationmark",
                           tint: .blue,
                           title: "Hari paling boros",
                           subtitle: biggestDay.map { "\(Self.dayFormatter.string(from: $0.dayStart)) · \(DaySorter.formatGB($0.totalBytes))" } ?? "Belum ada hari terbaca")
            }

            NavigationLink {
                SimilarListContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            } label: {
                actionCard(icon: "square.stack.2.viewfinder",
                           tint: .purple,
                           title: "Duplikat dan burst mirip",
                           subtitle: "\(duplicateGroups.count + burstGroups.count) kelompok · potensi \(DaySorter.formatGB(similarPotentialBytes))")
            }

            NavigationLink {
                ScreenshotListContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            } label: {
                actionCard(icon: "camera.viewfinder",
                           tint: .orange,
                           title: "Screenshot",
                           subtitle: "\(screenshotItems.count) item · \(DaySorter.formatGB(screenshotItems.reduce(0) { $0 + $1.byteSize }))")
            }

            NavigationLink {
                LargestListContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            } label: {
                actionCard(icon: "arrow.up.forward.square",
                           tint: .teal,
                           title: "Item terbesar",
                           subtitle: "Berburu satu per satu dari yang paling boros")
            }
        }
    }

    private func actionCard(icon: String, tint: Color, title: String, subtitle: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
                .frame(width: 46, height: 46)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote.bold())
                .foregroundStyle(.tertiary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Aturan aman dan tips

    private var protectionCard: some View {
        NavigationLink {
            SettingsView(settings: $settings)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "lock.shield.fill")
                    .font(.title3)
                    .foregroundStyle(.green)
                    .frame(width: 46, height: 46)
                    .background(Color.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Aturan Aman aktif")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(settings.summaryText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private var tipCard: some View {
        card {
            Label("Sesudah menghapus", systemImage: "trash")
                .font(.headline)
            Text("Item yang dihapus masuk Recently Deleted dulu. Storage baru benar benar kembali setelah kamu kosongkan Recently Deleted di app Foto.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "id_ID")
        formatter.dateFormat = "d MMM yyyy"
        return formatter
    }()
}
