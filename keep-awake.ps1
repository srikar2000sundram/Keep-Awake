param([ValidateSet('start','stop','status','run')][string]$Action = 'status')

$pidFile = Join-Path $env:TEMP 'keep-awake.pid'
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
    'run' {
        $api = Add-Type -Name Power -Namespace KeepAwake -PassThru -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetThreadExecutionState(uint flags);'
        # ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED
        [void]$api::SetThreadExecutionState([uint32]2147483651)
        while ($true) { Start-Sleep -Seconds 60 }
    }
}
