// Generates every app icon from the Dawn Mihrab Arch master (flutter_app/tool/icon-master-1024.png)
// using local Chrome/Edge via CDP or Playwright:
//   node flutter_app/tool/gen_icons.mjs
//
// Writes:
//   icons/favicon.svg, icons/icon-192.png, icons/icon-512.png, icons/icon-maskable-512.png, icons/apple-touch-icon.png
//   icons/app.ico, flutter_app/windows/runner/resources/app_icon.ico  (multi-size Windows ICO)
//   flutter_app/android/app/src/main/res/mipmap-*/ic_launcher_background.png  (adaptive icon background, 108dp)
//   flutter_app/android/app/src/main/res/mipmap-*/ic_launcher_foreground.png  (adaptive icon foreground, 108dp)
//   flutter_app/android/app/src/main/res/mipmap-*/ic_launcher.png             (Android 7 and older, 48dp)
import { spawn } from "node:child_process";
import { existsSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { createRequire } from "node:module";

const require = createRequire(import.meta.url);
const toolDir = dirname(fileURLToPath(import.meta.url));
const root = resolve(toolDir, "../..");
const res = resolve(root, "flutter_app/android/app/src/main/res");
const masterDataUrl = `data:image/png;base64,${readFileSync(resolve(toolDir, "icon-master-1024.png")).toString("base64")}`;

/** Pure vector Dawn Mihrab Arch SVG for crisp small browser favicons. */
export function buildFaviconSvg(size = 64) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 512 512"><defs><linearGradient id="wallBg" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#132430"/><stop offset="76%" stop-color="#0E1B24"/><stop offset="100%" stop-color="#0A131A"/></linearGradient><linearGradient id="dawnSky" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#1C344C"/><stop offset="28%" stop-color="#3F4D63"/><stop offset="56%" stop-color="#9E7B6E"/><stop offset="82%" stop-color="#E8B882"/><stop offset="100%" stop-color="#FFF0C2"/></linearGradient><radialGradient id="thresholdGlow" cx="0.5" cy="0.78" r="0.36"><stop offset="0%" stop-color="#FFF3C8" stop-opacity="0.95"/><stop offset="45%" stop-color="#E8B57A" stop-opacity="0.36"/><stop offset="100%" stop-color="#0A131A" stop-opacity="0"/></radialGradient><linearGradient id="floorSpill" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#F6D59B" stop-opacity="0.58"/><stop offset="48%" stop-color="#C89564" stop-opacity="0.22"/><stop offset="100%" stop-color="#0A131A" stop-opacity="0"/></linearGradient><linearGradient id="archFrame" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#283F4F"/><stop offset="50%" stop-color="#1B2E3B"/><stop offset="100%" stop-color="#101D26"/></linearGradient><linearGradient id="innerLit" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#536B7E" stop-opacity="0.45"/><stop offset="65%" stop-color="#D9A878" stop-opacity="0.55"/><stop offset="100%" stop-color="#FFE8B3" stop-opacity="0.82"/></linearGradient><linearGradient id="frameEdge" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.22"/><stop offset="50%" stop-color="#FFFFFF" stop-opacity="0.06"/><stop offset="100%" stop-color="#F5D398" stop-opacity="0.14"/></linearGradient><clipPath id="cardClip"><rect width="512" height="512" rx="115.2"/></clipPath></defs><g clip-path="url(#cardClip)"><rect width="512" height="512" fill="url(#wallBg)"/><rect x="0" y="398" width="512" height="114" fill="#0B151D"/><path d="M 138 398 L 138 202 C 138 140, 188 98, 256 72 C 324 98, 374 140, 374 202 L 374 398 Z" fill="url(#archFrame)" stroke="#324D60" stroke-width="2"/><path d="M 158 398 L 158 214 C 158 156, 200 116, 256 92 C 312 116, 354 156, 354 214 L 354 398 Z" fill="#0B161F"/><path d="M 182 398 L 182 238 L 194 225 C 176 180, 200 134, 256 108 C 312 134, 336 180, 318 225 L 330 238 L 330 398 Z" fill="url(#dawnSky)"/><path d="M 182 398 L 182 238 L 194 225 C 176 180, 200 134, 256 108 C 312 134, 336 180, 318 225 L 330 238 L 330 398" fill="none" stroke="url(#innerLit)" stroke-width="3.5" stroke-linejoin="round"/><polygon points="182,398 330,398 432,512 80,512" fill="url(#floorSpill)"/><rect width="512" height="512" fill="url(#thresholdGlow)"/><path d="M 251 154 C 238 159, 232 174, 238 187 C 244 200, 259 206, 273 200 C 277 198, 281 195, 283 191 C 273 195, 260 192, 253 182 C 246 172, 247 161, 251 154 Z" fill="#FFF7E2"/></g><rect x="1.25" y="1.25" width="509.5" height="509.5" rx="114.45" fill="none" stroke="url(#frameEdge)" stroke-width="2.5"/></svg>`;
}

