import Foundation
import XCTest
@testable import PhotoCleaner

final class PhotoCleanerUnitTests: XCTestCase {
    private let calendar = Calendar.current

    private func day(_ daysAgo: Int) -> Date {
        calendar.date(byAdding: .day, value: -daysAgo, to: Date())!
    }

    private func item(_ id: String, _ daysAgo: Int, _ gb: Double, video: Bool, favorite: Bool = false, screenshot: Bool = false) -> MediaItem {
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

    private var sampleItems: [MediaItem] {
        [
            item("a1", 40, 1.8, video: true),
            item("a2", 40, 0.4, video: true),
            item("a3", 40, 0.001, video: false),
            item("b1", 200, 3.5, video: true),
            item("b2", 200, 0.002, video: false, favorite: true),
            item("c1", 10, 2.0, video: true),
            item("d1", 400, 0.05, video: false),
            item("s1", 400, 0.01, video: false, screenshot: true),
        ]
    }

    func testDayGroupingCountsAndTotals() {
        let groups = DaySorter.groupByDay(sampleItems)
        XCTAssertEqual(groups.count, 4)
        let day200 = groups.first { $0.items.contains(where: { $0.id == "b1" }) }
        XCTAssertEqual(day200?.videoCount, 1)
        XCTAssertEqual(day200?.photoCount, 1)
        XCTAssertEqual(day200?.videoBytes, Int64(3.5 * 1_073_741_824))
    }

    func testSortBiggestGBOrdersHeaviestDayFirst() {
        let groups = DaySorter.sort(DaySorter.groupByDay(sampleItems), mode: .biggestGB)
        XCTAssertTrue(groups[0].items.contains(where: { $0.id == "b1" }))
        XCTAssertTrue(groups[1].items.contains(where: { $0.id == "a1" }))
    }

    func testSortNewestOrdersMostRecentDayFirst() {
        let groups = DaySorter.sort(DaySorter.groupByDay(sampleItems), mode: .newest)
        XCTAssertTrue(groups[0].items.contains(where: { $0.id == "c1" }))
    }

    func testProtectionFavoritesExcludesFavorite() {
        let day200 = DaySorter.groupByDay(sampleItems).first { $0.items.contains(where: { $0.id == "b1" }) }!
        let bytes = day200.reclaimableBytes(protectFavorites: true, filter: .all, protectYoungerThan: 0, now: Date())
        XCTAssertEqual(bytes, Int64(3.5 * 1_073_741_824))
    }

    func testProtectionRecentDaysExcludesRecentItem() {
        let day10 = DaySorter.groupByDay(sampleItems).first { $0.items.contains(where: { $0.id == "c1" }) }!
        let bytes = day10.reclaimableBytes(protectFavorites: false, filter: .all, protectYoungerThan: 30, now: Date())
        XCTAssertEqual(bytes, 0)
    }

    func testMediaFilters() {
        let groups = DaySorter.groupByDay(sampleItems)
        let day40 = groups.first { $0.items.contains(where: { $0.id == "a1" }) }!
        let videoBytes = day40.reclaimableItems(protectFavorites: false, filter: .videos, protectYoungerThan: 0, now: Date())
            .reduce(0) { $0 + $1.byteSize }
        XCTAssertEqual(videoBytes, Int64(2.2 * 1_073_741_824))

        let day400 = groups.first { $0.items.contains(where: { $0.id == "d1" }) }!
        let screenshotBytes = day400.reclaimableBytes(protectFavorites: false, filter: .screenshots, protectYoungerThan: 0, now: Date())
        XCTAssertEqual(screenshotBytes, Int64(0.01 * 1_073_741_824))
    }

    func testLikelyDuplicatesKeepOneFavoriteFirst() {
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
        XCTAssertEqual(duplicates.count, 1)
        XCTAssertEqual(duplicates[0].reclaimableKeeping(1).count, 2)
        XCTAssertEqual(SimilarDetector.bestFirst(duplicates[0].items).first?.id, "x3")
    }

    func testBurstKeepTwo() {
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        func fixedItem(_ id: String, _ offsetSeconds: Int) -> MediaItem {
            MediaItem(id: id,
                      date: fixedDate.addingTimeInterval(TimeInterval(offsetSeconds)),
                      byteSize: Int64(5.0 * 1_048_576),
                      sizeIsExact: true,
                      isVideo: false,
                      isScreenshot: false,
                      isLivePhoto: false,
                      isFavorite: false,
                      duration: 0,
                      pixelWidth: 4032,
                      pixelHeight: 3024)
        }
        let bursts = SimilarDetector.bursts((0..<6).map { fixedItem("burst\($0)", $0) })
        XCTAssertEqual(bursts.count, 1)
        XCTAssertEqual(bursts[0].reclaimableKeeping(2).count, 4)
    }

    func testPreviewPagerClampsIndex() {
        XCTAssertEqual(PreviewPager.clampedIndex(-3, count: 5), 0)
        XCTAssertEqual(PreviewPager.clampedIndex(9, count: 5), 4)
        XCTAssertEqual(PreviewPager.nextIndex(after: 1, count: 5), 2)
        XCTAssertNil(PreviewPager.nextIndex(after: 4, count: 5))
        XCTAssertNil(PreviewPager.previousIndex(before: 0, count: 5))
    }

    func testDayItemSorterModes() {
        func timedItem(_ id: String, _ hours: Int, _ mb: Double) -> MediaItem {
            MediaItem(id: id,
                      date: calendar.date(byAdding: .hour, value: hours, to: day(40))!,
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
        XCTAssertEqual(DayItemSorter.sort(timedItems, mode: .newest).first?.id, "late")
        XCTAssertEqual(DayItemSorter.sort(timedItems, mode: .oldest).first?.id, "early")
        XCTAssertEqual(DayItemSorter.sort(timedItems, mode: .largest).first?.id, "mid")
        XCTAssertEqual(DayItemSorter.sort(timedItems, mode: .smallest).first?.id, "early")
    }

    func testCombinedResourceSizesDedupeEqualFullSize() {
        XCTAssertEqual(ResourceTotals.combined(100, 100), 100)
        XCTAssertEqual(ResourceTotals.combined(100, 80), 180)
        XCTAssertEqual(ResourceTotals.livePhoto(photo: 100, fullSizePhoto: 100, pairedVideo: 40, fullSizePairedVideo: 40), 140)
    }

    func testDefaultProtectionSettings() {
        let settings = ProtectionSettings()
        let favoriteItem = sampleItems.first { $0.id == "b2" }!
        let recentItem = sampleItems.first { $0.id == "c1" }!
        let oldVideoItem = sampleItems.first { $0.id == "a1" }!
        XCTAssertFalse(settings.allows(favoriteItem))
        XCTAssertFalse(settings.allows(recentItem))
        XCTAssertTrue(settings.allows(oldVideoItem))
    }
}
