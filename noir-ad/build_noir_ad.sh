#!/usr/bin/env bash
# =============================================================================
#  NOIR — Luxury Perfume Ad Builder (macOS / Linux)
#  Input : [intro.mp4] shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
#          intro.mp4 is optional; if present it plays first (with the scent notes over it).
#  Audio : optional, picked up automatically if present (.wav .mp3 .m4a .aac .flac .ogg):
#          music.*   one music bed under the whole ad (looped if short); Veo audio drops to SFX level
#          vo1.* vo2.* vo3.*   voiceover lines, each starts with story line 1/2/3
#          vo_end.*            voiceover for the end card ("NOIR. Wear the night.")
#          The music and Veo sound automatically dip under the voice.
#  Output: noir_super_ad.mp4  (1080x1920, 30 fps, H.264 + AAC, loudness-normalized)
#  Usage : chmod +x build_noir_ad.sh && ./build_noir_ad.sh
# =============================================================================
set -euo pipefail
cd "$(dirname "$0")"

# ============================ COPY (EDIT ME) =================================
# Everything below is PLACEHOLDER copy. Replace it with your real brand text.
# Any characters are fine (commas, colons, apostrophes, %). Keep lines short:
# about 24 characters for story lines, 36 for the call to action.

# Scent notes: shown one at a time over intro.mp4 (skipped if there is no intro)
NOTE1_LABEL="TOP NOTE";    NOTE1="BERGAMOT"
NOTE2_LABEL="HEART NOTE";  NOTE2="BLACK TEA LEAF"
NOTE3_LABEL="BASE NOTE";   NOTE3="AMBER"

# Story: one line over each of shot1, shot2, shot3 (leave "" to skip a line)
LINE1="Born in darkness."
LINE2="Awakened by gold."
LINE3="Made for after midnight."

# End card over shot4
BRAND="NOIR"
SUBTITLE="EAU DE PARFUM"
TAGLINE="Wear the night."
CTA="AVAILABLE NOW  ·  NOIR-PARFUM.COM"
# =============================================================================

# ---------------------------- SETTINGS ---------------------------------------
TRIM=0.3          # seconds removed from the head AND tail of every clip
XF=0.5            # video cross-dissolve duration
AXF=$XF           # audio crossfade = same length as the picture dissolve
CLIP_LUFS=-20     # every clip is level-matched to this before joining
END_HOLD=1.5      # seconds the final frame holds so the end card can be read
TXT_FADE=0.6      # fade in/out time for every text element
OUT="noir_super_ad.mp4"
# Audio mix (only used when music.* / vo*.* are present)
MUSIC_LUFS=-21    # music bed level (before the final -14 LUFS master)
VO_LUFS=-16       # voiceover level: the loudest, clearest element
SFX_DB=-7         # how far the Veo clip audio drops when a music bed is present

