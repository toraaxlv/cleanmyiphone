import SwiftUI

/// Pengaturan aman dalam satu layar khusus, bukan numpuk di halaman utama.
struct SettingsView: View {
    @Binding var settings: ProtectionSettings
    @AppStorage("appLanguage") private var appLanguage: String = ""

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
                        Text(LocalizedStringKey(filter.rawValue)).tag(filter)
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
                Picker("Bahasa", selection: $appLanguage) {
                    Text("Sistem").tag("")
                    Text("Indonesia").tag("id")
                    Text("English").tag("en")
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Bahasa")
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
        summaryText(locale: .current)
    }

    func summaryText(locale: Locale) -> String {
        var parts: [String] = []
        if protectFavorites {
            parts.append(String(localized: "Favorit terlindungi", locale: locale))
        }
        switch mediaFilter {
        case .all:
            parts.append(String(localized: "Jenis: Semua", locale: locale))
        case .videos:
            parts.append(String(localized: "Jenis: Video", locale: locale))
        case .photos:
            parts.append(String(localized: "Jenis: Foto", locale: locale))
        case .screenshots:
            parts.append(String(localized: "Jenis: Screenshot", locale: locale))
        }
        if protectRecentDays == 0 {
            parts.append(String(localized: "Semua umur boleh dipilih", locale: locale))
        } else {
            parts.append(String(localized: "\(protectRecentDays) hari terakhir terlindungi", locale: locale))
        }
        return parts.joined(separator: " · ")
    }
}
