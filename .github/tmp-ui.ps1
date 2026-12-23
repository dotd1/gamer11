# Runs inside the guest, on its desktop.
param([string]$What)
Add-Type -Name K -Namespace W -MemberDefinition '[DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, System.UIntPtr e);'
function Key($k) { [W.K]::keybd_event($k, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 60; [W.K]::keybd_event($k, 0, 2, [UIntPtr]::Zero); Start-Sleep -Milliseconds 60 }
if ($What -eq 'menu') { Start-Process explorer.exe '/select,C:\demo\notes.txt'; Start-Sleep 8; Key 0x5D }   # the menu key
if ($What -eq 'esc') { Key 0x1B; Key 0x1B }
if ($What -eq 'sticky') { 1..5 | ForEach-Object { Key 0xA0 } }
if ($What -eq 'start') { Key 0x5B }
