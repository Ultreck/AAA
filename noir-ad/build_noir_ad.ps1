# =============================================================================
#  NOIR - Luxury Perfume Ad Builder (Windows PowerShell 5+ / PowerShell 7)
#  Input : [intro.mp4] shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
#          intro.mp4 is optional; if present it plays first.
#  Output: noir_super_ad.mp4  (1080x1920, 30 fps, H.264 + AAC, loudness-normalized)
#  Usage : powershell -ExecutionPolicy Bypass -File .\build_noir_ad.ps1
#          (optional)  -Font "C:\Windows\Fonts\BOD_R.TTF"
#  Needs : ffmpeg + ffprobe on PATH  (winget install Gyan.FFmpeg)
# =============================================================================
param([string]$Font = "")
$ErrorActionPreference = "Stop"
Set-Location -Path $PSScriptRoot
$inv = [System.Globalization.CultureInfo]::InvariantCulture   # always "." decimals

# ---------------------------- SETTINGS ---------------------------------------
$TRIM = 0.3      # seconds removed from the head AND tail of every clip
$XF   = 0.5      # video cross-dissolve duration
$AXF  = $XF      # audio crossfade = same length as the picture dissolve
$CARD = 2.0      # end-card length
$CLIP_LUFS = -20 # every clip is level-matched to this before joining
$OUT  = "noir_super_ad.mp4"

if (-not $Font) {
  foreach ($f in @("C:\Windows\Fonts\BOD_R.TTF", "C:\Windows\Fonts\georgia.ttf",
                   "C:\Windows\Fonts\times.ttf")) {
    if (Test-Path $f) { $Font = $f; break }
  }
}
if (-not $Font -or -not (Test-Path $Font)) { throw "No serif font found. Pass -Font C:\path\to\font.ttf" }
# drawtext needs forward slashes and an escaped drive colon:  C\:/Windows/Fonts/x.ttf
$FontEsc = ($Font -replace '\\', '/') -replace '^([A-Za-z]):', '$1\:'

foreach ($c in "ffmpeg", "ffprobe") { if (-not (Get-Command $c -ErrorAction SilentlyContinue)) { throw "$c not found on PATH" } }
# Clip order: optional intro.mp4 first, then shot1..shot4
$CLIPS = @()
if (Test-Path "intro.mp4") { $CLIPS += "intro.mp4" }
foreach ($i in 1..4) { if (-not (Test-Path "shot$i.mp4")) { throw "Missing shot$i.mp4" }; $CLIPS += "shot$i.mp4" }
$NC = $CLIPS.Count
Write-Host "Clips: $($CLIPS -join ' ')"

function N([double]$x) { $x.ToString("0.0000", $inv) }

# ---------------------------- TIMING MATH ------------------------------------
# NOTE: PowerShell variable names are case-insensitive, so loop vars must not reuse $D/$L.
$D = @(); $L = @()
foreach ($clip in $CLIPS) {
  $clipDur = [double]::Parse((& ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 $clip).Trim(), $inv)
  $D += $clipDur; $L += ($clipDur - 2 * $TRIM)
}

# Measure each trimmed clip's loudness -> gain that brings it to CLIP_LUFS
$G = @()
for ($i = 0; $i -lt $NC; $i++) {
  $log = (& ffmpeg -hide_banner -nostdin -ss (N $TRIM) -t (N $L[$i]) -i $CLIPS[$i] -vn -af ebur128 -f null - 2>&1) -join "`n"
  $gain = 0.0
  if ($log -match 'Integrated loudness:\s*\n\s*I:\s*(-?[0-9.]+)') {
    $m = [double]::Parse($Matches[1], $inv)
    if ($m -gt -60) { $gain = [Math]::Max(-12.0, [Math]::Min(12.0, [double]$CLIP_LUFS - $m)) }
  }
  $G += $gain
  Write-Host "  $($CLIPS[$i]): gain $($gain.ToString('0.00', $inv)) dB"
}

function Ease([double]$s) {
  $s = N $s
  "if(lt(t,$s),0,if(lt(t,$s+0.9),(3*pow((t-$s)/0.9,2)-2*pow((t-$s)/0.9,3)),1))"
}

# ---------------------------- FILTER GRAPH -----------------------------------
$prep  = "setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p"
$aprep = "asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo"
$lines = @(); $ffInputs = @()
for ($i = 0; $i -lt $NC; $i++) {
  $ffInputs += @("-i", $CLIPS[$i])
  $lines += "[$($i):v]trim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$prep[v$i];"
  $lines += "[$($i):a]atrim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$aprep,volume=$($G[$i].ToString('0.00', $inv))dB,afade=t=in:d=0.8:curve=hsin[a$i];"
}
$vPrev = "v0"; $aPrev = "a0"; $off = $L[0]
for ($i = 1; $i -lt $NC; $i++) {
  $off -= $XF
  $lines += "[$vPrev][v$i]xfade=transition=fade:duration=$(N $XF):offset=$(N $off)[x$i];"
  $lines += "[$aPrev][a$i]acrossfade=d=$(N $AXF):c1=qsin:c2=qsin[ax$i];"
  $vPrev = "x$i"; $aPrev = "ax$i"
  $off += $L[$i]
}
$TOTAL = $off
$CS = $TOTAL - $CARD
$SUB_IN = $CS + 0.35
Write-Host "Final duration: $(N $TOTAL)s | End-card from $(N $CS)s | Font: $Font"

$filter = ($lines -join "`n") + "`n" + @"
[$vPrev]curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
eq=contrast=1.05:saturation=1.03,
colorbalance=rs=-0.02:bs=0.03:rh=0.06:gh=0.025:bh=-0.06,
vignette=angle=PI/5,
noise=c0s=7:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,
drawtext=fontfile='$FontEsc':text='NOIR':fontsize=190:fontcolor=0xE8C97A:x=(w-text_w)/2:y=h*0.10:shadowcolor=black@0.6:shadowx=0:shadowy=4:alpha='$(Ease $CS)',
drawtext=fontfile='$FontEsc':text='E A U    D E    P A R F U M':fontsize=40:fontcolor=0xF4EFE6:x=(w-text_w)/2:y=h*0.10+205:shadowcolor=black@0.6:shadowx=0:shadowy=2:alpha='$(Ease $SUB_IN)',
tpad=stop_mode=clone:stop_duration=0.2,format=yuv420p[vout];
[$aPrev]afade=t=in:d=0.15,acompressor=threshold=-24dB:ratio=2.5:attack=15:release=300:knee=6:makeup=2,loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,apad,atrim=0:$(N $TOTAL),afade=t=out:st=$(N ($TOTAL-0.6)):d=0.6[aout]
"@

# Write the graph to a file: avoids every PowerShell/cmd quoting problem
$graphFile = Join-Path ([System.IO.Path]::GetTempPath()) "noir_filter.txt"
[System.IO.File]::WriteAllText($graphFile, $filter, (New-Object System.Text.UTF8Encoding $false))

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
Remove-Item $graphFile -ErrorAction SilentlyContinue
Write-Host "Done -> $OUT ($(N $TOTAL)s)"
