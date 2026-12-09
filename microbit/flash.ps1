# Copy a program onto a plugged-in micro:bit (drive label MICROBIT).
#   .\flash.ps1 probe   -> live stream, one line per second (for the Raspberry Pi / QNX run)
#   .\flash.ps1 logger  -> stores a reading every ~30 s in flash (overnight runs, read with read_log.py)
param([ValidateSet("probe", "logger")][string]$Program = "probe")
$hex = Join-Path $PSScriptRoot "microbit-ccg-fridge-$Program.hex"
$v = Get-Volume | Where-Object { $_.FileSystemLabel -eq "MICROBIT" } | Select-Object -First 1
if (-not $v) { Write-Output "micro:bit not plugged in (no MICROBIT drive)"; exit 1 }
Copy-Item $hex "$($v.DriveLetter):\"
Write-Output "$Program copied to $($v.DriveLetter): - the micro:bit restarts by itself in a few seconds"
