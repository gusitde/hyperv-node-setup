# Step 16 of chapter 2 for real, line X-9 (S-ACROSS-101 to -104): a role of the cluster that the VMs leave, that was stopped, hides its VM
# from Hyper-V, so no list of the step has it. The scan names such a role. The stand-ins: Helpers/Extra.Across.ps1 and
# Helpers/Extra.AcrossCut.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Three = '33333333-3333-4333-8333-333333333333'
    function script:Invoke-HiddenRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-HiddenText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-HiddenPage {
        $html = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html'))
        return ($html -replace '<[^>]+>', ' ' -replace '&#39;', "'" -replace '\s+', ' ')
    }
    # AZL-OLD has a role for a VM that none of its nodes shows: the role was stopped.
    function script:Add-HiddenRole { $global:HVAcross.Roles['AZL-OLD'][$script:Three] = 'APP-VM-03' }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: a VM that its stopped role hides is named by the scan' {
    BeforeEach { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }

    # Given the cluster that the VMs leave has a role that was stopped, so that no node shows its VM; When the scan is read, the page is
    # written and another VM is marked; Then line X-9 reads MISSING with the role, its state and its node, and says that the role is to be
    # started, the row of the scan and the page say it too, and the VM that was marked moves all the same; So that nobody believes that a
    # cluster is empty while a VM is left on it; As measured by the lines, the page and the record of the moves.
    It 'S-ACROSS-101: a role that was stopped is named with its state and its node, and holds back no other VM' {
        Add-HiddenRole
        $null = Invoke-HiddenRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $text = Get-HiddenText
        $text | Should -Match ([regex]::Escape('X-9 MISSING: 1 role(s) of AZL-OLD hide their VM: APP-VM-03 (Offline, on AZL-N1)'))
        $text | Should -Match 'Start the role in the cluster \(its VM can be shut down afterwards\), then run the scan again\.'
        $text | Should -Match 'not OK: X-9 MISSING'
        $page = Get-HiddenPage
        $page | Should -Match 'Every VM in the care of the cluster that the VMs leave is in this list'
        $page | Should -Match ([regex]::Escape('APP-VM-03 (Offline, on AZL-N1)'))
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -Match '\Amoved by copy'
    }

    # Given no role of that cluster hides its VM; When the scan is read; Then line X-9 reads OK; So that an empty list of hidden roles is
    # said and not left open; As measured by the line and the row of the scan.
    It 'S-ACROSS-102: with every VM shown the line reads OK' {
        $global:HVAcross.Mark = @()
        $null = Invoke-HiddenRun -Answers 'y'
        Get-HiddenText | Should -Match 'OK X-9 no role of AZL-OLD hides its VM'
        Get-HiddenText | Should -Not -Match 'not OK:'
    }

    # Given the roles of that cluster cannot be read; When the scan is read; Then line X-9 reads NOT CHECKED with the reason, never "none",
    # and the scan goes on to its lists; So that what was not read is not taken for good; As measured by the line and the lists.
    It 'S-ACROSS-103: roles that could not be read are NOT CHECKED with the reason, and the scan goes on' {
        $global:HVAcross.Mark = @()
        $global:HVAcross.RolesFail = @('AZL-OLD')
        $null = Invoke-HiddenRun -Answers 'y'
        $text = Get-HiddenText
        $text | Should -Match ([regex]::Escape('the roles of AZL-OLD could not be read: Access is denied'))
        $text | Should -Match 'X-9 NOT CHECKED'
        $text | Should -Match '2 VM\(s\) can move'
    }

    # Given a node of that cluster was not read, and its running VM has a role; When the scan is read; Then line X-9 does not call that
    # role hidden, and reads NOT CHECKED: the VMs of that node are not in the list; and Given a role was stopped besides; Then it reads
    # MISSING with that role alone and names the node too; So that a role is called hidden only when it is; As measured by the line.
    It 'S-ACROSS-104: the VM of a node that was not read is not called hidden, and the list is not called complete' {
        $global:HVAcross.Mark = @()
        $row = New-HVAcrossRow -Name 'APP-VM-04' -Id '44444444-4444-4444-8444-444444444444' -On 'AZL-N2'
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($row)
        $global:HVAcross.Roles['AZL-OLD']["$($row.id)"] = 'APP-VM-04'
        $global:HVAcross.Closed445 = @('AZL-N2')
        $null = Invoke-HiddenRun -Answers 'y'
        $text = Get-HiddenText
        $text | Should -Match 'the VMs of AZL-N2 are not in it \(line X-3\)'
        $text | Should -Match 'X-9 NOT CHECKED'
        $text | Should -Not -Match 'hide their VM'
        $global:HVLines.Clear()
        $global:HVAcross.Asked = 0
        Add-HiddenRole
        $null = Invoke-HiddenRun -Answers 'y'
        $said = '1 role(s) of AZL-OLD hide their VM: APP-VM-03 (Offline, on AZL-N1); the VMs of AZL-N2 are not in it (line X-3)'
        Get-HiddenText | Should -Match ([regex]::Escape($said))
    }
}
