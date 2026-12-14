# Security of phase 5: the commands. The code of phase 5 opens no remote session and runs no text (proved over the syntax trees of its
# files); the only commands that change something are the six of the design. A switch and a cluster role named by an attacker reach a
# command only as the value of one parameter, and the Command line of the step shows them as a quoted constant that the parser reads
# back (never run). An open folder of the wizard stops phase 5. The places (volumes) are in Security.Move.Places.Tests.ps1. ASCII only.

BeforeDiscovery {
    . (Join-Path $PSScriptRoot 'Helpers/Extra.MoveHostile.ps1')
    $names = Get-HVHostileNames
    $kinds = @($names.GetEnumerator() | ForEach-Object { @{ Label = $_.Key; Name = $_.Value } })
}

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    # Invoke-CimMethod runs one method only: DestroySystem of Hyper-V's WMI service, on a planned VM (Move/CopyUndo.ps1; see below).
    $script:Six = @('Remove-ClusterGroup', 'Add-ClusterVirtualMachineRole', 'Move-VM', 'Connect-VMNetworkAdapter', 'Disconnect-VMNetworkAdapter',
        'Install-WindowsFeature', 'Invoke-CimMethod')
    $script:Own = @('GET-VM', 'COMPARE-VM', 'MOVE-VM', 'REMOVE-CLUSTERGROUP', 'ADD-CLUSTERVIRTUALMACHINEROLE', 'CONNECT-VMNETWORKADAPTER',
        'DISCONNECT-VMNETWORKADAPTER')
    # Every command of Windows or of PowerShell that the files of phase 5 call and that changes something. A new one is added here on
    # purpose, never by the way: the seven above (a move that Hyper-V does itself); those of a move by copy, of its repairs and of the
    # files it leaves; New-VM, which makes the test VM of the proof of the path; and Write-Progress, which shows the copy.
    $script:Changing = $script:Six + @('New-Item', 'Remove-Item', 'Stop-VM', 'Start-VM', 'Remove-VM', 'Set-VM', 'Set-VMHardDiskDrive',
        'Start-ClusterGroup', 'New-VM', 'Write-Progress')
    # The files of phase 5 as syntax trees, the functions of the wizard, and the commands and parameters that the files use.
    $script:Trees = Get-HVMoveTrees
    $script:Known = Get-HVDefinedFunctions
    $found = Get-HVCommandNodes -Trees $script:Trees
    $script:Used = @($found | ForEach-Object { "$($_.GetCommandName())" } | Where-Object { $_ } | Sort-Object -Unique)
    $elements = @($found | ForEach-Object { $_.CommandElements })
    $script:Params = @($elements | Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } | ForEach-Object { $_.ParameterName } |
            Sort-Object -Unique)
}
AfterAll { Restore-HVEnvironment }

