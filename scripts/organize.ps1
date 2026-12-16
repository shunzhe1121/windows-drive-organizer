# organize.ps1 - move folders listed in a plan; optionally leave a hidden junction at the old path,
# so registry entries, shortcuts and autostart keep working. Works on any local drive, C: included.
#
#   organize.ps1 [-Plan <path\plan.csv>]   run the plan (default: plan.csv next to this script)
#   -DryRun   run every pre-check and print what would happen; changes nothing
#   -Verify   check finished items: target exists, junction exists and points to the target
#   -Undo     reverse the plan
#
# For agents and other non-interactive callers:
#   -NoPause    never wait for Enter or ask questions; exit code 0 = clean, 1 = something failed/bad
#   -NoElevate  do not open a separate admin window (its output would be invisible to the caller);
#               run with the current rights and report what failed
#   -Yes        close the processes that hold a folder and retry, without asking. Only pass this after
#               the user has seen the holder list from a previous run and agreed.
#
# plan.csv columns: Source,Target,Mode,Note   Mode = junction | plain
#   junction : move, then leave a hidden junction at Source (installed apps, games, app data)
#   plain    : move only (portable apps, personal files)
#
# How a folder is moved:
#   same volume  : rename. All or nothing; fails cleanly if a program holds a file open.
#   cross volume : rename in place to "<name>.__moving" (fails if anything is open) -> robocopy /XJ
#                  -> compare file count and bytes -> delete the staging copy -> link.
#                  Any failure before the delete restores the original folder.
param([string]$Plan = '', [switch]$Undo, [switch]$DryRun, [switch]$Verify, [switch]$NoPause, [switch]$NoElevate, [switch]$Yes)

if (-not $Plan) { $Plan = Join-Path $PSScriptRoot 'plan.csv' }
$Plan    = [IO.Path]::GetFullPath($Plan)
$planDir = Split-Path -Parent $Plan
$log     = Join-Path $planDir ('log-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + $(if ($Undo) {'-undo'} else {''}) + '.txt')

# ---------- elevation (moving under Program Files needs admin). DryRun/Verify never elevate ----------
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin -and -not $DryRun -and -not $Verify -and -not $NoElevate) {
    $a = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'), '-Plan', ('"' + $Plan + '"'))
    if ($Undo) { $a += '-Undo' }
    if ($Yes)  { $a += '-Yes' }
    Start-Process powershell -Verb RunAs -ArgumentList $a
    exit
}

function Wait-Close { if (-not $NoPause) { Read-Host 'Press Enter to close' | Out-Null } }

function Write-Log([string]$msg) {
    Write-Host $msg
    if (-not $DryRun -and -not $Verify) { Add-Content -LiteralPath $log -Value $msg -Encoding UTF8 }
}

