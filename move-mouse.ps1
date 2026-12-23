param(
    [ValidateSet('start','stop','status','run')][string]$Action = 'status',
    [int]$IntervalSeconds = 30
)

# Nudges the mouse pointer 1 pixel and back every $IntervalSeconds, only while you are idle,
# so apps see input activity. Separate from keep-awake.ps1 (which only blocks sleep).

$pidFile = Join-Path $env:TEMP 'move-mouse.pid'
$proc = $null
if (Test-Path $pidFile) {
    $proc = Get-Process -Id (Get-Content $pidFile) -ErrorAction SilentlyContinue |
        Where-Object ProcessName -eq 'powershell'
}

switch ($Action) {
    'start' {
        if ($proc) { 'Already on'; break }
        $p = Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -File `"$PSCommandPath`" run -IntervalSeconds $IntervalSeconds"
        Set-Content $pidFile $p.Id
        Start-Sleep -Seconds 2
        if ($p.HasExited) { 'Failed to start' } else { "Move-mouse ON (every $IntervalSeconds s)" }
    }
    'stop' {
        if ($proc) { $proc | Stop-Process -Force }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
        'Move-mouse OFF'
    }
    'status' { if ($proc) { 'ON' } else { 'OFF' } }
    'run' {
        Set-Content $pidFile $PID
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class MouseNudge {
    [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct LASTINPUTINFO { public uint cbSize; public uint dwTime; }
    [DllImport("user32.dll")] static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LASTINPUTINFO i);
    public static double IdleSeconds() {
        var i = new LASTINPUTINFO(); i.cbSize = (uint)Marshal.SizeOf(i);
        GetLastInputInfo(ref i);
        return ((uint)Environment.TickCount - i.dwTime) / 1000.0;
    }
    public static void Nudge() {
        POINT p; GetCursorPos(out p);
        SetCursorPos(p.X + 1, p.Y);
        SetCursorPos(p.X, p.Y);
    }
}
'@
        while ($true) {
            Start-Sleep -Seconds $IntervalSeconds
            if ([MouseNudge]::IdleSeconds() -ge $IntervalSeconds) { [MouseNudge]::Nudge() }
        }
    }
}
