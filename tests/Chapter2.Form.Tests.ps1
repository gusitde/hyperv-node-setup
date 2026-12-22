# Step 15 of chapter 2, tasks 15.1 and 15.2 for real: the unit and the deployment account in Active Directory, and
# what the deployment needs in Azure (S-FORM-1 to S-FORM-9). The stand-in is Helpers/Extra.Form.ps1: no test reaches
# a real directory, a real cloud or a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Unit = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'
    $script:Deploy = 'Deploy-Account-Pw-9$'
    $script:Local = 'Local-Admin-Pass-1!'
    $script:Server = 'aaaaaaaa-0000-0000-0000-000000000001'
    $script:Service = '99999999-0000-0000-0000-000000000009'
    function script:Invoke-FormRun {
        param([string[]]$Ids, [string[]]$Answers = @(), [string[]]$Typed = @())
        $global:HVAnswers.Clear()
        Set-HVFormTyped -Texts $Typed
        return (Invoke-HVEntryRun -Key 15 -Ids $Ids -Answers $Answers)
    }
    function script:Get-FormRow { param($Run, [string]$Id) return @($Run.Rows | Where-Object { $_.Id -eq $Id })[0] }
    function script:Get-FormAll {
        $all = @($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts) + @($global:HVForm.Prompts)
        return (($all -join "`n") -replace '\s+', ' ')
    }
}
AfterAll {
    Remove-Variable -Name HVWho, HVForm -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 15, tasks 15.1 and 15.2: the directory and Azure before the cluster is formed' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
    }

    # Given a plan whose unit and deployment account are not in the directory, and a person who may make units;
    # When task 15.1 runs, its question is answered with yes and the password is typed twice; Then Microsoft's tool
    # is called once with the unit and the account of the plan, each line it writes is shown as it comes, after
    # "Microsoft:" and before its next line, the row says that both were made and that the directory takes the
    # password, and the password is nowhere on the screen or in a log; So that the unit and the account are made by
    # Microsoft's own tool and proven by a read, and what the tool says is seen while it runs; As measured by the
    # call, the row, the text, and the count of the lines shown when the tool writes its second line.
    It 'S-FORM-1: task 15.1 makes the unit and the deployment account with Microsoft''s tool, and reads them back' {
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        $run.Exit | Should -Be 0
        (Get-FormRow $run '15.1').Result | Should -Be 'OK'
        (Get-FormRow $run '15.1').Detail | Should -Be 'the unit and the account are there (made now); the three rights on the unit; password taken'
        @($global:HVLines | Where-Object { $_ -eq "INFO Read back: $($script:Unit), and in it azl-new-deploy." }).Count | Should -Be 1
        @($global:HVForm.Directory.Calls) | Should -Be @("make $($script:Unit) for azl-new-deploy")
        $all = Get-FormAll
        # the question with the whole path of the unit would be longer than a line of the console: it names the cluster
        $all | Should -Match 'Make the unit of AZL-NEW and its deployment account azl-new-deploy\?'
        $all | Should -Match 'Now: the unit OU=AZL-NEW,OU=Servers,DC=corp,DC=example is not there yet; the account azl-new-deploy is not there yet\.'
        $all | Should -Match 'INFO Microsoft: The unit was made\. INFO Microsoft: The account was made and has its rights on the unit\.'
        $shown = @($global:HVForm.Directory.ShownAt)
        ($shown[1] - $shown[0]) | Should -Be 1 -Because 'the first line of the tool is on the console before it writes its second'
        $all | Should -Not -Match ([regex]::Escape($script:Deploy))
        @($global:HVForm.Prompts) | Should -Be @('  Password of azl-new-deploy (it is not shown)', '  The same password again')
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given the same plan; When a password that Azure Local would refuse is typed, then two that differ, then a good
    # one twice; Then each wrong try is said and asked again, and the tool runs once with the good one; and when
    # nothing is typed at all the task fails and the tool does not run; So that no account is made with a password
    # that the deployment refuses; As measured by the warnings, the calls and the rows.
    It 'S-FORM-2: a password that Azure Local would refuse, or two that differ, is asked again; without one nothing is made' {
        $run = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed 'short', $script:Deploy, 'another-Pass-word-1!', $script:Deploy, $script:Deploy
        (Get-FormRow $run '15.1').Result | Should -Be 'OK'
        @($global:HVLines | Where-Object { $_ -eq 'WARN Azure Local would refuse this password: it is shorter than 14 characters.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'WARN The two passwords are not the same.' }).Count | Should -Be 1
        @($global:HVForm.Directory.Calls).Count | Should -Be 1
        $global:HVForm.Directory.Password | Should -Be $script:Deploy
        # a domain controller that does not know the new account yet is asked again, and the task still reads OK
        Set-HVForm
        $global:HVForm.Directory.Behind = 2
        $late = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $late '15.1').Result | Should -Be 'OK'
        $global:HVForm.Directory.Asked | Should -Be 3
        Set-HVForm
        $none = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed @()
        (Get-FormRow $none '15.1').Result | Should -Be 'FAIL'
        (Get-FormRow $none '15.1').Detail | Should -Match 'no password was given for the deployment account\. Nothing was made'
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
    }

    # Given a directory that holds the unit and the account already; When task 15.1 runs; Then it asks no question
    # about making, asks the password once, makes nothing, and its row says that both were there; and a password
    # that the directory refuses fails the task; So that a second run never makes anything twice, and a wrong
    # password is found here and not in the deployment; As measured by the questions, the calls and the rows.
    It 'S-FORM-3: with the unit and the account there, task 15.1 makes nothing and proves the password that is typed' {
        Set-HVFormDirectoryThere
        $run = Invoke-FormRun -Ids '15.1' -Typed $script:Deploy
        (Get-FormRow $run '15.1').Result | Should -Be 'OK'
        (Get-FormRow $run '15.1').Detail | Should -Be 'the unit and the account are there (not changed); the three rights on the unit; password taken'
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
        @($global:HVForm.Prompts) | Should -Be @('  Password of azl-new-deploy (it is not shown)')
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 0
        (Get-FormAll) | Should -Match 'Nothing is made\. The password of the account is asked once: task 15\.2 needs it\.'
        Set-HVForm
        Set-HVFormDirectoryThere
        $wrong = Invoke-FormRun -Ids '15.1' -Typed 'Not-the-pass-word-7!'
        (Get-FormRow $wrong '15.1').Result | Should -Be 'FAIL'
        (Get-FormRow $wrong '15.1').Detail | Should -Match 'Active Directory does not take the password that was typed for azl-new-deploy'
    }

    # Given an account of that name outside the unit, a name that Azure Local refuses, and a person who may not
    # make units; When task 15.1 is reached; Then each fails before its question with the reason, the third writes
    # the commands for a domain administrator into a file and names it, and Microsoft's tool never runs; So that
    # nothing is made that cannot be right; As measured by the rows, the file and the calls that were not made.
    It 'S-FORM-4: an account elsewhere, a refused name, or no right to make units stops task 15.1 before its question' {
        Set-HVFormDirectoryThere -Place 'CN=azl-new-deploy,OU=People,DC=corp,DC=example'
        $else = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $else '15.1').Result | Should -Be 'FAIL'
        $outside = 'has an account azl-new-deploy already, outside the unit \(CN=azl-new-deploy,OU=People,DC=corp,DC=example\)'
        (Get-FormRow $else '15.1').Detail | Should -Match $outside
        Set-HVForm
        Get-FormAccountDoubt -Name 'admin' | Should -Be 'Azure Local refuses the name admin'
        Get-FormAccountDoubt -Name '9deploy' | Should -Match '1 to 20 letters'
        Get-FormAccountDoubt -Name 'Administrator' | Should -Match 'the name of the local administrator'
        Get-FormAccountDoubt -Name 'azl-new-deploy' | Should -Be ''
        $global:HVForm.Directory.MayMake = $false
        $may = Invoke-FormRun -Ids '15.1' -Answers 'y' -Typed $script:Deploy, $script:Deploy
        (Get-FormRow $may '15.1').Result | Should -Be 'FAIL'
        $not = 'your account may not make the unit OU=AZL-NEW,OU=Servers,DC=corp,DC=example: task 8\.6 gives the right to make units there\.'
        (Get-FormRow $may '15.1').Detail | Should -Match $not
        $file = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster-directory-commands.txt'
        $text = [System.IO.File]::ReadAllText($file)
        $text | Should -Match "New-HciAdObjectsPreCreation -AzureStackLCMUserCredential \(Get-Credential -UserName 'azl-new-deploy' "
        $text | Should -Match "-AsHciOUName 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'"
        $text | Should -Not -Match ([regex]::Escape($script:Deploy))
        @($global:HVForm.Directory.Calls).Count | Should -Be 0
        @($global:HVPrompts | Where-Object { $_ -like '*y/N*' }).Count | Should -Be 0
    }

    # Given a server without the tools, or without only the Group Policy commands that Microsoft's tool for Active
    # Directory needs, and a plan that does not name the unit yet; When step 15 is reached; Then
    # task 15.1 is left out with the reason, and task 15.2 is left out because task 15.1 did not run; So that
    # nothing is asked where nothing can be done; As measured by the rows.
    It 'S-FORM-5: without the tools, or without the answers of task 9.2, both tasks are left out with the reason' {
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'missing'; Text = 'MISSING' } }) }
        $run = Invoke-FormRun -Ids '15.1', '15.2'
        (Get-FormRow $run '15.1').Result | Should -Be 'SKIP'
        $tools = 'a tool for it is not on this server (AsHciADArtifactsPreCreationTool, RSAT-AD-PowerShell, GPMC): task 7.1 installs it'
        (Get-FormRow $run '15.1').Detail | Should -Be $tools
        (Get-FormRow $run '15.2').Result | Should -Be 'SKIP'
        $azure = 'a tool for it is not on this server \(Az\.Accounts, Az\.Resources, Az\.KeyVault\): task 7\.1 installs it'
        (Get-FormRow $run '15.2').Detail | Should -Match $azure
        # only the Group Policy commands that Microsoft's tool needs are missing: left out before any password is asked
        Mock Get-ChapterTwoToolState {
            @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = @('there', 'missing')[[int]($_.Name -eq 'GPMC')] } })
        }
        $gpmc = Invoke-FormRun -Ids '15.1'
        $row = Get-FormRow $gpmc '15.1'
        "$($row.Result)|$($row.Detail)" | Should -Be 'SKIP|a tool for it is not on this server (GPMC): task 7.1 installs it'
        Install-HVFormDirectoryMocks
        $alone = Invoke-FormRun -Ids '15.2'
        (Get-FormRow $alone '15.2').Result | Should -Be 'SKIP'
        (Get-FormRow $alone '15.2').Detail | Should -Match 'task 15\.1 did not run this time: it asks the password of the deployment account'
        Reset-HVGive
        Set-HVGiveFile
        $bare = Invoke-FormRun -Ids '15.1'
        (Get-FormRow $bare '15.1').Result | Should -Be 'SKIP'
        (Get-FormRow $bare '15.1').Detail | Should -Be 'task 9.2 has not named the unit and the deployment account of the new cluster yet'
    }

    # Given task 15.1 ran, a server that is registered and connected, no vault and no role; When task 15.2 runs and
    # its question is answered with yes; Then the password of the local administrator is asked once and proven on
    # the server by its service tag, the vault is made with rights by roles, three roles go to the identity of the
    # server and one to Azure Local's own service, the two secrets carry the name and the password of each account
    # under the names of Microsoft's template, each thing is in the record, and the row says what was read back; So
    # that the deployment finds in Azure what Microsoft's own template would make; As measured by the calls, the
    # secrets, the record and the row.
    It 'S-FORM-6: task 15.2 makes the vault, writes the two secrets and gives the four roles, and reads all of it back' {
        $run = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        $run.Exit | Should -Be 0
        (Get-FormRow $run '15.2').Result | Should -Be 'OK'
        (Get-FormRow $run '15.2').Detail | Should -Be 'the vault and 2 secrets are read back; every role is held (3 per server, 1 for the service)'
        $read = 'INFO Read back: the vault azl-new-kv and the roles on rg-azl-old, for 1 server(s) and the service.'
        @($global:HVLines | Where-Object { $_ -eq $read }).Count | Should -Be 1
        $a = $global:HVForm.Azure
        $three = @('Azure Stack HCI Connected InfraVMs', 'Azure Stack HCI Device Management Role', 'Key Vault Secrets User')
        @($a.Roles[$script:Server] | Sort-Object) | Should -Be $three
        @($a.Roles[$script:Service]) | Should -Be @('Azure Connected Machine Resource Manager')
        @($a.Calls | Where-Object { $_ -like 'role *' } | Where-Object { $_ -notlike '* (ServicePrincipal) on rg-azl-old' }).Count | Should -Be 0
        $a.Secrets['AZL-NEW-LocalAdminCredential'] | Should -Be "Administrator:$($script:Local)"
        $a.Secrets['AZL-NEW-AzureStackLCMUserCredential'] | Should -Be "azl-new-deploy:$($script:Deploy)"
        @($a.Kinds.Values | Sort-Object -Unique) | Should -Be @('Secret')
        $body = $a.Vault.Body | ConvertFrom-Json
        $body.properties.enableRbacAuthorization | Should -BeTrue
        $body.properties.softDeleteRetentionInDays | Should -Be 30
        $body.location | Should -Be 'eastus'
        @($global:HVForm.Users | Select-Object -Unique) | Should -Be @('AZN-01\Administrator@10.10.50.11')
        $given = @(Get-HVGiven | Where-Object { $_.what -in 'vault', 'role' })
        @($given | Where-Object { $_.what -eq 'vault' } | ForEach-Object { $_.name }) | Should -Be @('azl-new-kv')
        @($given | Where-Object { $_.what -eq 'role' }).Count | Should -Be 4
        @($given | Where-Object { $_.to -eq "Azure Local's own service" }).Count | Should -Be 1
        $all = Get-FormAll
        $all | Should -Match 'Make the vault azl-new-kv, write its two secrets and give the 4 roles on rg-azl-old\?'
        $all | Should -Match 'OK AZN-01 takes the password of its local administrator \(service tag ABC1231\)\.'
        $all | Should -Not -Match ([regex]::Escape($script:Deploy))
        $all | Should -Not -Match ([regex]::Escape($script:Local))
        @($global:HVLines + $global:HVPrompts | Where-Object { "$_".Length -gt 104 }) | Should -BeNullOrEmpty
    }

    # Given a server that Azure does not list, one that is not connected, a vault name that somebody else holds,
    # and a wrong password of the local administrator; When task 15.2 is reached; Then each fails with the reason
    # and what sets it right, and nothing is made in Azure; So that no right goes to an identity that is not there,
    # and no secret holds a password that the server refuses; As measured by the rows and the calls not made.
    It 'S-FORM-7: a server that is not registered, a taken vault name, or a wrong administrator password: nothing is made in Azure' {
        $global:HVForm.Azure.Machines['AZN-01'].Status = 'Disconnected'
        $off = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $off '15.2').Result | Should -Be 'FAIL'
        $not = 'AZN-01 is not registered with Azure Arc in rg-azl-old \(Azure lists it as Disconnected\): task 14\.9 registers it'
        (Get-FormRow $off '15.2').Detail | Should -Match $not
        Set-HVForm
        $global:HVForm.Azure.Machines.Remove('AZN-01')
        $gone = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $gone '15.2').Detail | Should -Match 'AZN-01 is not registered with Azure Arc in rg-azl-old \(Azure does not list it\)'
        Set-HVForm
        $global:HVForm.Azure.Vault.State = 'taken'
        $taken = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $taken '15.2').Result | Should -Be 'FAIL'
        $held = 'the name azl-new-kv is taken in Azure: by another vault, or by a deleted vault that Azure still keeps\. '
        (Get-FormRow $taken '15.2').Detail | Should -Match ($held + 'Task 9\.2 names another')
        Set-HVForm
        $wrong = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, 'Not-the-local-pass-1!'
        (Get-FormRow $wrong '15.2').Result | Should -Be 'FAIL'
        $refused = 'the new system of AZN-01 could not be reached at 10\.10\.50\.11, port 5986, as its local administrator'
        (Get-FormRow $wrong '15.2').Detail | Should -Match $refused
        @($global:HVForm.Azure.Calls).Count | Should -Be 0
    }

    # Given a vault and roles that are there already; When task 15.2 runs; Then nothing is made or given twice, the
    # two secrets are written anew, and the row reads OK; and when a role does not show after the giving, or the
    # vault gives its rights by policies and not by roles, the read back fails with the reason; and a vault that
    # refuses a secret at first is tried again; So that a second run is safe, and the read back proves and never
    # assumes; As measured by the calls and the rows.
    It 'S-FORM-8: what is there is left alone and the secrets are written anew; a role or a vault that reads wrong fails the read back' {
        $a = $global:HVForm.Azure
        $a.Vault.State = 'ours'
        $a.Roles[$script:Server] = @('Azure Stack HCI Device Management Role', 'Key Vault Secrets User', 'Azure Stack HCI Connected InfraVMs')
        $a.Roles[$script:Service] = @('Azure Connected Machine Resource Manager')
        $a.Refuses = 2
        $run = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $run '15.2').Result | Should -Be 'OK'
        @($a.Calls | Where-Object { $_ -like 'role *' -or $_ -like '* vault' }).Count | Should -Be 0
        @($a.Calls | Where-Object { $_ -like 'secret *' }).Count | Should -Be 2
        @($global:HVLines | Where-Object { $_ -like 'INFO The vault does not take the secret yet*Try 1 of 10.' }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO is there already: the vault azl-new-kv' }).Count | Should -Be 1
        Set-HVForm
        $global:HVForm.Azure.Vault.State = 'ours'
        $global:HVForm.Azure.Vault.Rbac = $false
        $policies = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $policies '15.2').Result | Should -Be 'FAIL'
        (Get-FormRow $policies '15.2').Detail | Should -Match 'the vault azl-new-kv does not give its rights by roles'
        Set-HVForm
        Mock New-AzRoleAssignment { [pscustomobject]@{ RoleAssignmentId = 'lost' } }
        $lost = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $lost '15.2').Result | Should -Be 'FAIL'
        (Get-FormRow $lost '15.2').Detail | Should -Match 'after the giving, 4 role\(s\) do not read as held on rg-azl-old'
    }

    # Given a window that is not signed in to Azure; When task 15.2 is reached; Then its head says so and reads
    # nothing of Azure before the question, and after the yes the task signs in once and goes on; and in step 15
    # says that every task of it does its work for real; So that nobody is asked to sign in for a task
    # that was not chosen; As measured by the sign-ins, the head and the list of the step.
    It 'S-FORM-9: a window that is not signed in signs in after the yes of task 15.2; step 15 says that every task is real' {
        $global:HVForm.Azure.SignedIn = ''
        Mock Open-FormAzure { $global:HVForm.Azure.SignIns++; $global:HVForm.Azure.SignedIn = 'helper@partner.example'; 'helper@partner.example' }
        $run = Invoke-FormRun -Ids '15.1', '15.2' -Answers 'y', 'y' -Typed $script:Deploy, $script:Deploy, $script:Local
        (Get-FormRow $run '15.2').Result | Should -Be 'OK'
        $global:HVForm.Azure.SignIns | Should -Be 1
        (Get-FormAll) | Should -Match 'This window is not signed in to Azure yet: after your yes the task signs in and reads what is there\.'
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 15
        $real = '^WARN IN THIS VERSION every task of this step does its work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
        @(Get-ChapterTwoEntry -Key 15).Tasks[0].Name | Should -Be 'Directory'
        @(Get-ChapterTwoEntry -Key 15).Tasks[1].Name | Should -Be 'Azure'
    }
}
