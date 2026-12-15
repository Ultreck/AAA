# =============================================================================
#  NOIR - Luxury Perfume Ad Builder (Windows PowerShell 5+ / PowerShell 7)
#  Input : [intro.mp4] shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
#          intro.mp4 is optional; if present it plays first (with the scent notes over it).
#  Audio : optional, picked up automatically if present (.wav .mp3 .m4a .aac .flac .ogg):
#          music.*   one music bed under the whole ad (looped if short); Veo audio drops to SFX level
#          vo1.* vo2.* vo3.*   voiceover lines, each starts with story line 1/2/3
#          vo_end.*            voiceover for the end card ("NOIR. Wear the night.")
#          The music and Veo sound automatically dip under the voice.
#  Output: noir_super_ad.mp4  (1080x1920, 30 fps, H.264 + AAC, loudness-normalized)
#  Usage : powershell -ExecutionPolicy Bypass -File .\build_noir_ad.ps1
#          (optional)  -Font "C:\Windows\Fonts\BOD_R.TTF"
#  Needs : ffmpeg + ffprobe on PATH  (winget install Gyan.FFmpeg)
# =============================================================================
param([string]$Font = "")
$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot
$inv = [System.Globalization.CultureInfo]::InvariantCulture   # always "." decimals

# ============================ COPY (EDIT ME) =================================
# Everything below is PLACEHOLDER copy. Replace it with your real brand text.
# Any characters are fine (commas, colons, apostrophes, %). Keep lines short:
# about 24 characters for story lines, 36 for the call to action.

# Scent notes: shown one at a time over intro.mp4 (skipped if there is no intro)
$NOTES = @(
  @("TOP NOTE",   "BERGAMOT"),
  @("HEART NOTE", "BLACK TEA LEAF"),
  @("BASE NOTE",  "AMBER")
)
# Story: one line over each of shot1, shot2, shot3 (use "" to skip a line)
$LINES = @("Born in darkness.", "Awakened by gold.", "Made for after midnight.")

# End card over shot4
$BRAND    = "NOIR"
$SUBTITLE = "EAU DE PARFUM"
$TAGLINE  = "Wear the night."
$CTA      = "AVAILABLE NOW  " + [char]0x00B7 + "  NOIR-PARFUM.COM"
# =============================================================================

# ---------------------------- SETTINGS ---------------------------------------
$TRIM      = 0.3   # seconds removed from the head AND tail of every clip
$XF        = 0.5   # video cross-dissolve duration
$AXF       = $XF   # audio crossfade = same length as the picture dissolve
$CLIP_LUFS = -20   # every clip is level-matched to this before joining
$END_HOLD  = 1.5   # seconds the final frame holds so the end card can be read
$TXT_FADE  = 0.6   # fade in/out time for every text element
$OUT       = "noir_super_ad.mp4"
# Audio mix (only used when music.* / vo*.* are present)
$MUSIC_LUFS = -21  # music bed level (before the final -14 LUFS master)
$VO_LUFS    = -16  # voiceover level: the loudest, clearest element
$SFX_DB     = -7   # how far the Veo clip audio drops when a music bed is present

if (-not $Font) {
  foreach ($f in @("C:\Windows\Fonts\BOD_R.TTF", "C:\Windows\Fonts\georgia.ttf",
                   "C:\Windows\Fonts\times.ttf")) {
    if (Test-Path $f) { $Font = $f; break }
  }
}
if (-not $Font -or -not (Test-Path $Font)) { throw "No serif font found. Pass -Font C:\path\to\font.ttf" }
# drawtext paths need forward slashes and an escaped drive colon:  C\:/Windows/Fonts/x.ttf
function FfPath([string]$p) { ($p -replace '\\', '/') -replace '^([A-Za-z]):', '$1\:' }
$FontEsc = FfPath $Font

foreach ($c in "ffmpeg", "ffprobe") { if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "$c not found on PATH" } }

# Clip order: optional intro.mp4 first, then shot1..shot4
$CLIPS = @(); $HAS_INTRO = 0
if (Test-Path "intro.mp4") { $CLIPS += "intro.mp4"; $HAS_INTRO = 1 }
foreach ($i in 1..4) { if (-not (Test-Path "shot$i.mp4")) { throw "Missing shot$i.mp4" }; $CLIPS += "shot$i.mp4" }
$NC = $CLIPS.Count
Write-Host "Clips: $($CLIPS -join ' ')"

