# organize.ps1 - move folders per plan.csv; leave a hidden junction at the old path when Mode=junction.
# Registry, shortcuts and autostart entries keep pointing to the old path; Windows follows the junction.
#   organize.ps1            run the plan
#   organize.ps1 -DryRun    show what would happen, change nothing
#   organize.ps1 -Undo      reverse the plan (remove junctions, move folders back)
#   organize.ps1 -Verify    check every finished item: junction exists and points to the right target
# plan.csv columns: Source,Target,Mode,Note   (Mode = junction | plain)
param([switch]$Undo, [switch]$DryRun, [switch]$Verify)

$plan = Join-Path $PSScriptRoot 'plan.csv'
$log  = Join-Path $PSScriptRoot ('log-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + $(if ($Undo) {'-undo'} else {''}) + '.txt')

# Elevate once (moving under Program Files may need admin). DryRun never elevates.
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $DryRun -and -not $Verify) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'))
    if ($Undo) { $a += '-Undo' }
    Start-Process powershell -Verb RunAs -ArgumentList $a
    exit
}

function Write-Log([string]$msg) {
    Write-Host $msg
    if (-not $DryRun -and -not $Verify) { Add-Content -LiteralPath $log -Value $msg -Encoding UTF8 }
}

function Test-Junction([string]$p) {
    if (-not (Test-Path -LiteralPath $p)) { return $false }
    $i = Get-Item -LiteralPath $p -Force
    return [bool]($i.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

function Remove-JunctionOnly([string]$p) {
    # rmdir on a junction removes the link, never the target's contents.
    cmd /c rmdir "$p" | Out-Null
}

$rows = @(Import-Csv -LiteralPath $plan -Encoding UTF8 | Where-Object { $_.Source -and -not $_.Source.StartsWith('#') })
if ($Undo) { [array]::Reverse($rows) }
if ($Verify) {
    $bad = 0
    foreach ($r in $rows) {
        $src = $r.Source.Trim(); $dst = $r.Target.Trim(); $mode = $r.Mode.Trim().ToLower()
        $problems = @()
        if (-not (Test-Path -LiteralPath $dst)) { $problems += 'target missing' }
        if ($mode -eq 'junction') {
            if (-not (Test-Junction $src)) { $problems += 'no junction at old path' }
            else {
                $t = @((Get-Item -LiteralPath $src -Force).Target)[0]
                if ($t.TrimEnd('\') -ne $dst.TrimEnd('\')) { $problems += "junction points to '$t'" }
            }
        } elseif (Test-Path -LiteralPath $src) { $problems += 'old path still exists' }
        if ($problems.Count -eq 0) { Write-Host "[ OK ] $src -> $dst" }
        else { Write-Host ("[BAD ] $src : " + ($problems -join '; ')); $bad++ }
    }
    Write-Host "Verify done. bad=$bad"
    Read-Host 'Press Enter to close'
    exit
}

$ok = 0; $skip = 0; $fail = 0

foreach ($r in $rows) {
    $src = $r.Source.Trim(); $dst = $r.Target.Trim(); $mode = $r.Mode.Trim().ToLower()
    if ($mode -ne 'junction' -and $mode -ne 'plain') { Write-Log "[FAIL] bad Mode '$mode': $src"; $fail++; continue }

    if (-not $Undo) {
        if (Test-Junction $src)                       { Write-Log "[SKIP] already a junction: $src"; $skip++; continue }
        if (-not (Test-Path -LiteralPath $src))       { Write-Log "[SKIP] source missing: $src"; $skip++; continue }
        if (Test-Path -LiteralPath $dst)              { Write-Log "[SKIP] target exists: $dst"; $skip++; continue }
        if ($DryRun) { Write-Log "[DRY ] $src -> $dst ($mode)"; continue }

        $parent = [IO.Path]::GetDirectoryName($dst)
        if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }
        try {
            # Same volume: a rename, so it either fully succeeds or does nothing.
            Move-Item -LiteralPath $src -Destination $dst -ErrorAction Stop
        } catch {
            Write-Log "[FAIL] cannot move (program still open?): $src  -- $($_.Exception.Message)"; $fail++; continue
        }
        if ($mode -eq 'junction') {
            try {
                New-Item -ItemType Junction -Path $src -Target $dst -ErrorAction Stop | Out-Null
                cmd /c attrib +h /l "$src" | Out-Null
            } catch {
                Move-Item -LiteralPath $dst -Destination $src   # roll back this item
                Write-Log "[FAIL] junction failed, moved back: $src  -- $($_.Exception.Message)"; $fail++; continue
            }
        }
        Write-Log "[ OK ] $src -> $dst ($mode)"; $ok++
    }
    else {
        if (-not (Test-Path -LiteralPath $dst))       { Write-Log "[SKIP] nothing to move back: $dst"; $skip++; continue }
        if ($DryRun) { Write-Log "[DRY ] undo $dst -> $src"; continue }
        if (Test-Junction $src) { Remove-JunctionOnly $src }
        if (Test-Path -LiteralPath $src)              { Write-Log "[FAIL] old path occupied: $src"; $fail++; continue }
        try {
            Move-Item -LiteralPath $dst -Destination $src -ErrorAction Stop
            Write-Log "[ OK ] moved back: $dst -> $src"; $ok++
        } catch {
            if ($mode -eq 'junction') { New-Item -ItemType Junction -Path $src -Target $dst | Out-Null; cmd /c attrib +h /l "$src" | Out-Null }
            Write-Log "[FAIL] cannot move back (program still open?): $dst  -- $($_.Exception.Message)"; $fail++
        }
    }
}

Write-Log "Done. ok=$ok skip=$skip fail=$fail"
if ($fail -gt 0) { Write-Log 'Close the programs listed as FAIL and run again; finished items are skipped automatically.' }
if (-not $DryRun) { Write-Host "Log: $log" }
Read-Host 'Press Enter to close'
