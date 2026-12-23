# Tests for harry-potter.ps1 (harry = keep-awake, hermione = move-mouse). Plain PowerShell, no Pester needed.
#   .\tests\test-harry-potter.ps1
# Runs in a sandbox: TEMP is redirected for this test process, so the pid files are separate and your
# real running keep-awake / move-mouse are NOT touched. Autostart is not tested (it edits the registry).
# The mouse test needs the mouse left alone for ~10 s (the script only nudges while you are idle).

$script = Join-Path (Split-Path $PSScriptRoot -Parent) 'harry-potter.ps1'
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ("ka-test-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory $sandbox | Out-Null
$realTemp = $env:TEMP
$env:TEMP = $sandbox
$script:pass = 0; $script:fail = 0; $script:skip = 0

function Assert($name, $cond) {
    if ($cond) { $script:pass++; "  PASS  $name" } else { $script:fail++; "  FAIL  $name" }
}
function Skip($name, $why) { $script:skip++; "  SKIP  $name ($why)" }
function Ka { & powershell -NoProfile -File $script @args 2>&1 | Out-String }
function PidOf($f) { $p = Join-Path $sandbox $f; if (Test-Path $p) { [int](Get-Content $p) } else { $null } }
function Alive($id) { [bool]($id -and (Get-Process -Id $id -ErrorAction SilentlyContinue)) }

Add-Type -TypeDefinition @'
using System; using System.Diagnostics; using System.Runtime.InteropServices;
public static class CursorWatch {
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    // Spins for ms milliseconds and counts how many times the pointer was seen away from its start spot.
    public static int CountMoves(int ms) {
        POINT s; GetCursorPos(out s); var sw = Stopwatch.StartNew(); int n = 0; bool away = false;
        while (sw.ElapsedMilliseconds < ms) {
            POINT p; GetCursorPos(out p);
            bool now = (p.X != s.X || p.Y != s.Y);
            if (now && !away) n++;
            away = now;
        }
        return n;
    }
}
'@

try {
    "== status / basic =="
    Assert 'status with nothing running: both OFF' ((Ka status) -match 'Harry: OFF' -and (Ka status) -match 'Hermione: OFF')
    Assert 'no argument behaves like status' ((Ka) -match 'Harry: OFF')
    Assert 'invalid action is rejected' ((Ka bogus) -match 'ValidateSet|does not belong')
    Assert 'invalid target is rejected' ((Ka start nothing) -match 'ValidateSet|does not belong')

    "== harry (keep-awake) =="
    $o = Ka start harry
    $a = PidOf 'harry-potter.pid'
    Assert 'start awake reports ON' ($o -match 'Harry: ON')
    Assert 'awake process is alive and has a pid file' (Alive $a)
    Assert 'awake start does not start the mouse' (-not (Test-Path (Join-Path $sandbox 'hermione-granger.pid')))
    Assert 'start awake again says already on, same pid' ((Ka start harry) -match 'already on' -and (PidOf 'harry-potter.pid') -eq $a)
    Assert 'status awake: ON' ((Ka status harry) -match 'Harry: ON')
    $req = powercfg /requests 2>&1 | Out-String
    if ($req -match 'administrator|permissions') { Skip 'OS shows an active power request (powercfg)' 'needs an admin shell' }
    else { Assert 'OS shows an active power request (powercfg)' ($req -match 'powershell') }
    Start-Sleep -Seconds 3
    Assert 'awake process still alive after 3 s' (Alive $a)
    $o = Ka stop harry
    Start-Sleep -Milliseconds 500
    Assert 'stop awake reports OFF' ($o -match 'Harry: OFF')
    Assert 'awake process is gone and pid file removed' ((-not (Alive $a)) -and -not (Test-Path (Join-Path $sandbox 'harry-potter.pid')))
    Assert 'stop awake when already off is harmless' ((Ka stop harry) -match 'Harry: OFF')

    "== hermione (move-mouse) =="
    $o = Ka start hermione -IntervalSeconds 2
    $m = PidOf 'hermione-granger.pid'
    Assert 'start mouse reports ON' ($o -match 'Hermione: ON')
    Assert 'mouse process is alive and has a pid file' (Alive $m)
    Assert 'mouse start does not start keep-awake' (-not (Test-Path (Join-Path $sandbox 'harry-potter.pid')))
    Assert 'start mouse again says already on' ((Ka start hermione) -match 'already on')
    "  ... leave the mouse alone for 10 s ..."
    # Sandbox nudges every 2 s => several in 10 s. Your real move-mouse (30 s) can add at most one, so require 2+.
    $n = [CursorWatch]::CountMoves(10000)
    if ($n -ge 2) { Assert "idle pointer is nudged repeatedly ($n nudges seen in 10 s)" $true }
    else { Skip 'idle pointer is nudged' "only $n nudge(s) seen: the mouse was used during the test or nudges were too quick to catch; re-run hands-off" }
    $o = Ka stop hermione
    Start-Sleep -Milliseconds 500
    Assert 'stop mouse reports OFF' ($o -match 'Hermione: OFF')
    Assert 'mouse process is gone and pid file removed' ((-not (Alive $m)) -and -not (Test-Path (Join-Path $sandbox 'hermione-granger.pid')))
    # Your real move-mouse (if running) may nudge once in this window; the stopped sandbox one must not.
    $realMouse = $false
    $rp = Join-Path $realTemp 'hermione-granger.pid'
    if (Test-Path $rp) { $realMouse = [bool](Get-Process -Id (Get-Content $rp) -ErrorAction SilentlyContinue) }
    $n = [CursorWatch]::CountMoves(6000)
    Assert "pointer stops being nudged after stop ($n seen)" ($n -le $(if ($realMouse) { 1 } else { 0 }))

    "== both together =="
    $o = Ka start
    Assert 'start (no target) starts both' ($o -match 'Harry: ON' -and $o -match 'Hermione: ON')
    $a = PidOf 'harry-potter.pid'; $m = PidOf 'hermione-granger.pid'
    Assert 'both processes alive, different pids' ((Alive $a) -and (Alive $m) -and $a -ne $m)
    $o = Ka stop hermione
    Assert 'stopping only mouse leaves keep-awake running' ((Alive $a) -and -not (Alive $m))
    $o = Ka status
    Assert 'status shows awake ON, mouse OFF' ($o -match 'Harry: ON' -and $o -match 'Hermione: OFF')
    Ka start hermione | Out-Null
    $m = PidOf 'hermione-granger.pid'
    Ka stop harry | Out-Null
    Assert 'stopping only awake leaves the mouse running' ((Alive $m) -and -not (Alive $a))
    Ka start harry | Out-Null
    $o = Ka stop
    Start-Sleep -Milliseconds 500
    Assert 'stop (no target) stops both' ($o -match 'Harry: OFF' -and $o -match 'Hermione: OFF' -and -not (Alive (PidOf 'harry-potter.pid')) -and -not (Alive $m))
    Assert 'status after stop: both OFF' ((Ka status) -match 'Harry: OFF' -and (Ka status) -match 'Hermione: OFF')

    "== stale pid file =="
    Set-Content (Join-Path $sandbox 'harry-potter.pid') 999999
    Assert 'stale pid file is treated as OFF' ((Ka status harry) -match 'Harry: OFF')
    $o = Ka start harry
    Assert 'start works over a stale pid file' ($o -match 'Harry: ON')
    Ka stop harry | Out-Null
}
finally {
    Ka stop | Out-Null
    $env:TEMP = $realTemp
    Remove-Item $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}

"`n$script:pass passed, $script:fail failed, $script:skip skipped"
if ($script:fail -gt 0) { exit 1 }
