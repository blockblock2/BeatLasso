# 🎵 BeatLasso

Download free [NCS (NoCopyrightSounds)](https://ncs.io) songs by name.

```bash
bananapeel install blockblock2/beatlasso
bananapeel run beatlasso
```

After installing, you can also open it like any Mac app: search **BeatLasso** with ⌘ Space (it's in `~/Applications`).

1. Type a song name (or artist + song) in the search bar.
2. Press **Enter**. If a song has exactly that name, it downloads straight to your **Downloads** folder as `Artist - Song.mp3`.
3. No exact match? Close matches are listed below — click ⬇︎ next to one.

**Or as a normal Mac disk image:**

```bash
bananapeel dmg blockblock2/beatlasso
```

That builds `BeatLasso-1.4.0.dmg` in your Downloads folder on your own Mac and opens it. Drag BeatLasso into Applications.

**For Scratch:** tick **Scratch size** before downloading. Scratch won't save any sound over 10 MB, and many NCS MP3s are bigger. Scratch size saves `Artist - Song (Scratch).wav` instead: a compressed WAV (the format Scratch 2 used, which Scratch 3 still opens), about 0.7 MB per minute. Upload it in Scratch's Sounds tab. Editing the sound inside Scratch makes it big again, so trim it before you upload.

You can also pass a name when starting it: `bananapeel run beatlasso Fade`.

## The website

Same thing in a browser: type a name, press Enter, the MP3 downloads. Results also get a ▶︎ preview button.

- `site/index.html` is the page.
- `functions/api/search.js` runs on Cloudflare and reads ncs.io search results (browsers can't, because of CORS). Downloads and previews come straight from ncs.io in your browser.

Deploy to Cloudflare Pages (https://beatlasso.pages.dev), from the repo folder so Wrangler picks up `functions/`:

```bash
wrangler pages deploy site --project-name beatlasso
```

## What you need

- **Mac** with Swift (comes with Xcode Command Line Tools: `xcode-select --install`). The first run takes ~30 seconds to build.

## Using the music

NCS songs are free to use in videos, but you have to credit them. Each song's ncs.io page (the 🧭 button) has the credit text to paste in your description.
