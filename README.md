# CleanMyiPhone

**Nothing leaves your iPhone.**

CleanMyiPhone is a small open source iOS app that maps where your Photos storage actually went, day by day, then helps you reclaim space without a single photo leaving your device.

Think CleanMyMac, but only for your photo library, and fully on device.

## Why this exists

On a nearly full phone, iOS Settings tells you Photos is the problem but not what inside Photos is eating the space. Its clean-up suggestions focus on Large Videos, which skips the per-day breakdown most people actually need. The dominant type is different for every library, videos for some people, thousands of photos and Live Photos for others.

The missing question is simple. For this specific library, what exactly is eating the storage day by day?

So this app answers that question first. It totals the whole library by type and by day, then sorts your heaviest days to the top so you can see what the storage really consists of. It makes no assumption about which type dominates.

## Screenshots

| Home | Triage | Day detail | Long-press preview |
| --- | --- | --- | --- |
| <img src="Screenshots/01-home.png" width="190" alt="Home"> | <img src="Screenshots/05-triage.png" width="190" alt="Triage"> | <img src="Screenshots/03-day-detail.png" width="190" alt="Day detail"> | <img src="Screenshots/07-long-press-preview.png" width="190" alt="Long-press preview"> |

| Per-day explorer | Review | Similar | |
| --- | --- | --- | --- |
| <img src="Screenshots/02-days.png" width="190" alt="Per-day explorer"> | <img src="Screenshots/04-review.png" width="190" alt="Review"> | <img src="Screenshots/06-similar.png" width="190" alt="Similar"> | |

Screenshots were captured in the iOS Simulator from the screenshot UI test in this repo.

## Features

- Four clear tabs, Home, one-by-one Review, Similar, and Selected, plus a dedicated Safe Rules screen
- Indonesian and English interface through a String Catalog, switchable in Safe Rules or following your iPhone language
- Home starts from saving categories, duplicates and bursts, screenshots, largest items, and largest videos, each with its potential saving under your Safe Rules
- One-by-one swipe triage with skip, undo, and a long-press preview pager you can swipe through to compare neighboring photos
- Per-day browsing as an optional explorer from Home, grouping the library by day with sort by heaviest day, newest day, or most items
- Library mapping at a glance with totals for photos, videos, and screenshots
- Per-day explorer sorted by heaviest day, newest day, or most items, with a visual weight bar
- Drill into any day and sort its contents by timestamp or by size, with the big preview and exact MB or GB on the right
- Large preview on the left and exact MB or GB size on the right for every item
- Honest size labels, marked as exact when iOS exposes the real file size and estimated when it does not
- Likely duplicate groups with a keep 1 workflow, plus burst clusters with a keep 2 workflow
- Filters for All, Videos, Photos, and Screenshots only
- Protection rules that lock Favorites and recent items so they can never be selected by accident
- Nothing is ever deleted automatically. You tap to select, you review everything in the Selected tab, you confirm, and iOS shows its own confirmation dialog

Duplicate and burst detection here is a lightweight on device heuristic based on capture time, dimensions, and file size. Results are labelled as likely, never certain, and previews stay big so a human makes the final call. The built in Apple Duplicates album remains the primary source for exact duplicates.

## Privacy promise

Nothing leaves your app. There is no server, no account, no analytics, and no tracking.

- Photo access uses PhotoKit locally on your iPhone
- The app requests read and write Photos authorization, and iOS still shows a system confirmation before any deletion batch runs
- The Swift source in this repo contains no networking code at all
- You can audit that claim yourself by searching the App folder for URLSession or any web address
- Deletion goes through the standard iOS photo library flow, so items land in Recently Deleted first and stay recoverable there for 30 days

See PRIVACY.md for the full policy. It is short because there is almost nothing to disclose.

## Build it yourself

You need a Mac with full Xcode installed. Command Line Tools alone are not enough to build and sign an iPhone app.

1. Clone this repo and open `PhotoCleaner.xcodeproj` in Xcode. The generated project is committed so it opens directly, and `project.yml` is included if you prefer regenerating it with XcodeGen
2. In project settings under Signing and Capabilities, enable automatically manage signing and pick your Personal Team
3. Connect your iPhone by cable, trust the computer if asked, select the phone as the run destination, and press Run
4. On the phone go to Settings, General, VPN and Device Management, and trust your developer profile
5. Open the app and grant Full Access to photos. Limited access makes every total in the app incomplete