# Optional audio files
function FindAudio([string]$name) {
  foreach ($ext in "wav", "mp3", "m4a", "aac", "flac", "ogg") { if (Test-Path "$name.$ext") { return "$name.$ext" } }
  return ""
}
$MUSIC = FindAudio "music"
$VO_FILES = @((FindAudio "vo1"), (FindAudio "vo2"), (FindAudio "vo3"), (FindAudio "vo_end"))
Write-Host "Music: $(if ($MUSIC) { $MUSIC } else { 'none' }) | Voiceover: $(($VO_FILES | Where-Object { $_ }) -join ' ')"

function N([double]$x) { $x.ToString("0.0000", $inv) }

# ---------------------------- TIMING MATH ------------------------------------
# NOTE: PowerShell variable names are case-insensitive, so loop vars must not reuse $D/$L/$S/$E.
$D = @(); $L = @()
foreach ($clip in $CLIPS) {
  $clipDur = [double]::Parse((& ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 $clip).Trim(), $inv)
  $D += $clipDur; $L += ($clipDur - 2 * $TRIM)
}
# Where each clip starts (S) and ends (E) on the final timeline
$S = @(0.0); $E = @($L[0])
for ($i = 1; $i -lt $NC; $i++) { $S += ($E[$i-1] - $XF); $E += ($S[$i] + $L[$i]) }
$CUT_END = $E[$NC-1]
$TOTAL = $CUT_END + $END_HOLD

# Loudness of a file section, and the clamped gain that brings it to a target
function Lufs([string]$file, [double]$from, [double]$len) {
  $log = (& ffmpeg -hide_banner -nostdin -ss (N $from) -t (N $len) -i $file -vn -af ebur128 -f null - 2>&1) -join "`n"
  if ($log -match 'Integrated loudness:\s*\n\s*I:\s*(-?[0-9.]+)') { return [double]::Parse($Matches[1], $inv) }
  return [double]::NaN
}
function GainTo([double]$target, [double]$measured, [double]$limit = 12.0) {
  if ([double]::IsNaN($measured) -or $measured -lt -70) { return 0.0 }
  [Math]::Max(-$limit, [Math]::Min($limit, $target - $measured))
}
function Db([double]$x) { $x.ToString('0.00', $inv) }
function FileDur([string]$file) { [double]::Parse((& ffprobe -v error -show_entries format=duration -of csv=p=0 $file).Trim(), $inv) }

# Measure each trimmed clip's loudness -> gain that brings it to CLIP_LUFS
$G = @()
for ($i = 0; $i -lt $NC; $i++) {
  $gain = GainTo $CLIP_LUFS (Lufs $CLIPS[$i] $TRIM $L[$i])
  $G += $gain
  Write-Host "  $($CLIPS[$i]): gain $(Db $gain) dB"
}

