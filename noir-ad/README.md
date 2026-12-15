# NOIR — AI Luxury Perfume Ad

A 22.5-second vertical (9:16) luxury perfume ad for **NOIR Eau de Parfum**, made with AI:
Claude wrote the Veo 3 prompts and the editing script, Google Veo 3 generated the clips,
FFmpeg does the edit, Kokoro TTS reads the voiceover, and the music is composed in Python.

**Finished video:** [`exports/noir_super_ad.mp4`](exports/noir_super_ad.mp4) (1080×1920, 30 fps, −14 LUFS)

## Folder layout

| Path | What it is |
|---|---|
| `build_noir_ad.sh` | Build script for macOS / Linux |
| `build_noir_ad.ps1` | Same build script for Windows (PowerShell) |
| `source-clips/` | The original Veo clips: `intro.mp4`, `shot1.mp4` … `shot4.mp4` |
| `placeholder-audio/` | Placeholder music (`music.flac`) and female voiceover (`vo1`, `vo2`, `vo3`, `vo_end`) |
| `placeholder-audio/alt-male-voice/` | Alternative deep British male voiceover (not used) |
| `tools/compose_music.py` | Regenerates the placeholder score |
| `tools/generate_voiceover.py` | Regenerates the voiceover (edit the lines inside first) |
| `exports/` | The finished ad |

## How to rebuild the ad

The script reads its inputs from the folder it sits in, so copy everything into one folder first:

```bash
mkdir -p build && cp build_noir_ad.sh source-clips/*.mp4 placeholder-audio/*.flac placeholder-audio/*.wav build/
```

```bash
cd build && ./build_noir_ad.sh
```

On Windows, copy the same files into one folder and run:

```bash
powershell -ExecutionPolicy Bypass -File .\build_noir_ad.ps1
```

Needs `ffmpeg` and `ffprobe` (`brew install ffmpeg`, `apt install ffmpeg` or `winget install Gyan.FFmpeg`).

### What the script does
1. Trims 0.3 s off the start and end of every clip (Veo ramp-up artifacts).
2. Joins the clips with 0.5 s cross-dissolves at 1080×1920, 30 fps.
3. Level-matches every clip to −20 LUFS, joins the audio with 0.5 s equal-power crossfades.
4. Applies one colour grade to everything: deeper blacks, +5% contrast, warm gold highlights, vignette, film grain.
5. Adds text: scent notes over the intro, a story line per shot, and the end card (logo, tagline, call to action).
6. Mixes the music bed and voiceover (if present): Veo audio drops to SFX level, music and SFX dip under the voice.
7. Holds the final frame 1.5 s, then normalizes the whole mix to −14 LUFS for mobile.

### Changing things
- **Text:** edit the `COPY (EDIT ME)` section at the top of the script. Any characters work; long text shrinks to fit.
- **Audio:** put `music.*`, `vo1.*`, `vo2.*`, `vo3.*`, `vo_end.*` next to the clips (wav/mp3/m4a/aac/flac/ogg). All optional.
- **Timing and levels:** `XF` (dissolve length), `END_HOLD`, `CLIP_LUFS`, `MUSIC_LUFS`, `VO_LUFS`, `SFX_DB` at the top of the script.
- **Font:** `FONT=/path/font.ttf ./build_noir_ad.sh` (macOS uses Didot by default) or `-Font "C:\path\font.ttf"` on Windows.

## Current copy (all placeholder)

| Where | Text |
|---|---|
| Scent notes (intro) | TOP NOTE · BERGAMOT — HEART NOTE · BLACK TEA LEAF — BASE NOTE · AMBER |
| Shot 1 / 2 / 3 | Born in darkness. / Awakened by gold. / Made for after midnight. |
| End card | NOIR · EAU DE PARFUM — *Wear the night.* — AVAILABLE NOW · NOIR-PARFUM.COM |
| Voiceover (female, af_bella) | "Born in darkness." / "Awakened by gold." / "Made for after midnight." / "Noir." … "Wear the night." |

## Open to-dos
- [ ] Replace the placeholder copy with the real scent notes, tagline and call to action (script + voiceover lines).
- [ ] Replace the placeholder music and voice with a licensed track and a professional voice artist.
- [ ] If NOIR is a concept brand, remove "AVAILABLE NOW" and the website, and call it a concept/spec ad.
- [ ] Optional: "text behind object" effect: big NOIR lettering behind the bottle, as a cover image and/or on the end card.
- [ ] Optional: a faster hook in the first second (the bottle first appears around 9 s).
- [ ] Optional: a human moment (spritz on wrist/neck) generated with Veo before the hero packshot.

---

## Veo 3 prompts (the four NOIR shots)

Edit plan: 4 shots of 2.5 s each. Generate each at full length and keep the best part.
Music is one continuous drone in D minor at 60 BPM across all shots.
Negative prompt for every shot: *no text distortion, no extra labels, no hands, no cartoon style, no warped glass*.

