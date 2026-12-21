const i18n = {
  en: {
    title: "Polari admin",
    subtitle: "Reading results are listed from catalog files. Images open only when selected.",
    load: "Load readings",
    time: "Time",
    site: "Site",
    meter: "Meter",
    device: "Device",
    values: "Values",
    confidence: "Confidence",
    lang: "日本語",
    loading: "Loading catalog…",
    empty: "No catalog entries yet.",
    error: "Could not load catalog.",
    count: "Readings:"
  },
  ja: {
    title: "Polari 管理一覧",
    subtitle: "一覧はカタログファイルから読みます。画像は選択したときだけ開きます。",
    load: "読み取り結果を読み込む",
    time: "時刻",
    site: "拠点",
    meter: "計器",
    device: "端末",
    values: "値",
    confidence: "信頼度",
    lang: "English",
    loading: "カタログを読み込み中…",
    empty: "まだカタログがありません。",
    error: "カタログを読み込めませんでした。",
    count: "件数:"
  }
};

let lang = navigator.language.startsWith("ja") ? "ja" : "en";
let currentConfig = null;

function applyLang() {
  const t = i18n[lang];
  document.getElementById("title").textContent = t.title;
  document.getElementById("subtitle").textContent = t.subtitle;
  document.getElementById("load").textContent = t.load;
  document.getElementById("lang").textContent = t.lang;
  document.querySelectorAll("[data-i18n]").forEach((node) => {
    node.textContent = t[node.dataset.i18n];
  });
}

document.getElementById("lang").onclick = () => {
  lang = lang === "en" ? "ja" : "en";
  applyLang();
};

document.getElementById("close").onclick = () => document.getElementById("viewer").close();

document.getElementById("config").onsubmit = async (event) => {
  event.preventDefault();
  const form = new FormData(event.target);
  currentConfig = {
    endpoint: form.get("endpoint").replace(/\/$/, ""),
    region: form.get("region"),
    bucket: form.get("bucket"),
    accessKey: form.get("accessKey"),
    secretKey: form.get("secretKey"),
    prefix: form.get("prefix").replace(/\/$/, ""),
    pathStyle: form.get("pathStyle") === "on"
  };
  const status = document.getElementById("status");
  status.textContent = i18n[lang].loading;
  try {
    const keys = await listKeys(currentConfig, `${currentConfig.prefix}/catalog/`);
    const indexKeys = keys.filter((key) => key.endsWith("/index.json"));
    const entries = [];
    if (indexKeys.length) {
      for (const key of indexKeys) {
        const index = JSON.parse(await getText(currentConfig, key));
        entries.push(...(index.entries || []));
      }
    } else {
      for (const key of keys.filter((item) => item.endsWith(".json") && !item.includes("/devices/"))) {
        entries.push(JSON.parse(await getText(currentConfig, key)));
      }
    }
    entries.sort((a, b) => String(b.capturedAt).localeCompare(String(a.capturedAt)));
    render(entries);
    status.textContent = entries.length ? `${i18n[lang].count} ${entries.length}` : i18n[lang].empty;
  } catch (error) {
    status.textContent = `${i18n[lang].error} ${error}`;
  }
};

function render(entries) {
  const rows = document.getElementById("rows");
  rows.innerHTML = "";
  for (const entry of entries) {
    const tr = document.createElement("tr");
    const values = (entry.values || []).map((item) => `${item.label || item.meterName}: ${item.value}`).join(" / ");
    tr.innerHTML = `<td>${entry.capturedAt || ""}</td><td>${entry.siteName || ""}</td><td>${entry.meterName || ""}</td><td>${entry.deviceId || ""}</td><td>${values}</td><td>${Math.round((entry.overallConfidence || 0) * 100)}%</td>`;
    tr.onclick = () => openImage(entry);
    rows.appendChild(tr);
  }
}

async function openImage(entry) {
  const url = await signedUrl(currentConfig, "GET", entry.imageKey);
  document.getElementById("photo").src = url;
  document.getElementById("meta").textContent = JSON.stringify(entry, null, 2);
  document.getElementById("viewer").showModal();
}

