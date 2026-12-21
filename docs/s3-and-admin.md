# S3 layout and admin list

Each capture writes three kinds of objects. The admin page lists the small catalog files and opens an image only when someone selects a row.

## Object keys

Prefix defaults to `polari`.

- Image: `polari/captures/{site}/{meter}/{device}/{yyyy}/{mm}/{dd}/{timestamp}_{site}_{meter}_{device}_c{confidence}.jpg`
- Sidecar metadata: the same stem with `.json`
- Catalog entry: `polari/catalog/{device}/{timestamp}_{captureId}_c{confidence}.json`
- Device index: `polari/catalog/{device}/index.json`
- Device marker: `polari/catalog/devices/{device}.json`

The confidence token is `c000` to `c100`. The sidecar repeats device id, site name, meter name, per-region values, and confidence.

Several phones can share a bucket because each phone writes under its own device id.

## Admin browser

Open `admin/index.html`. Enter the same endpoint, region, bucket, and keys that MDM uses. The page:

1. Lists catalog JSON, not image bodies
2. Shows site, meter, device, values, and confidence
3. Fetches the JPEG only when a row is opened

The bucket needs CORS that allows `GET` and `HEAD` from the page origin, and `ListBucket` on the catalog prefix. Path-style URLs are the default.

A local mock for development:

```bash
python3 scripts/mock-s3.py
```

Then point the app or the admin page at `http://127.0.0.1:9000`, bucket `meters`, any access key, path-style on.

## 日本語

一覧はカタログ JSON だけを読みます。画像は行を開いたときだけ取得します。複数の iPhone は同じバケットを使え、端末 ID で区別します。信頼度はファイル名の `c087` のような値と、サイドカー JSON の両方に残します。
