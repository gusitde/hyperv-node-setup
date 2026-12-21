# Chapter 2 as a dry run (S-C2DRY-1 to S-C2DRY-10): the page of Setup-AzureLocalCluster.ps1, its twelve steps (7 to 18)
# and their tasks, shown and asked as they will be, with nothing changed. The tasks are data (AzureLocalCluster/Steps);
# how a task is shown, asked and listed is the shared code of the module HyperVNode.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Get-C2Text { return ($global:HVConsole -join "`n") }
    function script:Get-C2Rows {
        param([int]$Key, [string[]]$Answers = @(), [bool]$CanAsk = $true)
        Set-HVCanAsk $CanAsk
        if ($Answers.Count -gt 0) { Set-HVAnswers $Answers }
        $steps = @((Get-ChapterTwoEntry -Key $Key).Tasks | ForEach-Object { New-ChapterTwoStep -Data $_ })
        return (Invoke-ChapterTwoSteps -Steps $steps)
    }
}
AfterAll { Restore-HVEnvironment }

Describe 'Chapter 2 as a dry run' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    It 'S-C2DRY-1: every step from 7 to 18 has its tasks, numbered in order, each with what, why, command and read back' {
        $entries = @(Get-ChapterTwoEntries)
        @($entries | ForEach-Object { [int]$_.Key }) | Should -Be @(7..18)
        foreach ($entry in $entries) {
            $ids = @($entry.Tasks | ForEach-Object { "$($_.Id)" })
            $ids | Should -Be @(1..$ids.Count | ForEach-Object { "$($entry.Key).$_" })
            foreach ($step in @($entry.Tasks)) {
                foreach ($field in 'Name', 'Command', 'Reads') { "$($step[$field])" | Should -Not -BeNullOrEmpty -Because "$($step.Id) $field" }
                @($step.What).Count | Should -BeGreaterThan 0 -Because "$($step.Id) What"
                @($step.Why).Count | Should -BeGreaterThan 0 -Because "$($step.Id) Why"
            }
        }
        @($entries | ForEach-Object { @($_.Tasks).Count } | Measure-Object -Sum).Sum | Should -Be 73
    }

    It 'S-C2DRY-2: a task with a typed word other than yes names what is typed, and a task without a question has no word' {
        foreach ($step in @(Get-ChapterTwoEntries | ForEach-Object { $_.Tasks })) {
            if (-not "$($step.Ask)") { "$($step.Word)$($step.Hint)" | Should -BeNullOrEmpty -Because "$($step.Id)"; continue }
            if ("$($step.Word)" -notin '', 'yes') { "$($step.Hint)" | Should -Match ([regex]::Escape("$($step.Word)")) -Because "$($step.Id)" }
        }
    }

    It 'S-C2DRY-3: the page lists the twelve steps under the numbers 7 to 18 and X, and Enter starts none of them' {
        Set-HVAnswers @('', '', '')
        Read-ChapterTwoChoice | Should -Be 0
        $text = Get-C2Text
        foreach ($key in 7..18) { $text | Should -Match ("(?m)^\s+$key\) ") }
        $text | Should -Match '(?m)^\s+X\) Exit'
        $text | Should -Not -Match 'choice # \['
        Set-HVAnswers @('13')
        Read-ChapterTwoChoice | Should -Be 13
    }

    It 'S-C2DRY-4: in a session that cannot ask, a step shows every task, names each question, and every row reads DRY' {
        Set-HVCanAsk $false
        # Step 17 is the step in which every task is still a dry run.
        Invoke-ChapterTwoEntry -Key 17 | Should -Be 0
        $text = Get-C2Text
        @([regex]::Matches($text, '(?m)^  TASK \d/8  17\.\d')).Count | Should -Be 8
        @($global:HVLines | Where-Object { $_ -like 'INFO Not asked, because this session cannot ask:*' }).Count | Should -Be 4
        @([regex]::Matches($text, '(?m)^  17\.\d\s+.+\sDRY\s')).Count | Should -Be 8
        $text | Should -Match 'totals: 0 done, 0 failed, 0 not done; 8 shown as a dry run: nothing was changed'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
    }

    It 'S-C2DRY-5: a question answered with no stops the step there: the task reads STOP and the later ones LEFT' {
        $run = Get-C2Rows -Key 16 -Answers @('n')
        $run.Exit | Should -Be 2
        @($run.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'STOP', 'LEFT', 'LEFT', 'LEFT')
        @($global:HVLines | Where-Object { $_ -like 'INFO 16.3 *not done, by your answer. Nothing was changed by this task.' }).Count | Should -Be 1
    }

    It 'S-C2DRY-6: a task that names what it acts on goes on only for the exact word, typed: a node, or the service tag of a server' {
        $wrong = Get-C2Rows -Key 11 -Answers @('AZL-N2')
        @($wrong.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'STOP', 'LEFT', 'LEFT', 'LEFT')
        @($global:HVPrompts | Where-Object { $_ -like '*Type the name of the node (AZL-N1) to do it (anything else: not done)' }).Count | Should -Be 1
        Reset-HV
        Install-HVMocks
        $right = Get-C2Rows -Key 11 -Answers @('azl-n1', 'y', 'AZL-N1')
        @($right.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'DRY')
        $right.Exit | Should -Be 0
        Reset-HV
        Install-HVMocks
        # In step 14 three tasks act on a server by its service tag: the third is answered with another word.
        $tag = Get-C2Rows -Key 14 -Answers @('ABC1234', 'y', 'ABC1234', 'y', 'yes')
        @($tag.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'STOP', 'LEFT', 'LEFT')
        @($global:HVPrompts | Where-Object { $_ -like '*Type the service tag of the server (ABC1234) to do it*' }).Count | Should -Be 3
    }

    It 'S-C2DRY-7: a task that deletes records asks for the typed word yes, and y is not enough' {
        $short = Get-C2Rows -Key 17 -Answers @('AZL-OLD', 'AZL-OLD', 'y')
        @($short.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'STOP', 'LEFT', 'LEFT')
        Reset-HV
        Install-HVMocks
        $full = Get-C2Rows -Key 17 -Answers @('AZL-OLD', 'AZL-OLD', 'yes', 'yes')
        @($full.Rows | ForEach-Object { $_.Result }) | Should -Be @('DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'DRY', 'DRY')
    }

    It 'S-C2DRY-8: a dry task says that nothing was changed and what a real run must read; only the named tasks do real work' {
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 17
        @($global:HVLines | Where-Object { $_ -like 'INFO DRY RUN: nothing was changed.*' }).Count | Should -Be 8
        @($global:HVLines | Where-Object { $_ -like 'INFO In a real run it is done when it reads: *' }).Count | Should -Be 8
        foreach ($data in @(Get-ChapterTwoEntries | ForEach-Object { $_.Tasks })) { (New-ChapterTwoStep -Data $data).Action | Should -BeNullOrEmpty }
        $ids = @(Get-ChapterTwoEntries | ForEach-Object { $_.Tasks } | ForEach-Object { "$($_.Id)" })
        $real = @($ids | Where-Object { Test-Path -LiteralPath "function:New-ChapterTwoRealStep$($_ -replace '\.', 'x')" })
        $want = @('7.1', '7.2', '7.3', '7.4', '7.5', '7.6', '7.7', '7.8', '8.1', '8.2', '8.3', '8.4', '8.5', '8.6', '8.7', '8.8', '9.1', '9.2', '9.3', '9.4')
        $want += @('10.1', '10.2', '10.3', '10.4', '10.5', '11.1', '11.2', '11.3', '11.4', '11.5', '11.6', '12.1', '12.2', '12.3')
        $want += @('13.1', '13.2', '13.3', '13.4', '13.5', '13.6', '14.1', '14.2', '14.3', '14.4', '14.5', '14.6', '14.7', '14.8', '14.9')
        $real | Should -Be ($want + @('15.1', '15.2', '15.3', '15.4', '15.5', '15.6', '16.1', '18.1', '18.2', '18.3', '18.4'))
        $verbs = 'Remove|Set|Add|Clear|Stop|Suspend|Resume|Register|Unregister|Disable|Enable|Grant|Rename|Install|Restart|Invoke|Move|Copy|New'
        $verbs += '|Mount|Dismount|Reset|Update'
        # The wizard's own functions with such a verb: Clear-PendingInput drops keys that were typed ahead of a question.
        $ours = @('Clear-PendingInput', 'Add-ServerReportPart', 'Invoke-ServerReportStep', 'Add-FirewallListRows', 'Add-SwitchReportParts',
            'New-SwitchSettingRow', 'New-SwitchCheckRow', 'Add-ResultPart', 'Invoke-ResultStep', 'Invoke-GiveAboutStep', 'Invoke-ServersStep',
            'Invoke-OtherStep',
            'Invoke-PlanReadStep', 'Set-PlanNode', 'New-PlanGateStep', 'Invoke-PlanGateStep', 'Invoke-PlanPageStep',
            'Invoke-DryStep', 'Invoke-ChapterTwoSteps', 'Invoke-ChapterTwoEntry', 'Invoke-ChapterTwoPage',
            'Invoke-ChapterTwoFromPage', 'Invoke-AzureLocalCluster', 'Invoke-FlowStep', 'Invoke-ToolsStep', 'Install-ChapterTwoNuGet',
            'Install-ChapterTwoModules', 'Install-ChapterTwoFeatures', 'Install-ChapterTwoTools', 'Invoke-WhoStep', 'New-ChapterTwoStep',
            'New-ChapterTwoFlowStep', 'New-FlowStep', 'New-StepCheck', 'New-Object', 'Invoke-SubscriptionStep', 'New-ChapterTwoLine',
            'New-ChapterTwoLineUnread', 'Invoke-RightsStep', 'Invoke-GiveAccountsStep', 'Invoke-GiveOwnStep', 'Add-ChapterTwoGiven',
            'Set-GiveSubscriptionPlan', 'Add-GiveProvider', 'Add-GiveGroup', 'Invoke-GiveSubscriptionStep', 'Set-GiveRolesPlan', 'Add-GiveRole',
            'Invoke-GiveRolesStep', 'Add-ChapterTwoDirectoryAllow', 'Set-GiveDirectoryPlan', 'Add-GiveDirectoryRight', 'Invoke-GiveDirectoryStep',
            'Set-GiveServersPlan', 'Set-GiveServersMarks', 'Add-GiveServersRight', 'Invoke-GiveServersStep',
            'Invoke-RightsDirectoryStep', 'Invoke-GiveVerifyStep', 'Invoke-KnownStep', 'Invoke-ParametersStep', 'New-ParametersBag',
            'Invoke-NewClusterPageStep',
            'New-ParametersCheck', 'Invoke-CheckStep', 'Invoke-ChapterTwoOnServer', 'Invoke-ServerStep', 'Invoke-HardwareStep',
            'Invoke-ChapterTwoChecker', 'Invoke-FirewallStep', 'Invoke-ReadinessStep', 'Invoke-IdracStep', 'Invoke-SettingsStep',
            'Set-ChapterTwoIdracSystem', 'Invoke-CablesStep', 'Enable-ChapterTwoPortAgents', 'Disable-ChapterTwoPortAgents', 'Invoke-ClusterStep',
            'Invoke-DrainCheckStep', 'Invoke-DrainRecordStep', 'Invoke-DrainPauseStep', 'Invoke-DrainVerifyStep', 'Invoke-DrainResumeStep',
            'Invoke-HandCheckStep', 'Invoke-HandServerStep', 'Invoke-HandStaysStep',
            'Set-DrainPausePlan', 'Set-DrainRecordPaused', 'Set-DrainPlacementPlan', 'Set-DrainResumePlan', 'Invoke-ChapterTwoDrainPause',
            'Invoke-ChapterTwoDrainResume', 'Invoke-ChapterTwoPlacementOut', 'Invoke-ChapterTwoPlacementIn', 'Invoke-InstallShutStep',
            'Invoke-InstallShutInside',
            'Set-InstallShutPlan', 'Invoke-InstallMediaStep', 'Set-InstallMediaPlan', 'Invoke-InstallRunStep', 'Set-InstallRunPlan',
            'Set-InstallShutRead', 'Set-InstallShutBlind', 'Invoke-ChapterTwoOnNewServer', 'Set-NewSettingsPlan', 'Invoke-NewSettingsStep',
            'Set-NewDrivesPlan', 'Invoke-NewDrivesStep', 'Invoke-NewVerifyStep', 'Set-NewArcPlan', 'Invoke-NewArcStep',
            'Reset-WindowContext', 'Reset-ChapterTwoInstallFiles', 'Reset-ChapterTwoInstallLeft', 'Reset-InstallServerStarted',
            'Reset-InstallServerDone', 'Set-FormDirectoryPlan', 'Invoke-FormDirectoryStep', 'New-FormDirectoryObjects', 'Set-FormAzurePlan',
            'Invoke-FormAzureStep', 'New-FormVault', 'Add-FormRole', 'Add-FormRoles', 'Set-FormSecret', 'New-FormIntent',
            'New-FormHostNetwork', 'New-FormDeploymentData', 'New-FormSettingsBody', 'Set-FormValidatePlan', 'Invoke-FormValidateStep',
            'Set-FormDeployAsk', 'Set-FormDeployPlan', 'Invoke-FormDeployStep', 'New-FormDeployBody', 'Set-FormFormedPlan',
            'Invoke-FormVerifyStep', 'Invoke-FormPlacesStep',
            'Invoke-AcrossScanStep', 'Set-AcrossPlace', 'New-AcrossNode', 'Invoke-AcrossPageStep', 'Invoke-AcrossMoveStep', 'Invoke-AcrossVm',
            'Invoke-FlowSteps', 'Add-MoveListRow', 'Add-AcrossEntry', 'Add-AcrossResult', 'Set-AcrossEntry', 'Set-AcrossGoText',
            'New-AcrossVmCtx', 'New-AcrossCheckStep', 'New-AcrossCareOffStep', 'New-AcrossGoStep', 'New-AcrossCareOnStep', 'New-AcrossVerifyStep',
            'New-AcrossPutBackStep', 'New-AcrossPlan', 'New-MovePlan', 'Set-MoveCopyPlan', 'Invoke-AcrossCheck', 'Invoke-AcrossCareOff',
            'Invoke-AcrossGo', 'Invoke-AcrossCareOn')
        # A command of Windows that changes something is CALLED in one part only, the install of the tools, and there are exactly
        # three. The parser of PowerShell finds the calls: a command that a text only names (the command line a task shows) is none.
        $found = @{}
        $tool = @{}
        foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) {
            $tokens = $null; $errors = $null
            $ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $script:C2Root $part), [ref]$tokens, [ref]$errors)
            $commands = @($ast.FindAll({ param($a) $a -is [System.Management.Automation.Language.CommandAst] }, $true))
            $calls = @($commands | ForEach-Object { "$($_.GetCommandName())" })
            $found[$part] = @($calls | Where-Object { $_ -match "^($verbs)-" -and $_ -notin $ours } | Sort-Object -Unique)
            if (@($calls | Where-Object { $_ -like 'dsacls*' }).Count -gt 0) { $tool[$part] = $true }
        }
        # What may be called, and where: the installs of the tools (after the yes of task 7.1); the two commands that keep the
        # sign-in to Azure in this window alone, and the one that sets how Azure's commands behave in this window alone;
        # the parameters file, put in its place when its new text is whole; the one
        # question to Azure about its policies (it is sent as a POST, and Azure only answers: nothing is made); the reads of
        # Azure through its own interface (a GET, or the question whether a name is free, which Azure only answers); the files of
        # chapter 2 (the parameters and the record of the rights), put in
        # their place when their new text is whole; and the two tasks of step 8 that give in Azure, each after its own
        # question: the providers and the resource group (task 8.4), the roles (task 8.5); and the one part of task 8.7 that
        # makes the account of the work a member of the group Administrators of a server and gives it full control of the
        # old cluster, after the sign-in name of that account was typed; and the one function of step 13
        # that runs a script on the server that becomes a node (a script that only reads, in this version), with the part
        # that runs Microsoft's own checker against such a server: it opens a session for the checker and closes it again,
        # and the checker only reads; and the one part of step 14 that connects to the iDRAC of such a server, through
        # the wizard's own functions for an iDRAC; and the one part of task 13.5 that switches the LLDP agent of such a
        # server on for its ports, after the yes of that task, and off again where it was off; and the one part of step
        # 11 that pauses a node of the old cluster with drain and resumes it, and takes it out of the VM placement of
        # Azure Local and puts it in again: Microsoft's own four commands for suspending and resuming a machine, each
        # after the question of its task; and the parts of the install of step 14: the one part that sends an iDRAC a
        # change (the power of the server, its virtual drive, its one start from that drive, a picture of its screen), the
        # tasks that call it for the power, the start and the virtual drive, each after its own question (a server is
        # switched off without its system being asked in one case alone: nobody can reach that system; a system that was
        # read, carries nothing and did not shut down on the request of its iDRAC is told from inside to shut down, after
        # its service tag was typed a second time), the part that
        # opens one port of this server for the install image and closes it again, and the part that builds the image:
        # it opens Microsoft's image and a copy of its installer on this server, and closes both again; and the one part
        # that compiles the small pieces of C# which hand the image out and write it, each under the name of its version
        # (a window that ran an older version keeps that version's classes); and the parts of the tasks that work in
        # the system which was just installed: the one part that reaches it (a remote session over HTTPS, as its local
        # administrator), the part whose script sets its first settings, and the part whose script clears its data
        # drives. Those two scripts run on the new system alone, after the question of their task, and the second after
        # the service tag of the server was typed; and the part of task 14.9, whose script runs Microsoft's own command
        # for the registration with Azure Arc on the new system, after the question of that task; and the two parts of
        # step 15 that make what a deployment needs: the one that lets Microsoft's own tool make the unit and the
        # deployment account in Active Directory, after the question of task 15.1, and the one that makes the vault,
        # gives the roles of a deployment and writes its two secrets in Azure, after the question of task 15.2 (it
        # also sets the subscription that this window works in); and the one part of tasks 15.3 and 15.4 that sends
        # Azure a request: the device record of the registered server, the empty record of the cluster, and the
        # deployment settings, to validate after the question of task 15.3, and to deploy after the name of the
        # cluster was typed in task 15.4; and the parts of step 18: the one that installs the cluster commands on this
        # server, after the question of task 18.1 (the wizard's own function of chapter 1 for that feature), and the two
        # that work on a VM which moves from one Azure Local system to another, each call after the question of its
        # task: the cluster role of the VM is removed in the cluster it leaves (task V.2), the VM is moved by the move by
        # copy of chapter 1 (task V.3), and a cluster role is made for it in the cluster that takes it (task V.4), or
        # again in the cluster it did not leave (task R.1). All of these are the wizard's own functions of chapter 1.
        # No other part calls a command that changes.
        $may = @{ 'Tools/Install.ps1' = @('Install-Module', 'Install-PackageProvider', 'Install-WindowsFeature')
            'Azure/SignIn.ps1' = @('Disable-AzContextAutosave', 'Update-AzConfig'); 'Who/Ask.ps1' = @('Set-AzContext'); 'Parameters/File.ps1' = @('Move-Item')
            'Subscription/Read.ps1' = @('Invoke-AzRestMethod'); 'Azure/Rest.ps1' = @('Invoke-AzRestMethod')
            'Give/Accounts.ps1' = @('Set-AzContext'); 'Give/Subscription.ps1' = @('New-AzResourceGroup', 'Register-AzResourceProvider')
            'Give/Roles.ps1' = @('New-AzRoleAssignment')
            'Give/Servers.ps1' = @('Add-ChapterTwoServerAdmin', 'Add-LocalGroupMember', 'Grant-ChapterTwoClusterFull', 'Grant-ClusterAccess')
            'Server/Read.ps1' = @('Invoke-Command')
            'Server/Checker.ps1' = @('Invoke-AzStackHciConnectivityValidation', 'Invoke-AzStackHciHardwareValidation', 'New-PSSession', 'Remove-PSSession')
            'Idrac/Open.ps1' = @('Enable-IdracTls', 'Invoke-IdracRequest', 'New-IdracSession')
            'Cables/Read.ps1' = @('Disable-NetLldpAgent', 'Enable-NetLldpAgent')
            'Drain/Change.ps1' = @('New-MocPhysicalNode', 'Remove-MocPhysicalNode', 'Resume-ClusterNode', 'Suspend-ClusterNode')
            'Idrac/Change.ps1' = @('Invoke-IdracRequest'); 'Install/ShutStep.ps1' = @('Set-ChapterTwoServerPower', 'Stop-ChapterTwoServerInside')
            'Install/MediaStep.ps1' = @('Dismount-ChapterTwoMedia', 'Mount-ChapterTwoMedia')
            'Install/RunStep.ps1' = @('Dismount-ChapterTwoMedia', 'Set-ChapterTwoBootOnce', 'Set-ChapterTwoServerPower')
            'Install/Serve.ps1' = @('New-NetFirewallRule', 'Remove-NetFirewallRule'); 'Install/Types.ps1' = @('Add-Type')
            'Install/Image.ps1' = @('Dismount-DiskImage', 'Dismount-WindowsImage', 'Mount-DiskImage', 'Mount-WindowsImage')
            'NewSystem/Remote.ps1' = @('Invoke-Command', 'New-PSSessionOption'); 'NewSystem/SettingsStep.ps1' = @('New-Item', 'Set-Item', 'Set-ItemProperty')
            'NewSystem/DrivesRead.ps1' = @('Clear-Disk', 'Remove-StoragePool', 'Remove-VirtualDisk', 'Reset-PhysicalDisk', 'Set-Disk',
                'Set-StoragePool', 'Update-StorageProviderCache')
            'NewSystem/ArcStep.ps1' = @('Invoke-AzStackHciArcInitialization')
            'Form/Directory.ps1' = @('New-HciAdObjectsPreCreation')
            'Form/Azure.ps1' = @('Invoke-AzRestMethod', 'New-AzRoleAssignment', 'Set-AzContext', 'Set-AzKeyVaultSecret')
            'Form/Requests.ps1' = @('Invoke-AzRestMethod'); 'Across/ScanStep.ps1' = @('Install-ClusterTools')
            'Across/VmWork.ps1' = @('Add-ClusterVMRole', 'Invoke-MoveCopySteps', 'Remove-ClusterVMGroup'); 'Across/VmEnd.ps1' = @('Add-ClusterVMRole') }
        foreach ($part in $may.Keys) { @($found[$part]) | Should -Be $may[$part] -Because $part }
        # Chapter 2 sends an iDRAC a change from one part only, the one of the install (Idrac/Change.ps1). Every other part
        # sends nothing but reads: where it sends a request itself, the request names no method, and a request without one
        # is a GET. The sign-in and the sign-out are the wizard's own functions.
        $sends = @{}
        foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) {
            if ([System.IO.File]::ReadAllText((Join-Path $script:C2Root $part)) -match 'Invoke-IdracRequest[^\r\n]*-Method') { $sends[$part] = $true }
        }
        @($sends.Keys) | Should -Be @('Idrac/Change.ps1')
        # The picture of the screen is a request that an iDRAC takes as a change too: two tasks alone ask for it, the
        # one that watches the install and the one that shows a server which nobody can read before it is switched off.
        $screens = @{}
        foreach ($part in @($found.Keys)) {
            if ([System.IO.File]::ReadAllText((Join-Path $script:C2Root $part)) -match '(?m)^[^#\r\n]*Save-ChapterTwoScreen -') { $screens[$part] = $true }
        }
        @($screens.Keys | Sort-Object) | Should -Be @('Install/RunStep.ps1', 'Install/ShutStep.ps1')
        # A change is sent to an iDRAC through one function, and that function is called in its own part alone: every
        # other part asks for a change by one of the named functions of that part (the power, the virtual drive, the
        # one start from it), which the list above ties to the tasks that may call them.
        $senders = @{}
        foreach ($part in @($found.Keys)) {
            if ([System.IO.File]::ReadAllText((Join-Path $script:C2Root $part)) -match '(?m)^[^#\r\n]*Send-ChapterTwoIdracChange -') { $senders[$part] = $true }
        }
        @($senders.Keys) | Should -Be @('Idrac/Change.ps1')
        # An access list of the directory is written in one part only, through the directory's own interface: task 8.6
        # adds one entry there, for its object only, after the sign-in name of the account was typed. No part calls dsacls:
        # that tool hands a right down to the objects below unless it is told otherwise.
        $writes = @{}
        foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) {
            if ([System.IO.File]::ReadAllText((Join-Path $script:C2Root $part)) -match '\.CommitChanges\(') { $writes[$part] = $true }
        }
        @($writes.Keys) | Should -Be @('Directory/Rights.ps1')
        @($tool.Keys) | Should -BeNullOrEmpty
        @($found.Keys | Where-Object { -not $may.ContainsKey($_) -and @($found[$_]).Count -gt 0 }) | Should -BeNullOrEmpty
    }

    It 'S-C2DRY-9: the shared results table counts dry rows on their own, and says nothing of them when there is none' {
        $rows = @([pscustomobject]@{ Id = '1.1'; Name = 'Ports'; Result = 'OK'; Seconds = 3; Detail = '' })
        Write-FlowSummary -Title 'Step 1' -Rows $rows
        (Get-C2Text) | Should -Match '(?m)^  totals: 1 done, 0 failed, 0 not done$'
        Reset-HV
        Install-HVMocks
        $rows += [pscustomobject]@{ Id = '1.2'; Name = 'Storage'; Result = 'DRY'; Seconds = 0; Detail = '' }
        Write-FlowSummary -Title 'Step 1' -Rows $rows
        # a real task ran in the same table: the sentence speaks of the dry task only
        (Get-C2Text) | Should -Match '(?m)^  totals: 1 done, 0 failed, 0 not done; 1 shown as a dry run: those changed nothing$'
    }

    # Given a start of Setup-AzureLocalCluster.ps1 with -Entry and a number of the earlier numbering (20 to 30); When
    # the run reads what it was started with; Then it takes the step that has that work now (27 is 14), -Step wins
    # when both are given, and no parameter means the page; and the script takes -Step 7 to 18 and -Entry 20 to 30
    # and nothing outside them, and its help lists the steps as the page names them; So that a call written for the
    # earlier numbers still runs the same work; As measured by the step taken, the two ranges and the help text.
    It 'S-C2DRY-10: -Entry with an earlier number starts the step that has that work now, and the help lists the steps as the page does' {
        Get-ChapterTwoStartStep -Bound @{ Entry = 27 } | Should -Be 14
        Get-ChapterTwoStartStep -Bound @{ Entry = 20 } | Should -Be 7
        Get-ChapterTwoStartStep -Bound @{ Entry = 30 } | Should -Be 17
        Get-ChapterTwoStartStep -Bound @{ Step = 9; Entry = 27 } | Should -Be 9
        Get-ChapterTwoStartStep -Bound @{} | Should -Be 0
        Get-ChapterTwoStartStep -Bound $null | Should -Be 0
        $file = Join-Path $global:HVRoot 'Setup-AzureLocalCluster.ps1'
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($file, [ref]$null, [ref]$null)
        $ranges = @{}
        foreach ($p in @($ast.ParamBlock.Parameters)) {
            $a = @($p.Attributes | Where-Object { $_.TypeName.Name -eq 'ValidateRange' })[0]
            $ranges[$p.Name.VariablePath.UserPath] = @($a.PositionalArguments | ForEach-Object { [int]$_.Value })
        }
        $ranges['Step'] | Should -Be @(7, 18)
        $ranges['Entry'] | Should -Be @(20, 30)
        $help = [System.IO.File]::ReadAllText($file)
        foreach ($entry in @(Get-ChapterTwoEntries)) {
            $help | Should -Match ("(?m)^ +$($entry.Key)  " + [regex]::Escape("Step $($entry.Key) - $($entry.Title)") + '\r?$')
        }
    }
}
