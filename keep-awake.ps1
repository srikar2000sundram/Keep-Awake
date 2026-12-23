param([ValidateSet('start','stop','status','run','autostart','noautostart')][string]$Action = 'status')

$pidFile = Join-Path $env:TEMP 'keep-awake.pid'
$localDir = Join-Path $env:LOCALAPPDATA 'KeepAwake'
$shortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'Keep Awake.lnk'
$runKey = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$runName = 'KeepAwake'
$proc = $null
if (Test-Path $pidFile) {
    $proc = Get-Process -Id (Get-Content $pidFile) -ErrorAction SilentlyContinue |
        Where-Object ProcessName -eq 'powershell'
}

switch ($Action) {
    'start' {
        if ($proc) { 'Already on'; break }
        $p = Start-Process powershell -WindowStyle Hidden -PassThru -ArgumentList "-NoProfile -File `"$PSCommandPath`" run"
        Set-Content $pidFile $p.Id
        Start-Sleep -Seconds 2
        if ($p.HasExited) { 'Failed to start' } else { 'Keep-awake ON' }
    }
    'stop' {
        if ($proc) { $proc | Stop-Process -Force }
        Remove-Item $pidFile -ErrorAction SilentlyContinue
        'Keep-awake OFF'
    }
    'status' { if ($proc) { 'ON' } else { 'OFF' } }
    'autostart' {
        # Start at every sign-in via a Startup-folder shortcut, using a local copy of this script
        # (synced folders such as OneDrive may not be ready at sign-in).
        New-Item -ItemType Directory -Force $localDir | Out-Null
        $localScript = Join-Path $localDir 'keep-awake.ps1'
        Copy-Item $PSCommandPath $localScript -Force
        $psExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $log = Join-Path $localDir 'autostart.log'
        $cmd = "`"$psExe`" -NoProfile -WindowStyle Hidden -Command `"Add-Content '$log' ((Get-Date -Format s) + ' sign-in start: ' + (& '$localScript' start 2>&1))`""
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
        Set-Content $pidFile $PID
        $api = Add-Type -Name Power -Namespace KeepAwake -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
        # ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED
        [void]$api::SetThreadExecutionState([uint32]2147483651)
        while ($true) { Start-Sleep -Seconds 60 }
    }
}