/**
 * Wraps the 1024x1024 Dawn Mihrab Arch master artwork for each target icon mask/layout mode.
 * @param {number} size Output pixel size
 * @param {"square"|"full"|"maskable"|"background"|"foreground"} mode Layout/mask mode
 */
export function buildIconSvg(size, mode = "square") {
  const S = 512;
  if (mode === "background") {
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${S} ${S}"><defs><linearGradient id="bg" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#101E27"/><stop offset="60%" stop-color="#0F1C24"/><stop offset="100%" stop-color="#111B25"/></linearGradient></defs><rect width="${S}" height="${S}" fill="url(#bg)"/></svg>`;
  }

  const rx = mode === "square" ? S * 0.225 : 0;
  const scale = mode === "foreground" ? 0.72 : mode === "maskable" ? 0.88 : 1.0;
  const inner = S * scale;
  const pad = (S - inner) / 2;

  const defs = `<linearGradient id="bg" x1="0.5" y1="0" x2="0.5" y2="1"><stop offset="0%" stop-color="#101E27"/><stop offset="78%" stop-color="#0F1C24"/><stop offset="100%" stop-color="#111B25"/></linearGradient><linearGradient id="frameEdge" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#FFFFFF" stop-opacity="0.20"/><stop offset="50%" stop-color="#FFFFFF" stop-opacity="0.05"/><stop offset="100%" stop-color="#F5D398" stop-opacity="0.10"/></linearGradient><clipPath id="cardClip"><rect width="${S}" height="${S}" rx="${rx}"/></clipPath>`;
  const body = `<rect width="${S}" height="${S}" fill="url(#bg)"/><image href="${masterDataUrl}" x="${pad}" y="${pad}" width="${inner}" height="${inner}" preserveAspectRatio="xMidYMid slice"/>`;
  const wrapped = mode === "square"
    ? `<g clip-path="url(#cardClip)">${body}</g><rect x="1.25" y="1.25" width="${S - 2.5}" height="${S - 2.5}" rx="${rx - 0.75}" fill="none" stroke="url(#frameEdge)" stroke-width="2.5"/>`
    : body;

  return `<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 ${S} ${S}"><defs>${defs}</defs>${wrapped}</svg>`;
}

function buildIcoBuffer(entries) {
  const header = Buffer.alloc(6);
  header.writeUInt16LE(0, 0);
  header.writeUInt16LE(1, 2);
  header.writeUInt16LE(entries.length, 4);

  const dirEntries = [];
  let offset = 6 + entries.length * 16;
  for (const { size, png } of entries) {
    const dir = Buffer.alloc(16);
    dir.writeUInt8(size >= 256 ? 0 : size, 0);
    dir.writeUInt8(size >= 256 ? 0 : size, 1);
    dir.writeUInt8(0, 2);
    dir.writeUInt8(0, 3);
    dir.writeUInt16LE(1, 4);
    dir.writeUInt16LE(32, 6);
    dir.writeUInt32LE(png.length, 8);
    dir.writeUInt32LE(offset, 12);
    dirEntries.push(dir);
    offset += png.length;
  }
  return Buffer.concat([header, ...dirEntries, ...entries.map((e) => e.png)]);
}

function findBrowser() {
  const candidates = [
    process.env.CHROME_PATH,
    "C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe",
    "C:\\Program Files (x86)\\Google\\Chrome\\Application\\chrome.exe",
    "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe",
    "C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe",
    "/usr/bin/google-chrome",
    "/usr/bin/chromium",
    "/usr/bin/chromium-browser",
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
  ].filter(Boolean);
  return candidates.find((p) => existsSync(p));
}

async function createRenderer() {
  try {
    let pw;
    try { pw = require("playwright"); } catch { pw = require("/opt/node-tools/node_modules/playwright"); }
    const browser = await pw.chromium.launch();
    const page = await browser.newPage();
    return {
      async renderSvg(svgMarkup, size) {
        await page.setViewportSize({ width: size, height: size });
        await page.setContent(`<html><body style="margin:0;background:transparent">${svgMarkup}</body></html>`);
        return await page.locator("svg").screenshot({ omitBackground: true });
      },
      async close() { await browser.close(); },
    };
  } catch {
    const bin = findBrowser();
    if (!bin) throw new Error("No Playwright or local Chrome/Edge binary found to render SVG icons.");
    const proc = spawn(bin, [
      "--headless=new",
      "--disable-gpu",
      "--no-sandbox",
      "--remote-debugging-port=0",
      "about:blank",
    ], { stdio: ["ignore", "pipe", "pipe"] });

    const wsUrl = await new Promise((resolveUrl, rejectUrl) => {
      let buf = "";
      const onData = (d) => {
        buf += d.toString();
        const m = buf.match(/DevTools listening on (ws:\/\/[^\s]+)/);
        if (m) resolveUrl(m[1]);
      };
      proc.stderr.on("data", onData);
      proc.stdout.on("data", onData);
      proc.on("error", rejectUrl);
      setTimeout(() => rejectUrl(new Error("Timed out waiting for browser DevTools")), 15000);
    });

    const port = new URL(wsUrl).port;
    const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
    const pageTarget = targets.find((t) => t.type === "page");
    const ws = new WebSocket(pageTarget.webSocketDebuggerUrl);
    await new Promise((r) => ws.addEventListener("open", r));

    let id = 0;
    const pending = new Map();
    ws.addEventListener("message", (ev) => {
      const msg = JSON.parse(ev.data);
      if (msg.id && pending.has(msg.id)) {
        const { res, rej } = pending.get(msg.id);
        pending.delete(msg.id);
        if (msg.error) rej(new Error(msg.error.message));
        else res(msg.result);
      }
    });
    const send = (method, params = {}) => new Promise((res, rej) => {
      const mid = ++id;
      pending.set(mid, { res, rej });
      ws.send(JSON.stringify({ id: mid, method, params }));
    });

    await send("Page.enable");
    await send("Emulation.setDefaultBackgroundColorOverride", { color: { r: 0, g: 0, b: 0, a: 0 } });
    const { frameTree } = await send("Page.getFrameTree");
    const frameId = frameTree.frame.id;

    return {
      async renderSvg(svgMarkup, size) {
        await send("Emulation.setDeviceMetricsOverride", { width: size, height: size, deviceScaleFactor: 1, mobile: false });
        await send("Page.setDocumentContent", {
          frameId,
          html: `<html><body style="margin:0;overflow:hidden;background:transparent">${svgMarkup}</body></html>`,
        });
        await new Promise((r) => setTimeout(r, 60));
        const { data } = await send("Page.captureScreenshot", { format: "png", fromSurface: true, omitBackground: true });
        return Buffer.from(data, "base64");
      },
      async close() {
        ws.close();
        proc.kill();
      },
    };
  }
}

const renderer = await createRenderer();
try {
  async function writePng(file, size, mode) {
    const buf = await renderer.renderSvg(buildIconSvg(size, mode), size);
    writeFileSync(file, buf);
    return buf;
  }

  writeFileSync(resolve(root, "icons/favicon.svg"), buildFaviconSvg(64));
  await writePng(resolve(root, "icons/icon-192.png"), 192, "square");
  await writePng(resolve(root, "icons/icon-512.png"), 512, "square");
  await writePng(resolve(root, "icons/icon-maskable-512.png"), 512, "maskable");
  await writePng(resolve(root, "icons/apple-touch-icon.png"), 180, "full");

  for (const [name, f] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
    const adaptivePx = Math.round(108 * f);
    const legacyPx = Math.round(48 * f);
    await writePng(`${res}/mipmap-${name}/ic_launcher_background.png`, adaptivePx, "background");
    await writePng(`${res}/mipmap-${name}/ic_launcher_foreground.png`, adaptivePx, "foreground");
    await writePng(`${res}/mipmap-${name}/ic_launcher.png`, legacyPx, "square");
  }

  const icoSizes = [16, 24, 32, 48, 64, 128, 256];
  const icoEntries = [];
  for (const sz of icoSizes) {
    const png = await renderer.renderSvg(buildIconSvg(sz, "square"), sz);
    icoEntries.push({ size: sz, png });
  }
  const icoBuf = buildIcoBuffer(icoEntries);
  writeFileSync(resolve(root, "icons/app.ico"), icoBuf);
  writeFileSync(resolve(root, "flutter_app/windows/runner/resources/app_icon.ico"), icoBuf);

  console.log("All Dawn Mihrab Arch icons generated successfully.");
} finally {
  await renderer.close();
}
