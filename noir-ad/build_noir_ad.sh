#!/usr/bin/env bash
# =============================================================================
#  NOIR — Luxury Perfume Ad Builder (macOS / Linux)
#  Input : shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
#  Output: noir_super_ad.mp4  (1080x1920, 30 fps, H.264 + AAC, loudness-normalized)
#  Usage : chmod +x build_noir_ad.sh && ./build_noir_ad.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

# ---------------------------- SETTINGS ---------------------------------------
TRIM=0.3          # seconds removed from the head AND tail of every clip
XF=0.2            # video fade-through-black duration
AXF=0.25          # audio crossfade duration
CARD=2.0          # end-card length (last N seconds of the ad)
OUT="noir_super_ad.mp4"

# Serif font for the end-card (first one found wins). Override: FONT=/path/x.ttf ./build_noir_ad.sh
if [[ -z "${FONT:-}" ]]; then
  for f in \
    "/System/Library/Fonts/Supplemental/Didot.ttc" \
    "/System/Library/Fonts/Supplemental/Bodoni 72.ttc" \
    "/Library/Fonts/Georgia.ttf" \
    "/System/Library/Fonts/Supplemental/Georgia.ttf" \
    "/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf" \
    "/usr/share/fonts/truetype/liberation/LiberationSerif-Regular.ttf" \
    "/usr/share/fonts/TTF/DejaVuSerif.ttf"; do
    [[ -f "$f" ]] && FONT="$f" && break
  done
fi
[[ -z "${FONT:-}" ]] && { echo "No serif font found. Run with FONT=/path/to/font.ttf"; exit 1; }

command -v ffmpeg >/dev/null  || { echo "ffmpeg not found (brew install ffmpeg / apt install ffmpeg)"; exit 1; }
command -v ffprobe >/dev/null || { echo "ffprobe not found"; exit 1; }
for i in 1 2 3 4; do [[ -f "shot$i.mp4" ]] || { echo "Missing shot$i.mp4"; exit 1; }; done

# ---------------------------- TIMING MATH ------------------------------------
dur() { ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$1"; }
calc() { awk "BEGIN{printf \"%.4f\", $1}"; }

D=(); L=()
for i in 1 2 3 4; do
  d=$(dur "shot$i.mp4"); D+=("$d")
  L+=("$(calc "$d - 2*$TRIM")")                 # trimmed length of each clip
done
O1=$(calc "${L[0]} - $XF")                       # xfade offsets (cumulative)
O2=$(calc "$O1 + ${L[1]} - $XF")
O3=$(calc "$O2 + ${L[2]} - $XF")
TOTAL=$(calc "$O3 + ${L[3]}")                    # final video length
CS=$(calc "$TOTAL - $CARD")                      # end-card start time
SUB_IN=$(calc "$CS + 0.35")                      # subtext trails the logo slightly

echo "Clip lengths after trim: ${L[*]}"
echo "Final duration: ${TOTAL}s | End-card from ${CS}s | Font: $FONT"

# Text fade: 0 -> 1 over 0.9 s with a smoothstep ease (no linear "pop")
ease() { echo "if(lt(t,$1),0,if(lt(t,$1+0.9),(3*pow((t-$1)/0.9,2)-2*pow((t-$1)/0.9,3)),1))"; }

# ---------------------------- FILTER GRAPH -----------------------------------
FILTER="
[0:v]trim=start=$TRIM:end=$(calc "${D[0]}-$TRIM"),setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p[v0];
[1:v]trim=start=$TRIM:end=$(calc "${D[1]}-$TRIM"),setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p[v1];
[2:v]trim=start=$TRIM:end=$(calc "${D[2]}-$TRIM"),setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p[v2];
[3:v]trim=start=$TRIM:end=$(calc "${D[3]}-$TRIM"),setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p[v3];

[v0][v1]xfade=transition=fadeblack:duration=$XF:offset=$O1[x1];
[x1][v2]xfade=transition=fadeblack:duration=$XF:offset=$O2[x2];
[x2][v3]xfade=transition=fadeblack:duration=$XF:offset=$O3[x3];

[x3]curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
eq=contrast=1.05:saturation=1.03,
colorbalance=rs=-0.02:bs=0.03:rh=0.06:gh=0.025:bh=-0.06,
vignette=angle=PI/5,
noise=c0s=7:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,
drawtext=fontfile='$FONT':text='NOIR':fontsize=190:fontcolor=0xE8C97A:
  x=(w-text_w)/2:y=h*0.10:
  shadowcolor=black@0.6:shadowx=0:shadowy=4:
  alpha='$(ease "$CS")',
drawtext=fontfile='$FONT':text='E A U    D E    P A R F U M':fontsize=40:fontcolor=0xF4EFE6:
  x=(w-text_w)/2:y=h*0.10+205:
  shadowcolor=black@0.6:shadowx=0:shadowy=2:
  alpha='$(ease "$SUB_IN")',
tpad=stop_mode=clone:stop_duration=0.2,format=yuv420p[vout];

[0:a]atrim=start=$TRIM:end=$(calc "${D[0]}-$TRIM"),asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo[a0];
[1:a]atrim=start=$TRIM:end=$(calc "${D[1]}-$TRIM"),asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo[a1];
[2:a]atrim=start=$TRIM:end=$(calc "${D[2]}-$TRIM"),asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo[a2];
[3:a]atrim=start=$TRIM:end=$(calc "${D[3]}-$TRIM"),asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo[a3];

[a0][a1]acrossfade=d=$AXF:c1=tri:c2=tri[ax1];
[ax1][a2]acrossfade=d=$AXF:c1=tri:c2=tri[ax2];
[ax2][a3]acrossfade=d=$AXF:c1=tri:c2=tri[ax3];
[ax3]loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,
apad,atrim=0:$TOTAL,afade=t=out:st=$(calc "$TOTAL-0.6"):d=0.6[aout]
"

ffmpeg -hide_banner -y \
  -i shot1.mp4 -i shot2.mp4 -i shot3.mp4 -i shot4.mp4 \
  -filter_complex "$FILTER" \
  -map "[vout]" -map "[aout]" \
  -c:v libx264 -preset slow -crf 20 -maxrate 16M -bufsize 32M -profile:v high -pix_fmt yuv420p \
  -r 30 -g 60 -movflags +faststart \
  -c:a aac -b:a 256k -ar 48000 \
  -t "$TOTAL" \
  "$OUT"

echo "Done -> $OUT (${TOTAL}s)"
