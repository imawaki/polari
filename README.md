# Polari

Unattended iPhone meter capture for external sale. The first release reads digital digits, stores images and results in the customer's S3-compatible bucket, and includes a simple admin list.

無人の計器撮影向け iPhone アプリです。最初のリリースはデジタル数字の読み取り、顧客の S3 互換ストレージへの保存、管理者向けの簡易一覧です。

## What this release includes

- iPhone app for a phone that stays plugged in front of meters
- 7-segment and LCD digit reading, including several values in one frame
- Separate capture and upload intervals
- Failed uploads stay on the phone until they succeed
- MDM managed app configuration for S3 settings, site name, meter name, and device id
- Japanese and English UI
- On-site region setup that survives reboot and must be repeated after the phone is moved
- Browser list that reads catalog JSON and opens an image only when needed

Not in this release: analog needles, lamps, on-screen text, a field-worker UI, full offline mode, or hosted customer storage.

## Build

```bash
xcodegen generate
xcodebuild -scheme Polari -destination 'platform=iOS Simulator,name=iPhone 17' -configuration Debug build
swift test --package-path Packages/PolariCore
```

Open `Polari.xcodeproj` in Xcode to run on a simulator or device.

Simulator camera is usually unavailable. The app then uses a built-in sample meter frame so setup and reading can still be exercised.

For a local bucket:

```bash
python3 scripts/mock-s3.py
```

Launch the app with managed configuration JSON, or push the same keys from MDM. See `docs/mdm-and-kiosk.md` and `docs/s3-and-admin.md`.

## 構成

- `App/` iOS アプリ
- `Packages/PolariCore/` 読み取り、ファイル名、送信再試行
- `admin/` 管理者向けブラウザ一覧
- `docs/` MDM と保存形式
