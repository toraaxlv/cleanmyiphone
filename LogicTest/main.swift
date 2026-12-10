import Foundation

// Tes logika sortir harian. Jalan di Mac dengan:
// swiftc -parse-as-library App/PhotoDayGroup.swift LogicTest/main.swift -o /tmp/logictest && /tmp/logictest

@main
struct LogicTest {
    static func main() {
        let calendar = Calendar.current
        func day(_ daysAgo: Int) -> Date {
            calendar.date(byAdding: .day, value: -daysAgo, to: Date())!
        }
        func item(_ id: String, _ daysAgo: Int, _ gb: Double, video: Bool, favorite: Bool = false, screenshot: Bool = false) -> MediaItem {
            MediaItem(id: id,
                      date: day(daysAgo),
                      byteSize: Int64(gb * 1_073_741_824),
                      sizeIsExact: true,
                      isVideo: video,
                      isScreenshot: screenshot,
                      isLivePhoto: false,
                      isFavorite: favorite,
                      duration: video ? 60 : 0,
                      pixelWidth: 4032,
                      pixelHeight: 3024)
        }

        let items = [
            item("a1", 40, 1.8, video: true),
            item("a2", 40, 0.4, video: true),
            item("a3", 40, 0.001, video: false),
            item("b1", 200, 3.5, video: true),
            item("b2", 200, 0.002, video: false, favorite: true),
            item("c1", 10, 2.0, video: true),
            item("d1", 400, 0.05, video: false),
            item("s1", 400, 0.01, video: false, screenshot: true),
        ]

        let groups = DaySorter.sort(DaySorter.groupByDay(items), mode: .biggestGB)

        print("Urutan hari paling boros ke paling kecil:")
        for group in groups {
            print("  \(group.dayStart) total=\(DaySorter.formatGB(group.totalBytes)) video=\(group.videoCount) foto=\(group.photoCount)")
        }

        // Harapan 1: hari 200 hari lalu paling boros (3.5 GB video), lalu hari 40 hari lalu (2.2 GB)
        precondition(groups.first?.items.contains(where: { $0.id == "b1" }) == true, "Hari paling boros harus 200 hari lalu")
        precondition(groups[1].items.contains(where: { $0.id == "a1" }) == true, "Peringkat dua harus hari 40 hari lalu")

        // Harapan 2: mode terbaru mengurutkan dari yang paling baru
        let newestFirst = DaySorter.sort(DaySorter.groupByDay(items), mode: .newest)
        precondition(newestFirst.first?.items.contains(where: { $0.id == "c1" }) == true, "Mode terbaru harus mulai dari hari 10 hari lalu")

        // Harapan 3: proteksi favorit membuang item favorit dari reclaimable
        let day200 = groups.first { $0.items.contains(where: { $0.id == "b1" }) }!
        let reclaimProtected = day200.reclaimableBytes(protectFavorites: true, filter: .all, protectYoungerThan: 0, now: Date())
        precondition(reclaimProtected == Int64(3.5 * 1_073_741_824), "Favorit harus terlindungi, sisa reclaimable 3.5 GB")

        // Harapan 4: filter video membuang foto dari reclaimable
        let day40 = groups.first { $0.items.contains(where: { $0.id == "a1" }) }!
        let videosOnlyBytes = day40.reclaimableItems(protectFavorites: false, filter: .videos, protectYoungerThan: 0, now: Date()).reduce(0) { $0 + $1.byteSize }
        precondition(videosOnlyBytes == Int64(2.2 * 1_073_741_824), "Filter video harus 2.2 GB")

        // Harapan 5: item 10 hari lalu terlindungi aturan 30 hari
        let day10 = groups.first { $0.items.contains(where: { $0.id == "c1" }) }!
        let protectedRecent = day10.reclaimableBytes(protectFavorites: false, filter: .all, protectYoungerThan: 30, now: Date())
        precondition(protectedRecent == 0, "Item 10 hari lalu harus terlindungi aturan 30 hari")

        // Harapan 6: filter screenshot hanya mengambil screenshot
        let day400 = groups.first { $0.items.contains(where: { $0.id == "d1" }) }!
        let screenshotBytes = day400.reclaimableBytes(protectFavorites: false, filter: .screenshots, protectYoungerThan: 0, now: Date())
        precondition(screenshotBytes == Int64(0.01 * 1_073_741_824), "Filter screenshot harus 0.01 GB")

        // Harapan 7: tiga salinan persis terdeteksi sebagai satu kelompok, simpan 1 sisanya 2
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        func fixedItem(_ id: String, _ offsetSeconds: Int, _ mb: Double, favorite: Bool = false) -> MediaItem {
            MediaItem(id: id,
                      date: fixedDate.addingTimeInterval(TimeInterval(offsetSeconds)),
                      byteSize: Int64(mb * 1_048_576),
                      sizeIsExact: true,
                      isVideo: false,
                      isScreenshot: false,
                      isLivePhoto: false,
                      isFavorite: favorite,
                      duration: 0,
                      pixelWidth: 4032,
                      pixelHeight: 3024)
        }
        let duplicates = SimilarDetector.likelyDuplicates([
            fixedItem("x1", 0, 6.0),
            fixedItem("x2", 0, 6.0),
            fixedItem("x3", 0, 6.0, favorite: true),
            fixedItem("y1", 500, 6.0),
        ])
        precondition(duplicates.count == 1, "Harus ada tepat satu kelompok duplikat")
        precondition(duplicates[0].reclaimableKeeping(1).count == 2, "Simpan 1 berarti 2 sisanya bisa dipilih")
        precondition(SimilarDetector.bestFirst(duplicates[0].items).first?.id == "x3", "Favorit harus jadi urutan simpan pertama")

        // Harapan 8: enam foto dalam jendela 10 detik jadi satu burst, simpan 2 sisanya 4
        let burstSource = (0..<6).map { fixedItem("burst\($0)", $0, 5.0) }
        let bursts = SimilarDetector.bursts(burstSource)
        precondition(bursts.count == 1, "Harus ada tepat satu kelompok burst")
        precondition(bursts[0].reclaimableKeeping(2).count == 4, "Simpan 2 berarti 4 sisanya bisa dipilih")

        // Harapan 9: ProtectionSettings bawaan melindungi favorit dan item baru
        let defaultSettings = ProtectionSettings()
        let favoriteItem = items.first { $0.id == "b2" }!
        let recentItem = items.first { $0.id == "c1" }!
        let oldVideoItem = items.first { $0.id == "a1" }!
        precondition(!defaultSettings.allows(favoriteItem), "Favorit harus ditolak default")
        precondition(!defaultSettings.allows(recentItem), "Item 10 hari harus ditolak default 30 hari")
        precondition(defaultSettings.allows(oldVideoItem), "Video lama bukan favorit harus lolos default")

        // Harapan 10: resource full size seukuran dianggap file sama, beda ukuran dijumlah
        precondition(ResourceTotals.combined(100, 100) == 100, "Full size sama ukuran harus dedup")
        precondition(ResourceTotals.combined(100, 80) == 180, "Full size beda ukuran harus dijumlah")
        precondition(ResourceTotals.livePhoto(photo: 100, fullSizePhoto: 100, pairedVideo: 40, fullSizePairedVideo: 40) == 140,
                     "Live Photo harus menjumlah video pendamping")

        // Harapan 11: sorter isi hari mendukung waktu dan ukuran dua arah
        let baseTime = Date(timeIntervalSince1970: 1_700_000_000)
        func timedItem(_ id: String, _ hourOffset: Int, _ mb: Double) -> MediaItem {
            MediaItem(id: id,
                      date: baseTime.addingTimeInterval(TimeInterval(hourOffset * 3600)),
                      byteSize: Int64(mb * 1_048_576),
                      sizeIsExact: true,
                      isVideo: false,
                      isScreenshot: false,
                      isLivePhoto: false,
                      isFavorite: false,
                      duration: 0,
                      pixelWidth: 100,
                      pixelHeight: 100)
        }
        let timedItems = [timedItem("early", 0, 1), timedItem("mid", 1, 9), timedItem("late", 2, 5)]
        precondition(DayItemSorter.sort(timedItems, mode: .newest).first?.id == "late", "Terbaru harus mendahulukan timestamp paling baru")
        precondition(DayItemSorter.sort(timedItems, mode: .oldest).first?.id == "early", "Terlama harus mendahulukan timestamp paling lama")
        precondition(DayItemSorter.sort(timedItems, mode: .largest).first?.id == "mid", "Terbesar harus mendahulukan MB terbesar")
        precondition(DayItemSorter.sort(timedItems, mode: .smallest).first?.id == "early", "Terkecil harus mendahulukan MB terkecil")

        // Harapan 12: pager preview menjaga indeks di dalam rentang daftar
        precondition(PreviewPager.clampedIndex(-3, count: 5) == 0, "Indeks negatif harus dijepit ke 0")
        precondition(PreviewPager.clampedIndex(9, count: 5) == 4, "Indeks berlebih harus dijepit ke terakhir")
        precondition(PreviewPager.nextIndex(after: 1, count: 5) == 2, "Next harus maju satu")
        precondition(PreviewPager.nextIndex(after: 4, count: 5) == nil, "Next di akhir harus nil")
        precondition(PreviewPager.previousIndex(before: 0, count: 5) == nil, "Previous di awal harus nil")

        print("Semua 12 pemeriksaan lolos.")
    }
}
