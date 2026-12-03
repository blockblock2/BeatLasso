// GET /api/download/FeelingsFade?name=jeonghyeon%20-%20Feelings%20Fade
// Streams the MP3 from ncs.io's free download link as a file download.
// Add &play=1 to stream it for the in-page player instead.

const UA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";

export async function onRequestGet({ request, params }) {
  const id = String(params.id || "");
  if (!/^[A-Za-z0-9_-]{1,80}$/.test(id)) return new Response("Bad song id", { status: 400 });

  const url = new URL(request.url);
  const play = url.searchParams.get("play") === "1";
  const name = (url.searchParams.get("name") || id).replace(/[\\/:*?"<>|\r\n]+/g, "-").slice(0, 120);

  const headers = { "User-Agent": UA, Referer: "https://ncs.io/" };
  const range = request.headers.get("Range");
  if (range && play) headers.Range = range; // lets the player seek

  const r = await fetch(`https://ncs.io/api/download/${id}`, { headers, redirect: "follow" });
  const type = r.headers.get("Content-Type") || "";
  if (!r.ok || type.includes("html") || type.includes("json")) {
    return new Response(`NCS didn't send an MP3 (error ${r.status}).`, { status: 502 });
  }

  const out = new Headers({
    "Content-Type": "audio/mpeg",
    "Cache-Control": "public, max-age=86400",
    "Accept-Ranges": "bytes",
  });
  for (const h of ["Content-Length", "Content-Range"]) if (r.headers.get(h)) out.set(h, r.headers.get(h));
  if (!play) {
    const file = name.toLowerCase().endsWith(".mp3") ? name : name + ".mp3";
    const ascii = file.replace(/[^\x20-\x7E]/g, "_").replace(/"/g, "'");
    out.set("Content-Disposition", `attachment; filename="${ascii}"; filename*=UTF-8''${encodeURIComponent(file)}`);
  }
  return new Response(r.body, { status: r.status, headers: out });
}
