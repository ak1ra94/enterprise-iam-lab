<#
.SYNOPSIS
    Read-only Active Directory security auditing script for DC01 (corp.lab).

.DESCRIPTION
    Collects key IAM and authentication security telemetry from a Domain Controller
    without making any modifications:
      1. Default Domain Password & Account Lockout Policy.
      2. Currently locked-out Active Directory accounts.
      3. Recent authentication and lockout events from the Security Event Log
         (Event IDs 4624, 4625, 4740, 4768, 4769).

    Optionally exports parsed Security Event Log records to a UTF-8 CSV file.

.PARAMETER HoursBack
    Number of hours prior to the current time to inspect in the Security Event Log.
    Valid range: 1 to 720. Defaults to 24.

.PARAMETER MaxEvents
    Maximum number of matching Security Event Log entries to retrieve. Defaults to 50.

.PARAMETER ExportCsvPath
    Optional file path to export parsed Security Event Log entries in UTF-8 CSV format.

.EXAMPLE
    .\audit-ad-security.ps1
    Audits password policy, locked-out accounts, and the last 24 hours of security events.

.EXAMPLE
    .\audit-ad-security.ps1 -HoursBack 48 -MaxEvents 100 -ExportCsvPath .\ad-security-audit.csv
    Audits the last 48 hours (up to 100 events) and exports parsed events to CSV.

.NOTES
    Target Environment : Windows Server 2025 Domain Controller (DC01 / corp.lab)
    Execution Model    : Read-only audit script
#>

#Requires -Version 5.1
#Requires -Modules ActiveDirectory

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateRange(1, 720)]
    [int]$HoursBack = 24,

    [Parameter()]
    [ValidateRange(1, 10000)]
    [int]$MaxEvents = 50,

    [Parameter()]
    [string]$ExportCsvPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Get-EventDataMap {
    param(
        [Parameter(Mandatory = $true)]
        [System.Diagnostics.Eventing.Reader.EventRecord]$EventRecord
    )

    $map = @{}
    $xml = [xml]$EventRecord.ToXml()

    if ($null -ne $xml.Event.EventData -and $null -ne $xml.Event.EventData.Data) {
        foreach ($node in $xml.Event.EventData.Data) {
            if ($null -ne $node.Name -and -not [string]::IsNullOrWhiteSpace($node.Name)) {
                $map[$node.Name] = $node.'#text'
            }
        }
    }

    return $map
}

function Get-MapValue {
    param(
        [hashtable]$Map,
        [string[]]$Keys
    )

    foreach ($key in $Keys) {
        if ($Map.ContainsKey($key) -and -not [string]::IsNullOrWhiteSpace($Map[$key]) -and $Map[$key] -ne '-') {
            return $Map[$key]
        }
    }

    return '-'
}

$eventLabels = @{
    4624 = 'Logon Success'
    4625 = 'Logon Failure'
    4740 = 'Account Lockout'
    4768 = 'Kerberos TGT Request'
    4769 = 'Kerberos Service Ticket'
}

# ---------------------------------------------------------------------------
# 1. Default Domain Password & Lockout Policy
# ---------------------------------------------------------------------------
Write-Host "`n=== 1. Default Domain Password & Lockout Policy ===" -ForegroundColor Cyan

$policy = Get-ADDefaultDomainPasswordPolicy
[PSCustomObject]@{
    LockoutThreshold          = $policy.LockoutThreshold
    LockoutDuration           = $policy.LockoutDuration
    LockoutObservationWindow  = $policy.LockoutObservationWindow
    MinPasswordLength         = $policy.MinPasswordLength
    ComplexityEnabled         = $policy.ComplexityEnabled
    MaxPasswordAge            = $policy.MaxPasswordAge
} | Format-Table -AutoSize

# ---------------------------------------------------------------------------
# 2. Currently Locked-Out Accounts
# ---------------------------------------------------------------------------
Write-Host "=== 2. Currently Locked-Out Accounts ===" -ForegroundColor Cyan

$lockedAccounts = @(Search-ADAccount -LockedOut -UsersOnly | Select-Object `
    SamAccountName,
    Name,
    Enabled,
    LockedOut,
    PasswordExpired,
    DistinguishedName)

if ($lockedAccounts.Count -eq 0) {
    Write-Host "No locked-out user accounts found." -ForegroundColor Green
}
else {
    $lockedAccounts | Format-Table -AutoSize
}

# ---------------------------------------------------------------------------
# 3. Security Event Log Inspection (4624, 4625, 4740, 4768, 4769)
# ---------------------------------------------------------------------------
$startTime = (Get-Date).AddHours(-$HoursBack)
$eventIds  = @(4624, 4625, 4740, 4768, 4769)

Write-Host "`n=== 3. Security Event Log (Last $HoursBack Hour(s), Max $MaxEvents Events) ===" -ForegroundColor Cyan

$rawEvents = @()
try {
    $rawEvents = @(Get-WinEvent -FilterHashtable @{
        LogName   = 'Security'
        Id        = $eventIds
        StartTime = $startTime
    } -MaxEvents $MaxEvents -ErrorAction Stop)
}
catch {
    if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') {
        $rawEvents = @()
    }
    else {
        throw
    }
}

$parsedEvents = New-Object System.Collections.Generic.List[PSCustomObject]

foreach ($evt in $rawEvents) {
    $data = Get-EventDataMap -EventRecord $evt

    $targetUser = Get-MapValue -Map $data -Keys @('TargetUserName', 'SubjectUserName')

    # Event 4740 records the caller computer name inside TargetDomainName
    if ($evt.Id -eq 4740) {
        $sourceComputer = Get-MapValue -Map $data -Keys @('TargetDomainName', 'WorkstationName')
    }
    else {
        $sourceComputer = Get-MapValue -Map $data -Keys @('WorkstationName')
    }

    $ipAddress = Get-MapValue -Map $data -Keys @('IpAddress')
    $label = if ($eventLabels.ContainsKey($evt.Id)) { $eventLabels[$evt.Id] } else { 'Security Event' }

    $parsedEvents.Add([PSCustomObject]@{
        Timestamp      = $evt.TimeCreated
        EventId        = $evt.Id
        EventLabel     = $label
        TargetUser     = $targetUser
        SourceComputer = $sourceComputer
        IpAddress      = $ipAddress
    }) | Out-Null
}

if ($parsedEvents.Count -eq 0) {
    Write-Host "No matching Security events (IDs: $($eventIds -join ', ')) found since $startTime." -ForegroundColor Yellow
}
else {
    $parsedEvents | Format-Table -AutoSize
}

# ---------------------------------------------------------------------------
# Optional CSV Export
# ---------------------------------------------------------------------------
if (-not [string]::IsNullOrWhiteSpace($ExportCsvPath)) {
    $parentDir = Split-Path -Path $ExportCsvPath -Parent
    if (-not [string]::IsNullOrWhiteSpace($parentDir) -and -not (Test-Path -Path $parentDir)) {
        New-Item -Path $parentDir -ItemType Directory -Force | Out-Null
    }

    $parsedEvents | Export-Csv -Path $ExportCsvPath -NoTypeInformation -Encoding UTF8
    Write-Host "Exported $($parsedEvents.Count) event record(s) to: $ExportCsvPath" -ForegroundColor Green
}
