#!/usr/bin/env bash
# =============================================================================
#  NOIR — Luxury Perfume Ad Builder (macOS / Linux)
#  Input : [intro.mp4] shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
#          intro.mp4 is optional; if present it plays first.
#  Output: noir_super_ad.mp4  (1080x1920, 30 fps, H.264 + AAC, loudness-normalized)
#  Usage : chmod +x build_noir_ad.sh && ./build_noir_ad.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

# ---------------------------- SETTINGS ---------------------------------------
TRIM=0.3          # seconds removed from the head AND tail of every clip
XF=0.5            # video cross-dissolve duration
AXF=$XF           # audio crossfade = same length as the picture dissolve
CLIP_LUFS=-20     # every clip is level-matched to this before joining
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

# Clip order: optional intro.mp4 first, then shot1..shot4
CLIPS=()
[[ -f intro.mp4 ]] && CLIPS+=("intro.mp4")
for i in 1 2 3 4; do [[ -f "shot$i.mp4" ]] || { echo "Missing shot$i.mp4"; exit 1; }; CLIPS+=("shot$i.mp4"); done
N=${#CLIPS[@]}
echo "Clips: ${CLIPS[*]}"

# ---------------------------- TIMING MATH ------------------------------------
dur() { ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$1"; }
calc() { awk "BEGIN{printf \"%.4f\", $1}"; }

D=(); L=()
for c in "${CLIPS[@]}"; do
  d=$(dur "$c"); D+=("$d")
  L+=("$(calc "$d - 2*$TRIM")")                 # trimmed length of each clip
done

# Measure each trimmed clip's loudness -> gain that brings it to CLIP_LUFS
lufs() { ffmpeg -hide_banner -nostdin -ss "$TRIM" -t "$2" -i "$1" -vn -af ebur128 -f null - 2>&1 \
         | awk '/Integrated loudness/{f=1} f&&/I:/{print $2; exit}'; }
G=()
for ((i=0; i<${#CLIPS[@]}; i++)); do
  m=$(lufs "${CLIPS[$i]}" "${L[$i]}")
  g=$(awk -v t="$CLIP_LUFS" -v m="$m" 'BEGIN{ if (m=="" || m=="-inf" || m<-60) g=0; else g=t-m;
                                              if (g>12) g=12; if (g<-12) g=-12; printf "%.2f", g }')
  G+=("$g"); echo "  ${CLIPS[$i]}: ${m} LUFS -> gain ${g} dB"
done

# Text fade: 0 -> 1 over 0.9 s with a smoothstep ease (no linear "pop")
ease() { echo "if(lt(t,$1),0,if(lt(t,$1+0.9),(3*pow((t-$1)/0.9,2)-2*pow((t-$1)/0.9,3)),1))"; }

# ---------------------------- FILTER GRAPH -----------------------------------
PREP="setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p"
APREP="asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo"
FILTER=""; INPUTS=()
for ((i=0; i<N; i++)); do
  INPUTS+=(-i "${CLIPS[$i]}")
  FILTER+="[$i:v]trim=start=$TRIM:end=$(calc "${D[$i]}-$TRIM"),$PREP[v$i];"$'\n'
  FILTER+="[$i:a]atrim=start=$TRIM:end=$(calc "${D[$i]}-$TRIM"),$APREP,volume=${G[$i]}dB,afade=t=in:d=0.8:curve=hsin[a$i];"$'\n'
done

# Chain the cross-dissolves (video) and equal-power crossfades (audio)
VPREV="v0"; APREV="a0"; OFF="${L[0]}"
for ((i=1; i<N; i++)); do
  OFF=$(calc "$OFF - $XF")
  FILTER+="[$VPREV][v$i]xfade=transition=fade:duration=$XF:offset=$OFF[x$i];"$'\n'
  FILTER+="[$APREV][a$i]acrossfade=d=$AXF:c1=qsin:c2=qsin[ax$i];"$'\n'
  VPREV="x$i"; APREV="ax$i"
  OFF=$(calc "$OFF + ${L[$i]}")
done
TOTAL="$OFF"                                      # final video length
CS=$(calc "$TOTAL - $CARD")                      # end-card start time
SUB_IN=$(calc "$CS + 0.35")                      # subtext trails the logo slightly
echo "Final duration: ${TOTAL}s | End-card from ${CS}s | Font: $FONT"

FILTER+="[$VPREV]curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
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
[$APREV]afade=t=in:d=0.15,
acompressor=threshold=-24dB:ratio=2.5:attack=15:release=300:knee=6:makeup=2,
loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,
apad,atrim=0:$TOTAL,afade=t=out:st=$(calc "$TOTAL-0.6"):d=0.6[aout]
"

ffmpeg -hide_banner -y \
  "${INPUTS[@]}" \
  -filter_complex "$FILTER" \
  -map "[vout]" -map "[aout]" \
  -c:v libx264 -preset slow -crf 20 -maxrate 16M -bufsize 32M -profile:v high -pix_fmt yuv420p \
  -r 30 -g 60 -movflags +faststart \
  -c:a aac -b:a 256k -ar 48000 \
  -t "$TOTAL" \
  "$OUT"

echo "Done -> $OUT (${TOTAL}s)"
