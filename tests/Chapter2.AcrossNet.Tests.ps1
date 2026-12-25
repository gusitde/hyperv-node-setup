# Step 16 of chapter 2 for real, part 9 (S-ACROSS-41 to S-ACROSS-43): the network of a VM after its move from one cluster
# to another. On 23 December 2026 a VM ran on its new node and answered Hyper-V, and its Windows had given itself an
# address, as no DHCP service had one left for its new MAC address: task V.5 read OK. The stand-ins:
# Helpers/Extra.Across.ps1 (NewIps: what the VM reports after its move; Pings: the addresses that answer a ping).
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-AcrossRun { param([string[]]$Answers = @()) return (Invoke-HVEntryRun -Key 16 -Ids '16.2', '16.3', '16.4' -Answers $Answers) }
    function script:Get-AcrossText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossAsked { return (($global:HVConsole -join ' ') -replace '\s+', ' ') }
    function script:Get-AcrossRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { "$($_.Id)" -eq $Id })[0] }
    # A world where APP-VM-01 reports 10.0.0.21 before its move, and some addresses after it.
    function script:Reset-Across {
        param([string[]]$After = @(), [string[]]$Pings = @(), [string[]]$Before = @('10.0.0.21'))
        Reset-HV; Install-HVMocks; Set-HVAcross; Install-HVAcrossMocks
        @($global:HVAcross.Rows | Where-Object { $_.name -eq 'APP-VM-01' })[0].cards[0].Ips = @($Before)
        $global:HVAcross.NewIps = @($After); $global:HVAcross.Pings = @($Pings)
        Mock Get-AcrossDoor { '' }     # the VM takes no connection either (S-ACROSS-145 has one that does)
    }
}
AfterAll {
    Remove-Variable -Name HVAcross -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 16: the network of a VM after its move' {
    BeforeEach { Reset-Across; Mock Wait-ForValue { @(& $Read) } }

    # Given APP-VM-01 has the address 10.0.0.21, and no DHCP service gives it one after its move; When the step moves
    # it; Then a line says that an address is waited for and how long at most, a WARN line says that the VM runs without
    # its network and why, task V.5 and the row of the step read GAPS, the risk of task V.7 says to keep the old files,
    # and the record and the end of the run say it too; So that a production VM without a network is never called moved
    # and well; As measured by the lines, the text of task V.7, the record and the row.
    It 'S-ACROSS-41: a VM that gets no address on its new node is told as that, and nothing is called well' {
        Reset-Across -After '169.254.7.9'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        $text = Get-AcrossText
        $lost = 'WITHOUT its network: it had the address 10\.0\.0\.21 before the move and has none of its network now'
        $text | Should -Match 'INFO APP-VM-01 has the address 10\.0\.0\.21 now; none of them answers a ping from this server\.'
        $text | Should -Match 'INFO APP-VM-01 reports no address of its network yet: waiting for one, for at most 10 minutes \.\.\.'
        $text | Should -Match ("WARN APP-VM-01 runs on AZN-01 $lost\. No DHCP service gave it an address \(it gave itself 169\.254\.7\.9\)\. " +
            'Either the range of the service has no free address, .*, or the switch ports of AZN-01 do not carry its VLAN \(untagged\)\.')
        $text | Should -Match "WARN checked: APP-VM-01 is on AZN-01 of AZL-NEW alone, running, under the care of AZL-NEW; .* any more; $lost"
        Get-AcrossAsked | Should -Match 'Risk: APP-VM-01 runs WITHOUT its network \(task V\.5\): keep these files until it works\. It cannot be taken back'
        "$(@(Get-HVAcrossRecord)[0].result)" | Should -Match "^moved by copy \(it was away for 01:35\); $lost; its old disk files stay on AZL-N1"
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
    }

    # Given the VM gets another address on its new node, or keeps the one it had; When the step moves it; Then a line names
    # the address that it has now and the one before; Given an address answered a ping before the move; Then the old one
    # or the new one must answer again, and when none does, the row reads GAPS and names the VLAN; So that whoever moves
    # a VM knows under which address it is reached now; As measured by the lines and the row.
    It 'S-ACROSS-42: the address that the VM has now is named, and an address that answered a ping before must answer again' {
        Reset-Across -After '10.0.0.35'
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match ('INFO APP-VM-01 has the address 10\.0\.0\.35 now \(before the move: 10\.0\.0\.21\)\. It answered no ping ' +
            'before the move: look whether its network works\.')
        Get-AcrossText | Should -Not -Match 'waiting for one|WITHOUT its network'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
        Reset-Across -After '10.0.0.21' -Pings '10.0.0.21'
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match 'INFO APP-VM-01 has the address 10\.0\.0\.21 now; 10\.0\.0\.21 answers a ping\.'
        Get-AcrossText | Should -Match 'INFO APP-VM-01 answers a ping at 10\.0\.0\.21, as before the move\.'
        Reset-Across -After '10.0.0.35' -Pings '10.0.0.21'
        Mock Test-MoveGuest { $Ip -eq '10.0.0.21' -and "$(@($global:HVAcross.Rows)[0].computer)" -eq 'AZL-N1' }
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        Get-AcrossText | Should -Match ('WARN APP-VM-01 runs on AZN-01 WITHOUT its network: it answered a ping at 10\.0\.0\.21 before the move and does ' +
            'not now\. Most likely the switch ports of AZN-01 do not carry its VLAN \(untagged\)')
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'GAPS'
        Reset-Across -After '10.0.0.35'
        Mock Test-MoveGuest { $Ip -eq '10.0.0.35' -or "$(@($global:HVAcross.Rows)[0].computer)" -eq 'AZL-N1' }
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match 'INFO APP-VM-01 answers a ping at 10\.0\.0\.35 now \(before the move: 10\.0\.0\.21\)\.'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
    }

    # Given the card of a VM has a dynamic MAC address; When the VM has moved; Then a WARN line says that it has another
    # one now, or gets another one when it is turned on, and gives the command that gives the card its old one back, on
    # its new node; Given a VM that reports no address, or one that was off, or one that does not run after its move;
    # Then the step does not claim that its network was looked at, and waits for nothing; So that the advice stands
    # where it is needed, and before the question whether to start the VM; As measured by the lines.
    It 'S-ACROSS-43: the way back to the old MAC address is named, and a network that was not looked at is said' {
        Reset-Across -After '10.0.0.35'
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match ("WARN card 'Network Adapter' had the MAC 00155D010203: started anew by the move, it got its MAC from the range " +
            "of AZN-01 .*To keep 00155D010203, with the VM off: Get-VM -Id '11111111-1111-4111-8111-111111111111' -ComputerName 'azn-01\.corp\.example' \| ")
        Reset-Across -Before @()
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match 'INFO APP-VM-01 reports no address now: its network is not compared after the move\.'
        Get-AcrossText | Should -Not -Match 'waiting for one|WITHOUT its network'
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'OK'
        Reset-Across
        $global:HVAcross.Mark = @('APP-VM-02')
        $null = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'yes'
        Get-AcrossText | Should -Match 'OK checked: APP-VM-02 runs on AZN-01 now; its network is not checked'
        Get-AcrossText | Should -Match ("WARN card 'Network Adapter' has the MAC 00155D010203, and gets another one from the range of AZN-01 when APP-VM-02 " +
            'is turned on .*OK checked: APP-VM-02 runs on AZN-01 now')
        Get-AcrossText | Should -Not -Match 'waiting for one|had the MAC|APP-VM-02 (reports no|has the) address'
        Reset-Across
        $global:HVAcross.StaysOff = @('APP-VM-01')
        $run = Invoke-AcrossRun -Answers 'y', 'y', 'y', 'y', 'y', ''
        (Get-AcrossRow $run '16.4').Result | Should -BeExactly 'FAIL'
        Get-AcrossText | Should -Not -Match 'waiting for one'
        Should -Invoke Wait-ForValue -Times 0 -Exactly
    }
}
