import Foundation

// MARK: - Model murni (Foundation saja, bisa dites di Mac tanpa iPhone)

struct MediaItem: Identifiable, Hashable, Sendable {
    let id: String
    let date: Date
    let byteSize: Int64          // ukuran asli kalau ketemu, fallback estimasi
    let sizeIsExact: Bool
    let isVideo: Bool
    let isScreenshot: Bool
    let isLivePhoto: Bool
    let isFavorite: Bool
    let duration: TimeInterval   // detik, foto = 0
    let pixelWidth: Int
    let pixelHeight: Int
}

enum MediaFilter: String, CaseIterable, Identifiable {
    case all = "Semua"
    case videos = "Video"
    case photos = "Foto"
    case screenshots = "Screenshot"

    var id: String { rawValue }

    func allows(_ item: MediaItem) -> Bool {
        switch self {
        case .all:
            return true
        case .videos:
            return item.isVideo
        case .photos:
            return !item.isVideo
        case .screenshots:
            return item.isScreenshot
        }
    }
}

/// Aturan aman yang dipakai semua layar. Default melindungi Favorit dan item 30 hari terakhir.
struct ProtectionSettings: Equatable, Sendable {
    var protectFavorites = true
    var mediaFilter: MediaFilter = .all
    var protectRecentDays = 30

    func allows(_ item: MediaItem, now: Date = Date()) -> Bool {
        guard mediaFilter.allows(item) else { return false }
        if protectFavorites && item.isFavorite { return false }
        if protectRecentDays > 0 && now.timeIntervalSince(item.date) < TimeInterval(protectRecentDays * 86400) { return false }
        return true
    }
}

/// Penjumlahan resource satu asset. Resource full size yang ukurannya persis sama dengan
/// resource utama dianggap file yang sama, selain itu keduanya memang tersimpan terpisah di disk.
enum ResourceTotals {
    static func combined(_ first: Int64?, _ second: Int64?) -> Int64 {
        switch (first, second) {
        case let (.some(a), .some(b)):
            return a == b ? a : a + b
        case let (.some(a), nil):
            return a
        case let (nil, .some(b)):
            return b
        case (nil, nil):
            return 0
        }
    }

    static func livePhoto(photo: Int64?, fullSizePhoto: Int64?, pairedVideo: Int64?, fullSizePairedVideo: Int64?) -> Int64 {
        combined(photo, fullSizePhoto) + combined(pairedVideo, fullSizePairedVideo)
    }
}

enum DayItemSortMode: String, CaseIterable, Identifiable {
    case newest = "Terbaru"
    case oldest = "Terlama"
    case largest = "Terbesar"
    case smallest = "Terkecil"

    var id: String { rawValue }

    var sectionTitle: String {
        switch self {
        case .newest:
            return "Isi hari ini, terbaru dulu"
        case .oldest:
            return "Isi hari ini, terlama dulu"
        case .largest:
            return "Isi hari ini, terbesar dulu"
        case .smallest:
            return "Isi hari ini, terkecil dulu"
        }
    }
}

enum DayItemSorter {
    static func sort(_ items: [MediaItem], mode: DayItemSortMode) -> [MediaItem] {
        switch mode {
        case .newest:
            return items.sorted { $0.date > $1.date }
        case .oldest:
            return items.sorted { $0.date < $1.date }
        case .largest:
            return items.sorted { $0.byteSize > $1.byteSize }
        case .smallest:
            return items.sorted { $0.byteSize < $1.byteSize }
        }
    }
}

/// Batas indeks pager preview. Tata letak halaman ditangani TabView, helper ini hanya
/// menjaga indeks awal dan perubahan daftar tetap di rentang yang valid.
enum PreviewPager {
    static func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    static func nextIndex(after index: Int, count: Int) -> Int? {
        let next = index + 1
        return next < count ? next : nil
    }

    static func previousIndex(before index: Int, count: Int) -> Int? {
        let previous = index - 1
        return previous >= 0 ? previous : nil
    }
}

struct DayGroup: Identifiable {
    let dayStart: Date
    var items: [MediaItem]

    var id: Date { dayStart }
    var totalBytes: Int64 { items.reduce(0) { $0 + $1.byteSize } }
    var videoBytes: Int64 { items.filter(\.isVideo).reduce(0) { $0 + $1.byteSize } }
    var photoCount: Int { items.filter { !$0.isVideo }.count }
    var videoCount: Int { items.filter(\.isVideo).count }
    var photoBytes: Int64 { totalBytes - videoBytes }

    /// Byte yang bisa direclaim dengan aturan proteksi aktif.
    func reclaimableBytes(protectFavorites: Bool, filter: MediaFilter, protectYoungerThan days: Int, now: Date) -> Int64 {
        reclaimableItems(protectFavorites: protectFavorites, filter: filter, protectYoungerThan: days, now: now)
            .reduce(0) { $0 + $1.byteSize }
    }

