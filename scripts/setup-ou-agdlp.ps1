<#
.SYNOPSIS
    Idempotently provisions the Enterprise IAM Lab OU hierarchy, AGDLP security groups,
    and NTFS/SMB share permissions on DC01 (corp.lab).

.DESCRIPTION
    Reproduces the Project 1 Active Directory governance baseline in an idempotent manner:
      1. Creates the 10-OU corporate hierarchy under OU=Corp,<DomainDN> with accidental
         deletion protection enabled.
      2. Creates Global role groups (GG_Financeiro, GG_HelpDesk) and the Domain Local
         resource group (DL_Pasta_Financeiro_RW), nesting GG_Financeiro into
         DL_Pasta_Financeiro_RW per AGDLP best practices.
      3. Creates the shared directory, disables broad inherited NTFS permissions while
         preserving SYSTEM and Administrators FullControl, grants Modify NTFS permissions
         to the Domain Local group, and publishes the SMB share with Authenticated Users
         Change access so NTFS enforces granular AGDLP authorization.

    Supports -WhatIf and -Confirm via ShouldProcess. Contains no hardcoded credentials.

.PARAMETER DomainDN
    Distinguished Name of the target Active Directory domain. Defaults to 'DC=corp,DC=lab'.

.PARAMETER SharePath
    Local filesystem path on the server for the Financeiro share. Defaults to 'C:\Shares\Financeiro'.

.PARAMETER ShareName
    SMB share name to expose on the server. Defaults to 'Financeiro'.

.EXAMPLE
    .\setup-ou-agdlp.ps1
    Provisions the default OU hierarchy, AGDLP groups, and C:\Shares\Financeiro share in corp.lab.

.EXAMPLE
    .\setup-ou-agdlp.ps1 -WhatIf
    Previews all AD, NTFS, and SMB actions without applying changes.

.NOTES
    Target Environment : Windows Server 2025 Domain Controller (DC01 / corp.lab)
    Execution Model    : Reusable, idempotent reference automation (no credentials embedded)
#>

#Requires -Version 5.1
#Requires -Modules ActiveDirectory

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$DomainDN = 'DC=corp,DC=lab',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$SharePath = 'C:\Shares\Financeiro',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$ShareName = 'Financeiro'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$summary = New-Object System.Collections.Generic.List[PSCustomObject]

function Add-ActionResult {
    param(
        [string]$Category,
        [string]$Target,
        [string]$Status,
        [string]$Details
    )

    $summary.Add([PSCustomObject]@{
        Category = $Category
        Target   = $Target
        Status   = $Status
        Details  = $Details
    }) | Out-Null
}

function Ensure-OrganizationalUnit {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [string]$ParentPath
    )

    $targetDN = "OU=$Name,$ParentPath"
    $existing = Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $ParentPath -SearchScope OneLevel -ErrorAction SilentlyContinue

    if ($null -ne $existing) {
        if (-not $existing.ProtectedFromAccidentalDeletion) {
            if ($PSCmdlet.ShouldProcess($targetDN, 'Enable ProtectedFromAccidentalDeletion')) {
                Set-ADOrganizationalUnit -Identity $existing.DistinguishedName -ProtectedFromAccidentalDeletion $true
                Add-ActionResult -Category 'OU' -Target $targetDN -Status 'Updated' -Details 'Enabled accidental deletion protection'
            }
            else {
                Add-ActionResult -Category 'OU' -Target $targetDN -Status 'WhatIf' -Details 'Would enable accidental deletion protection'
            }
        }
        else {
            Add-ActionResult -Category 'OU' -Target $targetDN -Status 'Already Exists' -Details 'Protected from accidental deletion'
        }
        return
    }

    if ($PSCmdlet.ShouldProcess($targetDN, 'Create Organizational Unit')) {
        New-ADOrganizationalUnit -Name $Name -Path $ParentPath -ProtectedFromAccidentalDeletion $true
        Add-ActionResult -Category 'OU' -Target $targetDN -Status 'Created' -Details 'Protected from accidental deletion'
    }
    else {
        Add-ActionResult -Category 'OU' -Target $targetDN -Status 'WhatIf' -Details 'Would create OU with deletion protection'
    }
}