Describe 'The code of phase 5 opens no remote session and runs no text' {
    It 'there are files to read: the engine and the flows' {
        $script:Trees.Count | Should -BeGreaterThan 25
        $script:Used | Should -Contain 'Move-VM'
    }
    It 'no command of any file is <Name>' -ForEach @(
        @{ Name = 'Invoke-Command' }, @{ Name = 'icm' }, @{ Name = 'New-PSSession' }, @{ Name = 'Enter-PSSession' }, @{ Name = 'Get-PSSession' }
        @{ Name = 'Invoke-Expression' }, @{ Name = 'iex' }, @{ Name = 'New-CimSession' }, @{ Name = 'Invoke-WmiMethod' }, @{ Name = 'Start-Process' }
    ) {
        $script:Used | Should -Not -Contain $Name
    }
    It 'no command takes a session or a credential: -Session, -CimSession, -Credential, -AsJob' {
        foreach ($p in 'Session', 'CimSession', 'Credential', 'AsJob', 'UseSSL', 'Authentication') { $script:Params | Should -Not -Contain $p }
    }
    It 'no script block is made from a text' {
        $all = @($script:Trees | ForEach-Object { $_.FindAll({ param($a) $a -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true) })
        @($all | Where-Object { "$($_.Member)" -eq 'Create' -and "$($_.Expression)" -match 'scriptblock' }).Count | Should -Be 0
    }
    It 'the guard of the tests works: a call of Invoke-Command, New-PSSession or Enter-PSSession fails and is counted' {
        $null = Initialize-HVHostile
        { Invoke-Command -ScriptBlock { 1 } } | Should -Throw '*opens no remote session*'
        { New-PSSession -ComputerName 'azl-n1' } | Should -Throw '*opens no remote session*'
        { Enter-PSSession -ComputerName 'azl-n1' } | Should -Throw '*opens no remote session*'
        Get-HVCallCount 'REMOTE' | Should -Be 3
    }
    It 'Invoke-CimMethod runs only DestroySystem, in Invoke-MovePlannedDestroy, which gives Hyper-V nothing but a planned VM' {
        @(Get-HVMoveCimMethods) | Should -Be @('Invoke-MovePlannedDestroy:DestroySystem')
        $null = Initialize-HVHostile
        Mock Invoke-CimMethod -RemoveParameterType 'InputObject' { [pscustomobject]@{ ReturnValue = 0 } }
        $vm = [pscustomobject]@{ Name = 'A1B2C3D4-E5F6-4A7B-8C9D-0E1F2A3B4C5D'; CimSystemProperties = [pscustomobject]@{ ClassName = 'Msvm_ComputerSystem' } }
        Remove-MovePlannedVM -Planned $vm -Fqdn 'azl-n1.corp.example' -Cfg @{ SettleSeconds = 0; PollSeconds = 1 } | Should -BeLike '*not touched'
        { Invoke-MovePlannedDestroy -Planned $vm -Fqdn 'azl-n1.corp.example' } | Should -Throw 'only a planned VM is ever given to DestroySystem'
        Should -Invoke Invoke-CimMethod -Times 0 -Exactly
    }
    It 'the commands that change something (outside the functions of the wizard) are those of the list and no other' {
        $external = @($script:Used | Where-Object { $script:Known -notcontains $_ })
        $verbs = 'Add|Clear|Connect|Copy|Disable|Disconnect|Enable|Format|Install|Invoke|Move|New|Out|Remove|Rename|Restart|Set|Start|Stop|Write'
        $changing = @($external | Where-Object { $_ -match "^($verbs)-" -and $_ -notin 'Add-Member', 'New-Object', 'Start-Sleep', 'Write-Host' })
        @($changing | Sort-Object) | Should -Be @($script:Changing | Sort-Object)
    }
}

Describe 'A switch named <Label> on the node: the card is connected to it by one parameter value' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        $global:HVWorld.Nodes['azl-n1.corp.example'].Switches = @($Name, 'Zeta')
        $script:Clean = Get-HVCleanName -Name $Name
        $script:Run = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1', '1')
        $script:Vm = Get-HVMoveVmOn -W $global:HVWorld -Where 'azl-n1' -Name 'APP-NEW01'
    }
    It 'the card was connected once, then the VM moved and was given its role; nothing else changed' {
        $script:Run.Code | Should -Be 0
        $script:Run.Changes | Should -Be @('Connect-VMNetworkAdapter', 'Move-VM', 'Add-ClusterVirtualMachineRole')
        $script:Run.Remote | Should -Be 0
    }
    It 'the switch reached Connect-VMNetworkAdapter as one value, and the VM is on it on the node' {
        $call = @($script:Run.Calls | Where-Object { $_.Name -eq 'Connect-VMNetworkAdapter' })
        $call.Count | Should -Be 1
        $call[0].Args.SwitchName | Should -BeExactly $Name
        $script:Vm.TestNics[0].SwitchName | Should -BeExactly $Name
    }
    It 'the Command line of the move holds the switch as one quoted constant, the name with a question mark for each control character' {
        $line = @($script:Run.Commands | Where-Object { $_ -match 'Connect-VMNetworkAdapter ' })
        $line.Count | Should -Be 1
        $tree = Get-HVCommandTree -Text $line[0]
        $tree.Errors.Count | Should -Be 0
        @($tree.Commands | Where-Object { $script:Own -notcontains $_ }).Count | Should -Be 0
        $tree.Expandable.Count | Should -Be 0
        @($tree.Variables | Where-Object { $_ -notin 'vm', 'r' }).Count | Should -Be 0
        @(Get-HVParameterValues -Text $line[0] -Command 'Connect-VMNetworkAdapter' -Parameter 'SwitchName') | Should -Be @($script:Clean)
    }
    It 'the console shows the switch cleaned in the question and in the lines, and no control or reordering character' {
        Get-HVUnsafeLines -Console $script:Run.Console | Should -Be @()
        @($script:Run.Console | Where-Object { $_ -match [regex]::Escape("Which switch of AZL-N1 for the cards on 'ExtSwitch'?") }).Count | Should -Be 1
        @($script:Run.Console | Where-Object { $_ -match [regex]::Escape("     1) $($script:Clean)") }).Count | Should -Be 1
    }
    It 'the record keeps the switch the card was on and the one it got, cleaned' {
        $entry = @((Read-MoveRecord).Moves)[0]
        $entry.cards[0].was | Should -BeExactly 'ExtSwitch'
        $entry.cards[0].now | Should -BeExactly $script:Clean
    }
}

