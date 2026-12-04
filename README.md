# autopilot-tools

Scripts for the Windows Autopilot device lifecycle: capturing hardware hashes, importing devices into Intune, and checking what's registered. They use Microsoft Graph, with no extra community modules needed.

| Script | What it does | Changes anything? |
|---|---|---|
| [`Get-AutopilotHash.ps1`](Get-AutopilotHash.ps1) | Captures the device's hardware hash into an import-ready CSV. Run it on the device. | No |
| [`Import-AutopilotDevices.ps1`](Import-AutopilotDevices.ps1) | Uploads a CSV of hashes to Autopilot with a group tag, waits for each import to finish, then syncs | Yes (`-WhatIf` supported) |
| [`Get-AutopilotReport.ps1`](Get-AutopilotReport.ps1) | Lists registered devices and flags ones with no profile assigned or never enrolled | No |

## Typical flow

```powershell
# On each device (admin PowerShell), or from a USB stick during OOBE (Shift+F10):
./Get-AutopilotHash.ps1 -CsvPath E:\hashes.csv -GroupTag 'Engineering'   # appends, so one CSV can hold many devices

# From an admin workstation:
./Import-AutopilotDevices.ps1 -CsvPath ./hashes.csv -WhatIf
./Import-AutopilotDevices.ps1 -CsvPath ./hashes.csv
./Get-AutopilotReport.ps1 -CsvPath ./autopilot-report.csv
```

Group tags let a dynamic Entra group, such as `(device.devicePhysicalIds -any _ -eq "[OrderID]:Engineering")`, pick devices up and assign the right deployment profile automatically.

## Graph scopes

- Import: `DeviceManagementServiceConfig.ReadWrite.All`
- Report: `DeviceManagementServiceConfig.Read.All`

## Licence

MIT
