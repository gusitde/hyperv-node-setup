# Task 7.1 of chapter 2, the first task that does real work (S-TOOLS-1 to S-TOOLS-11): the tools of the server the wizard
# runs on. It reads which PowerShell modules of Microsoft and which Windows features are there, asks once when one is
# missing, installs the missing ones, and reads them back with the signature of each module. The stand-in server holds its
# tools as a list of names: the reads answer from it, the installs add to it. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:AllTools = @($script:ChapterTwoTools | ForEach-Object { $_.Name })
    # The stand-in server: the tools it has, whether it has the NuGet provider, and how its installs behave.
    function global:Set-HVTools {
        param([string[]]$There = @(), [bool]$NuGet = $false)
        $global:HVTools = [System.Collections.Generic.List[string]]::new()
        foreach ($name in $There) { $global:HVTools.Add($name) }
        $global:HVToolCalls = [System.Collections.Generic.List[string]]::new()
        $global:HVToolWorld = @{ NuGet = $NuGet; Restart = 'No'; Signature = 'Valid'; Lost = ''
            Signer = 'CN=Microsoft Corporation, O=Microsoft Corporation, C=US' }
    }
    function script:Install-ToolsMocks {
        Mock Get-ChapterTwoModule {
            if ($global:HVTools -notcontains $Name) { return @() }
            return @([pscustomobject]@{ Name = $Name; Version = [version]'1.2.3'; Path = "C:\Modules\$Name\$Name.psd1" })
        }
        Mock Get-WindowsFeature {
            $states = @{ $true = 'Installed'; $false = 'Available' }
            return @($Name | ForEach-Object { [pscustomobject]@{ Name = $_; InstallState = $states[[bool]($global:HVTools -contains $_)] } })
        }
        Mock Get-PackageProvider {
            if (-not $global:HVToolWorld.NuGet) { return @() }
            return @([pscustomobject]@{ Name = 'NuGet'; Version = [version]'2.8.5.208' })
        }
        Mock Install-PackageProvider { $global:HVToolCalls.Add("Install-PackageProvider $Name $Scope"); $global:HVToolWorld.NuGet = $true }
        Mock Install-Module {
            $global:HVToolCalls.Add("Install-Module $Name $Repository $Scope")
            if ($Name -ne $global:HVToolWorld.Lost) { $global:HVTools.Add($Name) }
        }
        Mock Install-WindowsFeature {
            $global:HVToolCalls.Add("Install-WindowsFeature $(@($Name) -join ',')")
            foreach ($one in @($Name)) { $global:HVTools.Add($one) }
            return [pscustomobject]@{ Success = $true; RestartNeeded = $global:HVToolWorld.Restart }
        }
        Mock Get-AuthenticodeSignature {
            return [pscustomobject]@{ Status = $global:HVToolWorld.Signature; SignerCertificate = [pscustomobject]@{ Subject = $global:HVToolWorld.Signer } }
        }
    }
    # Task 7.1 as the step builds it now, and its run alone: @{ Exit; Rows }.
    function script:Get-ToolsStep { return (New-ChapterTwoFlowStep -Data @((Get-ChapterTwoEntry -Key 7).Tasks)[0]) }
    function script:Invoke-ToolsOnly { return (Invoke-ChapterTwoSteps -Steps @(Get-ToolsStep)) }
}
AfterAll {
    Remove-Item -Path function:global:Set-HVTools -ErrorAction SilentlyContinue
    Remove-Variable -Name HVTools, HVToolCalls, HVToolWorld -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Task 7.1: the tools of this server' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Install-ToolsMocks
        Set-HVTools
    }

    It 'S-TOOLS-1: with no tool on the server, one yes installs the provider, the six modules and the three features, and reads them back' {
        Set-HVAnswers @('y')
        $run = Invoke-ToolsOnly
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'the 6 modules (each signed by Microsoft) and the 3 Windows features are on this server'
        @(Get-HVConsoleMatch '^  Install the 9 missing tool\(s\) on this server\?$').Count | Should -Be 1
        $want = @('Install-PackageProvider NuGet AllUsers') + @('Az.Accounts', 'Az.Resources', 'Az.KeyVault', 'Az.Storage',
            'AzStackHci.EnvironmentChecker', 'AsHciADArtifactsPreCreationTool' | ForEach-Object { "Install-Module $_ PSGallery AllUsers" }) +
            @('Install-WindowsFeature RSAT-AD-PowerShell,RSAT-DNS-Server,GPMC')
        @($global:HVToolCalls) | Should -Be $want
        @($global:HVLines | Where-Object { $_ -like 'OK checked: the 6 modules (each signed by Microsoft)*' }).Count | Should -Be 1
        ($global:HVConsole -join "`n") | Should -Match 'Az\.KeyVault\s+there 1\.2\.3\s+the vault for the cluster''s secrets \(7, 9, 15\)'
    }

    It 'S-TOOLS-2: with every tool there the task only reads: no question, no install, and its head names no change' {
        Set-HVTools -There $script:AllTools -NuGet $true
        $step = Get-ToolsStep
        $step.Changes | Should -BeNullOrEmpty
        $step.Command | Should -Be 'Get-Module -ListAvailable; Get-WindowsFeature (reads only)'
        $run = Invoke-ChapterTwoSteps -Steps @($step)
        $run.Rows[0].Result | Should -Be 'OK'
        $global:HVToolCalls.Count | Should -Be 0
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
        ($global:HVConsole -join "`n") | Should -Not -Match 'CHANGES THIS SERVER'
        ($global:HVConsole -join "`n") | Should -Match 'On this server now: 9 of 9 are there\.'
    }

    It 'S-TOOLS-3: the question, the command and the install name exactly what is missing, and nothing that is there' {
        Set-HVTools -There @($script:AllTools | Where-Object { $_ -notin 'Az.Storage', 'RSAT-DNS-Server' }) -NuGet $true
        $step = Get-ToolsStep
        $step.Ask | Should -Be 'Install the 2 missing tool(s) on this server?'
        $modules = 'Install-PackageProvider NuGet; Install-Module Az.Storage -Repository PSGallery -Scope AllUsers'
        $step.Command | Should -Be "$modules; Install-WindowsFeature RSAT-DNS-Server"
        @($step.What)[-1] | Should -Be 'On this server now: 7 of 9 are there. Missing: Az.Storage, RSAT-DNS-Server.'
        Set-HVAnswers @('y')
        (Invoke-ChapterTwoSteps -Steps @($step)).Rows[0].Result | Should -Be 'OK'
        # the provider is there already: it is not installed again
        @($global:HVToolCalls) | Should -Be @('Install-Module Az.Storage PSGallery AllUsers', 'Install-WindowsFeature RSAT-DNS-Server')
    }

    It 'S-TOOLS-4: a no installs nothing, the task reads SKIP, and the step goes on with its other tasks' {
        Set-HVAnswers @('n')
        # the step reads gaps (exit 1): the tasks that read without the sign-in say what is missing
        Invoke-ChapterTwoEntry -Key 7 | Should -Be 1
        $global:HVToolCalls.Count | Should -Be 0
        $text = $global:HVConsole -join "`n"
        $text | Should -Match '(?m)^  7\.1\s+The tools of this server\s+SKIP\s'
        # the tasks that read with the sign-in of task 7.2 are left out: without the tools 7.2 is left out, and so are
        # they. The other requirements (7.7) and the page (7.8) are read all the same, and read gaps. No task is lost:
        # eight rows in all.
        $text | Should -Match '(?m)^  7\.2\s+Who and where\s+SKIP\s'
        $text | Should -Match '(?m)^  7\.3\s+The Azure subscription\s+SKIP\s'
        $gaps = @([regex]::Matches($text, '(?m)^  7\.[78]\s+.+\sGAPS\s')).Count
        $left = @([regex]::Matches($text, '(?m)^  7\.[2-6]\s+.+\sSKIP\s')).Count
        ($gaps + $left) | Should -Be 7
        $gaps | Should -Be 2
        @($global:HVLines | Where-Object { $_ -like 'INFO 7.1 The tools of this server: not done, by your answer.*' }).Count | Should -Be 1
    }

    It 'S-TOOLS-5: a session that cannot ask installs nothing and says which tools are missing' {
        Set-HVCanAsk $false
        $run = Invoke-ToolsOnly
        $run.Rows[0].Result | Should -Be 'SKIP'
        $nine = '^this session cannot ask: 9 tool\(s\) are missing \(Az\.Accounts, .+RSAT-DNS-Server, GPMC\), and nothing was installed$'
        $run.Rows[0].Detail | Should -Match $nine
        $global:HVToolCalls.Count | Should -Be 0
    }

    It 'S-TOOLS-6: a tool that is still not there after the install fails the task and ends the step; the page marks it as failed, not as shown' {
        $global:HVToolWorld.Lost = 'Az.KeyVault'
        Set-HVAnswers @('y', '')
        Invoke-FirstPageEntry -Entry @{ Text = 'x'; Phase = 0; Action = 'chapter2'; Key = 7 } -Cfg @{ Source = 'a test source' } | Should -Be 3
        $said = 'FAIL Task 7.1 The tools of this server failed: the task ran, but its result is not there: still not on this server: Az.KeyVault*'
        @($global:HVLines | Where-Object { $_ -like $said }).Count | Should -Be 1
        $note = (Read-PhaseState)['7']
        $note.code | Should -Be 3
        Get-PhaseMark -Note $note | Should -Be 'stopped'
    }

    It 'S-TOOLS-7: a module whose manifest carries no valid signature of Microsoft fails the task, by name' {
        Set-HVTools -There $script:AllTools -NuGet $true
        $global:HVToolWorld.Signature = 'NotSigned'
        $run = Invoke-ToolsOnly
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'Az\.Accounts 1\.2\.3: its manifest carries no valid signature'
        $global:HVToolWorld.Signature = 'Valid'
        $global:HVToolWorld.Signer = 'CN=Somebody Else, O=Somebody Else Ltd, C=US'
        Reset-HV
        Install-HVMocks
        Install-ToolsMocks
        (Invoke-ToolsOnly).Rows[0].Detail | Should -Match 'Az\.Accounts 1\.2\.3: it is not signed by Microsoft'
    }

    It 'S-TOOLS-8: when Windows asks for a restart after the features, the task says so and is not done' {
        $global:HVToolWorld.Restart = 'Yes'
        Set-HVAnswers @('y', '')
        $run = Invoke-ToolsOnly
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'Windows asks for a restart after the features: restart this server, then choose step 7 again'
    }

    It 'S-TOOLS-9: a feature that Windows does not report is never taken as there' {
        Mock Get-WindowsFeature { throw 'the server manager is not here' }
        $state = @(Get-ChapterTwoToolState)
        @($state | Where-Object { $_.Tool.Kind -eq 'feature' } | ForEach-Object { $_.State } | Sort-Object -Unique) | Should -Be @('unknown')
        @(Get-ToolsStepMissing -State $state).Count | Should -Be 9
    }

    It 'S-TOOLS-11: the list of the tools fits a console of 100 columns, with a version as long as 10.2605.0.2006' {
        Set-HVTools -There $script:AllTools -NuGet $true
        Mock Get-ChapterTwoModule { @([pscustomobject]@{ Name = $Name; Version = [version]'10.2605.0.2006'; Path = "C:\Modules\$Name\$Name.psd1" }) }
        $rows = @(Get-ChapterTwoToolRows -State @(Get-ChapterTwoToolState))
        $text = ($rows | Format-Table -Property * -AutoSize -Wrap | Out-String -Width 220)
        @($text -split "`r?`n" | Where-Object { $_.TrimEnd().Length -gt 100 }) | Should -BeNullOrEmpty
        $text | Should -Match 'AzStackHci\.EnvironmentChecker\s+there 10\.2605\.0\.2006\s+the readiness checker of Microsoft \(7, 13\)'
        $text | Should -Match 'RSAT-AD-PowerShell\s+there\s+Active Directory commands \(7, 8, 9, 17\)'
        $text | Should -Match 'AsHciADArtifactsPreCreationTool\s+there 10\.2605\.0\.2006\s+the unit and account in AD \(15\)'
    }

    It 'S-TOOLS-10: the step says which task is real: its head, its list, and the title and the totals of its table' {
        Set-HVTools -There $script:AllTools -NuGet $true
        # in a session that cannot ask, the tools task still reads (every tool is there); the task with questions is left out
        Set-HVCanAsk $false
        Invoke-ChapterTwoEntry -Key 7 | Should -Be 1
        $text = $global:HVConsole -join "`n"
        $every = 'WARN IN THIS VERSION every task of this step does its work for real, each after its own questions.'
        @($global:HVLines | Where-Object { $_ -eq $every }).Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO 7.1 The tools of this server (real in this version): it reads' }).Count | Should -Be 1
        $text | Should -Match 'Step 7 - Check the requirements\s+\(every task real\)'
        $text | Should -Match '(?m)^  totals: 1 done, 0 failed, 5 not done \(5 left out\)$'
        # a step without a real task still says that it is a dry run as a whole
        Install-HVDryMocks
        $global:HVConsole.Clear(); $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 17
        $said = 'WARN DRY RUN OF CHAPTER 2: every task is shown and asked as it will be, and nothing is changed.'
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
    }
}
