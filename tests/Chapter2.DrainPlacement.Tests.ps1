# Step 11 of chapter 2: the two changes of the VM placement of Azure Local (S-DPLC-1 to S-DPLC-10; more in Chapter2.DrainPlacementEnd). Seen on a real system on
# 23 December 2026: Microsoft's commands go on from one node to the other, which the wizard's remote session may not do; the
# way out ended with "Access is denied", and the way back waited without an end. The real script texts run here in a
# PowerShell of their own, as the task on the node runs them, against a stand-in of Microsoft's module. No test reaches a
# server, makes a task of Windows or signs in anywhere. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-PlcRun {
        param([string[]]$Answers = @('2', '1', 'RUN-N1', 'y'))
        return (Invoke-HVEntryRun -Key 11 -Ids @('11.1', '11.2', '11.3', '11.4', '11.5', '11.6') -Answers $Answers)
    }
    function script:Get-PlcText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-PlcRecord {
        return ([System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.drain.json')) | ConvertFrom-Json).records.'AZL-RUN'
    }
    # A module Moc that notes its commands in a file: the placement holds the nodes of nodes.txt, left.txt says how many of
    # Microsoft's services are on the node, and a command whose name is in fails.txt throws.
    function script:Set-PlcModule {
        param([string[]]$Nodes, [int]$Left = 0, [string]$Fails = '')
        $script:PlcAt = Join-Path $TestDrive "plc-$([guid]::NewGuid().ToString('N'))"
        $null = [System.IO.Directory]::CreateDirectory((Join-Path $script:PlcAt 'Moc'))
        [System.IO.File]::WriteAllLines((Join-Path $script:PlcAt 'nodes.txt'), $Nodes)
        [System.IO.File]::WriteAllText((Join-Path $script:PlcAt 'left.txt'), "$Left")
        [System.IO.File]::WriteAllText((Join-Path $script:PlcAt 'fails.txt'), $Fails)
        [System.IO.File]::WriteAllText((Join-Path $script:PlcAt 'Moc/Moc.psm1'), $script:PlcModule)
    }
    # The text of that module.
    $script:PlcModule = @'
$at = Split-Path $PSScriptRoot
function Note([string]$What) {
    [System.IO.File]::AppendAllText("$at\calls.txt", "$What;")
    Write-Warning 'a warning of the module'
    if ([System.IO.File]::ReadAllText("$at\fails.txt") -eq $What) { throw "Access is denied.`r`nsecond line" }
}
function Get-MocConfig { [pscustomobject]@{ cloudLocation = 'MocLocation' } }
function Get-MocNode { [CmdletBinding()] param([string]$Location)
    @([System.IO.File]::ReadAllLines("$at\nodes.txt")) | Where-Object { $_ } | ForEach-Object { [pscustomobject]@{ Name = $_ } }
}
function Remove-MocPhysicalNode { [CmdletBinding()] param([string]$nodeName)
    Note "out $nodeName"
    [System.IO.File]::WriteAllLines("$at\nodes.txt", [string[]]@([System.IO.File]::ReadAllLines("$at\nodes.txt") | Where-Object { $_ -ne $nodeName }))
}
function New-MocPhysicalNode { [CmdletBinding()] param([string]$nodeName)
    Note "in $nodeName"
    [System.IO.File]::AppendAllText("$at\nodes.txt", "$nodeName`r`n")
}
function Invoke-Command { [CmdletBinding()] param([string]$ComputerName, [scriptblock]$ScriptBlock) [int][System.IO.File]::ReadAllText("$at\left.txt") }
'@
    # A server as the wizard's calls see it: it notes the start and the end of the task, and answers a look with the next of
    # the answers that a test set.
    function script:Get-PlcServerAnswer {
        param([scriptblock]$Script, [object[]]$With)
        $w = $global:HVPlc
        if ("$Script" -eq "$script:PlacementStartScript") { $w.Steps.Add('start'); $w.Text = "$($With[1])"; $w.Who = $With[2]; return }
        if ("$Script" -eq "$script:PlacementEndScript") { $w.Ends = $With; $w.Steps.Add('end'); if ($w.EndFails) { throw $w.EndFails }; return }
        if ("$Script" -ne "$script:PlacementReadScript") { throw 'test guard: another script was sent to a server' }
        $w.Steps.Add('read')
        $next = "$($w.Then)"
        if ($w.Answers.Count -gt 0) { $next = $w.Answers.Dequeue() }
        $global:HVPlc.Clock += $w.LookTakes
        if ($next -eq 'broken') { throw 'The connection was closed.' }
        if ($next -like '{*') { return @{ State = 'gone'; Result = ''; Answer = $next } }
        return @{ State = $next; Result = '3221225786'; Answer = '' }
    }
    # What Microsoft's commands of the stand-in were asked, in their order.
    function script:Get-PlcCalls {
        $file = Join-Path $script:PlcAt 'calls.txt'
        if ([System.IO.File]::Exists($file)) { return [System.IO.File]::ReadAllText($file) }
        return ''
    }
    # Runs the text of the task in a PowerShell of its own, as Windows would, and gives back its answer.
    function script:Invoke-PlcTaskText {
        param([scriptblock]$Script, [string]$Node = 'RUN-N1')
        $file = Join-Path $script:PlcAt 'answer.json'
        $shell = [powershell]::Create()
        $away = "function Unregister-ScheduledTask { [CmdletBinding()] param([string]`$TaskName, [switch]`$Confirm) " +
            "[System.IO.File]::WriteAllText('$script:PlcAt\away.txt', `"`$TaskName `$([System.IO.File]::Exists('$file'))`") }`n"
        try { $null = $shell.AddScript($away + (Get-PlacementTaskText -Script $Script -Node $Node -File $file -Id 'the-task')).Invoke() }
        finally { $shell.Dispose() }
        return ([System.IO.File]::ReadAllText($file) | ConvertFrom-Json)
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVJoin, HVDrain, HVPlc -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'The VM placement: what runs on the node' {
    BeforeEach { Reset-HV; Install-HVMocks; $script:ModulesWere = $env:PSModulePath }
    AfterEach { $env:PSModulePath = $script:ModulesWere }

    # Given a node that is out of the placement while services of Microsoft's are still on it, as a way out that ended with
    # an error leaves them; When the way back runs; Then the way out is brought to its end first, and the node is put in
    # after it; and a node without such services is only put in, and one that is in already is not touched; So that the way
    # back never waits for a file that an old service holds; As measured by the commands in their order and the answer.
    It 'S-DPLC-1: the way back clears what an earlier try left on the node, and touches nothing when the node is in' {
        foreach ($case in @(@{ Nodes = @('run-n2'); Left = 3; Calls = 'out RUN-N1;in RUN-N1;' }, @{ Nodes = @('run-n2'); Left = 0; Calls = 'in RUN-N1;' },
                @{ Nodes = @('run-n2', 'run-n1'); Left = 3; Calls = '' })) {
            Set-PlcModule -Nodes $case.Nodes -Left $case.Left
            $env:PSModulePath = "$script:PlcAt$([System.IO.Path]::PathSeparator)$script:ModulesWere"
            $said = Invoke-PlcTaskText -Script $script:PlacementInScript
            "$($said.Error)" | Should -Be ''
            (@($said.Nodes) -join ',') | Should -Be 'run-n2,RUN-N1'
            Get-PlcCalls | Should -Be $case.Calls
        }
    }

    # Given a command of Microsoft's that fails with two lines, or works; When the task runs it; Then the answer holds the
    # first line of the reason, or the nodes that are left; So that the wizard can say what happened; As measured by the answer.
    It 'S-DPLC-2: the answer of the task holds the nodes of the placement, or the first line of what went wrong' {
        Set-PlcModule -Nodes @('run-n1', 'run-n2')
        $env:PSModulePath = "$script:PlcAt$([System.IO.Path]::PathSeparator)$script:ModulesWere"
        (@((Invoke-PlcTaskText -Script $script:PlacementOutScript).Nodes) -join ',') | Should -Be 'run-n2'
        Set-PlcModule -Nodes @('run-n1', 'run-n2') -Fails 'out RUN-N1'
        $env:PSModulePath = "$script:PlcAt$([System.IO.Path]::PathSeparator)$script:ModulesWere"
        "$((Invoke-PlcTaskText -Script $script:PlacementOutScript).Error)" | Should -Be 'Access is denied.'
        [System.IO.File]::ReadAllText((Join-Path $script:PlcAt 'away.txt')) | Should -Be 'the-task True' -Because 'its last act takes the task away'
    }
}

Describe 'The VM placement: the task on the node, seen from the wizard' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        $global:HVPlc = @{ Steps = [System.Collections.Generic.List[string]]::new(); Text = ''; EndFails = ''; Then = 'Running'
            Clock = 0; LookTakes = 0; Ends = @(); Answers = [System.Collections.Generic.Queue[string]]::new() }
        Mock Start-Sleep { $global:HVPlc.Clock += $Seconds }
        Mock Get-PlacementSeconds { $global:HVPlc.Clock }
        Mock Invoke-ChapterTwoOnServer { Get-PlcServerAnswer -Script $Script -With $Arguments }
        $secret = ConvertTo-SecureString -String 'Pass-word-of-the-test-1' -AsPlainText -Force
        $script:Account = New-Object System.Management.Automation.PSCredential('CORP\cluster-admin', $secret)
    }

    # Given a command that works for a while, with one look that breaks; When the wizard waits; Then it looks again, gives
    # back the nodes, takes the task away, and the text that is sent holds no password; So that a short break of the
    # connection does not end Microsoft's command; As measured by the steps, the answer and the text.
    It 'S-DPLC-3: the wizard waits for the answer, survives a look that fails, and takes the task away' {
        foreach ($one in 'Running', 'broken', '{"Nodes":["run-n2"],"Error":""}') { $global:HVPlc.Answers.Enqueue($one) }
        @(Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account) | Should -Be @('run-n2')
        ($global:HVPlc.Steps -join ',') | Should -Be 'start,read,read,read,end'
        $global:HVPlc.Who.UserName | Should -Be 'CORP\cluster-admin'
        $sent = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($global:HVPlc.Text))
        $sent | Should -Match 'Remove-MocPhysicalNode'
        $sent | Should -Not -Match 'Pass-word|cluster-admin'
    }

    # Given a command that never ends, and one that ends with a reason; When the wizard waits; Then the first is ended after
    # the time that is set, and both fail with the reason, with the task taken away; and looks that take long, for the node does not
    # answer, do not stretch that time, and a line says that it could not be asked; So that the wizard never hangs; As
    # measured by the message, the number of looks and the last step.
    It 'S-DPLC-4: a command that never ends is ended after the time that is set, and a failed one gives its reason' {
        { Invoke-ChapterTwoPlacementIn -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } |
            Should -Throw "Microsoft's command did not end within 20 minutes, and was ended"
        @($global:HVPlc.Steps | Where-Object { $_ -eq 'read' }).Count | Should -Be 240
        $global:HVPlc.Steps[-1] | Should -Be 'end'
        $global:HVPlc.Clock = 0; $global:HVPlc.LookTakes = 55; $global:HVPlc.Then = 'broken'; $global:HVPlc.Steps.Clear()
        { Invoke-ChapterTwoPlacementIn -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } | Should -Throw '*did not end within 20 minutes*'
        @($global:HVPlc.Steps | Where-Object { $_ -eq 'read' }).Count | Should -Be 20 -Because 'looks that take long count towards the time'
        Get-PlcText | Should -Match 'INFO RUN-N2 could not be asked just now whether Microsoft''s command still works'
        $global:HVPlc.Clock = 0
        $global:HVPlc.Answers.Enqueue('{"Nodes":[],"Error":"Access is denied."}')
        { Invoke-ChapterTwoPlacementIn -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } | Should -Throw 'Access is denied.'
        $global:HVPlc.Steps[-1] | Should -Be 'end'
    }

    # Given a task that cannot be taken away; When the command has ended well; Then its answer stands, and a line names the
    # task, the server and when Windows removes it; and When the command did not end either; Then it is not said to be
    # ended; So that nothing is left behind without a word; As measured by the answer, the line and the message.
    It 'S-DPLC-5: a task that cannot be taken away is named in a line' {
        $global:HVPlc.EndFails = 'Access is denied.'
        $global:HVPlc.Answers.Enqueue('{"Nodes":["run-n2"],"Error":""}')
        @(Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account) | Should -Be @('run-n2')
        Get-PlcText | Should -Match 'WARN The task HyperV-Node-Setup-[0-9a-f]{12} could not be taken away on RUN-N2\. Windows removes it there by itself'
        { Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } |
            Should -Throw "Microsoft's command did not end within 20 minutes, and could not be ended: it may still work on RUN-N2"
    }

    # Given a task that is not running any more and left no answer, or an answer without a node; When the wizard waits;
    # Then the first fails after the second look, with the result that Windows gives, and the second says that the
    # placement was not read; So that nobody waits twenty minutes for a command that is dead, and a read that failed is no
    # success; As measured by the messages and the number of looks.
    It 'S-DPLC-10: a task that died is said after two looks, and an answer without a node is no answer' {
        $global:HVPlc.Then = 'Ready'
        { Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } |
            Should -Throw "the task for Microsoft's command does not run on RUN-N2, and left no answer (Windows: task ready, result 0xC000013A)"
        ($global:HVPlc.Steps -join ',') | Should -Be 'start,read,read,end'
        $global:HVPlc.Answers.Enqueue('{"Nodes":[""],"Error":""}')
        { Invoke-ChapterTwoPlacementOut -Via 'RUN-N2' -Node 'RUN-N1' -Account $script:Account } |
            Should -Throw 'Microsoft''s command ended, and the nodes of the VM placement could not be read after it'
    }
}

