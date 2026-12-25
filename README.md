# Hourleaf

Hourleaf is an open-source ministry time tracker for iPhone and Apple Watch.
Record a visit on either device. At the end of the month, review service
hours and credit time separately, then share the report if you choose. The
ledger stays on your iPhone and works without an account.

[Watch Hourleaf on iPhone](https://kikuai.dev/apps/watch/hourleaf/) ·
[Try the monthly calculator](https://kikuai.dev/hourleaf/month/)

## A sample month

Two service entries of **1 h 45 min** and **2 h 30 min** add up to **4 h 15 min**.
Add **50 min** of credit and the service total stays at **4 h 15 min**.

Open the calculator and choose **Try example** to see both totals. It runs in
the browser, clears the entries when you reload and never changes your iPhone
ledger.

[Українська](https://kikuai.dev/hourleaf/month/uk/) ·
[Русский](https://kikuai.dev/hourleaf/month/ru/)

## Get Hourleaf

- App Store: **[Download Hourleaf](https://apps.apple.com/app/apple-store/id6801032003?pt=129302835&ct=github&mt=8)**
- App Store name: **Hourleaf: Ministry Hours**
- Platforms: iOS 17+ and watchOS 10+
- Languages: English, Russian, Ukrainian
- Storage: local Core Data on this iPhone
- Privacy: no accounts, ads, tracking, or third-party analytics
- Support: <https://kikuai.dev/hourleaf/support/>
- Privacy policy: <https://kikuai.dev/hourleaf/privacy/>

## Features

- Fast service and credit entry on iPhone
- Direct hours-and-minutes entry with the Digital Crown on Apple Watch
- Siri and Shortcuts for spoken minute entry and read-only monthly report text
- List and calendar history with editing and reversible deletion
- Monthly report preparation and system sharing
- Service-year progress toward the 600-hour goal
- Privacy-controlled small and medium iPhone widgets, also available on a
  nearby Mac through Apple's iPhone widget support
- Local reminders, portable backups, restore, and CSV import/export

Hourleaf is independent and is not affiliated with or endorsed by any
religious organization.

## Development

Open `Hourleaf.xcodeproj` in Xcode 26 or run:

```sh
xcodebuild -project Hourleaf.xcodeproj \
  -scheme Hourleaf \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  test
```

Every current build is local-only. Hourleaf does not sync records or require an
account; portable backups leave the app only when the user chooses to share
them. Private iCloud sync is a separate future opt-in feature.

The maintained App Store metadata, privacy answers, review notes, and release
checklist live in [`AppStore/`](AppStore/README.md). The source repository can
be ahead of the version currently available on the App Store.

## Personal Team device testing

An Apple Developer Program membership is not required for local testing on a
connected iPhone. The installer builds a temporary project copy with a separate
local bundle identifier and the `HOURLEAF_LOCAL_DEVICE` compilation condition.
The production target is not modified:

```sh
./scripts/install-local-device.sh <PERSONAL_TEAM_ID> <DEVICE_ID>
```

When the standard local Hourleaf app is already installed, close it first. The
installer refuses to continue while Hourleaf is running, copies every readable
file from its data container to a private recovery directory under Application
Support, and verifies the exact file inventory, sizes, and SHA-256 manifest
before it builds or installs the update.

For the isolated Slice 3 shortcut smoke build, append `--slice3-smoke`. It
uses `com.kikuai.hourleaf.slice3smoke`, separate from both production and the
normal local-device bundle, and is visibly named **Hourleaf Shortcut Smoke**
on the device so its disposable data cannot be mistaken for the real app:

```sh
./scripts/install-local-device.sh <PERSONAL_TEAM_ID> <DEVICE_ID> --slice3-smoke
```

All variants keep data locally on the iPhone. TestFlight still requires an
active Apple Developer Program membership. Personal Team provisioning is
temporary, so the app must be rebuilt periodically. Its data lives in a
separate app sandbox and will not automatically move into the App Store
build.

To move data to a later TestFlight or App Store build:

1. In the old local build, create and save a backup.
2. Install and open the new Hourleaf build.
3. In Data Management, choose that backup and restore it.
4. Check entries, reports, reminders, and settings in the new app.
5. Remove the old local build only after those checks, if you wish.

## License

Hourleaf source code is available under the [MIT License](LICENSE). The bundled
App Store screenshot editor retains its original MIT notice in
[`AppStore/marketing-screenshots/LICENSE.app-store-screenshots`](AppStore/marketing-screenshots/LICENSE.app-store-screenshots).
