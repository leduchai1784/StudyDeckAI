$ErrorActionPreference = 'Stop'
$emulator = Join-Path $env:LOCALAPPDATA 'Android\Sdk\emulator\emulator.exe'
if (-not (Test-Path -LiteralPath $emulator)) {
    throw 'Android Emulator was not found in the default SDK location.'
}

Add-Type -AssemblyName System.Windows.Forms
if (-not ('PixelWindow' -as [type])) {
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class PixelWindow {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr window, int command);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr window, out Rect rect);
}
'@
}

$deadline = (Get-Date).AddSeconds(180)
$launcher = $null
$attempts = 0
do {
    $pixel = Get-Process qemu-system-x86_64 -ErrorAction SilentlyContinue |
        Where-Object { $_.MainWindowTitle -match 'Android Emulator - Pixel_7_Pro:' -and $_.MainWindowHandle -ne 0 } |
        Select-Object -First 1
    if ($pixel) {
        Start-Sleep -Seconds 2
        $pixel.Refresh()
        if ($pixel.HasExited -or $pixel.MainWindowHandle -eq 0) { $pixel = $null }
    }
    if (-not $pixel -and ($null -eq $launcher -or ($launcher.HasExited -and $launcher.ExitCode -ne 0))) {
        if ($attempts -ge 3) {
            throw 'Android Emulator could not start Pixel 7 Pro after three attempts.'
        }
        if ($attempts -gt 0) { Start-Sleep -Seconds 3 }
        $launcher = Start-Process -FilePath $emulator -ArgumentList '-avd', 'Pixel_7_Pro', '-no-snapshot-load', '-no-snapshot-save' -WindowStyle Normal -PassThru
        $attempts++
    }
    if (-not $pixel) { Start-Sleep -Seconds 1 }
} until ($pixel -or (Get-Date) -ge $deadline)

if (-not $pixel) {
    throw 'Pixel 7 Pro did not open a window within 180 seconds. Check Android Emulator.'
}

$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$height = [Math]::Min(900, $area.Height - 20)
$width = [Math]::Min(500, [Math]::Round($height * 5 / 9))
[void][PixelWindow]::ShowWindowAsync($pixel.MainWindowHandle, 9)
$restoreDeadline = (Get-Date).AddSeconds(5)
while ([PixelWindow]::IsIconic($pixel.MainWindowHandle) -and (Get-Date) -lt $restoreDeadline) {
    Start-Sleep -Milliseconds 100
}
if ([PixelWindow]::IsIconic($pixel.MainWindowHandle)) {
    throw 'Pixel 7 Pro is minimized and did not respond to the restore request.'
}
if (-not [PixelWindow]::SetWindowPos($pixel.MainWindowHandle, [IntPtr]::Zero, ($area.Left + 10), ($area.Top + 10), $width, $height, 0x0040)) {
    throw 'Pixel 7 Pro was started, but its window could not be moved.'
}
$stableDeadline = (Get-Date).AddSeconds(15)
do {
    Start-Sleep -Seconds 1
    $rect = New-Object PixelWindow+Rect
    if (-not [PixelWindow]::GetWindowRect($pixel.MainWindowHandle, [ref]$rect)) {
        throw 'Pixel 7 Pro window is no longer available.'
    }
    if (-not [PixelWindow]::IsIconic($pixel.MainWindowHandle) -and ($rect.Bottom -le $area.Top -or $rect.Top -ge $area.Bottom -or $rect.Right -le $area.Left -or $rect.Left -ge $area.Right)) {
        if (-not [PixelWindow]::SetWindowPos($pixel.MainWindowHandle, [IntPtr]::Zero, ($area.Left + 10), ($area.Top + 10), $width, $height, 0x0040)) {
            throw 'Pixel 7 Pro window moved off-screen and could not be restored.'
        }
    }
} until ((Get-Date) -ge $stableDeadline)
Write-Host 'Pixel 7 Pro window is on the primary screen.'
