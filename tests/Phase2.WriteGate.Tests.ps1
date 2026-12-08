# The write gate has its own sentence. When Add-DirectoryDelegation refuses what it was asked to write (its own last check, not
# Active Directory), Set-LinkAccount says that, saves no commands file for a domain administrator and records nothing: what the wizard
# does not write, nobody is handed to write. A refusal by Active Directory keeps its own sentence and its commands file. The gate
# itself is the real function here (Add-DirectoryDelegationReal); its searcher is a stand-in that counts. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:Gate = 'The wizard did not write to the computer account {0}: what it was to write there is not the file service or the ' +
        "migration service of a computer. That is the wizard's own check, not a refusal of Active Directory. Nothing was written to this " +
        'account, and no commands were saved for it: do not make this change by hand. Choose phase 2 again; when it stays so, keep the log ' +
        'and have the cluster looked at.'
    # The mock of the write hands over to the real function: its gate decides, and its searcher is the counting stand-in.
    function script:Install-RealGate {
        Import-HVRealFunction -Name 'Add-DirectoryDelegation'
        $global:SecSearched = 0
        Mock New-DirectoryComputerSearcher { $global:SecSearched++; New-SecSearcher -Found $null }
        Mock Add-DirectoryDelegation {
            Add-HVCall 'Add-DirectoryDelegation'
            Add-DirectoryDelegationReal -Name $Name -Domain $Domain -Spns $Spns -Flag $Flag -Server $Server
        }
    }
}
AfterAll {
    Remove-Item 'function:global:Add-DirectoryDelegationReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The refusal of the write gate is told from a refusal of Active Directory' {
    It 'New-WriteGateRefusal carries the text of the gate, and Test-WriteGateRefusal knows it' {
        $refusal = New-WriteGateRefusal
        $refusal.Message | Should -Be 'what was to be written is not the file service or the migration service of a computer: nothing was written'
        try { throw $refusal } catch { $caught = $_ }
        Test-WriteGateRefusal $caught | Should -BeTrue
    }
    It 'it is known inside another error too (an error that wraps it)' {
        $outer = New-Object System.Exception 'outer', (New-WriteGateRefusal)
        $problem = New-Object System.Management.Automation.ErrorRecord $outer, 'Id', 'NotSpecified', $null
        Test-WriteGateRefusal $problem | Should -BeTrue
    }
    It 'another error is no refusal of the gate: <Label>' -ForEach @(
        @{ Label = 'a text that was thrown'; Throw = { throw 'Insufficient access rights to perform the operation.' } }
        @{ Label = 'an error with the same words and no mark'; Throw = {
                throw (New-Object System.InvalidOperationException 'what was to be written is not the file service or the migration service of a computer')
            }
        }
        @{ Label = 'an error of the directory'; Throw = { throw (New-Object System.UnauthorizedAccessException 'Access is denied.') } }) {
        try { & $Throw } catch { $caught = $_ }
        Test-WriteGateRefusal $caught | Should -BeFalse
    }
}

Describe 'Set-LinkAccount: a write that the gate refuses' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Install-RealGate
        $script:Link = @{ HostName = 'HV-NODE-01'; Domain = 'corp.example'; Server = 'dc01.corp.example'; Cluster = @{ Name = 'AZL-OLD' }; Changes = @() }
        $script:Commands = Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt'
    }

    It 'a name that is not one of the two services (<Label>): the sentence of the gate, no commands file, no record, nothing searched' -ForEach @(
        @{ Label = 'another service'; Spn = 'host/AZL-N1' }, @{ Label = 'a quote in the computer name'; Spn = "cifs/AZL-N1.x'+(calc)+'" }
        @{ Label = 'a line break at the end'; Spn = ('cifs/AZL-N1' + [char]10) }, @{ Label = 'the service in capitals'; Spn = 'CIFS/AZL-N1' }) {
        $change = [pscustomobject]@{ Account = 'HV-NODE-01'; Add = @('cifs/AZL-N1', $Spn); Flag = $true }
        $script:Link.Changes = @($change)
        $ctx = @{ Link = $script:Link; Done = @() }
        { Set-LinkAccount -Ctx $ctx -Change $change } | Should -Throw ($script:Gate -f 'HV-NODE-01')
        Get-HVCallCount 'Add-DirectoryDelegation' | Should -Be 1 -Because 'the write was asked for, and the gate refused it'
        $global:SecSearched | Should -Be 0 -Because 'the gate stands before the search of the account'
        Test-Path -LiteralPath $script:Commands | Should -BeFalse
        @(Get-HVRecord).Count | Should -Be 0
        $ctx.Done.Count | Should -Be 0
        (Get-HVLineMatch '^OK written to').Count | Should -Be 0
    }
    It 'an account that is no computer name: the sentence shows it without control characters, and no commands are saved' {
        $name = Join-SecText 'AZL' 0x1B '[2J' 0x0A 'N1'
        $change = [pscustomobject]@{ Account = $name; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $script:Link.Changes = @($change)
        $said = ''
        try { Set-LinkAccount -Ctx @{ Link = $script:Link; Done = @() } -Change $change } catch { $said = "$($_.Exception.Message)" }
        $said | Should -Be ($script:Gate -f 'AZL?[2J?N1')
        $said | Should -Not -Match '[\x00-\x1F\x7F-\x9F]'
        Test-Path -LiteralPath $script:Commands | Should -BeFalse
    }
    It 'a refusal by Active Directory keeps its own sentence and saves the commands' {
        Mock Add-DirectoryDelegation { Add-HVCall 'Add-DirectoryDelegation'; throw 'Insufficient access rights to perform the operation.' }
        $change = [pscustomobject]@{ Account = 'AZL-N1'; Add = @('cifs/HV-NODE-01'); Flag = $true }
        $script:Link.Changes = @($change)
        { Set-LinkAccount -Ctx @{ Link = $script:Link; Done = @() } -Change $change } |
            Should -Throw '*Active Directory refused the change of the computer account AZL-N1 (Insufficient access rights to perform the operation.)*'
        Test-Path -LiteralPath $script:Commands | Should -BeTrue
    }
}