Describe 'The VM placement: tasks 11.4 and 11.6 of the wizard' {
    BeforeEach {
        Reset-HV; Install-HVMocks; Reset-HVGive; Install-HVWhoMocks
        Set-HVJoin; Install-HVJoinMocks; Set-HVDrain; Install-HVDrainMocks
        $script:DrainStorageTries = 3
    }

    # Given a node that is taken out by a command that then ends with an error; When task 11.4 runs, and later the way
    # back; Then the row reads OK for the node is out, a line says what may be left, the VMs are verified, and the node goes
    # back under the account that was typed; So that a clean-up that failed does not stop the step; As measured by the
    # rows, the line and the accounts.
    It 'S-DPLC-6: a node that is out although the command ended with an error is out, and a line says what may be left' {
        $global:HVDrain.PlacementOutFails = 'Access is denied.'
        $run = Invoke-PlcRun
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('OK', 'OK', 'OK', 'OK', 'OK', 'SKIP')
        Get-PlcText | Should -Match "WARN Microsoft's command took RUN-N1 out and then ended with an error \(Access is denied\.\)"
        $back = Invoke-PlcRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'OK'
        @($global:HVDrain.Accounts) | Should -Be @('CORP\cluster-admin', 'CORP\cluster-admin')
    }

    # Given a command that fails and leaves the node in the placement; When task 11.4 runs; Then it fails with the reason;
    # So that a node that still takes new VMs is never read as out; As measured by the row.
    It 'S-DPLC-7: a node that is still in the placement after an error fails the task with the reason' {
        $global:HVDrain.PlacementOutFails = 'Access is denied.'
        $global:HVDrain.PlacementOutStays = $true
        $run = Invoke-PlcRun
        $run.Rows[3].Result | Should -Be 'FAIL'
        $run.Rows[3].Detail | Should -Match 'Access is denied\.'
    }

    # Given nobody who types an account; When the node is paused, and later resumed after it was out; Then nothing is
    # changed in the placement, both rows read GAPS and say so, the node is resumed all the same, and the open return stands
    # in the record and is offered again; So that a missing password never keeps a node paused, and is never forgotten; As
    # measured by the rows, the calls and the record.
    It 'S-DPLC-8: without an account the placement is left as it is, the node is resumed, and the return stays open' {
        $global:HVDrain.NoAccount = $true
        $run = Invoke-PlcRun
        $run.Rows[3].Result | Should -Be 'GAPS'
        $run.Rows[3].Detail | Should -Match '\Ano account was typed: RUN-N1 stays in the VM placement of Azure Local'
        $run.Rows[4].Result | Should -Be 'OK'
        @($global:HVDrain.Calls) | Should -Be @('pause RUN-N1 on RUN-N2')
        $global:HVDrain.NoAccount = $false
        (Invoke-PlcRun -Answers @('2', '1', 'y')).Rows[3].Result | Should -Be 'OK'
        $global:HVDrain.NoAccount = $true
        $back = Invoke-PlcRun -Answers @('2', '2', 'RUN-N1')
        $back.Rows[5].Result | Should -Be 'GAPS'
        $back.Rows[5].Detail | Should -Match 'RUN-N1 is up .+ no account was typed: RUN-N1 is not in the VM placement of Azure Local yet'
        (Get-PlcRecord).placementPending | Should -BeTrue
        $global:HVDrain.NoAccount = $false
        $last = Invoke-PlcRun -Answers @('2', '1', 'RUN-N1')
        $last.Rows[5].Result | Should -Be 'OK'
        @($global:HVDrain.Placement.Nodes | Sort-Object) | Should -Be @('RUN-N1', 'RUN-N2')
        (Get-PlcRecord).placementPending | Should -BeFalse
    }
}