function Ensure-ADSecurityGroup {
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Name,

        [Parameter(Mandatory = $true)]
        [ValidateSet('Global', 'DomainLocal', 'Universal')]
        [string]$Scope,

        [Parameter(Mandatory = $true)]
        [string]$Path,

        [Parameter()]
        [string]$Description = ''
    )

    $existing = Get-ADGroup -Filter "SamAccountName -eq '$Name'" -ErrorAction SilentlyContinue
    if ($null -ne $existing) {
        Add-ActionResult -Category 'Group' -Target $Name -Status 'Already Exists' -Details "Scope=$Scope; Path=$($existing.DistinguishedName)"
        return
    }

    if ($PSCmdlet.ShouldProcess("$Name ($Scope) in $Path", 'Create AD Security Group')) {
        New-ADGroup -Name $Name `
            -SamAccountName $Name `
            -GroupCategory Security `
            -GroupScope $Scope `
            -Path $Path `
            -Description $Description
        Add-ActionResult -Category 'Group' -Target $Name -Status 'Created' -Details "Scope=$Scope; Path=$Path"
    }
    else {
        Add-ActionResult -Category 'Group' -Target $Name -Status 'WhatIf' -Details "Would create $Scope group in $Path"
    }
}

# Resolve NetBIOS domain name dynamically for NTFS identity references
$adDomain = Get-ADDomain -Identity $DomainDN
$netBiosDomain = $adDomain.NetBIOSName

Write-Verbose "Target domain DN: $DomainDN (NetBIOS: $netBiosDomain)"

# ---------------------------------------------------------------------------
# 1. Organizational Unit (OU) Hierarchy (10 OUs)
# ---------------------------------------------------------------------------
$ouDefinitions = @(
    @{ Name = 'Corp';         Parent = $DomainDN },
    @{ Name = 'Users';        Parent = "OU=Corp,$DomainDN" },
    @{ Name = 'Financeiro';   Parent = "OU=Users,OU=Corp,$DomainDN" },
    @{ Name = 'TI';           Parent = "OU=Users,OU=Corp,$DomainDN" },
    @{ Name = 'Computers';    Parent = "OU=Corp,$DomainDN" },
    @{ Name = 'Workstations'; Parent = "OU=Computers,OU=Corp,$DomainDN" },
    @{ Name = 'Groups';       Parent = "OU=Corp,$DomainDN" },
    @{ Name = 'Global';       Parent = "OU=Groups,OU=Corp,$DomainDN" },
    @{ Name = 'DomainLocal';  Parent = "OU=Groups,OU=Corp,$DomainDN" },
    @{ Name = 'Privileged';   Parent = "OU=Corp,$DomainDN" }
)

foreach ($ou in $ouDefinitions) {
    Ensure-OrganizationalUnit -Name $ou.Name -ParentPath $ou.Parent
}

# ---------------------------------------------------------------------------
# 2. AGDLP Security Groups & Nesting
# ---------------------------------------------------------------------------
$globalGroupsOU      = "OU=Global,OU=Groups,OU=Corp,$DomainDN"
$domainLocalGroupsOU = "OU=DomainLocal,OU=Groups,OU=Corp,$DomainDN"

Ensure-ADSecurityGroup -Name 'GG_Financeiro' `
    -Scope 'Global' `
    -Path $globalGroupsOU `
    -Description 'Role group for Financeiro department users'

Ensure-ADSecurityGroup -Name 'GG_HelpDesk' `
    -Scope 'Global' `
    -Path $globalGroupsOU `
    -Description 'Role group for IT Help Desk personnel'

Ensure-ADSecurityGroup -Name 'DL_Pasta_Financeiro_RW' `
    -Scope 'DomainLocal' `
    -Path $domainLocalGroupsOU `
    -Description 'Resource group granting Read/Write (Modify) NTFS access to Financeiro share'

# Nest GG_Financeiro -> DL_Pasta_Financeiro_RW (idempotent check)
$dlGroup = Get-ADGroup -Filter "SamAccountName -eq 'DL_Pasta_Financeiro_RW'" -ErrorAction SilentlyContinue
$ggGroup = Get-ADGroup -Filter "SamAccountName -eq 'GG_Financeiro'" -ErrorAction SilentlyContinue

if ($null -ne $dlGroup -and $null -ne $ggGroup) {
    $currentMembers = @(Get-ADGroupMember -Identity $dlGroup.DistinguishedName -ErrorAction Stop)
    $alreadyMember = $currentMembers | Where-Object { $_.SamAccountName -eq 'GG_Financeiro' }

    if ($null -ne $alreadyMember) {
        Add-ActionResult -Category 'AGDLP Nesting' -Target 'GG_Financeiro -> DL_Pasta_Financeiro_RW' -Status 'Already Exists' -Details 'Global group already nested in Domain Local group'
    }
    elseif ($PSCmdlet.ShouldProcess('DL_Pasta_Financeiro_RW', 'Add member GG_Financeiro')) {
        Add-ADGroupMember -Identity $dlGroup.DistinguishedName -Members $ggGroup.DistinguishedName
        Add-ActionResult -Category 'AGDLP Nesting' -Target 'GG_Financeiro -> DL_Pasta_Financeiro_RW' -Status 'Created' -Details 'Nested Global group into Domain Local group'
    }
    else {
        Add-ActionResult -Category 'AGDLP Nesting' -Target 'GG_Financeiro -> DL_Pasta_Financeiro_RW' -Status 'WhatIf' -Details 'Would nest GG_Financeiro into DL_Pasta_Financeiro_RW'
    }
}
else {
    Add-ActionResult -Category 'AGDLP Nesting' -Target 'GG_Financeiro -> DL_Pasta_Financeiro_RW' -Status 'WhatIf' -Details 'Deferred because one or more groups do not yet exist'
}

# ---------------------------------------------------------------------------
# 3. Filesystem Directory & Hardened NTFS ACL (AGDLP)
# ---------------------------------------------------------------------------
if (-not (Test-Path -Path $SharePath -PathType Container)) {
    if ($PSCmdlet.ShouldProcess($SharePath, 'Create shared directory')) {
        New-Item -Path $SharePath -ItemType Directory -Force | Out-Null
        Add-ActionResult -Category 'Directory' -Target $SharePath -Status 'Created' -Details 'Created share root directory'
    }
    else {
        Add-ActionResult -Category 'Directory' -Target $SharePath -Status 'WhatIf' -Details 'Would create share root directory'
    }
}
else {
    Add-ActionResult -Category 'Directory' -Target $SharePath -Status 'Already Exists' -Details 'Share root directory present'
}

$dlIdentity = "$netBiosDomain\DL_Pasta_Financeiro_RW"

if (Test-Path -Path $SharePath -PathType Container) {
    $acl = Get-Acl -Path $SharePath

    $inheritFlags     = [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
    $propagationFlags = [System.Security.AccessControl.PropagationFlags]::None
    $allowType        = [System.Security.AccessControl.AccessControlType]::Allow

    $desiredRules = @(
        New-Object System.Security.AccessControl.FileSystemAccessRule(
            'NT AUTHORITY\SYSTEM',
            [System.Security.AccessControl.FileSystemRights]::FullControl,
            $inheritFlags,
            $propagationFlags,
            $allowType
        ),
        New-Object System.Security.AccessControl.FileSystemAccessRule(
            'BUILTIN\Administrators',
            [System.Security.AccessControl.FileSystemRights]::FullControl,
            $inheritFlags,
            $propagationFlags,
            $allowType
        ),
        New-Object System.Security.AccessControl.FileSystemAccessRule(
            $dlIdentity,
            [System.Security.AccessControl.FileSystemRights]::Modify,
            $inheritFlags,
            $propagationFlags,
            $allowType
        )
    )

    $broadPrincipals = @('BUILTIN\Users', 'NT AUTHORITY\Authenticated Users', 'Everyone')
    $hasBroadAce = @($acl.Access | Where-Object { $broadPrincipals -contains $_.IdentityReference.Value }).Count -gt 0

    $hasSystemFull = @($acl.Access | Where-Object {
        $_.IdentityReference.Value -eq 'NT AUTHORITY\SYSTEM' -and
        -not $_.IsInherited -and
        ($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::FullControl) -eq [System.Security.AccessControl.FileSystemRights]::FullControl -and
        $_.AccessControlType -eq $allowType
    }).Count -gt 0

    $hasAdminFull = @($acl.Access | Where-Object {
        $_.IdentityReference.Value -eq 'BUILTIN\Administrators' -and
        -not $_.IsInherited -and
        ($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::FullControl) -eq [System.Security.AccessControl.FileSystemRights]::FullControl -and
        $_.AccessControlType -eq $allowType
    }).Count -gt 0

    $hasDlModify = @($acl.Access | Where-Object {
        $_.IdentityReference.Value -eq $dlIdentity -and
        -not $_.IsInherited -and
        ($_.FileSystemRights -band [System.Security.AccessControl.FileSystemRights]::Modify) -eq [System.Security.AccessControl.FileSystemRights]::Modify -and
        $_.AccessControlType -eq $allowType
    }).Count -gt 0

    $isAclCompliant = $acl.AreAccessRulesProtected -and (-not $hasBroadAce) -and $hasSystemFull -and $hasAdminFull -and $hasDlModify

    if ($isAclCompliant) {
        Add-ActionResult -Category 'NTFS ACL' -Target $SharePath -Status 'Already Exists' -Details "Inheritance disabled; SYSTEM/Administrators FullControl; $dlIdentity Modify"
    }
    elseif ($PSCmdlet.ShouldProcess($SharePath, "Disable inheritance and apply AGDLP NTFS ACL ($dlIdentity Modify)")) {
        # Disable inheritance and strip inherited rules
        $acl.SetAccessRuleProtection($true, $false)

        # Remove any explicit broad user ACEs if previously added
        foreach ($rule in @($acl.Access)) {
            if ($broadPrincipals -contains $rule.IdentityReference.Value) {
                [void]$acl.RemoveAccessRule($rule)
            }
        }

        foreach ($desiredRule in $desiredRules) {
            $acl.SetAccessRule($desiredRule)
        }

        Set-Acl -Path $SharePath -AclObject $acl
        Add-ActionResult -Category 'NTFS ACL' -Target $SharePath -Status 'Updated' -Details "Inheritance disabled; SYSTEM/Administrators FullControl; $dlIdentity Modify"
    }
    else {
        Add-ActionResult -Category 'NTFS ACL' -Target $SharePath -Status 'WhatIf' -Details "Would disable inheritance and grant Modify to $dlIdentity"
    }
}
else {
    Add-ActionResult -Category 'NTFS ACL' -Target $SharePath -Status 'WhatIf' -Details 'Deferred because share directory does not yet exist'
}

# ---------------------------------------------------------------------------
# 4. SMB Share Provisioning
# ---------------------------------------------------------------------------
$existingShare = Get-SmbShare -Name $ShareName -ErrorAction SilentlyContinue
if ($null -ne $existingShare) {
    Add-ActionResult -Category 'SMB Share' -Target $ShareName -Status 'Already Exists' -Details "Path=$($existingShare.Path)"
}
elseif ($PSCmdlet.ShouldProcess($ShareName, "Create SMB share for $SharePath (Authenticated Users: Change)")) {
    New-SmbShare -Name $ShareName `
        -Path $SharePath `
        -ChangeAccess 'Authenticated Users' `
        -Description 'Financeiro department share governed by AGDLP NTFS permissions' | Out-Null
    Add-ActionResult -Category 'SMB Share' -Target $ShareName -Status 'Created' -Details "Path=$SharePath; ShareAccess='Authenticated Users:Change'"
}
else {
    Add-ActionResult -Category 'SMB Share' -Target $ShareName -Status 'WhatIf' -Details "Would create SMB share '$ShareName' at $SharePath"
}

# ---------------------------------------------------------------------------
# Summary Output
# ---------------------------------------------------------------------------
Write-Host "`n=== Enterprise IAM Lab: OU & AGDLP Provisioning Summary ===" -ForegroundColor Cyan
$summary | Format-Table -AutoSize
