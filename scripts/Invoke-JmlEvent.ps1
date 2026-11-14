<#
.SYNOPSIS
    Runs one joiner, mover or leaver event in Active Directory for the Lakeview Health lab.

.DESCRIPTION
    AD is the source of truth. Entra Cloud Sync carries each change to Entra ID, and the
    DYN-Clinical-Staff dynamic group adds or removes the user on its own.
    Supports -WhatIf. Prints the distinguished name to paste into Cloud Sync
    "Provision on demand" to skip the sync wait.

.EXAMPLE
    .\Invoke-JmlEvent.ps1 -EventType Joiner -SamAccountName nruiz -FirstName Nina -LastName Ruiz -Department Clinical -Title "Registered Nurse" -Manager ppatel -UpnSuffix contoso.onmicrosoft.com
    .\Invoke-JmlEvent.ps1 -EventType Mover  -SamAccountName nruiz -Department Billing -Title "Billing Specialist" -Manager ddunn
    .\Invoke-JmlEvent.ps1 -EventType Leaver -SamAccountName nruiz
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateSet('Joiner','Mover','Leaver')][string]$EventType,
    [Parameter(Mandatory)][string]$SamAccountName,
    [string]$FirstName,
    [string]$LastName,
    [string]$Department,
    [string]$Title,
    [string]$Manager,
    [string]$UpnSuffix,
    [string]$RootOu = 'OU=Hospital,DC=lab,DC=local'
)

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

switch ($EventType) {
    'Joiner' {
        foreach ($p in 'FirstName','LastName','Department','Title','UpnSuffix') {
            if (-not $PSBoundParameters[$p]) { throw "Joiner needs -$p" }
        }
        $path = "OU=$Department,$RootOu"
        if ($PSCmdlet.ShouldProcess($SamAccountName, "Create user in $path")) {
            $params = @{
                Name                  = "$FirstName $LastName"
                GivenName             = $FirstName
                Surname               = $LastName
                DisplayName           = "$FirstName $LastName"
                SamAccountName        = $SamAccountName
                UserPrincipalName     = "$SamAccountName@$UpnSuffix"
                Department            = $Department
                Title                 = $Title
                Company               = 'Lakeview Health (lab)'
                Path                  = $path
                AccountPassword       = (Read-Host -AsSecureString "Temporary password for $SamAccountName")
                ChangePasswordAtLogon = $true
                Enabled               = $true
            }
            if ($Manager) { $params.Manager = $Manager }
            New-ADUser @params
            Add-ADGroupMember -Identity "GG-$Department" -Members $SamAccountName
        }
    }
    'Mover' {
        if (-not $Department) { throw 'Mover needs -Department' }
        $user = Get-ADUser $SamAccountName -Properties Department, MemberOf
        $old  = $user.Department
        if ($PSCmdlet.ShouldProcess($SamAccountName, "Move from $old to $Department")) {
            $set = @{ Identity = $SamAccountName; Department = $Department }
            if ($Title)   { $set.Title = $Title }
            if ($Manager) { $set.Manager = $Manager }
            Set-ADUser @set
            if ($old) { Remove-ADGroupMember -Identity "GG-$old" -Members $SamAccountName -Confirm:$false }
            Add-ADGroupMember -Identity "GG-$Department" -Members $SamAccountName
            $user | Move-ADObject -TargetPath "OU=$Department,$RootOu"
        }
    }
    'Leaver' {
        if ($PSCmdlet.ShouldProcess($SamAccountName, 'Disable account (keep it for audit, delete later)')) {
            Disable-ADAccount -Identity $SamAccountName
            Set-ADUser $SamAccountName -Description "Disabled $(Get-Date -Format yyyy-MM-dd) (leaver)"
        }
    }
}

if (-not $WhatIfPreference) {
    $dn = (Get-ADUser $SamAccountName).DistinguishedName
    Write-Host "`nDone. For Cloud Sync provision on demand, use:" -ForegroundColor Green
    Write-Host $dn
}
