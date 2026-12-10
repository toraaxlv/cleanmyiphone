# CleanMyiPhone

**Nothing leaves your iPhone.**

CleanMyiPhone is a small open source iOS app that maps where your Photos storage actually went, day by day, then helps you reclaim space without a single photo leaving your device.

Think CleanMyMac, but only for your photo library, and fully on device.

## Why this exists

The phone this app was built for was nearly full with Photos dominating storage, even after big unused videos had already been deleted by hand. Apple storage settings meanwhile showed Large Videos as a small leftover with nothing meaningful left to clean there.

The missing question was simple. If videos are mostly gone, what exactly is eating the storage inside Photos?

So this app answers that question first. It totals the whole library by type and by day, then sorts your heaviest days to the top so you can see what the storage really consists of. In many real libraries the answer turns out to be thousands of photos, not the videos Apple settings suggest you chase.

## Screenshots

| Home | Days |
| --- | --- |
| ![Home](Screenshots/01-home.png) | ![Days list](Screenshots/02-days.png) |

| Day detail | Review |
| --- | --- |
| ![Day detail](Screenshots/03-day-detail.png) | ![Review](Screenshots/04-review.png) |

| Similar |
| --- |
| ![Similar](Screenshots/06-similar.png) |

Screenshots were captured in the iOS Simulator from the screenshot UI test in this repo.

## Features

- Four clear tabs, Home, Days, Similar, and Selected, plus a dedicated Safe Rules screen
- Library mapping at a glance with totals for photos, videos, and screenshots
- Days sorted by total GB, heaviest day first, with a visual weight bar
- Drill into any day to see items sorted from largest to smallest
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
3. Start from the Days tab heaviest day at the top, or start with the Screenshot action on Home for the safest mass cleanup
4. Use the Similar tab to keep 1 from duplicates or keep 2 from bursts and prepare the rest
5. Inside a day, rows are sorted largest first with a big preview and the MB cost on the right. Tap rows to select or undo
6. Review everything in the Selected tab, press Delete, confirm, then empty Recently Deleted inside the Photos app so the space actually comes back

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

App ini memetakan library foto per hari dari yang paling boros lewat tab Hari, masuk ke satu hari isinya urut dari MB terbesar dengan preview besar dan angka di kanan, lalu kelompok duplikat dan burst di tab Mirip bisa disiapkan dengan pola simpan 1 atau simpan 2 sebelum dicek ulang di tab Terpilih dan dihapus manual. Semua proses di dalam iPhone dan tidak ada yang dikirim ke mana pun.

## License

MIT. See LICENSE. Build it, read it, change it, and ship your own cleanup Sundays with it.
