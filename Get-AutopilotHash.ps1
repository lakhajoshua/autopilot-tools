<#
.SYNOPSIS
    Captures this device's Autopilot hardware hash into an import-ready CSV.

.DESCRIPTION
    Reads the hash from the MDM bridge WMI provider (no internet or modules needed), so it
    works during OOBE via Shift+F10. Appends to the CSV if it exists, so one file on a USB
    stick can collect many devices. Output format matches the Intune import:
    Device Serial Number,Windows Product ID,Hardware Hash,Group Tag

.EXAMPLE
    ./Get-AutopilotHash.ps1 -CsvPath E:\hashes.csv -GroupTag Engineering

.NOTES
    Must run elevated.
#>
[CmdletBinding()]
param(
    [string]$CsvPath = (Join-Path (Get-Location) "$env:COMPUTERNAME-autopilot.csv"),
    [string]$GroupTag = ''
)

$ErrorActionPreference = 'Stop'

$principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script from an elevated PowerShell session.'
}

$devDetail = Get-CimInstance -Namespace 'root/cimv2/mdm/dmmap' -ClassName 'MDM_DevDetail_Ext01' `
    -Filter "InstanceID='Ext' AND ParentID='./DevDetail'"
$hash   = $devDetail.DeviceHardwareData
$serial = (Get-CimInstance -ClassName Win32_BIOS).SerialNumber.Trim()

if (-not $hash) { throw 'Hardware hash is empty. Is this a supported Windows 10/11 edition?' }

# Intune's importer expects unquoted values; serial numbers and hashes never contain commas.
if (-not (Test-Path $CsvPath)) {
    'Device Serial Number,Windows Product ID,Hardware Hash,Group Tag' | Set-Content -Path $CsvPath -Encoding ascii
}
$existing = Get-Content -Path $CsvPath
if ($existing | Where-Object { $_ -like "$serial,*" }) {
    Write-Warning "Serial $serial is already in $CsvPath. Skipped."
    return
}
"$serial,,$hash,$GroupTag" | Add-Content -Path $CsvPath -Encoding ascii

Write-Host "Captured $serial ($((Get-CimInstance -ClassName Win32_ComputerSystem).Model)) -> $CsvPath"