Describe 'A cluster role named <Label>: it goes back to the cluster as one value, and the check names it as a quoted constant' -ForEach $kinds {
    BeforeAll {
        $cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'azl-n1' -Role $Name
        $script:Clean = Get-HVCleanName -Name $Name
        $script:In = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
        $global:HVWorld.RoleAddStops = $true
        $script:Out = Invoke-HVHostileRun -Cfg $cfg -Answers @('3', '1', '1')
    }
    It 'flow I removed the role by the VM id, and showed the role cleaned' {
        $script:In.Changes | Should -Be @('Remove-ClusterGroup', 'Move-VM')
        "$(@($script:In.Calls | Where-Object { $_.Name -eq 'Remove-ClusterGroup' })[0].Args.Name)" | Should -BeExactly ''
        @($script:In.Console | Where-Object { $_ -match [regex]::Escape("its cluster role '$($script:Clean)' is removed") }).Count | Should -Be 1
    }
    It 'the role was asked for from the cluster as a parameter value of the read, too (Get-ClusterOwnerNode -Group)' {
        $call = @($script:In.Calls | Where-Object { $_.Name -eq 'Get-ClusterOwnerNode' })
        $call.Count | Should -BeGreaterThan 0
        $call[0].Args.Group | Should -BeExactly $Name
    }
    It 'flow O gave the role its old name as one value, and the Command line holds it as one quoted constant' {
        $call = @($script:Out.Calls | Where-Object { $_.Name -eq 'Add-ClusterVirtualMachineRole' })
        $call.Count | Should -Be 1
        $call[0].Args.Name | Should -BeExactly $script:Clean
        $line = @($script:Out.Commands | Where-Object { $_ -match '^Add-ClusterVirtualMachineRole ' })
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Name') | Should -Be @($script:Clean)
    }
    It 'when the cluster stops the VM, the sentence that names Start-ClusterGroup holds the role as one quoted constant' {
        $text = @($script:Out.Console | Where-Object { $_ -match '^  FAIL .*Start-ClusterGroup' })
        $text.Count | Should -Be 1
        $command = ($text[0] -replace '^.*(Start-ClusterGroup .*?) starts it.*$', '$1')
        $tree = Get-HVCommandTree -Text $command
        $tree.Errors.Count | Should -Be 0
        $tree.Commands | Should -Be @('START-CLUSTERGROUP')
        @(Get-HVParameterValues -Text $command -Command 'Start-ClusterGroup' -Parameter 'Name') | Should -Be @($script:Clean)
    }
    It 'the console shows no control or reordering character' {
        Get-HVUnsafeLines -Console $script:In.Console | Should -Be @()
        Get-HVUnsafeLines -Console $script:Out.Console | Should -Be @()
    }
}

Describe 'An open folder of the wizard: phase 5 does not start' {
    BeforeEach {
        $script:Cfg = Initialize-HVHostile
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'host'
        $global:HVWorld.OpenWriters = @('BUILTIN\Users may write to the folder itself')
        $script:Fail = ('^FAIL Phase 5 is not started: accounts other than the administrators group, the system and the account that runs ' +
            'the wizard can change the folder of the wizard \(' + [regex]::Escape((Get-ScriptFolder)) + '\), and what is saved there steers ' +
            'the next run\. Copy the folder from the zip again to C:\\Program Files\\HyperV-Node-Setup and start the wizard there; take a ' +
            'saved file along only after you have read it\. Nothing was changed\.$')
    }

    It 'called directly, with every question answered yes: exit 1, the FAIL line, no change, no question, no page of the phase' {
        Clear-HVRun
        $before = Get-Content -LiteralPath (Get-HVMoveRecordPath) -Raw
        Get-HVExit (Invoke-PhaseMove -Cfg $script:Cfg) | Should -Be 1
        (Get-HVLineMatch $script:Fail).Count | Should -Be 1
        (Get-HVLineMatch '^FAIL ').Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        Get-HVCallCount 'Read-Answer' | Should -Be 0
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 0
        Get-Content -LiteralPath (Get-HVMoveRecordPath) -Raw | Should -BeExactly $before
    }
    It 'in a session that cannot ask the same: exit 1 (not the 0 of a session that reads), the FAIL line, no change' {
        Set-HVCanAsk $false
        Clear-HVRun
        Get-HVExit (Invoke-PhaseMove -Cfg $script:Cfg) | Should -Be 1
        (Get-HVLineMatch $script:Fail).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
    }
    It 'through -Phase 5: exit 1, and the first page notes it as "not complete"' {
        Clear-HVRun
        Get-HVExit (Invoke-HyperVNode -Bound @{ Phase = 5; ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }) | Should -Be 1
        (Get-HVLineMatch $script:Fail).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Read-PhaseState)['5'].code | Should -Be 1
    }
    It 'through the first page (choice 5): the FAIL line, no change, exit 1 at Exit' {
        Clear-HVRun
        Set-HVAnswers @('5', '', '10')
        Get-HVExit (Invoke-HyperVNode -Bound @{ ClusterName = 'AZL-OLD'; SwitchName = 'ExtSwitch' }) | Should -Be 1
        (Get-HVLineMatch $script:Fail).Count | Should -Be 1
        @(Get-HVChangeCalls).Count | Should -Be 0
        (Get-HVConsoleMatch '^     5\) Phase 5 - Move VMs +not complete \(').Count | Should -Be 1
    }
    It 'without a finding the same run goes on: the page of the phase is shown and the first choice is asked' {
        $global:HVWorld.OpenWriters = @()
        Clear-HVRun
        Set-HVAnswers @('4')
        Get-HVExit (Invoke-PhaseMove -Cfg $script:Cfg) | Should -Be 2
        (Get-HVLineMatch 'is not started').Count | Should -Be 0
        (Get-HVConsoleMatch '^==== STATE ').Count | Should -Be 1
    }
}