### Shot 1 — Macro Reveal

> Vertical 9:16 luxury perfume commercial, ultra-photorealistic, shot on a 35mm cinema lens with macro extension. Subject: A heavy obsidian-black rectangular glass perfume bottle with sharp beveled edges, a brushed-gold cylindrical cap, and minimal gold-foil typography reading "NOIR". The bottle stands on a wet black volcanic stone surface in a dark, moody studio.
>
> **Camera:** Extreme macro opening on the bottle's top beveled edge. Slow, steady dolly-back and tilt-down over the full duration, ending framed tight on the gold-foil "NOIR" lettering. Razor-thin depth of field (T1.4). The focal plane travels down the bevel like a blade of light. Foreground mist and the background fall into creamy black bokeh.
>
> **Lighting & particles:** The frame starts in near-total darkness. A single warm gold rim light rises slowly from behind camera-left and catches the sharp bevel first, one thin line of molten gold along the edge. The light spills into the glass and reveals depth inside the obsidian body. Fine atmospheric mist drifts left to right through the beam and glows gold where it crosses the light. Tiny water beads on the volcanic stone pick up pinpoint specular highlights. High-contrast reflections of the rim light slide across the glass as the camera moves. Deep crushed blacks, no fill light.
>
> **Audio:** Ambient: near-silent studio room tone with a faint low hum. Foley: a soft crystalline glass "ting" when the light first hits the bevel, then a delicate water-droplet drip on stone. Music: a deep sub-bass drone swells in from silence, with a single sustained cello note in D minor and a slow, intimate, expensive feel. No dialogue.

### Shot 2 — Slow-Motion Mist Action

> Vertical 9:16 luxury perfume commercial, ultra-photorealistic, 35mm cinema lens, high-frame-rate slow motion (1000 fps look). Subject: A heavy obsidian-black rectangular glass perfume bottle with sharp beveled edges, a brushed-gold cylindrical cap, and minimal gold-foil typography reading "NOIR". The bottle stands on a wet black volcanic stone surface in a dark, moody studio.
>
> **Camera:** Locked-off medium close-up at a low angle, level with the stone surface, plus a very slight push-in. Medium-shallow depth of field (T2.0). The bottle is tack-sharp. Mist plumes in the foreground and background stay soft and dimensional.
>
> **Lighting & particles:** A single drop of water falls from above and hits the wet volcanic stone beside the bottle in extreme slow motion. A crown splash rises and scatters tiny droplets that turn gold in the warm rim light. The impact pushes a ring of atmospheric mist outward. It rolls past the base of the bottle in slow, heavy curls lit gold from behind against pure black. Hard warm-gold backlight from camera-right separates the bottle's silhouette. High-contrast reflections of the splash and mist ripple across the black glass. The gold cap glints as droplets pass in front of it.
>
> **Audio:** Ambient: a hushed, airy studio atmosphere with soft wind-like mist movement. Foley: a deep, slowed-down water impact (a low "thoom" with reverb tail), then a fine shimmering scatter of droplets and a soft whoosh of rolling mist. Music: the same D-minor sub-bass drone continues. A low, breathy female vocal pad enters and a soft reverse-cymbal swell builds tension. No dialogue.

### Shot 3 — Orbital Detail Glide

> Vertical 9:16 luxury perfume commercial, ultra-photorealistic, 35mm cinema lens. Subject: A heavy obsidian-black rectangular glass perfume bottle with sharp beveled edges, a brushed-gold cylindrical cap, and minimal gold-foil typography reading "NOIR". The bottle stands on a wet black volcanic stone surface in a dark, moody studio.
>
> **Camera:** Smooth, motion-controlled 90-degree orbit clockwise around the bottle at cap height, with a gentle downward crane. Close-up framing favors the brushed-gold cap and the top bevels. Shallow depth of field (T1.8) with a pull-focus from the cap's brushed texture to the edge of the "NOIR" foil as the orbit finishes. Background parallax shows drifting mist layers sliding past.
>
> **Lighting & particles:** The fixed warm gold rim light stays in place while the camera orbits, so highlights sweep across each beveled facet one by one, like light passing over a cut gemstone. The brushed-metal grain on the cap catches long anisotropic streaks of gold light. The obsidian glass shifts from opaque black to a deep smoky translucence as the angle changes. Light atmospheric mist drifts slowly through frame, and fine suspended dust particles sparkle gold in the beam. Mirror-like reflections of the bottle sit on the wet volcanic stone below. High contrast, inky shadows.
>
> **Audio:** Ambient: low studio room tone and soft drifting air. Foley: a smooth, satisfying metallic "shhhk" texture timed to light sweeping across the brushed-gold cap, plus subtle glass resonance tones as each bevel catches light. Music: the D-minor drone thickens with a slow pulsing heartbeat-like bass at 60 BPM and soft analog synth shimmer, building toward resolution. No dialogue.

