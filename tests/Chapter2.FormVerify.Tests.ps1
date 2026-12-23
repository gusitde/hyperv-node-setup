# Step 15 of chapter 2, tasks 15.5 and 15.6 for real: the formed cluster is verified, and its places for the VMs
# are read and kept (S-FORM-18 to S-FORM-21). The stand-ins are Helpers/Extra.Form.ps1 and
# Helpers/Extra.FormRun.ps1: no test reaches a real cloud or a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Local = 'Local-Admin-Pass-1!'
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

Describe 'Step 15, tasks 15.5 and 15.6: the formed cluster is verified and its places for the VMs are kept' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVForm
        Install-HVFormDirectoryMocks
        Install-HVFormAzureMocks
        Set-HVFormRun
        Install-HVFormRunMocks
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
    }

    # Given a cluster that Azure has formed: the deployment says Succeeded, Azure shows the cluster as connected with
    # its place for VMs and its bridge, and on the server the node is up and the pool and the volumes are healthy;
    # When task 15.5 runs; Then it asks nothing but the password of the local administrator, reads Azure and the
    # server, shows seven lines that are all OK with what was found, and changes nothing; So that a deployment that
    # says Succeeded is proven by what the cluster and Azure show; As measured by the lines, the row and the requests.
    It 'S-FORM-18: task 15.5 reads the formed cluster in Azure and on the server: seven lines, all OK' {
        $run = Invoke-FormRun -Ids '15.5' -Typed $script:Local
        (Get-FormRow $run '15.5').Result | Should -Be 'OK'
        (Get-FormRow $run '15.5').Detail | Should -Be '7 of 7 lines are OK'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        @($global:HVPrompts).Count | Should -Be 0
        @($global:HVForm.Prompts).Count | Should -Be 1
        $all = Get-FormAll
        $all | Should -Match 'F-1 Azure reports the deployment as Succeeded OK'
        $all | Should -Match 'Azure says Succeeded, in Deploy mode'
        $all | Should -Match 'status ConnectedRecently, connection Connected'
        $all | Should -Match 'azl-new-cl: Succeeded'
        $all | Should -Match 'azl-new-arcbridge: Running'
        $all | Should -Match 'AZN-01: Up'
        $all | Should -Match 'Pool 1: Healthy'
        $all | Should -Match 'Infrastructure_1: Healthy, UserStorage_1: Healthy'
        $all | Should -Not -Match ([regex]::Escape($script:Local))
    }

    # Given a formed cluster with one thing wrong: a node that is down, a server that does not take the password,
    # or a cluster that Azure does not show as connected yet; When task 15.5 runs; Then the line of that thing is
    # MISSING with what sets it right, or NOT CHECKED when it could not be read, the row has gaps and names the
    # lines, and no line that could not be read is taken for a good one; So that the row never says more than was
    # read; As measured by the rows and the lines.
    It 'S-FORM-19: a node that is down is MISSING, a server that cannot be read is NOT CHECKED, and the row names the lines' {
        $global:HVForm.Cluster.Nodes = @(@{ Name = 'AZN-01'; State = 'Down' })
        $global:HVForm.Cluster.Disks = @(@{ Name = 'Infrastructure_1'; Health = 'Healthy' }, @{ Name = 'UserStorage_1'; Health = 'Warning' })
        $down = Invoke-FormRun -Ids '15.5' -Typed $script:Local
        (Get-FormRow $down '15.5').Result | Should -Be 'GAPS'
        (Get-FormRow $down '15.5').Detail | Should -Be '5 of 7 lines are OK; MISSING: F-5, F-7'
        (Get-FormAll) | Should -Match 'AZN-01: Down'
        Set-HVFormRun
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $wrong = Invoke-FormRun -Ids '15.5' -Typed 'Not-the-local-pass-1!'
        (Get-FormRow $wrong '15.5').Result | Should -Be 'GAPS'
        (Get-FormRow $wrong '15.5').Detail | Should -Be '4 of 7 lines are OK; NOT CHECKED: F-5, F-6, F-7'
        (Get-FormAll) | Should -Match 'it could not be read: the new system of AZN-01 could not be reached at 10\.10\.50\.11, port 5986'
        Set-HVFormRun
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $global:HVForm.Azure.Record = @{ status = 'NotConnectedRecently'; connectivityStatus = 'Disconnected' }
        $global:HVForm.Azure.Location = ''
        $global:HVForm.Azure.Bridges = @()
        $late = Invoke-FormRun -Ids '15.5' -Typed $script:Local
        (Get-FormRow $late '15.5').Detail | Should -Be '4 of 7 lines are OK; MISSING: F-2, F-3, F-4'
        (Get-FormAll) | Should -Match 'Azure shows it some minutes after the deployment: choose this step again\.'
    }

    # Given a cluster that is not formed yet; When task 15.5 or 15.6 is reached in a window that is signed in to
    # Azure; Then the task is left out and says where Azure stands; and in a window that is not signed in, task
    # 15.5 signs in, its first line is MISSING, and the server is not asked for a password; So that nobody verifies
    # a cluster that is not there; As measured by the rows, the lines and the password questions.
    It 'S-FORM-20: a cluster that is not formed is not verified: left out when Azure can be read, one line when it cannot yet' {
        Set-HVFormSettings -Mode 'Deploy' -State 'InProgress'
        $run = Invoke-FormRun -Ids '15.5', '15.6'
        (Get-FormRow $run '15.5').Result | Should -Be 'SKIP'
        $want = 'Azure does not report the deployment of AZL-NEW as Succeeded (Azure says InProgress, in Deploy mode): task 15.4 forms the cluster'
        (Get-FormRow $run '15.5').Detail | Should -Be $want
        (Get-FormRow $run '15.6').Result | Should -Be 'SKIP'
        $global:HVForm.Azure.SignedIn = ''
        Mock Open-FormAzure { $global:HVForm.Azure.SignIns++; $global:HVForm.Azure.SignedIn = 'helper@partner.example'; 'helper@partner.example' }
        $out = Invoke-FormRun -Ids '15.5'
        (Get-FormRow $out '15.5').Result | Should -Be 'GAPS'
        (Get-FormRow $out '15.5').Detail | Should -Be '3 of 5 lines are OK; MISSING: F-1; NOT CHECKED: F-5'
        $global:HVForm.Azure.SignIns | Should -Be 1
        @($global:HVForm.Prompts).Count | Should -Be 0
    }

    # Given a formed cluster with a volume for the workloads and a virtual switch for the VMs; When tasks 15.5 and
    # 15.6 run in one run; Then the server is read once, task 15.6 shows the volume with its size and the switch by
    # its name, keeps both in the parameters file, and changes nothing on the cluster; and when Azure made no volume
    # for workloads, the line says so with what to do and the file keeps no volume; and step 15 says that every
    # task of it does its work for real; So that the move of the VMs finds its target; As measured by the file, the
    # lines, the rows and the reads of the server.
    It 'S-FORM-21: task 15.6 reads the volume for the workloads and the switch for the VMs, and keeps both' {
        $run = Invoke-FormRun -Ids '15.5', '15.6' -Typed $script:Local
        (Get-FormRow $run '15.6').Result | Should -Be 'OK'
        (Get-FormRow $run '15.6').Detail | Should -Be '2 of 2 lines are OK'
        @($global:HVForm.Users) -join ' ' | Should -Be 'AZN-01\ASBuiltInAdmin@10.10.50.11 AZN-01\ASBuiltInAdmin@10.10.50.11'
        $kept = (Read-ChapterTwoParameters).places
        "$($kept.cluster)|$($kept.volume)|$($kept.switch)" | Should -Be 'AZL-NEW|C:\ClusterStorage\UserStorage_1|ConvergedSwitch(compute_management)'
        (Get-FormAll) | Should -Match 'C:\\ClusterStorage\\UserStorage_1, 2[.,]00 TB, 1[.,]90 TB free'
        @($global:HVForm.Azure.Requests).Count | Should -Be 0
        Set-HVFormRun
        Set-HVFormSettings -Mode 'Deploy' -State 'Succeeded'
        $global:HVForm.Cluster.Volumes = @($global:HVForm.Cluster.Volumes | Where-Object { $_.Path -match 'Infrastructure' })
        $global:HVLines.Clear()
        $none = Invoke-FormRun -Ids '15.6' -Typed $script:Local
        (Get-FormRow $none '15.6').Result | Should -Be 'GAPS'
        (Get-FormRow $none '15.6').Detail | Should -Be '1 of 2 lines are OK; MISSING: P-1'
        "$((Read-ChapterTwoParameters).places.volume)" | Should -Be ''
        (Get-FormAll) | Should -Match 'A place that is missing is kept as empty, never as an older value\.'
        @(Get-HVLineMatch 'Kept in the parameters file: the volume for the workloads and the switch').Count | Should -Be 0
        (Get-FormAll) | Should -Match 'Make a volume for workloads in the Azure portal, at the cluster, then choose this step again\.'
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 15
        $real = '^WARN IN THIS VERSION every task of this step does its work for real, each after its own questions\.'
        @(Get-HVLineMatch $real).Count | Should -Be 1
    }
}