One honest note about free signing. Apps signed with a free Personal Team stop launching after 7 days because the certificate expires. That is fine for a cleanup mission. A paid Apple Developer membership removes that limit.

### Wireless debugging after the first cable install

Once the first cable pairing works, later installs can go over WiFi.

1. Keep the Mac and the iPhone on the same WiFi network
2. In Xcode open Window, then Devices and Simulators, select your iPhone, and tick Connect via network
3. Your phone then appears as a wireless run destination in Xcode whenever both devices share the network
4. Press Run again and the app installs over the air
5. After installation the app runs on its own. The Mac does not need to stay on for normal use
6. If you prefer the terminal after a successful Xcode build, you can install the built app with `xcrun devicectl device install app --device <your-phone-id> <path-to-the-built-app>`

## How to use it

1. Open the app and let the first scan finish. A large library can take a few minutes
2. Read the Home summary first. It shows the photo, video, and screenshot split of the whole library
3. Start from the category cards on Home, Similar, Screenshots, Largest items, and Largest videos, each showing its potential saving under your Safe Rules
4. Use the Review tab for one-by-one decisions, swipe or use the buttons, undo is always available
5. Optionally open the per-day explorer from Home to group the library by day, and inside a day sort by timestamp or by size to find one keeper inside a burst of spam shots from a single moment
6. Long-press any row for the big preview pager and swipe left or right to compare neighbors before you decide
7. Review everything in the Selected tab, press Delete, confirm, then empty Recently Deleted inside the Photos app so the space actually comes back

## How sizes work

iOS does not expose a clean file size for every photo the way a desktop file manager does. This app uses the real size from the photo resource when iOS provides it, and falls back to a resolution and duration based estimate otherwise. Every row says which one it is. Day totals are good enough for decisions even when single photo numbers are estimates.

## Performance on a large library

The first scan is read only. It enumerates every photo and video asset and reads its resource size on a background queue, then builds the in memory day and similar groups. No photo is moved, downloaded as a copy, or deleted during scanning. Thumbnails are only requested for rows that are actually visible on screen.

On a very large library the first scan can still take minutes and warm the device, especially when iCloud photo metadata needs to sync first. Keep the phone plugged in and on WiFi for that first pass. Later scans reuse the same fast enumeration and feel much lighter in day to day use because most people open the app, select from one or two heavy days, and are done.

## Testing

The repo ships three layers of automated tests.

- Unit tests cover day grouping, sorting, protection rules, media filters, duplicate detection, and burst keeping rules
- End to end UI tests drive the real app in the simulator through permission, tab navigation, day detail selection, the review screen, and both delete confirmations
- A screenshot capture UI test saves the main screens as attachments on every run, which is how the images at the top of this README were produced

Run everything with the default scheme on any iOS 27.2 simulator.

```bash
xcodebuild test -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 17'
```

Run only the unit tests, or only the UI tests, like this.

```bash
xcodebuild test -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:PhotoCleanerUnitTests
xcodebuild test -project PhotoCleaner.xcodeproj -scheme PhotoCleaner -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:PhotoCleanerUITests
```

## Roadmap

- Perceptual image hashing computed fully on device for stronger duplicate detection
- Smart ranking inside bursts using on device image analysis
- Localisation into English for the whole interface

## Ringkasan bahasa Indonesia

App ini memulai dari kategori hemat di Beranda, duplikat mirip, screenshot, item dan video terbesar, dengan mode tinjau satu per satu pakai swipe dan tombol yang bisa diurungkan. Jelajah per hari tersedia sebagai fitur tambahan dari Beranda buat melihat rangkaian foto dalam urutan waktu aslinya. Semua pilihan dicek ulang di tab Terpilih sebelum dihapus manual. Semua proses di dalam iPhone dan tidak ada yang dikirim ke mana pun.

## License

MIT. See LICENSE. Build it, read it, change it, and ship your own cleanup Sundays with it.
