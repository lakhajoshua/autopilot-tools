<#
.SYNOPSIS
    Lists Autopilot-registered devices and flags the ones that need attention.

.DESCRIPTION
    Read-only. Flags devices with no deployment profile assigned (they will get a default OOBE
    instead of your Autopilot experience) and devices registered more than -StaleDays ago that
    have never enrolled (often returned or lost hardware still holding a registration).

.EXAMPLE
    ./Get-AutopilotReport.ps1 -CsvPath ./autopilot-report.csv

.NOTES
    Graph scope: DeviceManagementServiceConfig.Read.All
#>
[CmdletBinding()]
param(
    [string]$CsvPath,
    [int]$StaleDays = 90
)

$ErrorActionPreference = 'Stop'
if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes 'DeviceManagementServiceConfig.Read.All' -NoWelcome
}

$uri = 'https://graph.microsoft.com/v1.0/deviceManagement/windowsAutopilotDeviceIdentities'
$devices = @()
do {
    $page = Invoke-MgGraphRequest -Method GET -Uri $uri
    $devices += $page.value
    $uri = $page.'@odata.nextLink'
} while ($uri)

$cutoff = (Get-Date).AddDays(-$StaleDays)
$report = foreach ($d in $devices) {
    $flags = @()
    if ($d.deploymentProfileAssignmentStatus -notmatch '^assigned') { $flags += 'No profile assigned' }
    $lastContact = if ($d.lastContactedDateTime) { [datetime]$d.lastContactedDateTime } else { $null }
    if ($d.enrollmentState -ne 'enrolled' -and (-not $lastContact -or $lastContact -lt $cutoff)) {
        $flags += "Not enrolled / no contact in $StaleDays+ days"
    }
    [pscustomobject]@{
        Serial        = $d.serialNumber
        Manufacturer  = $d.manufacturer
        Model         = $d.model
        GroupTag      = $d.groupTag
        Enrollment    = $d.enrollmentState
        ProfileStatus = $d.deploymentProfileAssignmentStatus
        LastContacted = $lastContact
        User          = $d.userPrincipalName
        Flags         = $flags -join '; '
    }
}

$flagged = @($report | Where-Object Flags)
Write-Host ("{0} Autopilot devices, {1} flagged." -f @($report).Count, $flagged.Count)
$report | Group-Object GroupTag | Sort-Object Count -Descending |
    Select-Object @{ n = 'GroupTag'; e = { if ($_.Name) { $_.Name } else { '(none)' } } }, Count |
    Format-Table -AutoSize | Out-Host

if ($CsvPath) { $report | Export-Csv -Path $CsvPath -NoTypeInformation -Encoding utf8; Write-Host "Saved to $CsvPath" }
$report
