# Usage: .\keep-awake.ps1 <start|stop|status> [both|awake|mouse]     (target defaults to both)
#        .\keep-awake.ps1 <autostart|noautostart>
#   awake = block sleep / screen off      mouse = nudge pointer 1 px while idle
param(
    [ValidateSet('start','stop','status','run','autostart','noautostart')][string]$Action = 'status',
    [ValidateSet('both','awake','mouse')][string]$Target = 'both',
    [int]$IntervalSeconds = 10
)

$localDir = Join-Path $env:LOCALAPPDATA 'KeepAwake'
$shortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Keep Awake.lnk'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$runName = 'KeepAwake'
$pidFiles = @{ awake = (Join-Path $env:TEMP 'keep-awake.pid'); mouse = (Join-Path $env:TEMP 'move-mouse.pid') }
$labels = @{ awake = 'Keep-awake'; mouse = 'Move-mouse' }
$targets = if ($Target -eq 'both') { @('awake', 'mouse') } else { @($Target) }

function Get-Running($name) {
    if (Test-Path $pidFiles[$name]) {
        Get-Process -Id (Get-Content $pidFiles[$name]) -ErrorAction SilentlyContinue |
            Where-Object ProcessName -eq 'powershell'
    }
}

switch ($Action) {
    'start' {
        foreach ($t in $targets) {
            if (Get-Running $t) { "$($labels[$t]): already on"; continue }
            $p = Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -File `"$PSCommandPath`" run $t -IntervalSeconds $IntervalSeconds"
            Set-Content $pidFiles[$t] $p.Id
            Start-Sleep -Seconds 2
            if ($p.HasExited) { "$($labels[$t]): failed to start" } else { "$($labels[$t]): ON" }
        }
    }
    'stop' {
        foreach ($t in $targets) {
            $r = Get-Running $t
            if ($r) { $r | Stop-Process -Force }
            Remove-Item $pidFiles[$t] -ErrorAction SilentlyContinue
            "$($labels[$t]): OFF"
        }
    }
    'status' {
        foreach ($t in $targets) { "$($labels[$t]): $(if (Get-Running $t) { 'ON' } else { 'OFF' })" }
    }
    'autostart' {
        # Start at every sign-in via a Startup-folder shortcut, using a local copy of this script
        # (synced folders such as OneDrive may not be ready at sign-in).
        New-Item -ItemType Directory -Force $localDir | Out-Null
        $localScript = Join-Path $localDir 'keep-awake.ps1'
        Copy-Item $PSCommandPath $localScript -Force
        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $log = Join-Path $localDir 'autostart.log'
        $cmd = "`"$psExe`" -NoProfile -WindowStyle Hidden -Command `"Add-Content '$log' ((Get-Date -Format s) + ' sign-in start: ' + (& '$localScript' start -IntervalSeconds $IntervalSeconds 2>&1))`""
        Set-ItemProperty -Path $runKey -Name $runName -Value $cmd
        Remove-Item $shortcut -ErrorAction SilentlyContinue   # replaced by the Run entry; avoids a double start
        'Autostart at sign-in ENABLED'
    }
    'noautostart' {
        Remove-Item $shortcut -ErrorAction SilentlyContinue
        Remove-ItemProperty -Path $runKey -Name $runName -ErrorAction SilentlyContinue
        Unregister-ScheduledTask -TaskName 'KeepAwake' -Confirm:$false -ErrorAction SilentlyContinue
        'Autostart at sign-in DISABLED'
    }
    'run' {
        # Internal: runs inside the hidden process. $Target is awake or mouse here.
        Set-Content $pidFiles[$Target] $PID
        if ($Target -eq 'awake') {
            $api = Add-Type -Name Power -Namespace KeepAwake -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
            # ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED
            [void]$api::SetThreadExecutionState([uint32]2147483651)
            while ($true) { Start-Sleep -Seconds 60 }
        } else {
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
}