function Norm([string]$p) { return [IO.Path]::GetFullPath($p.Trim()).TrimEnd('\') }

function Test-Junction([string]$p) {
    if (-not (Test-Path -LiteralPath $p)) { return $false }
    return [bool]((Get-Item -LiteralPath $p -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)
}

# rmdir on a junction removes only the link. NEVER use Remove-Item -Recurse on a junction:
# Windows PowerShell 5.1 follows it and deletes the real files in the target.
function Remove-JunctionOnly([string]$p) { cmd /c rmdir "$p" | Out-Null }

# rd /s does not follow junctions or symlinks; it removes the links themselves.
function Remove-TreeSafe([string]$p) { cmd /c rd /s /q "$p" | Out-Null }

function Get-Drive([string]$p) {
    try { return New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($p)) } catch { return $null }
}

function Test-SameVolume([string]$a, [string]$b) {
    return [IO.Path]::GetPathRoot($a).ToUpper() -eq [IO.Path]::GetPathRoot($b).ToUpper()
}

# File count and bytes, never descending into junctions/symlinks. Reparse = links found inside.
function Get-TreeStats([string]$root) {
    $files = [long]0; $bytes = [long]0; $reparse = 0
    $stack = New-Object System.Collections.Stack
    $stack.Push((New-Object IO.DirectoryInfo $root))
    while ($stack.Count -gt 0) {
        $d = $stack.Pop()
        foreach ($e in $d.EnumerateFileSystemInfos('*')) {
            if ($e.Attributes -band [IO.FileAttributes]::ReparsePoint) { $reparse++; continue }
            if ($e -is [IO.DirectoryInfo]) { $stack.Push($e) } else { $files++; $bytes += $e.Length }
        }
    }
    return [pscustomobject]@{ Files = $files; Bytes = $bytes; Reparse = $reparse }
}

# ---------- protected locations: the script refuses these no matter what the plan says ----------
# Any path containing one of these folder names (exact match, any depth) is refused.
$protectedNames = @(
    'Windows', 'Boot', 'Recovery', 'System Volume Information', '$Recycle.Bin', '$WINDOWS.~BT', '$WINDOWS.~WS',
    '$WinREAgent', '$SysReset', '$GetCurrent', 'Config.Msi', 'MSOCache', 'PerfLogs', 'WindowsApps', 'WpSystem',
    'ModifiableWindowsApps', 'WUDownloadCache', 'Common Files', 'Microsoft', 'Microsoft Office', 'Microsoft.NET',
    'Microsoft Visual Studio', 'Microsoft SDKs', 'Windows Kits', 'dotnet', 'Reference Assemblies', 'MSBuild',
    'Windows Defender', 'Windows Defender Advanced Threat Protection', 'Windows Security', 'Windows NT',
    'Windows Mail', 'Windows Media Player', 'Windows Photo Viewer', 'Windows Portable Devices', 'Windows Sidebar',
    'WindowsPowerShell', 'PowerShell', 'Internet Explorer', 'Microsoft Update Health Tools', 'PackageManagement',
    'NVIDIA Corporation', 'NVIDIA', 'AMD', 'Intel', 'Realtek'
)
# Folders directly inside a user profile that Windows itself tracks.
$knownFolders = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos', 'Favorites', 'Saved Games',
    'Contacts', 'Links', 'Searches', '3D Objects', 'OneDrive', 'AppData')

function Get-ProtectReason([string]$p) {
    $root = [IO.Path]::GetPathRoot($p).TrimEnd('\')
    if ($p -eq $root) { return 'drive root' }
    $win = Norm $env:windir
    if ($p -eq $win -or $p.StartsWith($win + '\', 'OrdinalIgnoreCase')) { return 'Windows folder' }
    $segs = $p.Substring($root.Length).Trim('\').Split('\')
    foreach ($s in $segs) { if ($protectedNames -contains $s) { return "system or shared component ('$s')" } }
    $usersRoot = Norm (Split-Path -Parent $env:PUBLIC)
    if ($p -eq $usersRoot) { return 'Users folder' }
    if ($p.StartsWith($usersRoot + '\', 'OrdinalIgnoreCase')) {
        $rel = $p.Substring($usersRoot.Length + 1).Split('\')
        if ($rel.Count -eq 1) { return 'a whole user profile' }
        if ($rel.Count -eq 2 -and ($knownFolders -contains $rel[1])) {
            return "known folder '$($rel[1])': move it with Properties > Location instead"
        }
        if ($rel.Count -le 3 -and $rel[1] -eq 'AppData') { return 'AppData root (Local/Roaming/LocalLow)' }
        if ($rel.Count -ge 4 -and $rel[1] -eq 'AppData' -and (@('Packages', 'Temp') -contains $rel[3])) {
            return "AppData\$($rel[2])\$($rel[3]) (Store apps / temp)"
        }
    }
    foreach ($v in @($env:OneDrive, $env:OneDriveConsumer, $env:OneDriveCommercial)) {
        if ($v) { $o = Norm $v; if ($p -eq $o -or $p.StartsWith($o + '\', 'OrdinalIgnoreCase')) { return 'inside a OneDrive sync folder' } }
    }
    return $null
}

# ---------- pre-checks for one row (forward direction). Returns $null when the row may run ----------
function Get-RowProblem($src, $dst, $mode) {
    foreach ($p in @($src, $dst)) {
        if ($p.StartsWith('\\')) { return "network path not supported: $p" }
        $why = Get-ProtectReason $p
        if ($why) { return "protected: $p ($why)" }
    }
    if ($dst.StartsWith($src + '\', 'OrdinalIgnoreCase')) { return 'target is inside source' }
    if ($src.StartsWith($dst + '\', 'OrdinalIgnoreCase')) { return 'source is inside target' }
    if (-not (Test-Path -LiteralPath $src -PathType Container)) { return 'source is not an existing folder' }
    if (Test-Path -LiteralPath $dst) { return 'target already exists' }
    $sd = Get-Drive $src; $td = Get-Drive $dst
    if (-not $td -or -not $td.IsReady) { return 'target drive not available' }
    if ($mode -eq 'junction') {
        if ($sd.DriveFormat -ne 'NTFS') { return "junction needs NTFS at the source; $($sd.Name) is $($sd.DriveFormat). Use Mode=plain" }
        if ($td.DriveType -ne 'Fixed') { return "junction target must be a fixed internal drive; $($td.Name) is $($td.DriveType)" }
    }
    return $null
}

# ---------- move a folder (rename on one volume, copy-verify-delete across volumes) ----------
function Move-Tree([string]$from, [string]$to) {
    $parent = [IO.Path]::GetDirectoryName($to)
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force | Out-Null }

    if (Test-SameVolume $from $to) {
        Move-Item -LiteralPath $from -Destination $to -ErrorAction Stop
        return 'renamed'
    }

    $s = Get-TreeStats $from
    if ($s.Reparse -gt 0) { throw "contains $($s.Reparse) junction/symlink(s) inside; move this one by hand" }
    $free = (Get-Drive $to).AvailableFreeSpace
    if ($free -lt ($s.Bytes + 1GB)) { throw ('not enough free space on target: need {0:N1} GB' -f (($s.Bytes + 1GB) / 1GB)) }

    # Lock probe + staging: a folder with open files cannot be renamed, so nothing is copied while in use.
    $staging = $from + '.__moving'
    if (Test-Path -LiteralPath $staging) { throw "leftover staging folder exists: $staging" }
    Move-Item -LiteralPath $from -Destination $staging -ErrorAction Stop

    robocopy "$staging" "$to" /E /COPY:DAT /DCOPY:DAT /XJ /R:1 /W:1 /NP /NFL /NDL /NJH /NJS | Out-Null
    $rc = $LASTEXITCODE
    $d = $null
    if ($rc -lt 8 -and (Test-Path -LiteralPath $to)) { try { $d = Get-TreeStats $to } catch { $d = $null } }
    if ($rc -ge 8 -or -not $d -or $d.Files -ne $s.Files -or $d.Bytes -ne $s.Bytes) {
        if (Test-Path -LiteralPath $to) { Remove-TreeSafe $to }
        Move-Item -LiteralPath $staging -Destination $from
        throw "copy failed or did not match (robocopy=$rc); original restored"
    }

    Remove-TreeSafe $staging
    if (Test-Path -LiteralPath $staging) {
        Write-Log "[WARN] copied and verified, but could not fully delete $staging - safe to delete by hand"
    }
    return ('copied {0} files, {1:N1} GB, verified' -f $s.Files, ($s.Bytes / 1GB))
}

function New-HiddenJunction([string]$link, [string]$target) {
    New-Item -ItemType Junction -Path $link -Target $target -ErrorAction Stop | Out-Null
    # Hiding is cosmetic: a failure here must not trigger a rollback.
    cmd /c attrib +h /l "$link" 2>&1 | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Log "[WARN] junction created but could not be hidden: $link" }
}

# ---------- who is using a folder ----------
# Index every module (exe/dll) loaded by every process we can read, once per run.
# Catches the common blockers: the app itself, and DLLs injected into explorer.exe (shell extensions,
# taskbar mods). Open data files (editor, Python, indexer) are not visible here; see Get-LockHint.
$script:procIndex = $null
$script:uninspected = 0
function Get-Holders([string]$dir, [switch]$Refresh) {
    if ($Refresh) { $script:procIndex = $null }
    if ($null -eq $script:procIndex) {
        $script:procIndex = New-Object System.Collections.ArrayList
        $script:uninspected = 0
        foreach ($p in Get-Process) {
            try { foreach ($m in $p.Modules) { [void]$script:procIndex.Add(@($p.ProcessName, $p.Id, $m.FileName)) } }
            catch { if ($p.Id -gt 4) { $script:uninspected++ } }
        }
    }
    $hits = @{}
    foreach ($e in $script:procIndex) {
        if ($e[2] -and $e[2].StartsWith($dir + '\', 'OrdinalIgnoreCase')) { $hits["$($e[0]).exe($($e[1]))"] = @($e[0], $e[1]) }
    }
    return $hits
}

function Get-LockHint($holders, [int]$code) {
    if ($holders.Count -gt 0) {
        $names = ($holders.Keys | Sort-Object) -join ', '
        if (@($holders.Values | ForEach-Object { $_[0] }) -contains 'explorer') {
            return "in use by $names. A DLL from this folder is loaded into Windows Explorer (shell extension or taskbar mod): quit the app from the tray, then Task Manager > Windows Explorer > Restart, and run again"
        }
        return "in use by ${names}: close them and run again"
    }
    $blind = ''
    if ($script:uninspected -gt 20) { $blind = " ($($script:uninspected) processes could not be inspected with the current rights; run as administrator to see who holds it)" }
    if ($code -eq 32) {
        return 'a file inside is open (editor, Python/Jupyter, a terminal whose current folder is in here, Windows Search, antivirus). Close them; to find the holder: Resource Monitor > CPU > Associated Handles, search the folder name' + $blind
    }
    if ($code -eq 5) {
        return 'access denied: usually a DLL loaded into Explorer or another process. Quit the app from the tray and restart Windows Explorer; if it persists, sign out and in, or use Resource Monitor > Associated Handles' + $blind
    }
    return 'a program may still be open' + $blind
}

# Never offered for closing, whatever loaded the DLL.
$criticalProcs = @('System', 'Idle', 'smss', 'csrss', 'wininit', 'winlogon', 'services', 'lsass', 'svchost',
    'dwm', 'fontdrvhost', 'sihost', 'ctfmon', 'MsMpEng', 'SearchIndexer', 'conhost', 'powershell', 'pwsh')

# Ask the user, close the processes that hold $dir, run $action, and always bring Explorer back.
# Explorer is closed rather than restarted on purpose: on start it reloads shell extensions and would
# lock the folder again, so the move has to happen while it is gone.
function Invoke-FreeAndRetry([string]$dir, $holders, [scriptblock]$action) {
    $targets = @($holders.Values | Where-Object { ($criticalProcs -notcontains $_[0]) -and ($_[1] -ne $PID) })
    $skipped = @($holders.Values | Where-Object { ($criticalProcs -contains $_[0]) -or ($_[1] -eq $PID) })
    if ($skipped.Count -gt 0) { Write-Log ("       system processes also hold it and will not be closed: " + (($skipped | ForEach-Object { $_[0] }) -join ', ')) }
    if ($targets.Count -eq 0) { return $false }
    $names = ($targets | ForEach-Object { "$($_[0])($($_[1]))" }) -join ', '
    if (-not $Yes) {
        if ($NoPause) { Write-Log "       holders: $names. To close them and retry, run again with -Yes (after the user agrees)"; return $false }
        $ans = Read-Host "       Close $names and retry? Unsaved work in them is lost; Explorer comes back by itself. [y/N]"
        if ($ans -notmatch '^[yY]') { return $false }
    }
    Write-Log "       closing: $names"
    $hadExplorer = @($targets | ForEach-Object { $_[0] }) -contains 'explorer'
    try {
        foreach ($t in $targets) { Stop-Process -Id $t[1] -Force -ErrorAction SilentlyContinue }
        Start-Sleep -Seconds 2
        & $action
        return $true
    }
    finally {
        if ($hadExplorer -and -not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
    }
}

# PowerShell often rethrows file errors with its own message and no Win32 code, so also look at
# the exception type and message text. Chinese patterns are \u escapes to keep this file ASCII.
function Get-ErrorCode($ex) {
    while ($ex) {
        $c = $ex.HResult -band 0xFFFF
        if ($c -eq 5 -or $c -eq 32) { return $c }
        if ($ex -is [UnauthorizedAccessException]) { return 5 }
        $m = [string]$ex.Message
        if ($m -match 'in use|used by another process|\u6B63\u5728\u4F7F\u7528|\u53E6\u4E00\u4E2A\u8FDB\u7A0B') { return 32 }
        if ($m -match 'denied|\u62D2\u7EDD') { return 5 }
        $ex = $ex.InnerException
    }
    return 0
}

# ---------- main ----------
if (-not (Test-Path -LiteralPath $Plan)) { Write-Host "Plan not found: $Plan"; Wait-Close; exit 1 }
$rows = @(Import-Csv -LiteralPath $Plan -Encoding UTF8 | Where-Object { $_.Source -and -not $_.Source.Trim().StartsWith('#') })
if ($Undo) { [array]::Reverse($rows) }

if ($Verify) {
    $bad = 0
    foreach ($r in $rows) {
        $src = Norm $r.Source; $dst = Norm $r.Target; $mode = $r.Mode.Trim().ToLower()
        $problems = @()
        $dstOk = Test-Path -LiteralPath $dst -PathType Container
        $srcJ  = Test-Junction $src
        $srcReal = (Test-Path -LiteralPath $src) -and -not $srcJ
        if ($srcJ -and -not $dstOk)         { $problems += 'junction exists but its target is missing' }
        elseif (-not $dstOk -and $srcReal)  { $problems += 'not moved yet (still only at the old path)' }
        elseif (-not $dstOk -and -not $srcReal) { $problems += 'MISSING at both paths - check the log and the .__moving folder' }
        elseif ($dstOk -and $srcReal)       { $problems += 'partial: a real folder exists at both paths' }
        elseif ($mode -eq 'junction') {
            if (-not $srcJ) { $problems += 'moved, but no junction at the old path' }
            else {
                $t = @((Get-Item -LiteralPath $src -Force).Target)[0]
                if ($t.TrimEnd('\') -ne $dst) { $problems += "junction points to '$t'" }
            }
        } elseif ($srcJ) { $problems += 'plain mode, but a junction exists at the old path' }
        if (Test-Path -LiteralPath ($src + '.__moving')) { $problems += 'leftover .__moving folder' }
        if ($problems.Count -eq 0) { Write-Host "[ OK ] $src -> $dst" }
        else { Write-Host ("[BAD ] $src : " + ($problems -join '; ')); $bad++ }
    }
    Write-Host "Verify done. bad=$bad"
    Wait-Close
    if ($bad -gt 0) { exit 1 } else { exit 0 }
}

$ok = 0; $skip = 0; $fail = 0
foreach ($r in $rows) {
    $src = Norm $r.Source; $dst = Norm $r.Target; $mode = $r.Mode.Trim().ToLower()
    if ($mode -ne 'junction' -and $mode -ne 'plain') { Write-Log "[FAIL] bad Mode '$mode': $src"; $fail++; continue }

    if (-not $Undo) {
        if (Test-Junction $src) { Write-Log "[SKIP] already a junction: $src"; $skip++; continue }
        if (-not (Test-Path -LiteralPath $src) -and (Test-Path -LiteralPath $dst)) { Write-Log "[SKIP] already moved: $src"; $skip++; continue }
        $problem = Get-RowProblem $src $dst $mode
        if ($problem) { Write-Log "[SKIP] $src : $problem"; $skip++; continue }
        $how = if (Test-SameVolume $src $dst) { 'rename' } else { 'copy-verify-delete' }
        if ($DryRun) {
            Write-Log "[DRY ] $src -> $dst ($mode, $how)"
            $h = Get-Holders $src
            if ($h.Count -gt 0) { Write-Log ("[WARN]   " + (Get-LockHint $h 0)) }
            continue
        }

        $result = $null
        try { $result = Move-Tree $src $dst }
        catch {
            $code = Get-ErrorCode $_.Exception
            $h = Get-Holders $src -Refresh
            Write-Log "[FAIL] $src : $($_.Exception.Message)"
            Write-Log ("       -> " + (Get-LockHint $h $code))
            if ($h.Count -gt 0) {
                try {
                    $done = Invoke-FreeAndRetry $src $h {
                        $script:retryResult = Move-Tree $src $dst
                        # Link before Explorer comes back, so it finds its DLLs at the old path again.
                        if ($mode -eq 'junction') { try { New-HiddenJunction $src $dst } catch { } }
                    }
                    if ($done) { $result = $script:retryResult; Write-Log "       retried after closing them: moved" }
                } catch { Write-Log "       retry failed: $($_.Exception.Message)" }
            }
            if ($null -eq $result) { $fail++; continue }
        }

        if ($mode -eq 'junction' -and -not (Test-Junction $src)) {
            try { New-HiddenJunction $src $dst }
            catch {
                if (Test-Junction $src) { Write-Log "[ OK ] $src -> $dst ($mode, $result; junction created with a warning)"; $ok++; continue }
                try { Move-Tree $dst $src | Out-Null; Write-Log "[FAIL] junction failed, moved back: $src -- $($_.Exception.Message)" }
                catch { Write-Log "[FAIL] junction failed AND move-back failed. Data is safe at $dst; recreate the link by hand: mklink /J `"$src`" `"$dst`"" }
                $fail++; continue
            }
        }
        Write-Log "[ OK ] $src -> $dst ($mode, $result)"; $ok++
    }
    else {
        if (-not (Test-Path -LiteralPath $dst)) { Write-Log "[SKIP] nothing to move back: $dst"; $skip++; continue }
        if ($DryRun) { Write-Log "[DRY ] undo $dst -> $src"; continue }
        $wasJunction = Test-Junction $src
        if ($wasJunction) { Remove-JunctionOnly $src }
        if (Test-Path -LiteralPath $src) { Write-Log "[FAIL] old path occupied by a real folder: $src"; $fail++; continue }
        try { $result = Move-Tree $dst $src; Write-Log "[ OK ] moved back: $dst -> $src ($result)"; $ok++ }
        catch {
            if ($wasJunction) { New-HiddenJunction $src $dst }
            Write-Log "[FAIL] cannot move back: $dst -- $($_.Exception.Message)"
            Write-Log ("       -> " + (Get-LockHint (Get-Holders $dst) (Get-ErrorCode $_.Exception))); $fail++
        }
    }
}

Write-Log "Done. ok=$ok skip=$skip fail=$fail"
if ($fail -gt 0) { Write-Log 'Fix what each FAIL line says and run again; finished items are skipped automatically.' }
if (-not $DryRun) { Write-Host "Log: $log" }
if (-not $isAdmin -and $fail -gt 0) { Write-Log 'Note: not running as administrator; moves under Program Files may need it.' }
Wait-Close
if ($fail -gt 0) { exit 1 } else { exit 0 }
