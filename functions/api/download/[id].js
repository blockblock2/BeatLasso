// GET /api/download/FeelingsFade?name=jeonghyeon%20-%20Feelings%20Fade
// Streams the MP3 from ncs.io's free download link as a file download.
// Add &play=1 to stream it for the in-page player instead.
//
// ncs.io can answer "206 Partial Content" (only part of the file). For downloads,
// this keeps asking for the rest and sends the browser one complete file.

const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";

export async function onRequestGet({ request, params }) {
  const id = String(params.id || "");
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) return new Response("Bad song id", { status: 400 });

  const url = new URL(request.url);
  const play = url.searchParams.get("play") === "1";
  const name = (url.searchParams.get("name") || id).replace(/[\\/:*?"<>|\r\n]+/g, "-").slice(0, 120);
  const src = `https://ncs.io/api/download/${id}`;

  const get = (range) =>
    fetch(src, { headers: { "User-Agent": UA, Referer: "https://ncs.io/", Range: range }, redirect: "follow" });
  const bad = (r) => {
    const type = r.headers.get("Content-Type") || "";
    return !(r.status >= 200 && r.status < 300) || type.includes("html") || type.includes("json");
  };

  // Player: pass ranges straight through so the browser can seek.
  if (play) {
    const r = await get(request.headers.get("Range") || "bytes=0-");
    if (bad(r)) return new Response(`NCS didn't send an MP3 (error ${r.status}).`, { status: 502 });
    const out = new Headers({ "Content-Type": "audio/mpeg", "Accept-Ranges": "bytes", "Cache-Control": "public, max-age=86400" });
    for (const h of ["Content-Length", "Content-Range"]) if (r.headers.get(h)) out.set(h, r.headers.get(h));
    return new Response(r.body, { status: r.status, headers: out });
  }

  // Download: one complete file.
  const first = await get("bytes=0-");
  if (bad(first)) return new Response(`NCS didn't send an MP3 (error ${first.status}).`, { status: 502 });

  const total = first.status === 206 ? totalOf(first) : Number(first.headers.get("Content-Length")) || null;
  const out = new Headers({ "Content-Type": "audio/mpeg", "Cache-Control": "public, max-age=86400" });
  if (total) out.set("Content-Length", String(total));
  const file = name.toLowerCase().endsWith(".mp3") ? name : name + ".mp3";
  const ascii = file.replace(/[^\x20-\x7E]/g, "_").replace(/"/g, "'");
  out.set("Content-Disposition", `attachment; filename="${ascii}"; filename*=UTF-8''${encodeURIComponent(file)}`);

  if (first.status === 200 || !total) return new Response(first.body, { status: 200, headers: out });

  const { readable, writable } = new TransformStream();
  (async () => {
    const w = writable.getWriter();
    let got = 0, r = first;
    try {
      for (let i = 0; i < 200; i++) {
        const reader = r.body.getReader();
        const before = got;
        for (;;) {
          const { done, value } = await reader.read();
          if (done) break;
          got += value.byteLength;
          await w.write(value);
        }
        if (got >= total || got === before) break;
        r = await get(`bytes=${got}-`);
        if (bad(r) || r.status !== 206) break;
      }
      await w.close();
    } catch (e) {
      await w.abort(e);
    }
  })();
  return new Response(readable, { status: 200, headers: out });
}

function totalOf(r) {
  const m = /\/(\d+)\s*$/.exec(r.headers.get("Content-Range") || "");
  return m ? Number(m[1]) : null;
}
