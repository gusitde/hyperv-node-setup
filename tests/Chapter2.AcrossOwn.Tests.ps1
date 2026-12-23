# Step 16 of chapter 2 for real, part 8 (S-ACROSS-39, -40 and -44): sentences that were not true for the VM they were
# said of, seen in the runs of 23 December 2026. The page called the move "not ready" for the VM that every Azure Local
# has for itself, and called a VM with a warning not read; and task V.6 said of a VM that the wizard had shut down that
# it may be off on purpose. The stand-ins: Helpers/Extra.Across.ps1. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:One = '11111111-1111-4111-8111-111111111111'
    $script:Own = 'a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f6071829-control-plane-0-1a2b3c4d'
    $script:Folder = 'C:\ClusterStorage\UserStorage_1\APP-VM-01'
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Reset-Across { Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks }
    function script:Get-AcrossPage { return [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-move.html')) }
    # One more VM on AZL-N2, as the scan reads it: whether it is held back for its name is the wizard's own rule.
    function script:Add-AcrossNamed {
        param([string]$Name)
        $row = New-HVAcrossRow -Name $Name -Id '33333333-3333-4333-8333-333333333333' -On 'AZL-N2'
        $row.platform = [bool](Test-PlatformVMName $Name)
        $global:HVAcross.Rows = @($global:HVAcross.Rows) + @($row)
    }
    # The record of a run that was cut off while it copied APP-VM-01, which ran before; the VM is off on AZL-N1 now.
    # With -Later a second run of the step ended a move of that VM: it said then what was left of the first.
    function script:Set-AcrossCutOff {
        param([string]$State = 'Running', [switch]$Later)
        $row = @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0]
        $row.state = 'Off'; $row.running = $false; $row.clustered = $false
        $global:HVAcross.Roles['AZL-OLD'] = @{}
        $entry = [ordered]@{ id = $script:One; name = 'APP-VM-01'; fromCluster = 'AZL-OLD'; fromNode = 'AZL-N1'; fromFolder = $script:Folder
            toCluster = 'AZL-NEW'; toNode = 'AZN-01'; toFolder = $script:Folder; startedAt = '2026-12-20T10:00:00Z'; endedAt = ''; result = 'started'
            state = $State; role = 'APP-VM-01'; seconds = 0; kept = @() }
        $moves = @($entry)
        if ($Later) { $moves += [ordered]@{ id = $script:One; name = 'APP-VM-01'; endedAt = '2026-12-20T12:20:00Z'; result = 'not moved'; kept = @() } }
        [System.IO.File]::WriteAllText((Join-Path (Get-HVFolder) 'HyperV-Node.cluster-moves.json'), ([ordered]@{ moves = $moves } | ConvertTo-Json -Depth 6))
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: what is said of a VM is true for it' {
    BeforeEach { Reset-Across }

    # Given the cluster that the VMs leave runs the VM that Azure Local has for itself, and nothing stops the other VMs;
    # When the scan is read and the page is written; Then the line of that VM reads OK and says that it stays, the page
    # calls the move ready, and the row of the scan counts the VM apart; and Given a VM of the customer whose name only
    # looks like that (load-balancer-01), or a VM that a real finding stops; Then its line reads MISSING and says what
    # can be done; So that a cluster with nothing to set right is not called "not ready" for ever, and no VM of the
    # customer is left behind unseen; As measured by the page, the line of the VM and the result of the scan.
    It 'S-ACROSS-39: the VM that Azure Local has for itself stays, and does not make the page read "not ready"' {
        Add-AcrossNamed -Name $script:Own
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers 'y'
        $page = Get-AcrossPage
        $page | Should -Match ([regex]::Escape("$($script:Own) on AZL-N2 stays where it is"))
        $page | Should -Not -Match 'must be set right first'
        $page | Should -Not -Match 'Set it right, then run the scan again'
        $page | Should -Match "it stays: Azure Local(&#39;|')s own"
        $text = Get-AcrossText
        $text | Should -Match "2 VM\(s\) can move, 0 cannot as they are, 1 stay\(s\) \(Azure Local's own\)"
        $text | Should -Match '3 VM\(s\); 11 lines, 11 OK, 0 MISSING, 0 NOT CHECKED'
        Reset-Across
        $global:HVAcross.Mark = @()
        Add-AcrossNamed -Name 'load-balancer-01'
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossPage | Should -Match 'When it is a VM of your own, give it another name in Hyper-V and run the scan again'
        Get-AcrossText | Should -Match '2 VM\(s\) can move, 1 cannot as they are(?!, )'
        Get-AcrossText | Should -Match '3 VM\(s\); 11 lines, 10 OK, 1 MISSING, 0 NOT CHECKED'
        Reset-Across
        $global:HVAcross.Mark = @()
        @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0].sharedDisk = $true
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossPage | Should -Match 'Set it right, then run the scan again'
        Get-AcrossText | Should -Match '1 VM\(s\) can move, 1 cannot as they are(?!, )'
    }

    # Given APP-VM-01 ran, and a run was cut off after it had shut the VM down for its copy; When a later run has moved
    # the VM; Then task V.6 says that it ran until that move was cut off, and not that it may be off on purpose; and
    # Given a VM that was off before that run too, or one that a later run of the step has ended its move of; Then the
    # task says that it was off before its move; So that nobody leaves a VM down that only the wizard had turned off; As
    # measured by the question and the text of the task.
    It 'S-ACROSS-40: a VM that a move that was cut off had shut down is not called off on purpose' {
        Set-AcrossCutOff
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        $asked = Get-AcrossAsked
        $asked | Should -Match 'APP-VM-01 ran until the move of 2026-12-20T10:00:00Z was cut off: start it on AZN-01 of AZL-NEW now\?'
        $asked | Should -Match 'Why: that run had shut it down for its copy\.'
        $asked | Should -Not -Match 'may be off on purpose'
        @($global:HVAcross.Calls) | Should -Contain 'start APP-VM-01'
        Reset-Across
        Set-AcrossCutOff -State 'Off'
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', '', ''
        Get-AcrossAsked | Should -Match 'APP-VM-01 was off before its move: start it on AZN-01 of AZL-NEW now\?'
        Get-AcrossAsked | Should -Match 'Why: a VM that is off may be off on purpose'
        Reset-Across
        Set-AcrossCutOff -Later
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', '', ''
        Get-AcrossAsked | Should -Match 'APP-VM-01 was off before its move: start it on AZN-01 of AZL-NEW now\?'
    }

    # Given every line was read, and DC-01, a domain controller, carries a warning; When the page is written; Then its
    # card NOT CHECKED and its foot say that such a line has a warning, or could not be read; and the pages of the other
    # steps keep their words; So that nobody looks for a fault of the read where there is none; As measured by the pages.
    It 'S-ACROSS-44: the page does not say of a VM with a warning that it could not be read' {
        Add-AcrossNamed -Name 'DC-01'
        $global:HVAcross.Mark = @()
        $null = Invoke-AcrossRun -Answers 'y'
        Get-AcrossText | Should -Match '3 VM\(s\); 11 lines, 10 OK, 0 MISSING, 1 NOT CHECKED'
        $page = (Get-AcrossPage) -replace '\s+', ' '
        $page | Should -Match 'NOT CHECKED</div><div class="v">1</div><div class="s">has a warning, or could not be read</div>'
        $page | Should -Match 'a line that reads NOT CHECKED has a warning, or could not be read, and is never counted as OK\.'
        $line = New-ChapterTwoLine -Id 'A-1' -Text 'one' -Result 'NOT CHECKED' -Found 'x' -Do 'y'
        $parts = @(@{ Title = 'P'; Note = ''; Lines = @($line); Rows = @() })
        $other = (Get-ReportPageHtml -Page @{ Kind = 'K'; Title = 'T'; Meta = 'M' } -Parts $parts) -replace '\s+', ' '
        $other | Should -Match 'NOT CHECKED</div><div class="v">1</div><div class="s">could not be read</div>'
        $other | Should -Match 'a line that reads NOT CHECKED could not be read, and is never counted as OK\.'
    }
}