Describe 'The Command lines of a whole proof of the path (flow T: the test VM is made in the cluster and moved here), and of flow I' {
    BeforeAll {
        $cfg = Initialize-HVHostile
        Install-HVProveWorld
        $global:HVWorld.UnclusterPolls = 2
        $script:Proof = Invoke-HVHostileRun -Cfg $cfg -Answers @('1', '1', '1')
        $null = Set-HVMoveProof -Care 'proven' -Clustered @{ ids = @(); error = '' }
        $null = Add-HVHostileVm -W $global:HVWorld -Name 'APP-NEW01' -Where 'azl-n1'
        $script:In = Invoke-HVHostileRun -Cfg $cfg -Answers @('2')
    }
    It 'the proof ran: exit 0, and only the commands of the design changed anything' {
        $script:Proof.Code | Should -Be 0
        @($script:Proof.Changes | Select-Object -Unique | Where-Object { $_ -notin @($script:Six + 'New-VM') }).Count | Should -Be 0
        @($script:Proof.Changes)[0] | Should -Be 'New-VM'
        $script:Proof.Changes.Count | Should -BeGreaterThan 3
        $script:Proof.Remote | Should -Be 0
    }
    It 'every Command line of the proof and of flow I parses; each calls only commands of the move; no variable but $vm and $r; no expanded string' {
        $lines = @($script:Proof.Commands) + @($script:In.Commands)
        $lines.Count | Should -BeGreaterOrEqual 7
        foreach ($line in $lines) {
            $tree = Get-HVCommandTree -Text $line
            $tree.Errors.Count | Should -Be 0 -Because $line
            @($tree.Commands | Where-Object { @($script:Own + 'NEW-VM') -notcontains $_ }).Count | Should -Be 0 -Because $line
            @($tree.Variables | Where-Object { $_ -notin 'vm', 'r' }).Count | Should -Be 0 -Because $line
            $tree.Expandable.Count | Should -Be 0 -Because $line
        }
    }
    It 'the Command line that makes the test VM names the node, the VM, its folder and its disk as one quoted constant each' {
        $line = @($script:Proof.Commands | Where-Object { $_ -match 'New-VM ' })
        $line.Count | Should -Be 1
        @(Get-HVParameterValues -Text $line[0] -Command 'New-VM' -Parameter 'ComputerName') | Should -Be @('azl-n1.corp.example')
        @(Get-HVParameterValues -Text $line[0] -Command 'New-VM' -Parameter 'Name') | Should -Be @('VM01-path')
        @(Get-HVParameterValues -Text $line[0] -Command 'New-VM' -Parameter 'Path').Count | Should -Be 1
        @(Get-HVParameterValues -Text $line[0] -Command 'New-VM' -Parameter 'NewVHDPath').Count | Should -Be 1
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Cluster') | Should -Be @('azl-old.corp.example')
        @(Get-HVParameterValues -Text $line[0] -Command 'Add-ClusterVirtualMachineRole' -Parameter 'Name') | Should -Be @('VM01-path')
    }
    It 'every id, computer and folder in those lines is one quoted constant: no argument of a command is a bare word that came from outside' {
        $lines = @($script:Proof.Commands) + @($script:In.Commands)
        foreach ($line in $lines) {
            @(Get-HVParameterValues -Text $line -Command 'Remove-ClusterGroup' -Parameter 'VMId') | ForEach-Object { $_ | Should -Match '^[0-9a-f-]{36}$' }
            $cluster = @(Get-HVParameterValues -Text $line -Command 'Remove-ClusterGroup' -Parameter 'Cluster')
            $cluster | ForEach-Object { $_ | Should -BeExactly 'azl-old.corp.example' }
            @(Get-HVParameterValues -Text $line -Command 'Compare-VM' -Parameter 'DestinationHost') | ForEach-Object { $_ | Should -Match '^[a-z0-9.-]+$' }
        }
    }
}
