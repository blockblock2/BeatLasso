# 🎵 BeatLasso

Download free [NCS (NoCopyrightSounds)](https://ncs.io) songs by name.

```bash
bananapeel install blockblock2/beatlasso
bananapeel run beatlasso
```

1. Type a song name (or artist + song) in the search bar.
2. Press **Enter**. The best match downloads straight to your **Downloads** folder as an MP3.
3. Got the wrong one? The other results are listed below — click ⬇︎ next to any of them.

You can also pass a name when starting it: `bananapeel run beatlasso Fade`.

## The website

Same thing in a browser: type a name, press Enter, the MP3 downloads. Results also get a ▶︎ preview button.

- `site/index.html` is the page.
- `functions/api/search.js` and `functions/api/download/[id].js` run on Cloudflare and talk to ncs.io (browsers can't, because of CORS).

Deploy to Cloudflare Pages (run from the repo folder so Wrangler picks up `functions/`):

```bash
git clone https://github.com/blockblock2/beatlasso ~/sites/beatlasso && cd ~/sites/beatlasso && wrangler pages deploy site --project-name beatlasso
```

## What you need

- **Mac** with Swift (comes with Xcode Command Line Tools: `xcode-select --install`). The first run takes ~30 seconds to build.

## Using the music

NCS songs are free to use in videos, but you have to credit them. Each song's ncs.io page (the 🧭 button) has the credit text to paste in your description.
