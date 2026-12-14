# =============================================================================
#  NOIR - Luxury Perfume Ad Builder (Windows PowerShell 5+ / PowerShell 7)
#  Input : shot1.mp4 shot2.mp4 shot3.mp4 shot4.mp4  (same folder as this script)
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
$TRIM = 0.3; $XF = 0.2; $AXF = 0.25; $CARD = 2.0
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
1..4 | ForEach-Object { if (-not (Test-Path "shot$_.mp4")) { throw "Missing shot$_.mp4" } }

function N([double]$x) { $x.ToString("0.0000", $inv) }

# ---------------------------- TIMING MATH ------------------------------------
$D = @(); $L = @()
foreach ($i in 1..4) {
  $clipDur = [double]::Parse((& ffprobe -v error -select_streams v:0 -show_entries stream=duration -of csv=p=0 "shot$i.mp4").Trim(), $inv)
  $D += $clipDur; $L += ($clipDur - 2 * $TRIM)
}
$O1 = $L[0] - $XF
$O2 = $O1 + $L[1] - $XF
$O3 = $O2 + $L[2] - $XF
$TOTAL = $O3 + $L[3]
$CS = $TOTAL - $CARD
$SUB_IN = $CS + 0.35
Write-Host "Final duration: $(N $TOTAL)s | End-card from $(N $CS)s | Font: $Font"

function Ease([double]$s) {
  $s = N $s
  "if(lt(t,$s),0,if(lt(t,$s+0.9),(3*pow((t-$s)/0.9,2)-2*pow((t-$s)/0.9,3)),1))"
}

# ---------------------------- FILTER GRAPH -----------------------------------
$prep = "setpts=PTS-STARTPTS,scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=30,format=yuv420p"
$aprep = "asetpts=PTS-STARTPTS,aresample=48000,aformat=channel_layouts=stereo"
$v = @(); $a = @()
foreach ($i in 0..3) {
  $v += "[$($i):v]trim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$prep[v$i];"
  $a += "[$($i):a]atrim=start=$(N $TRIM):end=$(N ($D[$i]-$TRIM)),$aprep[a$i];"
}

$filter = @"
$($v -join "`n")
[v0][v1]xfade=transition=fadeblack:duration=$(N $XF):offset=$(N $O1)[x1];
[x1][v2]xfade=transition=fadeblack:duration=$(N $XF):offset=$(N $O2)[x2];
[x2][v3]xfade=transition=fadeblack:duration=$(N $XF):offset=$(N $O3)[x3];
[x3]curves=master='0/0 0.08/0.035 0.25/0.21 0.5/0.5 0.8/0.83 1/1',
eq=contrast=1.05:saturation=1.03,
colorbalance=rs=-0.02:bs=0.03:rh=0.06:gh=0.025:bh=-0.06,
vignette=angle=PI/5,
noise=c0s=7:c0f=t+u:c1s=2:c1f=t+u:c2s=2:c2f=t+u,
drawtext=fontfile='$FontEsc':text='NOIR':fontsize=190:fontcolor=0xE8C97A:x=(w-text_w)/2:y=h*0.10:shadowcolor=black@0.6:shadowx=0:shadowy=4:alpha='$(Ease $CS)',
drawtext=fontfile='$FontEsc':text='E A U    D E    P A R F U M':fontsize=40:fontcolor=0xF4EFE6:x=(w-text_w)/2:y=h*0.10+205:shadowcolor=black@0.6:shadowx=0:shadowy=2:alpha='$(Ease $SUB_IN)',
tpad=stop_mode=clone:stop_duration=0.2,format=yuv420p[vout];
$($a -join "`n")
[a0][a1]acrossfade=d=$(N $AXF):c1=tri:c2=tri[ax1];
[ax1][a2]acrossfade=d=$(N $AXF):c1=tri:c2=tri[ax2];
[ax2][a3]acrossfade=d=$(N $AXF):c1=tri:c2=tri[ax3];
[ax3]loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000,apad,atrim=0:$(N $TOTAL),afade=t=out:st=$(N ($TOTAL-0.6)):d=0.6[aout]
"@

# Write the graph to a file: avoids every PowerShell/cmd quoting problem
$graphFile = Join-Path ([System.IO.Path]::GetTempPath()) "noir_filter.txt"
[System.IO.File]::WriteAllText($graphFile, $filter, (New-Object System.Text.UTF8Encoding $false))

& ffmpeg -hide_banner -y `
  -i shot1.mp4 -i shot2.mp4 -i shot3.mp4 -i shot4.mp4 `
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
