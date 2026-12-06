$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class ZallaWin {
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
  [DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr hWnd, IntPtr hdc, uint flags);
  [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);
  public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
}
"@

$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $root 'preview-out'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$setup = Get-ChildItem (Join-Path $root 'release') -Filter 'Zalla-Setup-*.exe' | Select-Object -First 1
if (-not $setup) { throw 'Zalla-Setup executable was not found.' }

function Get-ProcessWindow($proc) {
  if (-not $proc) { return $null }
  $proc.Refresh()
  if ($proc.HasExited) { return $null }
  $handle = $proc.MainWindowHandle
  if ($handle -and $handle -ne 0) {
    return [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr]$handle)
  }
  return $null
}

function Get-TopWindow([string]$title) {
  $condition = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::NameProperty, $title)
  return [System.Windows.Automation.AutomationElement]::RootElement.FindFirst(
    [System.Windows.Automation.TreeScope]::Children, $condition)
}

function Wait-TopWindow([string]$title, [int]$seconds) {
  $deadline = (Get-Date).AddSeconds($seconds)
  while ((Get-Date) -lt $deadline) {
    $window = Get-TopWindow $title
    if ($window) { return $window }
    Start-Sleep -Milliseconds 200
  }
  $root = [System.Windows.Automation.AutomationElement]::RootElement
  $all = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
  $names = @()
  foreach ($node in $all) { if ($node.Current.Name) { $names += $node.Current.Name } }
  throw "The window '$title' did not appear. Open windows: $($names -join ' | ')"
}

function Get-WindowWords($window) {
  $all = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  $words = New-Object System.Collections.Generic.List[string]
  foreach ($node in $all) {
    $name = $node.Current.Name
    if ($name) { $words.Add($name) }
  }
  return ($words -join ' | ')
}

function Save-Window($window, [string]$path) {
  $handle = [IntPtr]$window.Current.NativeWindowHandle
  [ZallaWin]::ShowWindow($handle, 9) | Out-Null
  [ZallaWin]::SetForegroundWindow($handle) | Out-Null
  Start-Sleep -Milliseconds 400
  $rect = New-Object ZallaWin+RECT
  [void][ZallaWin]::GetWindowRect($handle, [ref]$rect)
  $width = $rect.Right - $rect.Left
  $height = $rect.Bottom - $rect.Top
  if ($width -lt 300 -or $height -lt 200) { throw "Window is too small to be the installer ($width x $height)." }
  $bitmap = New-Object System.Drawing.Bitmap $width, $height
  $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
  $hdc = $graphics.GetHdc()
  $printed = [ZallaWin]::PrintWindow($handle, $hdc, 2)
  $graphics.ReleaseHdc($hdc)
  if (-not $printed) {
    $graphics.CopyFromScreen($rect.Left, $rect.Top, 0, 0, $bitmap.Size)
  }
  $bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
  $colors = @{}
  for ($y = 8; $y -lt $height; $y += [Math]::Max(1, [int]($height / 24))) {
    for ($x = 8; $x -lt $width; $x += [Math]::Max(1, [int]($width / 24))) {
      $colors[$bitmap.GetPixel($x, $y).ToArgb()] = $true
    }
  }
  $graphics.Dispose()
  $bitmap.Dispose()
  if ($colors.Count -lt 4) { throw "Capture looks blank: $path" }
  Write-Host "Saved $path ($width x $height)"
}

function Invoke-NamedButton($window, [string[]]$names) {
  $all = $window.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
  foreach ($node in $all) {
    if ($node.Current.ControlType.ProgrammaticName -ne 'ControlType.Button') { continue }
    foreach ($name in $names) {
      if ($node.Current.Name -like "*$name*") {
        $handle = [IntPtr]$node.Current.NativeWindowHandle
        [void][ZallaWin]::SendMessage($handle, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)
        return $node.Current.Name
      }
    }
  }
  throw "No button matched: $($names -join ', '). Window says: $(Get-WindowWords $window)"
}

function Stop-Setup {
  Get-Process | Where-Object { $_.ProcessName -match 'Zalla|Uninstall' } | Stop-Process -Force -ErrorAction SilentlyContinue
}

