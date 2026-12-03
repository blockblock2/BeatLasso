// GET /api/download/FeelingsFade?name=jeonghyeon%20-%20Feelings%20Fade
// Fetches the whole MP3 from ncs.io's free download link and sends it as one file.
// Add &play=1 to stream it for the in-page player instead.
//
// ncs.io can answer "206 Partial Content" (only part of the file), so this keeps
// asking for the rest until it has every byte, and only then answers. If it can't
// get the whole song it says why (as text) instead of sending a broken file.

const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";
const MAX = 40 * 1024 * 1024; // NCS songs are ~5–15 MB

export async function onRequestGet({ request, params }) {
  const id = String(params.id || "");
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) return text("Bad song id", 400);

  const url = new URL(request.url);
  const play = url.searchParams.get("play") === "1";
  const name = (url.searchParams.get("name") || id).replace(/[\\/:*?"<>|\r\n]+/g, "-").slice(0, 120);
  const src = `https://ncs.io/api/download/${id}`;
  const get = (range) =>
    fetch(src, { headers: { "User-Agent": UA, Referer: "https://ncs.io/", Range: range }, redirect: "follow" });

  try {
    // Player: pass ranges straight through so the browser can seek.
    if (play) {
      const r = await get(request.headers.get("Range") || "bytes=0-");
      const why = problem(r);
      if (why) return text(why, 502);
      const out = new Headers({ "Content-Type": "audio/mpeg", "Accept-Ranges": "bytes", "Cache-Control": "public, max-age=86400" });
      for (const h of ["Content-Length", "Content-Range"]) if (r.headers.get(h)) out.set(h, r.headers.get(h));
      return new Response(r.body, { status: r.status, headers: out });
    }

    // Download: collect every byte first.
    const parts = [];
    let got = 0, total = null;
    for (let i = 0; i < 300; i++) {
      const r = await get(`bytes=${got}-`);
      const why = problem(r);
      if (why) return text(why, 502);
      const buf = new Uint8Array(await r.arrayBuffer());

      if (r.status === 200) {            // whole file in one go
        parts.length = 0; parts.push(buf); got = buf.byteLength; total = got;
        break;
      }
      total = totalOf(r) ?? total;
      if (!buf.byteLength) break;
      parts.push(buf); got += buf.byteLength;
      if (got > MAX) return text("That song is too big to download here.", 502);
      if (!total || got >= total) break;
    }
    if (!got) return text("NCS sent an empty file. Try again.", 502);
    if (total && got < total) return text(`NCS only sent ${mb(got)} of ${mb(total)}. Try again.`, 502);

    const body = new Uint8Array(got);
    let at = 0;
    for (const p of parts) { body.set(p, at); at += p.byteLength; }

    const file = name.toLowerCase().endsWith(".mp3") ? name : name + ".mp3";
    const ascii = file.replace(/[^\x20-\x7E]/g, "_").replace(/"/g, "'");
    return new Response(body, {
      status: 200,
      headers: {
        "Content-Type": "audio/mpeg",
        "Content-Length": String(got),
        "Cache-Control": "public, max-age=86400",
        "Content-Disposition": `attachment; filename="${ascii}"; filename*=UTF-8''${encodeURIComponent(file)}`,
      },
    });
  } catch (e) {
    return text("Couldn't get the song from ncs.io: " + (e && e.message ? e.message : e), 502);
  }
}

function problem(r) {
  const type = r.headers.get("Content-Type") || "";
  if (r.status < 200 || r.status >= 300) return `NCS didn't send the song (error ${r.status}).`;
  if (type.includes("html") || type.includes("json")) return "NCS sent a web page instead of the song.";
  return null;
}
function totalOf(r) {
  const m = /\/(\d+)\s*$/.exec(r.headers.get("Content-Range") || "");
  return m ? Number(m[1]) : null;
}
const mb = (n) => (n / 1048576).toFixed(1) + " MB";
const text = (s, status) => new Response(s, { status, headers: { "Content-Type": "text/plain; charset=utf-8" } });