    func reclaimableItems(protectFavorites: Bool, filter: MediaFilter, protectYoungerThan days: Int, now: Date) -> [MediaItem] {
        items.filter { item in
            if !filter.allows(item) { return false }
            if protectFavorites && item.isFavorite { return false }
            if days > 0 && now.timeIntervalSince(item.date) < TimeInterval(days * 86400) { return false }
            return true
        }
    }
}

enum DaySortMode: String, CaseIterable, Identifiable {
    case biggestGB = "Paling boros"
    case newest = "Terbaru"
    case mostItems = "Paling banyak isi"

    var id: String { rawValue }
}

/// Tempat semua keputusan sortir tinggal di sini, gampang dites sendirian.
enum DaySorter {
    static func groupByDay(_ items: [MediaItem]) -> [DayGroup] {
        let calendar = Calendar.current
        var byDay: [Date: [MediaItem]] = [:]
        for item in items {
            let key = calendar.startOfDay(for: item.date)
            byDay[key, default: []].append(item)
        }
        return byDay.map { DayGroup(dayStart: $0.key, items: $0.value.sorted { $0.byteSize > $1.byteSize }) }
    }

    static func sort(_ groups: [DayGroup], mode: DaySortMode) -> [DayGroup] {
        switch mode {
        case .biggestGB:
            return groups.sorted { $0.totalBytes > $1.totalBytes }
        case .newest:
            return groups.sorted { $0.dayStart > $1.dayStart }
        case .mostItems:
            return groups.sorted { $0.items.count > $1.items.count }
        }
    }

    static func formatGB(_ bytes: Int64) -> String {
        let gb = Double(bytes) / 1_073_741_824
        if gb >= 1 { return String(format: "%.2f GB", gb) }
        let mb = Double(bytes) / 1_048_576
        if mb >= 1 { return String(format: "%.1f MB", mb) }
        return "\(bytes) B"
    }

    static func formatMB(_ bytes: Int64) -> String {
        let mb = Double(bytes) / 1_048_576
        if mb >= 1024 { return String(format: "%.2f GB", mb / 1024) }
        if mb >= 1 { return String(format: "%.1f MB", mb) }
        return "\(bytes) B"
    }
}

// MARK: - Kelompok mirip untuk pola simpan 1 sampai 2

struct SimilarGroup: Identifiable {
    enum Kind: String {
        case likelyDuplicate = "Kemungkinan duplikat"
        case burst = "Burst mirip"
    }

    let id: String
    let kind: Kind
    let items: [MediaItem]

    var totalBytes: Int64 { items.reduce(0) { $0 + $1.byteSize } }

    /// Sisa yang bisa dibersihkan kalau user mempertahankan sejumlah item terbaik.
    func reclaimableKeeping(_ keepCount: Int) -> [MediaItem] {
        let ordered = SimilarDetector.bestFirst(items)
        guard ordered.count > keepCount else { return [] }
        return Array(ordered.dropFirst(keepCount))
    }
}

enum SimilarDetector {
    /// Urutan kandidat simpan. Favorit menang, lalu resolusi terbesar, lalu paling lama.
    static func bestFirst(_ items: [MediaItem]) -> [MediaItem] {
        items.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite { return lhs.isFavorite && !rhs.isFavorite }
            let lhsArea = lhs.pixelWidth * lhs.pixelHeight
            let rhsArea = rhs.pixelWidth * rhs.pixelHeight
            if lhsArea != rhsArea { return lhsArea > rhsArea }
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.byteSize > rhs.byteSize
        }
    }

    /// Versi hemat dari deteksi duplikat. Kunci adalah detik pemotretan, dimensi, dan ukuran file.
    /// Salinan persis dari forward chat biasanya berbagi ketiganya. Label di UI selalu menyebut kemungkinan, bukan kepastian.
    static func likelyDuplicates(_ items: [MediaItem]) -> [SimilarGroup] {
        var byKey: [String: [MediaItem]] = [:]
        for item in items where !item.isVideo {
            let key = "\(Int(item.date.timeIntervalSince1970))|\(item.pixelWidth)x\(item.pixelHeight)|\(item.byteSize)"
            byKey[key, default: []].append(item)
        }
        return byKey.values
            .filter { $0.count >= 2 }
            .map { group in
                SimilarGroup(id: "dup-" + group.map(\.id).sorted().joined(separator: "-"), kind: .likelyDuplicate, items: group)
            }
            .sorted { $0.totalBytes > $1.totalBytes }
    }

    /// Foto beruntun dalam jendela 10 detik dengan dimensi sama dikelompokkan sebagai burst.
    static func bursts(_ items: [MediaItem]) -> [SimilarGroup] {
        var byKey: [String: [MediaItem]] = [:]
        for item in items where !item.isVideo {
            let bucket = Int(item.date.timeIntervalSince1970) / 10
            let key = "\(bucket)|\(item.pixelWidth)x\(item.pixelHeight)"
            byKey[key, default: []].append(item)
        }
        return byKey.values
            .filter { $0.count >= 5 }
            .map { group in
                SimilarGroup(id: "burst-" + group.map(\.id).sorted().joined(separator: "-"), kind: .burst, items: group)
            }
            .sorted { $0.totalBytes > $1.totalBytes }
    }
}