async function listKeys(config, prefix) {
  const query = `list-type=2&prefix=${encodeURIComponent(prefix)}`;
  const xml = await signedFetch(config, "GET", "", query);
  return [...xml.matchAll(/<Key>([^<]+)<\/Key>/g)].map((match) => match[1]);
}

async function getText(config, key) {
  return signedFetch(config, "GET", key, "");
}

async function signedFetch(config, method, key, query) {
  const url = objectUrl(config, key, query);
  const headers = await sign(config, method, key, query, "");
  const response = await fetch(url, { method, headers });
  if (!response.ok) throw new Error(`${response.status} ${key || query}`);
  return response.text();
}

async function signedUrl(config, method, key) {
  const headers = await sign(config, method, key, "", "");
  const url = objectUrl(config, key, "");
  const response = await fetch(url, { method, headers });
  if (!response.ok) throw new Error(`${response.status} ${key}`);
  const blob = await response.blob();
  return URL.createObjectURL(blob);
}

function requestHost(config) {
  const endpoint = new URL(config.endpoint);
  const port = endpoint.port ? `:${endpoint.port}` : "";
  return config.pathStyle ? `${endpoint.hostname}${port}` : `${config.bucket}.${endpoint.hostname}${port}`;
}

function objectUrl(config, key, query) {
  const endpoint = new URL(config.endpoint);
  const q = query ? `?${canonicalQuery(query)}` : "";
  const cleanPath = config.pathStyle ? `/${config.bucket}${key ? `/${key}` : ""}` : `/${key}`;
  return `${endpoint.protocol}//${requestHost(config)}${cleanPath}${q}`;
}

function canonicalQuery(query) {
  return query.split("&").filter(Boolean).sort().join("&");
}

async function sign(config, method, key, query, body) {
  const now = new Date();
  const amzDate = now.toISOString().replace(/[-:]/g, "").replace(/\.\d+Z$/, "Z");
  const dateStamp = amzDate.slice(0, 8);
  const payloadHash = await sha256Hex(body);
  const host = requestHost(config);
  const headers = {
    host,
    "x-amz-content-sha256": payloadHash,
    "x-amz-date": amzDate
  };
  const signedHeaderNames = Object.keys(headers).sort();
  const canonicalHeaders = signedHeaderNames.map((name) => `${name}:${headers[name]}\n`).join("");
  const signedHeaders = signedHeaderNames.join(";");
  const canonicalUri = config.pathStyle
    ? `/${encodeURIComponent(config.bucket)}${key ? `/${encodeKey(key)}` : ""}`
    : `/${key ? encodeKey(key) : ""}`;
  const canonical = [method, canonicalUri || "/", canonicalQuery(query), canonicalHeaders, signedHeaders, payloadHash].join("\n");
  const scope = `${dateStamp}/${config.region}/s3/aws4_request`;
  const stringToSign = ["AWS4-HMAC-SHA256", amzDate, scope, await sha256Hex(canonical)].join("\n");
  const signingKey = await getSigningKey(config.secretKey, dateStamp, config.region);
  const signature = await hmacHex(signingKey, stringToSign);
  return {
    Authorization: `AWS4-HMAC-SHA256 Credential=${config.accessKey}/${scope}, SignedHeaders=${signedHeaders}, Signature=${signature}`,
    "x-amz-content-sha256": payloadHash,
    "x-amz-date": amzDate
  };
}

function encodeKey(key) {
  return key.split("/").map(encodeURIComponent).join("/");
}

async function sha256Hex(text) {
  const data = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest("SHA-256", data);
  return [...new Uint8Array(hash)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function hmac(key, text) {
  const cryptoKey = await crypto.subtle.importKey("raw", key, { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  return new Uint8Array(await crypto.subtle.sign("HMAC", cryptoKey, new TextEncoder().encode(text)));
}

async function hmacHex(key, text) {
  return [...await hmac(key, text)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function getSigningKey(secret, dateStamp, region) {
  const kDate = await hmac(new TextEncoder().encode(`AWS4${secret}`), dateStamp);
  const kRegion = await hmac(kDate, region);
  const kService = await hmac(kRegion, "s3");
  return hmac(kService, "aws4_request");
}

applyLang();
