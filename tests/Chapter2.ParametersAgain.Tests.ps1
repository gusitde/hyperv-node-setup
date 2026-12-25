# Step 9 of chapter 2 for a second cluster (S-PARAM-33 and S-PARAM-34): the parameters file still holds the cluster that
# was made before, which runs. Seen on 23 December 2026 with a cluster that played the old one of a customer: the text
# of the question said that the name of the cluster is proposed, and the question proposed the OU, the account, the vault
# and the witness of the old one. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # The answers of a whole run with one server that starts and two in the end, for the cluster $Name; the last four
    # answer the OU, the account, the vault and the witness ('' is Enter: the name in [ ] is kept).
    function script:Get-AgainAnswers {
        param([string]$Name, [string[]]$Names = @('', '', '', ''))
        return @('1', '2', $Name, '', '', '', '', 'azn-01', 'abc1234', '10.10.60.11', '10.10.50.11', 'azn-02', 'abc1235', '10.10.60.12',
            '10.10.50.12', '10.10.50.60', '1', '', '') + $Names + @('', '')
    }
    function script:Get-AgainFile { return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | ConvertFrom-Json) }
    function script:Get-AgainNames { $c = (Get-AgainFile).cluster; return "$($c.name)|$($c.unit)|$($c.deploymentAccount)|$($c.vault)|$($c.witness)" }
    function script:Get-AgainAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVKnown, HVOldRuns -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9 again, for another cluster' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        $net = @{ Address = '10.10.50.20'; Prefix = 24; Gateway = '10.10.50.1'; Dns = @('10.10.50.2', '10.10.50.3') }
        $global:HVKnown = @{ Domain = 'corp.example'; Network = $net; TimeZone = 'W. Europe Standard Time'; TimeServers = @('dc01.corp.example')
            None = @(); Unread = @() }
        Mock Get-ChapterTwoKnown { $global:HVKnown }
        # The OU of AZL-OLD comes with its deployment, after its names were given in the first run of the step.
        $global:HVOldRuns = $false
        Mock Get-ChapterTwoUnitsBelow { if ($global:HVOldRuns -and "$Place" -notmatch '\AOU=AZL-OLD,') { return @("OU=AZL-OLD,$Place") }; @() }
        Mock Get-ChapterTwoUnitComputers { @('AZO-01') }
        Mock Get-ChapterTwoUnitUsers { @() }
        Mock Test-ChapterTwoAzureWindow { $false }
        Set-HVGiveFile
    }

    # Given the parameters file holds the cluster AZL-OLD with the names that the wizard made from it; When task 9.2 runs
    # again and the new cluster is named AZL-NEW; Then the OU, the account, the vault and the witness are proposed as
    # they are made from AZL-NEW, and Enter keeps those; and Given the vault was typed otherwise (corp-secrets); Then it
    # stays proposed; and with the name AZL-OLD kept, every name of AZL-OLD is proposed as before; So that Enter never
    # gives the new cluster what the running one holds; As measured by the questions and the file.
    It 'S-PARAM-33: the names made from the name of the earlier cluster follow the new name' {
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name 'azl-old')
        Get-AgainNames | Should -Be 'AZL-OLD|AZL-OLD|azl-old-deploy|azl-old-kv|azloldwitness'
        $global:HVOldRuns = $true
        $global:HVConsole.Clear()
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name '')
        Get-AgainAsked | Should -Match 'The name of the new OU for the cluster, like AZL-CLU01 \[AZL-OLD\]'
        Get-AgainNames | Should -Be 'AZL-OLD|AZL-OLD|azl-old-deploy|azl-old-kv|azloldwitness'
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name '' -Names '', '', 'corp-secrets', '')
        $global:HVConsole.Clear()
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name 'azl-new')
        $asked = Get-AgainAsked
        $asked | Should -Match 'The name of the new OU for the cluster, like AZL-CLU01 \[AZL-NEW\]'
        $asked | Should -Match 'The name of the deployment account, like azl-deploy \[azl-new-deploy\]'
        $asked | Should -Match 'like azl-clu01-kv \[corp-secrets\].*like azlclu01witness \[azlnewwitness\]'
        Get-AgainNames | Should -Be 'AZL-NEW|AZL-NEW|azl-new-deploy|corp-secrets|azlnewwitness'
    }

    # Given the OU of AZL-OLD holds the computer accounts of its servers, and the parameters file names that OU; When the
    # new cluster is named AZL-NEW and AZL-OLD is typed as its OU; Then that name is refused with the reason and asked
    # again; and with the name AZL-OLD kept for the cluster it is taken, for it is then its own OU; So that a new cluster
    # never moves into the OU of the running one; As measured by the line and the file.
    It 'S-PARAM-34: the OU of the earlier cluster, with its servers in it, is not taken for another cluster' {
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name 'azl-old')
        $global:HVOldRuns = $true
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name '' -Names 'azl-old', '', '', '')
        (Get-HVLineMatch "^WARN 'azl-old' cannot be used").Count | Should -Be 0
        $null = Invoke-HVEntryRun -Key 9 -Ids '9.2' -Answers (Get-AgainAnswers -Name 'azl-new' -Names 'azl-old', '', '', '', '')
        @(Get-HVLineMatch "^WARN 'azl-old' cannot be used: an OU of that name is there already in this place").Count | Should -Be 1
        Get-AgainNames | Should -Be 'AZL-NEW|AZL-NEW|azl-new-deploy|azl-new-kv|azlnewwitness'
    }
}