# ---------------------------- TEXT HELPERS -----------------------------------
$TXT_DIR = Join-Path ([System.IO.Path]::GetTempPath()) ("noir_txt_" + [guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TXT_DIR | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding $false
$script:txtN = 0
$script:vtext = ""

function Track([string]$s) { ($s.ToCharArray() -join ' ') }      # "NOIR" -> "N O I R"
function SS([string]$x) { "(3*pow($x,2)-2*pow($x,3))" }           # smoothstep ease
function Win([double]$a, $b) {
  $F = N $TXT_FADE; $as = N $a
  if ($b -eq "hold") { return "if(lt(t,$as),0,if(lt(t,$as+$F),$(SS "(t-$as)/$F"),1))" }
  $bs = N $b
  "if(lt(t,$as),0,if(lt(t,$as+$F),$(SS "(t-$as)/$F"),if(lt(t,$bs-$F),1,if(lt(t,$bs),$(SS "($bs-t)/$F"),0))))"
}
# Text TEXT MAXSIZE COLOR Y START END [FIT] -> appends one drawtext filter
# FIT shrinks long text so it stays inside the frame: size = min(MAXSIZE, FIT / characters)
function Text([string]$t, [int]$size, [string]$color, [string]$y, [double]$a, $b, [int]$fit = 1650) {
  if (-not $t) { return }
  if ([Math]::Floor($fit / $t.Length) -lt $size) { $size = [int][Math]::Floor($fit / $t.Length) }
  $script:txtN++
  $file = Join-Path $TXT_DIR "t$($script:txtN).txt"
  [System.IO.File]::WriteAllText($file, $t, $utf8)
  $en = if ($b -eq "hold") { "gte(t,$(N $a))" } else { "between(t,$(N $a),$(N $b))" }
  $script:vtext += "drawtext=fontfile='$FontEsc':textfile='$(FfPath $file)':expansion=none:fontsize=${size}:fontcolor=${color}:x=(w-text_w)/2:y=${y}:shadowcolor=black@0.7:shadowx=0:shadowy=3:enable='$en':alpha='$(Win $a $b)',`n"
}

$GOLD = "0xE8C97A"; $IVORY = "0xF4EFE6"
# 1) Scent notes over the intro: three evenly spaced beats before the first dissolve
if ($HAS_INTRO) {
  $beat = ($E[0] - $XF - 0.6) / 3
  for ($k = 0; $k -lt 3; $k++) {
    $na = 0.6 + $k * $beat; $nb = $na + $beat - 0.25
    Text (Track $NOTES[$k][0]) 30 "$IVORY@0.85" "h*0.78"    $na          $nb 1480
    Text (Track $NOTES[$k][1]) 62 $GOLD         "h*0.78+52" ($na + 0.15) $nb 1480
  }
}
# 2) Story lines over shot1..shot3 (after the dissolve in, gone before the dissolve out)
$TXT_START = @()
for ($k = 0; $k -lt 3; $k++) {
  $ci = $HAS_INTRO + $k
  $TXT_START += ($S[$ci] + $XF + 0.15)
  Text $LINES[$k] 62 $IVORY "h*0.80" ($S[$ci] + $XF + 0.15) ($E[$ci] - $XF + 0.1)
}
# 3) End card over shot4: logo top, tagline + call to action bottom, staggered
$CS = $S[$NC-1] + $XF + 0.1
Text $BRAND              190 $GOLD  "h*0.10"     $CS         "hold" 1500
Text (Track $SUBTITLE)    40 $IVORY "h*0.10+205" ($CS + 0.3) "hold" 1480
Text $TAGLINE             64 $IVORY "h*0.80"     ($CS + 0.7) "hold"
Text $CTA                 38 $GOLD  "h*0.80+100" ($CS + 1.0) "hold" 1430

Write-Host "Final duration: $(N $TOTAL)s (cut $(N $CUT_END)s + $($END_HOLD)s hold) | End-card from $(N $CS)s | Font: $Font"

# ---------------------------- FILTER GRAPH -----------------------------------
$prep  = "setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p"
$aprep = "asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo"
$graph = @(); $ffInputs = @()
for ($i = 0; $i -lt $NC; $i++) {
  $ffInputs += @("-i", $CLIPS[$i])
  $graph += "[$($i):v]trim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$prep[v$i];"
  $graph += "[$($i):a]atrim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$aprep,volume=$($G[$i].ToString('0.00', $inv))dB,afade=t=in:d=0.8:curve=hsin[a$i];"
}
$vPrev = "v0"; $aPrev = "a0"
for ($i = 1; $i -lt $NC; $i++) {
  $graph += "[$vPrev][v$i]xfade=transition=fade:duration=$(N $XF):offset=$(N $S[$i])[x$i];"
  $graph += "[$aPrev][a$i]acrossfade=d=$(N $AXF):c1=qsin:c2=qsin[ax$i];"
  $vPrev = "x$i"; $aPrev = "ax$i"
}

# Hold the last frame BEFORE the grade, so film grain keeps moving during the hold
$filter = ($graph -join "`n") + "`n" + @"
[$vPrev]tpad=stop_mode=clone:stop_duration=$(N ($END_HOLD + 0.2)),
curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
eq=contrast=1.05:saturation=1.03,
colorbalance=rs=-0.02:bs=0.03:rh=0.06:gh=0.025:bh=-0.06,
vignette=angle=PI/5,
noise=c0s=7:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,
$($script:vtext)format=yuv420p[vout];
"@

# ---------------------------- AUDIO MIX --------------------------------------
$nextIn = $NC
$mixIn = @()
$sfxGain = if ($MUSIC) { $SFX_DB } else { 0 }
$filter += "[$aPrev]afade=t=in:d=0.15,volume=$($sfxGain)dB,afade=t=out:st=$(N ($CUT_END - 1.0)):d=1.0,apad,atrim=0:$(N $TOTAL)[sfx];`n"

# Voiceover: each line starts when its text appears
$voAt = @(($TXT_START[0] + 0.1), ($TXT_START[1] + 0.1), ($TXT_START[2] + 0.1), ($CS + 0.1))
$voLabels = ""; $nvo = 0
for ($k = 0; $k -lt 4; $k++) {
  $vf = $VO_FILES[$k]; if (-not $vf) { continue }
  $vd = FileDur $vf
  $vm = Lufs $vf 0 $vd; $vg = GainTo $VO_LUFS $vm 24.0
  $ms = [int]($voAt[$k] * 1000)
  Write-Host "  ${vf}: $(N $vd)s at $(N $voAt[$k])s -> gain $(Db $vg) dB"
  for ($j = $k + 1; $j -lt 4; $j++) {
    if ($VO_FILES[$j]) {
      if ($voAt[$k] + $vd -gt $voAt[$j]) { Write-Host "  WARNING: $vf overlaps $($VO_FILES[$j]); shorten it or speed it up." }
      break
    }
  }
  $ffInputs += @("-i", $vf)
  $filter += "[$($nextIn):a]aresample=48000,aformat=channel_layouts=stereo,highpass=f=80,acompressor=threshold=-22dB:ratio=3:attack=5:release=150:makeup=1.5,volume=$(Db $vg)dB,aecho=0.8:0.75:45|95:0.16|0.08,adelay=$($ms):all=1[vo$k];`n"
  $voLabels += "[vo$k]"; $nvo++; $nextIn++
}

if ($MUSIC) {
  $md = FileDur $MUSIC
  $mg = GainTo $MUSIC_LUFS (Lufs $MUSIC 0 ([Math]::Min($md, $TOTAL))) 24.0
  Write-Host "  ${MUSIC}: gain $(Db $mg) dB"
  $ffInputs += @("-stream_loop", "-1", "-i", $MUSIC)
  $filter += "[$($nextIn):a]atrim=0:$(N $TOTAL),asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo,volume=$(Db $mg)dB,afade=t=in:d=0.4[mus];`n"
  $nextIn++
}

if ($nvo -gt 0) {
  if ($nvo -eq 1) { $filter += "$($voLabels)apad,atrim=0:$(N $TOTAL)[vo];`n" }
  else { $filter += "$($voLabels)amix=inputs=$($nvo):normalize=0:duration=longest,apad,atrim=0:$(N $TOTAL)[vo];`n" }
  # duck the Veo sound and the music under the voice
  $filter += "[vo]asplit=3[vom][sc1][sc2];`n[sfx][sc1]sidechaincompress=threshold=0.02:ratio=4:attack=30:release=450[sfxd];`n"
  $mixIn += @("[sfxd]", "[vom]")
  if ($MUSIC) {
    $filter += "[mus][sc2]sidechaincompress=threshold=0.02:ratio=5:attack=30:release=600[musd];`n"
    $mixIn += "[musd]"
  } else { $filter += "[sc2]anullsink;`n" }
} else {
  $mixIn += "[sfx]"; if ($MUSIC) { $mixIn += "[mus]" }
}

if ($mixIn.Count -gt 1) { $filter += "$($mixIn -join '')amix=inputs=$($mixIn.Count):normalize=0:duration=longest[mix];`n" }
else { $filter += "$($mixIn[0])anull[mix];`n" }
$filter += "[mix]acompressor=threshold=-24dB:ratio=2.5:attack=15:release=300:knee=6:makeup=2,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,afade=t=out:st=$(N ($TOTAL - 1.2)):d=1.2,apad,atrim=0:$(N $TOTAL)[aout]"

# Write the graph to a file: avoids every PowerShell/cmd quoting problem
$graphFile = Join-Path $TXT_DIR "filter.txt"
[System.IO.File]::WriteAllText($graphFile, $filter, $utf8)

try {
  & ffmpeg -hide_banner -y `
    @ffInputs `
    -filter_complex_script $graphFile `
    -map "[vout]" -map "[aout]" `
    -c:v libx264 -preset slow -crf 20 -maxrate 16M -bufsize 32M -profile:v high -pix_fmt yuv420p `
    -r 30 -g 60 -movflags +faststart `
    -c:a aac -b:a 256k -ar 48000 `
    -t (N $TOTAL) `
    $OUT
  if ($LASTEXITCODE -ne 0) { throw "ffmpeg failed ($LASTEXITCODE)" }
} finally {
  Remove-Item -Recurse -Force $TXT_DIR -ErrorAction SilentlyContinue
}
Write-Host "Done -> $OUT ($(N $TOTAL)s)"