try {
  Stop-Setup
  $process = Start-Process -FilePath $setup.FullName -PassThru
  $installer = Wait-TopWindow 'Zalla Setup' 30
  Start-Sleep -Milliseconds 600
  $welcomeWords = Get-WindowWords $installer
  if ($welcomeWords -notmatch 'Welcome to Zalla') { throw "Welcome page was not showing. Saw: $welcomeWords" }
  Save-Window $installer (Join-Path $out 'installer-welcome.png')

  $clicked = Invoke-NamedButton $installer @('Next')
  Write-Host "Clicked $clicked"
  Start-Sleep -Milliseconds 700
  $process.Refresh()
  Write-Host "After Next: title='$($process.MainWindowTitle)' handle=$($process.MainWindowHandle) exited=$($process.HasExited)"
  $progressSaved = $false
  $finishSaved = $false
  $lastWords = ''
  $deadline = (Get-Date).AddSeconds(45)
  while ((Get-Date) -lt $deadline) {
    if ($process.HasExited) { throw "The installer closed. Exit code $($process.ExitCode). Last text: $lastWords" }
    $installer = Get-ProcessWindow $process
    if (-not $installer) { $installer = Get-TopWindow 'Zalla Setup' }
    if (-not $installer) { Start-Sleep -Milliseconds 120; continue }
    $words = Get-WindowWords $installer
    $lastWords = $words
    if ($words -match 'Installing Zalla' -and -not $progressRich) {
      Save-Window $installer (Join-Path $out 'installer-progress.png')
      $progressSaved = $true
      $progressRich = $true
    } elseif (-not $progressSaved -and $words -notmatch 'Welcome to Zalla' -and $words -notmatch 'Zalla is ready|Start browsing') {
      Save-Window $installer (Join-Path $out 'installer-progress.png')
      $progressSaved = $true
    }
    if ($words -notmatch 'Welcome to Zalla' -and $words -notmatch 'Zalla is ready|Start browsing') {
      if ($words -match 'completed successfully') {
        try { Invoke-NamedButton $installer @('Next') | Out-Null } catch { Write-Host $_ }
      }
    }
    if ($words -match 'Zalla is ready|Start browsing') {
      Start-Sleep -Milliseconds 400
      $installer = Get-ProcessWindow $process
      if (-not $installer) { $installer = Get-TopWindow 'Zalla Setup' }
      Save-Window $installer (Join-Path $out 'installer-finish.png')
      $finishSaved = $true
      break
    }
    Start-Sleep -Milliseconds 120
  }
  if (-not $progressSaved) { throw "The install progress page was not captured. Last text: $lastWords" }
  if (-not $finishSaved) { throw "The install finish page was not captured. Last text: $lastWords" }

  Invoke-NamedButton $installer @('Finish') | Out-Null
  Start-Sleep -Seconds 3
  Get-Process Zalla -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

  $uninstaller = Join-Path $env:LOCALAPPDATA 'Programs\Zalla\Uninstall Zalla.exe'
  if (-not (Test-Path $uninstaller)) { throw "Uninstaller not found at $uninstaller" }
  $unproc = Start-Process -FilePath $uninstaller -PassThru
  $remove = Wait-TopWindow 'Zalla Uninstall' 30
  Start-Sleep -Milliseconds 600
  $bye = Get-WindowWords $remove
  if ($bye -notmatch 'Before you go') { throw "Uninstall welcome was not showing. Saw: $bye" }
  Save-Window $remove (Join-Path $out 'uninstaller-welcome.png')
  Invoke-NamedButton $remove @('Uninstall', 'Next') | Out-Null
  Start-Sleep -Milliseconds 350

  $progressSaved = $false
  $finishSaved = $false
  $deadline = (Get-Date).AddSeconds(40)
  while ((Get-Date) -lt $deadline) {
    if ($unproc.HasExited -and -not $finishSaved) { break }
    $remove = Get-ProcessWindow $unproc
    if (-not $remove) { $remove = Get-TopWindow 'Zalla Uninstall' }
    if (-not $remove) { Start-Sleep -Milliseconds 150; continue }
    $words = Get-WindowWords $remove
    if (-not $progressSaved -and $words -notmatch 'Before you go' -and $words -notmatch 'Zalla has left') {
      Save-Window $remove (Join-Path $out 'uninstaller-progress.png')
      $progressSaved = $true
    }
    if ($words -match 'Zalla has left') {
      Start-Sleep -Milliseconds 400
      $remove = Get-ProcessWindow $unproc
      if (-not $remove) { $remove = Get-TopWindow 'Zalla Uninstall' }
      if ($remove) {
        Save-Window $remove (Join-Path $out 'uninstaller-finish.png')
        $finishSaved = $true
        try { Invoke-NamedButton $remove @('Close', 'Finish', 'Next') | Out-Null } catch { Write-Host $_ }
      }
      break
    }
    Start-Sleep -Milliseconds 150
  }
  if (-not $progressSaved) { Write-Host 'The uninstall progress page was not captured.' }
  if (-not $finishSaved) { Write-Host 'The uninstall finish page was not captured.' }
}
finally {
  Stop-Setup
}