Describe 'Phase 2: the gate refuses a write in a whole run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-HVMocksExtraCluster
        Add-HVCluster -W $global:HVWorld
        Set-HVDefaultAnswer 'yes'
        Install-RealGate
        # The answer of the cluster is taken as given here (Find-Cluster is the mock, and the cluster is not asked itself): a node name
        # that the real Find-Cluster, and the cluster asked itself, would refuse.
        Install-HVClusterAsGiven
        $global:HVWorld.ClusterResult.Nodes[2].Name = "AZL-N3.x'+(Start-Process calc)+'"
    }

    It 'the step of this host fails with the sentence of the gate: exit 3, nothing written, no commands file, no record' {
        Invoke-HVLinkRun | Should -Be 3
        $fail = 'FAIL Step 2.3 Account HV-NODE-01 failed: ' + ($script:Gate -f 'HV-NODE-01')
        @($global:HVLines | Where-Object { $_ -ceq $fail }).Count | Should -Be 1
        (Get-HVLineMatch 'Active Directory refused|Domain Admins may').Count | Should -Be 0
        $global:SecSearched | Should -Be 0
        Test-Path -LiteralPath (Join-Path (Get-HVFolder) 'HyperV-Node.delegation-commands.txt') | Should -BeFalse
        @(Get-HVRecord).Count | Should -Be 0
        Get-HVCallCount 'Invoke-TicketPurge' | Should -Be 0
        (Get-HVConsoleMatch '^  2\.3 +Account HV-NODE-01 +FAIL ').Count | Should -Be 1
        (Get-HVConsoleMatch '^  2\.4[ab] +Account AZL-N[12] +LEFT').Count | Should -Be 2 -Because 'the steps after the failed one are not reached'
        (Get-HVConsoleMatch '^  2\.(5|6) +\S+ +LEFT').Count | Should -Be 2
    }
}
