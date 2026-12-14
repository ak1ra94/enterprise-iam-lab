<#
.SYNOPSIS
    Read-only Active Directory and DNS health validation script for DC01 (corp.lab).

.DESCRIPTION
    Validates core Domain Controller readiness and hardening controls, outputting a
    structured PASS/FAIL summary table and returning exit code 0 when all checks pass
    or exit code 1 if any check fails:
      1. Critical AD services (NTDS, DNS, Netlogon, kdc) Running and set to Automatic.
      2. AD-integrated Primary DNS zone for the target domain.
      3. Single-homed DNS listener hardening restricted solely to the expected IP.
      4. Active Directory SRV record resolution (_ldap and _kerberos).
      5. Domain and Domain Controller reachability via ActiveDirectory cmdlets.

.PARAMETER DomainName
    DNS name of the Active Directory domain to validate. Defaults to 'corp.lab'.

.PARAMETER ExpectedDnsIp
    IPv4 address that the DNS Server service is expected to listen on exclusively.
    Defaults to '10.10.10.10'.

.EXAMPLE
    .\verify-domain-health.ps1
    Runs all health checks against corp.lab and expected DNS IP 10.10.10.10.

.EXAMPLE
    .\verify-domain-health.ps1 -DomainName 'corp.lab' -ExpectedDnsIp '10.10.10.10'
    Explicitly validates domain and listener configuration.

.NOTES
    Target Environment : Windows Server 2025 Domain Controller (DC01 / corp.lab)
    Execution Model    : Read-only verification script (Exit 0 = PASS, Exit 1 = FAIL)
#>

#Requires -Version 5.1

[CmdletBinding()]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$DomainName = 'corp.lab',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$ExpectedDnsIp = '10.10.10.10'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$results = New-Object System.Collections.Generic.List[PSCustomObject]

function Add-CheckResult {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Check,

        [Parameter(Mandatory = $true)]
        [bool]$Passed,

        [Parameter(Mandatory = $true)]
        [string]$Details
    )

    $results.Add([PSCustomObject]@{
        Check   = $Check
        Status  = if ($Passed) { 'PASS' } else { 'FAIL' }
        Details = $Details
    }) | Out-Null
}

# ---------------------------------------------------------------------------
# 1. Critical AD Services (NTDS, DNS, Netlogon, kdc)
# ---------------------------------------------------------------------------
$criticalServices = @('NTDS', 'DNS', 'Netlogon', 'kdc')

foreach ($serviceName in $criticalServices) {
    try {
        $svc = Get-Service -Name $serviceName -ErrorAction Stop
        $cimSvc = Get-CimInstance -ClassName Win32_Service -Filter "Name='$serviceName'" -ErrorAction Stop

        $isRunning   = ($svc.Status -eq [System.ServiceProcess.ServiceControllerStatus]::Running)
        $isAutomatic = ($cimSvc.StartMode -eq 'Auto')
        $passed      = $isRunning -and $isAutomatic

        Add-CheckResult -Check "Service: $serviceName" `
            -Passed $passed `
            -Details "Status=$($svc.Status); StartMode=$($cimSvc.StartMode)"
    }
    catch {
        Add-CheckResult -Check "Service: $serviceName" `
            -Passed $false `
            -Details "Error querying service: $($_.Exception.Message)"
    }
}

# ---------------------------------------------------------------------------
# 2. AD-Integrated Primary DNS Zone
# ---------------------------------------------------------------------------
try {
    $zone = Get-DnsServerZone -Name $DomainName -ErrorAction Stop
    $passed = ($zone.ZoneType -eq 'Primary') -and ($zone.IsDsIntegrated -eq $true)

    Add-CheckResult -Check "DNS Zone: $DomainName" `
        -Passed $passed `
        -Details "ZoneType=$($zone.ZoneType); IsDsIntegrated=$($zone.IsDsIntegrated)"
}
catch {
    Add-CheckResult -Check "DNS Zone: $DomainName" `
        -Passed $false `
        -Details "Error querying DNS zone: $($_.Exception.Message)"
}