# Serif font (first one found wins). Override: FONT=/path/x.ttf ./build_noir_ad.sh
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
CLIPS=(); HAS_INTRO=0
[[ -f intro.mp4 ]] && { CLIPS+=("intro.mp4"); HAS_INTRO=1; }
for i in 1 2 3 4; do [[ -f "shot$i.mp4" ]] || { echo "Missing shot$i.mp4"; exit 1; }; CLIPS+=("shot$i.mp4"); done
N=${#CLIPS[@]}
echo "Clips: ${CLIPS[*]}"

# Optional audio files
find_audio() { local e; for e in wav mp3 m4a aac flac ogg; do [[ -f "$1.$e" ]] && { echo "$1.$e"; return; }; done; echo ""; }
MUSIC=$(find_audio music)
VO_FILES=("$(find_audio vo1)" "$(find_audio vo2)" "$(find_audio vo3)" "$(find_audio vo_end)")
echo "Music: ${MUSIC:-none} | Voiceover: $(printf '%s ' "${VO_FILES[@]}" | xargs echo)"

# ---------------------------- TIMING MATH ------------------------------------
dur() { ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "$1"; }
calc() { awk "BEGIN{printf \"%.4f\", $1}"; }

D=(); L=()
for c in "${CLIPS[@]}"; do
  d=$(dur "$c"); D+=("$d")
  L+=("$(calc "$d - 2*$TRIM")")                 # trimmed length of each clip
done

# Where each clip starts (S) and ends (E) on the final timeline
S=(0); E=("${L[0]}")
for ((i=1; i<N; i++)); do
  S+=("$(calc "${E[$((i-1))]} - $XF")")
  E+=("$(calc "${S[$i]} + ${L[$i]}")")
done
CUT_END="${E[$((N-1))]}"                         # end of the last clip
TOTAL=$(calc "$CUT_END + $END_HOLD")             # + held final frame

# Measure each trimmed clip's loudness -> gain that brings it to CLIP_LUFS
lufs() { ffmpeg -hide_banner -nostdin -ss "$3" -t "$2" -i "$1" -vn -af ebur128 -f null - 2>&1 \
         | awk '/Integrated loudness/{f=1} f&&/I:/{print $2; exit}'; }
gain_to() {  # gain_to TARGET MEASURED [MAX] -> dB gain, clamped
  awk -v t="$1" -v m="$2" -v x="${3:-12}" 'BEGIN{ if (m=="" || m=="-inf" || m<-70) g=0; else g=t-m;
                                              if (g>x) g=x; if (g<-x) g=-x; printf "%.2f", g }'; }
G=()
for ((i=0; i<N; i++)); do
  m=$(lufs "${CLIPS[$i]}" "${L[$i]}" "$TRIM"); g=$(gain_to "$CLIP_LUFS" "$m")
  G+=("$g"); echo "  ${CLIPS[$i]}: ${m} LUFS -> gain ${g} dB"
done

# ---------------------------- TEXT HELPERS -----------------------------------
TXT_DIR=$(mktemp -d); trap 'rm -rf "$TXT_DIR"' EXIT
TXT_N=0
track() { echo "$1" | sed 's/./& /g; s/ *$//'; }   # "NOIR" -> "N O I R" (letter-spacing)

# smoothstep ease of x (0..1)
ss() { echo "(3*pow($1,2)-2*pow($1,3))"; }
# alpha: fade in at $1, fade out ending at $2 (pass "hold" as $2 to never fade out)
win() {
  local a=$1 b=$2 F=$TXT_FADE
  if [[ "$b" == "hold" ]]; then
    echo "if(lt(t,$a),0,if(lt(t,$a+$F),$(ss "(t-$a)/$F"),1))"
  else
    echo "if(lt(t,$a),0,if(lt(t,$a+$F),$(ss "(t-$a)/$F"),if(lt(t,$b-$F),1,if(lt(t,$b),$(ss "($b-t)/$F"),0))))"
  fi
}
# text TEXT MAXSIZE COLOR Y START END [FIT]  -> one drawtext filter (with trailing comma)
# FIT shrinks long text so it stays inside the frame: size = min(MAXSIZE, FIT / characters)
VTEXT=""
text() {
  local t=$1 size=$2 color=$3 y=$4 a=$5 b=$6 fit=${7:-1650} en n
  [[ -z "$t" ]] && return 0
  n=${#t}; (( n > 0 && fit / n < size )) && size=$(( fit / n ))
  TXT_N=$((TXT_N+1)); printf '%s' "$t" > "$TXT_DIR/t$TXT_N.txt"
  if [[ "$b" == "hold" ]]; then en="gte(t,$a)"; else en="between(t,$a,$b)"; fi
  VTEXT+="drawtext=fontfile='$FONT':textfile='$TXT_DIR/t$TXT_N.txt':expansion=none:
  fontsize=$size:fontcolor=$color:x=(w-text_w)/2:y=$y:
  shadowcolor=black@0.7:shadowx=0:shadowy=3:enable='$en':alpha='$(win "$a" "$b")',
"
}

GOLD=0xE8C97A; IVORY=0xF4EFE6
# 1) Scent notes over the intro: three evenly spaced beats before the first dissolve
if (( HAS_INTRO )); then
  span=$(calc "${E[0]} - $XF - 0.6")             # usable intro time
  beat=$(calc "$span / 3")
  for k in 1 2 3; do
    a=$(calc "0.6 + ($k-1)*$beat"); b=$(calc "$a + $beat - 0.25")
    lab="NOTE${k}_LABEL"; val="NOTE$k"
    text "$(track "${!lab}")" 30 "$IVORY@0.85" "h*0.78"     "$a" "$b" 1480
    text "$(track "${!val}")" 62 "$GOLD"       "h*0.78+52"  "$(calc "$a+0.15")" "$b" 1480
  done
fi
TXT_START=()
# 2) Story lines over shot1..shot3 (after the dissolve in, gone before the dissolve out)
for k in 1 2 3; do
  i=$((HAS_INTRO + k - 1)); val="LINE$k"
  a=$(calc "${S[$i]} + $XF + 0.15"); b=$(calc "${E[$i]} - $XF + 0.1")
  TXT_START+=("$a")
  text "${!val}" 62 "$IVORY" "h*0.80" "$a" "$b"
done
# 3) End card over shot4: logo top, tagline + call to action bottom, staggered
CS=$(calc "${S[$((N-1))]} + $XF + 0.1")
text "$BRAND"                 190 "$GOLD"         "h*0.10"      "$CS"                  hold 1500
text "$(track "$SUBTITLE")"    40 "$IVORY"        "h*0.10+205"  "$(calc "$CS+0.3")"    hold 1480
text "$TAGLINE"                64 "$IVORY"        "h*0.80"      "$(calc "$CS+0.7")"    hold
text "$CTA"                    38 "$GOLD"         "h*0.80+100"  "$(calc "$CS+1.0")"    hold 1430

echo "Final duration: ${TOTAL}s (cut ${CUT_END}s + ${END_HOLD}s hold) | End-card from ${CS}s | Font: $FONT"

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
VPREV="v0"; APREV="a0"
for ((i=1; i<N; i++)); do
  FILTER+="[$VPREV][v$i]xfade=transition=fade:duration=$XF:offset=${S[$i]}[x$i];"$'\n'
  FILTER+="[$APREV][a$i]acrossfade=d=$AXF:c1=qsin:c2=qsin[ax$i];"$'\n'
  VPREV="x$i"; APREV="ax$i"
done

# Hold the last frame BEFORE the grade, so film grain keeps moving during the hold
FILTER+="[$VPREV]tpad=stop_mode=clone:stop_duration=$(calc "$END_HOLD+0.2"),
curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
eq=contrast=1.05:saturation=1.03,
colorbalance=rs=-0.02:bs=0.03:rh=0.06:gh=0.025:bh=-0.06,
vignette=angle=PI/5,
noise=c0s=7:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,
${VTEXT}format=yuv420p[vout];
"

# ---------------------------- AUDIO MIX --------------------------------------
NEXT_IN=$N
MIX_IN=()
SFX_GAIN=0; [[ -n "$MUSIC" ]] && SFX_GAIN=$SFX_DB
FILTER+="[$APREV]afade=t=in:d=0.15,volume=${SFX_GAIN}dB,afade=t=out:st=$(calc "$CUT_END-1.0"):d=1.0,apad,atrim=0:$TOTAL[sfx];"$'\n'

# Voiceover: each line starts when its text appears
VO_AT=()
for k in 0 1 2; do VO_AT+=("$(calc "${TXT_START[$k]:-0} + 0.1")"); done
VO_AT+=("$(calc "$CS + 0.1")")
VO_LABELS=""; NVO=0
for k in 0 1 2 3; do
  f="${VO_FILES[$k]}"; [[ -z "$f" ]] && continue
  vd=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$f")
  m=$(lufs "$f" "$vd" 0); g=$(gain_to "$VO_LUFS" "$m" 24)
  at="${VO_AT[$k]}"; ms=$(awk -v a="$at" 'BEGIN{printf "%d", a*1000}')
  echo "  $f: ${vd}s at ${at}s, ${m} LUFS -> gain ${g} dB"
  # warn if this line would run into the next one
  for ((j=k+1; j<4; j++)); do
    [[ -n "${VO_FILES[$j]}" ]] && { awk -v a="$at" -v d="$vd" -v b="${VO_AT[$j]}" 'BEGIN{exit !(a+d > b)}' \
      && echo "  WARNING: $f (${vd}s) overlaps ${VO_FILES[$j]}; shorten it or speed it up."; break; }
  done
  INPUTS+=(-i "$f")
  FILTER+="[$NEXT_IN:a]aresample=48000,aformat=channel_layouts=stereo,highpass=f=80,
acompressor=threshold=-22dB:ratio=3:attack=5:release=150:makeup=1.5,volume=${g}dB,
aecho=0.8:0.75:45|95:0.16|0.08,adelay=$ms:all=1[vo$k];"$'\n'
  VO_LABELS+="[vo$k]"; NVO=$((NVO+1)); NEXT_IN=$((NEXT_IN+1))
done

if [[ -n "$MUSIC" ]]; then
  md=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MUSIC")
  m=$(lufs "$MUSIC" "$(awk -v a="$md" -v b="$TOTAL" 'BEGIN{print (a<b)?a:b}')" 0); g=$(gain_to "$MUSIC_LUFS" "$m" 24)
  echo "  $MUSIC: ${m} LUFS -> gain ${g} dB"
  INPUTS+=(-stream_loop -1 -i "$MUSIC")
  FILTER+="[$NEXT_IN:a]atrim=0:$TOTAL,asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo,
volume=${g}dB,afade=t=in:d=0.4[mus];"$'\n'
  NEXT_IN=$((NEXT_IN+1))
fi

if (( NVO > 0 )); then
  if (( NVO == 1 )); then FILTER+="${VO_LABELS}apad,atrim=0:$TOTAL[vo];"$'\n'
  else FILTER+="${VO_LABELS}amix=inputs=$NVO:normalize=0:duration=longest,apad,atrim=0:$TOTAL[vo];"$'\n'; fi
  # duck the Veo sound and the music under the voice
  FILTER+="[vo]asplit=3[vom][sc1][sc2];
[sfx][sc1]sidechaincompress=threshold=0.02:ratio=4:attack=30:release=450[sfxd];"$'\n'
  MIX_IN+=("[sfxd]" "[vom]")
  if [[ -n "$MUSIC" ]]; then
    FILTER+="[mus][sc2]sidechaincompress=threshold=0.02:ratio=5:attack=30:release=600[musd];"$'\n'
    MIX_IN+=("[musd]")
  else FILTER+="[sc2]anullsink;"$'\n'; fi
else
  MIX_IN+=("[sfx]"); [[ -n "$MUSIC" ]] && MIX_IN+=("[mus]")
fi

if (( ${#MIX_IN[@]} > 1 )); then
  FILTER+="$(printf '%s' "${MIX_IN[@]}")amix=inputs=${#MIX_IN[@]}:normalize=0:duration=longest[mix];"$'\n'
else FILTER+="${MIX_IN[0]}anull[mix];"$'\n'; fi
FILTER+="[mix]acompressor=threshold=-24dB:ratio=2.5:attack=15:release=300:knee=6:makeup=2,
loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,
afade=t=out:st=$(calc "$TOTAL-1.2"):d=1.2,apad,atrim=0:$TOTAL[aout]"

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