Describe 'The VM placement: the account that is typed' {
    BeforeEach {
        Reset-HV; Install-HVMocks
        $global:HVPlc = @{ Names = [System.Collections.Generic.Queue[string]]::new(); Asked = 0; Roots = @()
            Faults = [System.Collections.Generic.Queue[string]]::new(); Secret = 'Pass-word-of-the-test-1' }
        Mock Get-CurrentAccount { 'CORP\me' }
        Mock Get-ClusterLinkHostDomain { @{ Error = ''; Domain = 'corp.example' } }
        Mock Read-Answer { $global:HVPlc.Names.Dequeue() }
        Mock Read-GuestSecret {
            $global:HVPlc.Asked++
            if (-not $global:HVPlc.Secret) { return (New-Object System.Security.SecureString) }
            ConvertTo-SecureString -String $global:HVPlc.Secret -AsPlainText -Force
        }
        Mock Test-DirectorySignIn { $global:HVPlc.Roots += $Root; return $global:HVPlc.Faults.Dequeue() }
    }

    # Given Enter at the name; a wrong password twice; and no password; When the account is asked; Then Enter takes the
    # account that runs the wizard, two wrong passwords end the question, no password signs in nowhere, and a name without
    # its domain is not taken; So that no
    # account is locked out by the wizard; As measured by the answer, and by how often it asked and signed in.
    It 'S-DPLC-9: Enter takes the own account; two wrong passwords, or none, give no account' {
        Set-HVCanAsk $true
        $global:HVPlc.Names.Enqueue(''); $global:HVPlc.Faults.Enqueue('')
        (Read-PlacementAccount -Via 'RUN-N2' -Node 'RUN-N1').UserName | Should -Be 'CORP\me'
        $global:HVPlc.Roots | Should -Be @('corp.example')
        foreach ($one in 1, 2) { $global:HVPlc.Names.Enqueue('CORP\other'); $global:HVPlc.Faults.Enqueue('the name or the password is not right') }
        Read-PlacementAccount -Via 'RUN-N2' -Node 'RUN-N1' | Should -BeNullOrEmpty
        $global:HVPlc.Asked | Should -Be 3
        $global:HVPlc.Secret = ''
        $global:HVPlc.Names.Enqueue('CORP\other')
        Read-PlacementAccount -Via 'RUN-N2' -Node 'RUN-N1' | Should -BeNullOrEmpty
        @($global:HVPlc.Roots).Count | Should -Be 3
        foreach ($one in 1, 2) { $global:HVPlc.Names.Enqueue('admin') }
        Read-PlacementAccount -Via 'RUN-N2' -Node 'RUN-N1' | Should -BeNullOrEmpty
        $global:HVPlc.Asked | Should -Be 4 -Because 'no password is asked for a name without its domain'
        Set-HVCanAsk $false
        Read-PlacementAccount -Via 'RUN-N2' -Node 'RUN-N1' | Should -BeNullOrEmpty
        $global:HVPlc.Asked | Should -Be 4
    }
}
