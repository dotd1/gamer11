# Service presets

Three presets for the Windows services. Double-click one, check the list it shows, answer `y`, restart the PC.

| File | What it does |
| --- | --- |
| `Services - Steam games.bat` | Deadlock, CS2, THE FINALS, KovaaK's and other Steam games without Xbox sign-in. The Xbox services are off. |
| `Services - Xbox.bat` | The same, plus Xbox sign-in, the Xbox app, Game Pass, the Store and Windows Update. Also for Steam games that sign in to Xbox (Forza, Halo, Sea of Thieves). |
| `Services - Default.bat` | Stock Windows 11 start types for every service in the list: Xbox, printing, search and notifications come back too. |
| `Services - Undo.bat` | Back to how the services were before the first preset. |

- To look without changing anything: `.\Set-ServicePreset.ps1 -Preset Steam -WhatIf`
- The list of services is in `ServicePresets.psd1`, one line each with a value for every preset.
- Only start types change. Nothing is stopped or started, so a restart is needed.
- Not in any preset, so Default does not bring them back: anti-cheat, antivirus, telemetry, diagnostics, Edge update,
  NVIDIA and Hyper-V services, and services without a published stock value (DeviceAssociationBrokerSvc, McmSvc, P9RdrService, PlutonQcService, PrintDeviceConfigurationService, PrintScanBrokerService, WSAIFabricSvc).
- Windows Update: Xbox and Default set its service (`wuauserv`) to Manual, Steam disables it. Policies are not touched.
  **On this PC, Store and Game Pass installs will most likely still fail with the Xbox preset**: the policies
  `DisableWindowsUpdateAccess`, `DoNotConnectToWindowsUpdateInternetLocations` and a fake `WUServer` block them (under
  `HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate`).
- Game Bar recording stays off while the policy `AllowGameDVR` is 0, as it is on this PC.
- Bluetooth, Wi-Fi, shared folders and Remote Desktop stay as they are in every preset. On this PC their drivers are
  disabled as well, so Default does not bring them back.
- Xbox controllers need the Xbox preset: Steam keeps their driver (`xboxgip`) off.
- This is not in `catalog\` on purpose: the Steam preset turns off services that the Gaming=On build protects.
