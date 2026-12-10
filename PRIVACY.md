# Privacy Policy

CleanMyiPhone collects no data. This policy is short because the app has no server, no account system, no analytics, and no tracking of any kind.

## Photos access

The app requests photo library access through PhotoKit on your iPhone. With Full Access it reads capture dates, media types, dimensions, durations, and file sizes so it can group items by day and sort them by size. Limited access produces incomplete totals.

## Permission level and manual deletion

The app asks for read and write photo library authorization, which is the highest Photos permission available to a third party app.

Even with that granted, iOS itself presents a system confirmation dialog before any deletion batch runs. There is no silent mass delete path for third party apps, by design. Inside the app, deletion can only start when you tap selected items yourself, press Delete, and confirm. Nothing runs on a timer and nothing deletes in the background.

## What never happens

- No photo or metadata is uploaded anywhere
- No network request is made by the app code
- No analytics or advertising identifiers are used
- No third party service receives anything from the app

## Deletion

Deletion uses the standard iOS photo library deletion flow. Items move to Recently Deleted in the Photos app first and remain recoverable there for 30 days. Storage space is only returned after Recently Deleted is emptied inside the Photos app.

## Verify it yourself

This project is open source under the MIT license. Clone it, search the App folder for URLSession or any web address, and confirm there is no networking code. Build it with your own Apple ID so even the signing identity is yours.