# ---------------------------------------------------------------------------
# 3. Single-Homed DNS Listener Hardening
# ---------------------------------------------------------------------------
try {
    $dnsSetting = Get-DnsServerSetting -All -ErrorAction Stop
    $listenIps = @()

    if ($null -ne $dnsSetting.ListeningIpAddress) {
        $listenIps = @($dnsSetting.ListeningIpAddress | ForEach-Object { $_.ToString().Trim() } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }

    $passed = ($listenIps.Count -eq 1) -and ($listenIps[0] -eq $ExpectedDnsIp)
    $listenDisplay = if ($listenIps.Count -gt 0) { $listenIps -join ', ' } else { 'All Interfaces (unrestricted)' }

    Add-CheckResult -Check 'DNS Single-Homed Listener' `
        -Passed $passed `
        -Details "ListeningIPs=[$listenDisplay]; Expected=[$ExpectedDnsIp]"
}
catch {
    Add-CheckResult -Check 'DNS Single-Homed Listener' `
        -Passed $false `
        -Details "Error querying DNS server settings: $($_.Exception.Message)"
}

# ---------------------------------------------------------------------------
# 4. Active Directory SRV Record Resolution
# ---------------------------------------------------------------------------
$srvRecords = @(
    "_ldap._tcp.dc._msdcs.$DomainName",
    "_kerberos._tcp.dc._msdcs.$DomainName"
)

foreach ($srv in $srvRecords) {
    try {
        $resolved = @(Resolve-DnsName -Name $srv -Type SRV -Server $ExpectedDnsIp -ErrorAction Stop |
            Where-Object { $_.QueryType -eq 'SRV' })

        if ($resolved.Count -gt 0) {
            $targets = ($resolved | ForEach-Object { "$($_.NameTarget):$($_.Port)" }) -join ', '
            Add-CheckResult -Check "SRV: $srv" -Passed $true -Details "Resolved -> $targets"
        }
        else {
            Add-CheckResult -Check "SRV: $srv" -Passed $false -Details "No SRV records returned by $ExpectedDnsIp"
        }
    }
    catch {
        Add-CheckResult -Check "SRV: $srv" `
            -Passed $false `
            -Details "Resolution failed via ${ExpectedDnsIp}: $($_.Exception.Message)"
    }
}

# ---------------------------------------------------------------------------
# 5. Domain & Domain Controller Reachability
# ---------------------------------------------------------------------------
try {
    $domain = Get-ADDomain -Identity $DomainName -ErrorAction Stop
    $passed = ($domain.DNSRoot -ieq $DomainName) -and (-not [string]::IsNullOrWhiteSpace($domain.Forest))

    Add-CheckResult -Check 'AD Domain Reachability' `
        -Passed $passed `
        -Details "DNSRoot=$($domain.DNSRoot); NetBIOS=$($domain.NetBIOSName); Forest=$($domain.Forest)"
}
catch {
    Add-CheckResult -Check 'AD Domain Reachability' `
        -Passed $false `
        -Details "Get-ADDomain failed: $($_.Exception.Message)"
}

try {
    $dc = Get-ADDomainController -DomainName $DomainName -Discover -ErrorAction Stop
    $passed = (-not [string]::IsNullOrWhiteSpace($dc.HostName)) -and (-not [string]::IsNullOrWhiteSpace($dc.IPv4Address))

    Add-CheckResult -Check 'AD Domain Controller Discovery' `
        -Passed $passed `
        -Details "HostName=$($dc.HostName); IPv4=$($dc.IPv4Address); Site=$($dc.Site)"
}
catch {
    Add-CheckResult -Check 'AD Domain Controller Discovery' `
        -Passed $false `
        -Details "Get-ADDomainController failed: $($_.Exception.Message)"
}

# ---------------------------------------------------------------------------
# Output Summary & Exit Code
# ---------------------------------------------------------------------------
Write-Host "`n=== Enterprise IAM Lab: Domain Health Verification ($DomainName) ===" -ForegroundColor Cyan
$results | Format-Table -AutoSize

$failedCount = @($results | Where-Object { $_.Status -eq 'FAIL' }).Count
$passedCount = @($results | Where-Object { $_.Status -eq 'PASS' }).Count

if ($failedCount -eq 0) {
    Write-Host "Result: ALL CHECKS PASSED ($passedCount/$($results.Count))." -ForegroundColor Green
    exit 0
}
else {
    Write-Host "Result: $failedCount CHECK(S) FAILED ($passedCount/$($results.Count) passed)." -ForegroundColor Red
    exit 1
}
