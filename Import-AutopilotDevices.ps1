<#
.SYNOPSIS
    Imports hardware hashes from a CSV into Windows Autopilot and waits for the result.

.DESCRIPTION
    For each row: posts an importedWindowsAutopilotDeviceIdentity, then polls until Intune
    reports complete or error, and prints the error name when one fails (for example
    ZtdDeviceAlreadyAssigned). Finishes with an Autopilot sync so profiles get assigned sooner.

.PARAMETER GroupTag
    Overrides the CSV's Group Tag column for every row.

.EXAMPLE
    ./Import-AutopilotDevices.ps1 -CsvPath ./hashes.csv -GroupTag Engineering -WhatIf

.NOTES
    Graph scope: DeviceManagementServiceConfig.ReadWrite.All
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][string]$CsvPath,
    [string]$GroupTag,
    [int]$TimeoutMinutes = 15
)

$ErrorActionPreference = 'Stop'
$base = 'https://graph.microsoft.com/v1.0/deviceManagement'

$rows = Import-Csv -Path $CsvPath
if (-not $rows) { throw "No rows in $CsvPath" }

if (-not $WhatIfPreference -and -not (Get-MgContext)) {
    Connect-MgGraph -Scopes 'DeviceManagementServiceConfig.ReadWrite.All' -NoWelcome
}

$pending = @()
foreach ($row in $rows) {
    $serial = $row.'Device Serial Number'
    $tag    = if ($PSBoundParameters.ContainsKey('GroupTag')) { $GroupTag } else { $row.'Group Tag' }

    if (-not $PSCmdlet.ShouldProcess($serial, "Import to Autopilot (group tag '$tag')")) { continue }

    $body = @{
        '@odata.type'      = '#microsoft.graph.importedWindowsAutopilotDeviceIdentity'
        serialNumber       = $serial
        hardwareIdentifier = $row.'Hardware Hash'
        groupTag           = $tag
        productKey         = ''
        state              = @{
            '@odata.type'        = 'microsoft.graph.importedWindowsAutopilotDeviceIdentityState'
            deviceImportStatus   = 'pending'
            deviceRegistrationId = ''
            deviceErrorCode      = 0
            deviceErrorName      = ''
        }
    }
    $created = Invoke-MgGraphRequest -Method POST -Uri "$base/importedWindowsAutopilotDeviceIdentities" `
        -Body ($body | ConvertTo-Json -Depth 5) -ContentType 'application/json'
    $pending += [pscustomobject]@{ Id = $created.id; Serial = $serial }
    Write-Host "Submitted $serial"
}

if (-not $pending) { return }

$deadline = (Get-Date).AddMinutes($TimeoutMinutes)
$results = @{}
while ($results.Count -lt $pending.Count -and (Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 15
    foreach ($p in $pending | Where-Object { -not $results.ContainsKey($_.Id) }) {
        $item  = Invoke-MgGraphRequest -Method GET -Uri "$base/importedWindowsAutopilotDeviceIdentities/$($p.Id)"
        $state = $item.state
        if ($state.deviceImportStatus -in 'complete', 'error') {
            $results[$p.Id] = [pscustomobject]@{
                Serial = $p.Serial
                Status = $state.deviceImportStatus
                Error  = $state.deviceErrorName
            }
        }
    }
    Write-Host ("{0}/{1} imports finished..." -f $results.Count, $pending.Count)
}

$report = $results.Values
$report | Format-Table -AutoSize | Out-Host
$timedOut = $pending.Count - $results.Count
if ($timedOut) { Write-Warning "$timedOut imports still processing after $TimeoutMinutes minutes. Check Intune later." }

# Ask Autopilot to sync so profile assignment starts now rather than on its own schedule.
Invoke-MgGraphRequest -Method POST -Uri "$base/windowsAutopilotSettings/sync" | Out-Null
Write-Host "Autopilot sync requested."

$report
