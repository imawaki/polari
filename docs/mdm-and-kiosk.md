# MDM, VPP, and kiosk settings

This first release is a self-service deployment. The customer owns the S3-compatible bucket and pushes connection settings with MDM managed app configuration. No Apple enrollment secrets, APNs certificates, or supervision identities are stored in this repository.

English | [日本語は後半](#日本語)

## What the phone must do

The iPhone stays plugged in, faces the meters, and keeps capturing after reboot and iOS updates. The app itself disables the idle timer while it is open. iOS will still stop a normal app if the screen locks, the user leaves the app, or an update reboots the device. Unattended capture therefore depends on a **supervised** device and **Single App Mode**.

## Supervised Single App Mode

1. Supervise the iPhone with Apple Configurator or Automated Device Enrollment. Supervision is an MDM/organization step; this project does not include enrollment credentials.
2. Distribute Polari with MDM or Volume Purchase Program (VPP / Apps and Books).
3. Put the device in Single App Mode for `com.polari.meter`.
4. Prefer **Autonomous Single App Mode** if the MDM supports it, so the app can enter and leave kiosk mode without a cable. For a meter that never needs the Home Screen, locked Single App Mode is enough.
5. After a reboot or an iOS update, Single App Mode should relaunch Polari automatically. Confirm that setting in the MDM payload; do not rely on the user opening the app.
6. Allow the camera permission through MDM if the MDM can pre-grant it. Otherwise grant it once during on-site setup.
7. Keep the phone on power. Disable Auto-Lock in the Single App Mode / restrictions payload if the MDM exposes it. The app also sets `isIdleTimerDisabled`.
8. Defer iOS updates until a maintenance window if the MDM can do that. After the update, confirm Single App Mode started Polari again.

Useful restriction ideas, all optional and customer-controlled:

- Disable Home Screen modification
- Disable app removal
- Disable Control Center in Single App Mode if the MDM allows it
- Keep Wi-Fi on

## Managed app configuration

MDM delivers a dictionary under `com.apple.configuration.managed`. Polari reads it at launch and whenever the app becomes active. Values may be strings, which is common for MDM consoles.

| Key | Required | Meaning |
| --- | --- | --- |
| `s3Endpoint` | yes | S3-compatible endpoint, for example `https://s3.amazonaws.com` or a MinIO URL |
| `s3Region` | no | Default `us-east-1` |
| `s3Bucket` | yes | Customer bucket |
| `s3AccessKey` | yes | Access key with put/list on the prefix |
| `s3SecretKey` | yes | Secret key |
| `s3Prefix` | no | Default `polari` |
| `s3UsePathStyle` | no | Default `true`, useful for MinIO and many compatible stores |
| `siteName` | yes | Customer site label |
| `meterName` | yes | Default meter label |
| `deviceId` | yes | Stable phone identifier chosen by the customer |
| `captureIntervalSeconds` | no | Default `60`. Capture and OCR run on this interval |
| `uploadIntervalSeconds` | no | Default `3600`. Uploads run on this separate interval |

Several phones can share one bucket. Each phone writes under its own `deviceId`. Site name, meter name, and device id are generic customer fields.

Example payload:

```xml
<dict>
  <key>s3Endpoint</key>
  <string>https://s3.example-customer.test</string>
  <key>s3Region</key>
  <string>ap-northeast-1</string>
  <key>s3Bucket</key>
  <string>meter-archive</string>
  <key>s3AccessKey</key>
  <string>REPLACE_IN_MDM</string>
  <key>s3SecretKey</key>
  <string>REPLACE_IN_MDM</string>
  <key>siteName</key>
  <string>North plant</string>
  <key>meterName</key>
  <string>Main kWh</string>
  <key>deviceId</key>
  <string>iphone-north-01</string>
  <key>captureIntervalSeconds</key>
  <integer>60</integer>
  <key>uploadIntervalSeconds</key>
  <integer>3600</integer>
</dict>
```

Do not put these secrets in the app binary or in this repository.

## On-site setup

After the app is in kiosk mode:

1. Open Polari (Single App Mode does this).
2. Grant camera access if needed.
3. Drag a box around each digital display. Several values in one frame are supported.
4. Save. The regions, gravity sample, and a reference frame stay on the device across reboot.
5. If the phone is moved, tilted, or the view changes, Polari asks for setup again.

Capture interval and upload interval stay independent. A typical pattern is capture every minute and upload every hour. If the network is down, files stay on the phone until upload succeeds. Full offline operation is out of scope; the phone is expected to have a path to the customer bucket.

## 日本語

最初のリリースはセルフサービスです。顧客が自分の S3 互換バケットを持ち、接続情報は MDM の管理対象アプリ設定で配ります。このリポジトリに Apple の加入用秘密情報は置きません。

### 無人撮影を止めないために

アプリは起動中に自動ロックを抑止します。ただし通常のアプリのままでは、画面ロック、ホーム画面への移動、再起動、iOS 更新で撮影が止まります。そのため **監視対象端末** と **シングルアプリモード** を前提にします。

1. Apple Configurator または自動デバイス登録で iPhone を監視対象にする。加入用の秘密情報はこのプロジェクトでは扱いません。
2. MDM または Volume Purchase Program で Polari を配布する。
3. `com.polari.meter` をシングルアプリモードにする。
4. MDM が対応していれば Autonomous Single App Mode を使えます。計器専用ならロックしたシングルアプリモードで足ります。
5. 再起動や iOS 更新のあと、シングルアプリモードが Polari を自動で起動する設定を確認する。
6. 可能なら MDM でカメラ権限を許可する。できない場合は現場セットアップで一度許可する。
7. 電源は常時接続する。MDM に自動ロック無効があれば併用する。
8. 可能なら iOS 更新を保守時間まで延期し、更新後に Polari が再開したことを確認する。

### 管理対象アプリ設定

MDM は `com.apple.configuration.managed` に辞書を入れます。キーは上の表と同じです。撮影間隔と送信間隔は別です。送信に失敗した画像と結果は、成功するまで端末に残します。

現場では計器の前で撮影範囲を一度指定します。設定は再起動後も残ります。端末を動かしたあとは再設定します。
