# quarantine.ps1 - recoverable delete. Moves files/folders into <drive>:\_to_delete\<timestamp>\ on the
# same drive (a rename: instant, no size limit, nothing is destroyed) and writes a manifest there.
# The user empties _to_delete by hand once they are sure; until then -Restore puts everything back.
#
#   quarantine.ps1 -Path 'D:\a','D:\b\c'          quarantine these
#   quarantine.ps1 -List paths.txt                 one path per line ('#' lines ignored, UTF-8)
#   quarantine.ps1 -Restore D:\_to_delete\<stamp>  move that batch back to where it came from
#   -NoPause   do not wait for Enter (for agents); exit code 0 = all ok, 1 = something failed
#
# Why not the Recycle Bin: when an item is too big for it, Windows may delete it permanently
# without asking. Why not Remove-Item: it is permanent, and on a junction it deletes the target's files.
param([string[]]$Path = @(), [string]$List = '', [string]$Restore = '', [switch]$NoPause)

function Wait-Close { if (-not $NoPause) { Read-Host 'Press Enter to close' | Out-Null } }
$ok = 0; $fail = 0

if ($Restore) {
    $batch = [IO.Path]::GetFullPath($Restore).TrimEnd('\')
    $manifest = Join-Path $batch 'manifest.tsv'
    if (-not (Test-Path -LiteralPath $manifest)) { Write-Host "No manifest in $batch"; Wait-Close; exit 1 }
    foreach ($line in (Get-Content -LiteralPath $manifest -Encoding UTF8)) {
        $f = $line.Split("`t"); if ($f.Count -lt 3) { continue }
        $orig = $f[1]; $held = $f[2]
        if (-not (Test-Path -LiteralPath $held)) { Write-Host "[SKIP] already gone from quarantine: $held"; continue }
        if (Test-Path -LiteralPath $orig) { Write-Host "[FAIL] original path is occupied: $orig"; $fail++; continue }
        $parent = [IO.Path]::GetDirectoryName($orig)
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        try { Move-Item -LiteralPath $held -Destination $orig -ErrorAction Stop; Write-Host "[ OK ] restored: $orig"; $ok++ }
        catch { Write-Host "[FAIL] $orig : $($_.Exception.Message)"; $fail++ }
    }
    Write-Host "Restore done. ok=$ok fail=$fail"
    Wait-Close
    if ($fail -gt 0) { exit 1 } else { exit 0 }
}

if ($List) {
    $Path += @(Get-Content -LiteralPath $List -Encoding UTF8 |
        ForEach-Object { $_.Trim() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}
if ($Path.Count -eq 0) { Write-Host 'Nothing to quarantine. Use -Path or -List.'; Wait-Close; exit 1 }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$win = [IO.Path]::GetFullPath($env:windir).TrimEnd('\')
foreach ($p in $Path) {
    $full = [IO.Path]::GetFullPath($p).TrimEnd('\')
    $root = [IO.Path]::GetPathRoot($full).TrimEnd('\')
    if ($full -eq $root -or $full.StartsWith($win, 'OrdinalIgnoreCase')) { Write-Host "[FAIL] refused (drive root or Windows): $full"; $fail++; continue }
    if ($full -match '\\_to_delete(\\|$)') { Write-Host "[SKIP] already in quarantine: $full"; continue }
    if (-not (Test-Path -LiteralPath $full)) { Write-Host "[SKIP] not found: $full"; continue }

    $batch = Join-Path ($root + '\') ('_to_delete\' + $stamp)
    $held  = Join-Path $batch $full.Substring($root.Length).TrimStart('\')
    $parent = [IO.Path]::GetDirectoryName($held)
    try {
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        # Same drive, so this is a rename. A junction is moved as a link; its target is not touched.
        Move-Item -LiteralPath $full -Destination $held -ErrorAction Stop
        Add-Content -LiteralPath (Join-Path $batch 'manifest.tsv') -Value ("{0}`t{1}`t{2}" -f (Get-Date -Format s), $full, $held) -Encoding UTF8
        Write-Host "[ OK ] $full -> $held"; $ok++
    }
    catch { Write-Host "[FAIL] $full : $($_.Exception.Message) (a program may still be using it)"; $fail++ }
}

Write-Host "Done. ok=$ok fail=$fail"
if ($ok -gt 0) { Write-Host "Quarantined under <drive>:\_to_delete\$stamp. Check, then delete that folder by hand to free space; or restore with -Restore." }
Wait-Close
if ($fail -gt 0) { exit 1 } else { exit 0 }