### Shot 4 — Hero Packshot

> Vertical 9:16 luxury perfume commercial, ultra-photorealistic, 35mm cinema lens. Subject: A heavy obsidian-black rectangular glass perfume bottle with sharp beveled edges, a brushed-gold cylindrical cap, and minimal gold-foil typography reading "NOIR". The bottle stands centered on a wet black volcanic stone surface in a dark, moody studio.
>
> **Camera:** Slow, decelerating push-in that settles into a perfectly still, symmetrical, front-facing hero frame. The bottle sits in the lower-middle third, with negative space above for end-card text. Deeper depth of field (T4.0): the whole bottle is crisp edge to edge, the stone surface falls off gently, and the background stays pure black.
>
> **Lighting & particles:** Dual warm gold rim lights from both sides draw a clean glowing outline around the bottle's silhouette. A soft top light gently lights the brushed-gold cap. The gold-foil "NOIR" typography catches a final slow glint that travels left to right across the letters. Atmospheric mist settles low and pools around the base, glowing faintly gold. A sharp, symmetrical reflection of the bottle sits on the wet volcanic stone. The mist slowly stills and the frame holds. Rich, high-contrast luxury product lighting with deep blacks.
>
> **Audio:** Ambient: the room tone fades to near silence. Foley: one clean, resonant crystal chime synced to the glint across "NOIR", then a soft final water drip. Music: the D-minor drone resolves to a warm sustained chord with a low cello and a soft piano note, with a long reverb tail fading to silence. No dialogue, no voiceover.

---

## Social media posts ("How I used AI to make this ad")

Before posting: turn on each platform's AI label (YouTube "altered or synthetic content", TikTok "AI-generated content", Instagram "AI info"). Pin a comment with the link on YouTube and TikTok.

### YouTube Shorts

**Title:** I Made a Luxury Perfume Ad with AI (No Camera, No Studio) 🤯 #shorts

Alternatives:
- How I Used AI to Make a $10,000-Looking Perfume Ad
- This Perfume Ad Is 100% AI. Here's How I Made It #shorts
- AI Made This Luxury Commercial in [X] Hours. Full Breakdown

**Description:**
```
No camera. No studio. No film crew. This entire luxury perfume ad was made with AI. 🖤

Here's exactly how I did it:

1️⃣ Concept & prompts: Claude wrote cinematic shot-by-shot prompts (camera moves, lighting, sound)
2️⃣ Video: Google Veo 3 generated every shot, including the sound effects
3️⃣ Edit: one FFmpeg script trims the clips, adds smooth dissolves, colour-grades everything to match, and animates the text
4️⃣ Voiceover: an open-source AI voice (Kokoro TTS)
5️⃣ Music: an original score composed in code, timed to every cut

The product: NOIR Eau de Parfum ([concept brand / available at link]).

💬 Comment "AI" and I'll share the prompts I used.

#AI #AIVideo #Veo3 #AIAds #ClaudeAI #AIMarketing #LuxuryPerfume #ContentCreation #Shorts
```

### Instagram Reels

**Cover text:** I MADE THIS AD WITH AI

**Caption:**
```
This luxury perfume ad was made 100% with AI. No camera, no studio, no crew. 🤯🖤

Here's the workflow 👇

🎬 Claude → wrote cinematic Veo 3 prompts
🎥 Google Veo 3 → generated every shot + sound effects
✂️ One FFmpeg script → edit, transitions, colour grade, text
🎙️ AI voiceover → open-source Kokoro TTS
🎵 Music → composed in code, timed to each cut

Would you have guessed it was AI? Tell me below 👇
Save this for your next product shoot 📌

.
.
#AIVideo #Veo3 #AIAds #AIMarketing #ClaudeAI #ProductVideo #LuxuryBranding #PerfumeAd #ContentCreator #AITools
```

### TikTok

**Caption:**
```
this perfume ad is 100% AI 🤯 no camera, no studio. made with Claude + Veo 3 + one editing script. comment "AI" for the prompts 🖤 #aivideo #veo3 #aiads #ai #fyp
```

On-screen hooks for the first second (test 2–3):
- "This perfume ad cost me $0 in filming" (only if true)
- "Wait till you see how this was made 👀"
- "Brands are paying thousands for this. I used AI."
- "Real ad or AI? 👇"

### Product-focused versions (no AI angle)

**YouTube title:** NOIR Eau de Parfum | Wear the Night 🖤 #shorts

**Instagram caption:**
```
Some scents are made for daylight. This one isn't. 🖤

NOIR Eau de Parfum. Born in darkness, awakened by gold.

Top: bergamot
Heart: black tea leaf
Base: amber

Wear the night.
Available now · link in bio ✨
```

**TikTok caption:**
```
the scent of after midnight 🖤 bergamot, black tea leaf & amber. NOIR Eau de Parfum, wear the night. #perfumetok #fragrancetok #luxuryperfume #NOIR #fyp
```
