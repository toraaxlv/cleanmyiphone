import SwiftUI

/// Pengaturan aman dalam satu layar khusus, bukan numpuk di halaman utama.
struct SettingsView: View {
    @Binding var settings: ProtectionSettings

    var body: some View {
        List {
            Section {
                Toggle("Lindungi Favorit", isOn: $settings.protectFavorites)
                Text("Foto atau video yang kamu tandai Favorit tidak akan pernah ikut terpilih.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Foto penting")
            }

            Section {
                Picker("Jenis item", selection: $settings.mediaFilter) {
                    ForEach(MediaFilter.allCases) { filter in
                        Text(filter.rawValue).tag(filter)
                    }
                }
                .pickerStyle(.segmented)
                Text("Pilih Video buat fokus hanya pada video, Screenshot buat jalur bersih bersih paling aman, atau Semua buat lihat semuanya.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Jenis item yang bisa dipilih")
            }

            Section {
                Picker("Lindungi item terbaru", selection: $settings.protectRecentDays) {
                    Text("Tidak ada").tag(0)
                    Text("7 hari terakhir").tag(7)
                    Text("30 hari terakhir").tag(30)
                    Text("90 hari terakhir").tag(90)
                }
                Text("Item dalam rentang ini dikunci. Ini jaring pengaman biar foto momen terbaru tidak ikut terhapus tidak sengaja.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Rentang waktu aman")
            }

            Section {
                Button("Kembalikan ke aturan bawaan") {
                    settings = ProtectionSettings()
                }
                Text("Bawaan app adalah Lindungi Favorit aktif, jenis Semua, dan 30 hari terakhir terkunci.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } footer: {
                Text("Aturan ini berlaku di semua menu. Item yang terkunci selalu terlihat berikon gembok dan tidak bisa dipilih.")
            }
        }
        .navigationTitle("Aturan Aman")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension ProtectionSettings {
    var summaryText: String {
        var parts: [String] = []
        if protectFavorites { parts.append("Favorit terlindungi") }
        parts.append("Jenis: \(mediaFilter.rawValue)")
        if protectRecentDays == 0 {
            parts.append("Semua umur boleh dipilih")
        } else {
            parts.append("\(protectRecentDays) hari terakhir terlindungi")
        }
        return parts.joined(separator: " · ")
    }
}
