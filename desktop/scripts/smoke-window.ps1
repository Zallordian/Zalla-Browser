$ErrorActionPreference = 'Stop'
$exe = Join-Path $PSScriptRoot '..\release\win-unpacked\Zalla.exe'
$exe = (Resolve-Path $exe).Path
$log = Join-Path $env:APPDATA 'Zalla\startup.log'
if (Test-Path $log) { Remove-Item $log -Force }

Get-Process Zalla -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep -Seconds 1

$process = Start-Process -FilePath $exe -PassThru
$deadline = (Get-Date).AddSeconds(30)
$visible = $false
try {
  while ((Get-Date) -lt $deadline) {
    $owners = Get-Process Zalla -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
    if ($owners) {
      $visible = $true
      break
    }
    Start-Sleep -Milliseconds 500
  }
  if (-not $visible) {
    Write-Host 'No visible Zalla window.'
    Get-Process Zalla -ErrorAction SilentlyContinue | Format-Table Id, MainWindowHandle, MainWindowTitle -AutoSize | Out-String | Write-Host
    if (Test-Path $log) { Get-Content $log | Write-Host }
    exit 1
  }
  $second = Start-Process -FilePath $exe -PassThru
  Start-Sleep -Seconds 4
  $still = Get-Process Zalla -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 }
  if (-not $still) {
    Write-Host 'The window disappeared after a second launch.'
    exit 1
  }
  if (-not $second.HasExited) {
    Write-Host 'The second launch was still running, but a window is visible.'
  }
  Write-Host "Visible window handle $($still[0].MainWindowHandle)"
  exit 0
} finally {
  Get-Process Zalla -ErrorAction SilentlyContinue | Stop-Process -Force
}
