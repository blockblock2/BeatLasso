// GET /api/search?q=fade → { tracks: [{ id, title, artists }] }
// Reads ncs.io's own search page (browsers can't, because of CORS).

const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";

export async function onRequestGet({ request }) {
  const q = (new URL(request.url).searchParams.get("q") || "").trim().slice(0, 100);
  if (!q) return json({ error: "Type a song name." }, 400);

  const r = await fetch("https://ncs.io/music-search?q=" + encodeURIComponent(q), {
    headers: { "User-Agent": UA, Accept: "text/html" },
    cf: { cacheTtl: 600, cacheEverything: true },
  });
  if (!r.ok) return json({ error: `ncs.io answered with error ${r.status}. Try again in a minute.` }, 502);

  return json({ tracks: parse(await r.text()) }, 200, { "Cache-Control": "public, max-age=600" });
}

export function parse(html) {
  const dl = /href="(?:https?:\/\/(?:www\.)?ncs\.io)?\/api\/download\/([^"?#/]+)"/gi;
  const tracks = [];
  const seen = new Set();
  let start = 0, m;
  while ((m = dl.exec(html))) {
    const id = m[1];
    const chunk = html.slice(start, m.index); // HTML between the previous result and this one
    start = dl.lastIndex;
    if (seen.has(id.toLowerCase())) continue;
    seen.add(id.toLowerCase());

    let title = "";
    for (const t of chunk.matchAll(/<a\b[^>]*href="(?:https?:\/\/(?:www\.)?ncs\.io)?\/([A-Za-z0-9_-]+)"[^>]*>([\s\S]*?)<\/a>/gi)) {
      if (t[1].toLowerCase() !== id.toLowerCase()) continue;
      const text = clean(t[2]);
      if (text) title = text;
    }
    const artists = [];
    for (const a of chunk.matchAll(/<a\b[^>]*href="(?:https?:\/\/(?:www\.)?ncs\.io)?\/artist\/[^"]+"[^>]*>([\s\S]*?)<\/a>/gi)) {
      const n = clean(a[1]);
      if (n && !artists.includes(n)) artists.push(n);
    }
    tracks.push({ id, title: title || id.replace(/_/g, " "), artists: artists.join(", ") });
  }
  return tracks;
}

function clean(s) {
  return s
    .replace(/<[^>]+>/g, " ")
    .replace(/&amp;/g, "&").replace(/&quot;/g, '"').replace(/&#0?39;|&#x27;|&apos;/g, "'")
    .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&nbsp;/g, " ").replace(/&#x2F;/g, "/")
    .replace(/\s+/g, " ").trim();
}

function json(body, status = 200, headers = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8", ...headers },
  });
}
