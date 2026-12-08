# Copy the fridge-probe program onto a plugged-in micro:bit (drive label MICROBIT).
$hex = Join-Path $PSScriptRoot "microbit-ccg-fridge-logger.hex"
$v = Get-Volume | Where-Object { $_.FileSystemLabel -eq "MICROBIT" } | Select-Object -First 1
if (-not $v) { Write-Output "micro:bit not plugged in (no MICROBIT drive)"; exit 1 }
Copy-Item $hex "$($v.DriveLetter):\"
Write-Output "copied to $($v.DriveLetter): - the micro:bit restarts by itself in a few seconds"
