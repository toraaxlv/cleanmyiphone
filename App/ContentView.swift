import SwiftUI
import UIKit

private enum AppTab: Hashable {
    case home
    case triage
    case similar
    case review
}

/// Root aplikasi. Izin dulu dengan penjelasan langkah, sesudahnya tab kategori, tinjau geser,
/// mirip, dan terpilih yang terpisah jelas. Jelajah per hari adalah ekstensi dari Beranda.
struct ContentView: View {
    @StateObject private var service = PhotoService()
    @AppStorage("appLanguage") private var appLanguage: String = ""
    @State private var settings = ProtectionSettings()
    @State private var selectedIDs: Set<String> = []
    @State private var tab: AppTab = .home

    init() {
        let rawObject = UserDefaults.standard.object(forKey: "testProtectRecentDays")
        let seededDays = (rawObject as? NSNumber)?.intValue ?? (rawObject as? String).flatMap(Int.init)
        if let seededDays {
            _settings = State(initialValue: ProtectionSettings(protectRecentDays: seededDays))
        }
    }

    var body: some View {
        Group {
            if service.authState == .authorized || service.authState == .limited {
                mainTabs
            } else {
                PermissionWelcomeView(service: service)
            }
        }
        .environment(\.locale, appLanguage.isEmpty ? .autoupdatingCurrent : Locale(identifier: appLanguage))
        .onChange(of: service.items) { _, newItems in
            let validIDs = Set(newItems.map(\.id))
            selectedIDs.formIntersection(validIDs)
        }
    }

    private var mainTabs: some View {
        TabView(selection: $tab) {
            NavigationStack {
                HomeView(service: service,
                         settings: $settings,
                         selectedIDs: $selectedIDs,
                         onOpenReview: { tab = .review })
            }
            .tabItem {
                Label("Beranda", systemImage: "house.fill")
            }
            .tag(AppTab.home)

            NavigationStack {
                TriageContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            }
            .tabItem {
                Label("Tinjau", systemImage: "hand.tap")
            }
            .tag(AppTab.triage)

            NavigationStack {
                SimilarListContent(service: service, settings: settings, selectedIDs: $selectedIDs)
            }
            .tabItem {
                Label("Mirip", systemImage: "square.on.square")
            }
            .tag(AppTab.similar)

            NavigationStack {
                ReviewView(service: service,
                           selectedIDs: $selectedIDs,
                           settings: settings,
                           onDelete: performDelete,
                           onBrowseDays: { tab = .home })
            }
            .tabItem {
                Label("Terpilih", systemImage: "checkmark.circle.fill")
                    .badge(selectedIDs.count)
            }
            .tag(AppTab.review)
        }
    }

    private func performDelete() async -> Bool {
        let success = await service.delete(ids: selectedIDs)
        if success {
            selectedIDs.removeAll()
            await service.loadAll()
        }
        return success
    }
}

/// Layar izin buat first timer. Jelaskan urutan kerjanya sebelum tombol sistem muncul.
private struct PermissionWelcomeView: View {
    @ObservedObject var service: PhotoService

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(spacing: 12) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 54))
                            .foregroundStyle(.tint)
                        Text("Bersihin Foto")
                            .font(.largeTitle.bold())
                        Text("Lihat kategori mana yang paling banyak makan storage, langsung di iPhone kamu.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 24)

                    VStack(alignment: .leading, spacing: 14) {
                        welcomeStep(number: "1", title: "Izinkan akses semua foto", detail: "Dibutuhkan supaya ukuran tiap foto dan video bisa dihitung. Tanpa full access hitungannya tidak lengkap.")
                        welcomeStep(number: "2", title: "Pilih kategori paling boros", detail: "Duplikat mirip, screenshot, video terbesar, dan item terbesar sudah dikelompokkan dengan potensi hematnya di Beranda.")
                        welcomeStep(number: "3", title: "Tinjau lalu tandai", detail: "Tahan lama buat preview besar. Tinjau satu per satu dari tab Tinjau, atau ketuk baris buat menandai di kategori mana pun.")
                    }
                    .padding(20)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))

                    Label("Tidak ada foto yang dikirim ke mana pun. Semua hitungan terjadi di dalam iPhone kamu.", systemImage: "lock.shield.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .background(Color.green.opacity(0.10), in: RoundedRectangle(cornerRadius: 16))

                    if service.authState == .denied {
                        Text("Akses foto sebelumnya ditolak. Aktifkan lagi di Pengaturan iPhone untuk app ini, lalu kembali ke sini.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button("Buka Pengaturan") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                    } else {
                        Button("Izinkan Akses Foto") {
                            service.requestAccessAndLoad()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .frame(maxWidth: .infinity)
                    }

                    if service.isLoading {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Membaca library...")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(20)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Mulai")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func welcomeStep(number: String, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(number)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor, in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
