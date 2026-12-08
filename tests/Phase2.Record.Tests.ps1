# The delegation record holds what the write really changed, not what the dry run planned. A name that
# someone else added between the dry run and the yes is not in "added"; a setting that was on by then gives flagSet false (the undo of
# the guide turns "added" into -Remove and flagSet into -TrustedToAuthForDelegation $false). Add-DirectoryDelegation returns
# @{ Added; FlagSet }; its mock in Helpers/Extra.Review.ps1 does the same. Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Names = @('cifs/AZL-N1', 'cifs/azl-n1.corp.example', 'Microsoft Virtual System Migration Service/AZL-N1',
        'Microsoft Virtual System Migration Service/azl-n1.corp.example')
    # Set-LinkAccount for the account AZL-N1: the plan says four names and the flag.
    $script:Write = {
        $link = @{ HostName = 'HV-NODE-01'; Domain = 'corp.example'; Server = 'dc01.corp.example' }
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = $script:Names; Flag = $true }
        $ctx = @{ Link = $link; Done = @() }
        Set-LinkAccount -Ctx $ctx -Change $change
        return $ctx
    }
}
AfterAll { Clear-HVExtraReview; Restore-HVEnvironment }

Describe 'Set-LinkAccount: the record holds what the write changed' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
    }

    It 'nothing changed in between: all four names and the flag are in the record' {
        $ctx = & $script:Write
        $r = @(Get-HVRecord)
        $r.Count | Should -Be 1
        $r[0].account | Should -Be 'AZL-N1'
        @($r[0].added) | Should -Be $script:Names
        $r[0].flagSet | Should -BeTrue
        $r[0].server | Should -Be 'dc01.corp.example'
        $ctx.Done | Should -Be @('AZL-N1')
        (Get-HVLineMatch '^OK written to AZL-N1$').Count | Should -Be 1
    }
    It 'two names were added by someone else between the dry run and the yes: only the other two are in "added"' {
        $global:HVWorld.AD['AZL-N1'].Targets = @($script:Names[0], $script:Names[2])
        $null = & $script:Write
        $r = @(Get-HVRecord)
        @($r[0].added) | Should -Be @($script:Names[1], $script:Names[3])
        $r[0].flagSet | Should -BeTrue
    }
    It 'the setting was switched on by then: flagSet is false, the names are still recorded' {
        $global:HVWorld.AD['AZL-N1'].Uac = [int64]$global:HVWorld.AD['AZL-N1'].Uac -bor 0x1000000
        $null = & $script:Write
        $r = @(Get-HVRecord)
        $r[0].flagSet | Should -BeFalse
        @($r[0].added) | Should -Be $script:Names
    }
    It 'everything was there by then: the record says that this write changed nothing' {
        $global:HVWorld.AD['AZL-N1'].Targets = @($script:Names)
        $global:HVWorld.AD['AZL-N1'].Uac = [int64]$global:HVWorld.AD['AZL-N1'].Uac -bor 0x1000000
        $null = & $script:Write
        $r = @(Get-HVRecord)
        $r.Count | Should -Be 1
        @($r[0].added).Count | Should -Be 0
        $r[0].flagSet | Should -BeFalse
    }
    It 'a write that gives no account of itself is recorded as planned (the plan is what it was asked to do)' {
        $global:HVAdIgnore = $true
        $null = & $script:Write
        $r = @(Get-HVRecord)
        @($r[0].added) | Should -Be $script:Names
        $r[0].flagSet | Should -BeTrue
    }
    It 'a refusal records nothing' {
        $global:HVAdRefusal = 'Insufficient access rights to perform the operation.'
        $global:HVWorld.AdFail = '*'
        { & $script:Write } | Should -Throw '*Active Directory refused the change of the computer account AZL-N1*'
        @(Get-HVRecord).Count | Should -Be 0
    }
}

Describe 'Phase 2: the record of a whole run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
    }

    It 'four entries: 12 names and the flag for this host, 4 names and the flag for each node' {
        Invoke-HVLinkRun | Should -Be 0
        $r = @(Get-HVRecord)
        @($r | ForEach-Object account) | Should -Be @('HV-NODE-01', 'AZL-N1', 'AZL-N2', 'AZL-N3')
        @($r | ForEach-Object { @($_.added).Count }) | Should -Be @(12, 4, 4, 4)
        @($r | ForEach-Object flagSet) | Should -Be @($true, $true, $true, $true)
    }
    It 'a second host switched the setting on and added two names of AZL-N2 during the run: the record of AZL-N2 says so' {
        Mock Add-DirectoryDelegation {
            Add-HVCall 'Add-DirectoryDelegation'
            if ($Name -eq 'AZL-N2') {
                $global:HVWorld.AD['AZL-N2'].Targets = @($Spns | Select-Object -First 2)
                $global:HVWorld.AD['AZL-N2'].Uac = [int64]$global:HVWorld.AD['AZL-N2'].Uac -bor 0x1000000
            }
            Set-HVDelegation -Name $Name -Spns $Spns -Flag $Flag
        }
        Invoke-HVLinkRun | Should -Be 0
        $r = @(Get-HVRecord)
        $n2 = @($r | Where-Object { $_.account -eq 'AZL-N2' })[0]
        @($n2.added).Count | Should -Be 2
        $n2.flagSet | Should -BeFalse
        $n1 = @($r | Where-Object { $_.account -eq 'AZL-N1' })[0]
        @($n1.added).Count | Should -Be 4
        $n1.flagSet | Should -BeTrue
    }
}

Describe 'The mock of Add-DirectoryDelegation returns what the real one returns' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Install-HVMocksExtraReview
        Add-HVCluster -W $global:HVWorld
    }

    It 'a hashtable with the names it added and whether it switched the setting on' {
        $got = Add-DirectoryDelegation -Name 'AZL-N1' -Domain 'corp.example' -Spns $script:Names -Flag $true -Server 'dc01.corp.example'
        $got | Should -BeOfType [hashtable]
        @($got.Added) | Should -Be $script:Names
        $got.FlagSet | Should -BeTrue
    }
    It 'asked again for the same names it adds nothing and switches nothing on' {
        $null = Add-DirectoryDelegation -Name 'AZL-N1' -Domain 'corp.example' -Spns $script:Names -Flag $true -Server 'dc01.corp.example'
        $got = Add-DirectoryDelegation -Name 'AZL-N1' -Domain 'corp.example' -Spns $script:Names -Flag $true -Server 'dc01.corp.example'
        @($got.Added).Count | Should -Be 0
        $got.FlagSet | Should -BeFalse
    }
}
