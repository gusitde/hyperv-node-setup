# Step 9 of chapter 2, task 9.3 for real: check the values (S-PCHK-1 to S-PCHK-8 and S-PCHK-10; S-PCHK-9, the reads
# themselves, is in Chapter2.ParametersCheckReads.Tests.ps1). The task reads every parameter of
# the new cluster against what is there today: its rule, Active Directory, DNS, the network, Azure, the install image.
# It changes nothing and asks nothing. A line reads OK, MISSING or NOT CHECKED; a read that fails is NOT CHECKED, never
# OK. The stand-in below holds what is there: computer accounts, DNS records, addresses that answer, the paths of the
# directory, the names that Azure has taken. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    $script:Place = 'OU=Servers,DC=corp,DC=example'
    # The parameters file as tasks 7.2 and 9.2 leave it: a cluster of two servers (or one), with or without an image.
    function script:Set-ChkFile {
        param([int]$Servers = 2, [string]$Image = '', [string]$Deploy = 'azl-new-deploy', [string[]]$Time = @('dc01.corp.example', 'dc02.corp.example'))
        Set-HVGiveFile
        $cluster = [ordered]@{ name = 'AZL-NEW'; serversAtStart = 1; serversInTheEnd = $Servers; domain = 'corp.example'; unit = 'AZL-NEW'
            unitPath = "OU=AZL-NEW,$($script:Place)"; deploymentAccount = $Deploy; vault = 'azl-new-kv'; witness = 'azlnewwitness'
            installImage = $Image; timeZone = 'W. Europe Standard Time' }
        if ($Servers -lt 2) { $cluster.witness = '' }
        $list = @(1..$Servers | ForEach-Object {
                [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" }
            })
        $network = [ordered]@{ gateway = '10.10.50.1'; prefixLength = 24; dnsServers = @('10.10.50.2', '10.10.50.3'); servicesFirst = '10.10.50.60'
            servicesLast = '10.10.50.65' }
        if ($Servers -ge 2) { $network.storageThroughSwitches = $true; $network.storageVlans = @(711, 712) }
        if ($Time.Count -gt 0) { $network.timeServers = @($Time) }
        Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster; servers = $list; network = $network })
    }
    # What is there today: nothing is taken, nothing answers, the place of the unit is there, the window is signed in.
    function script:Set-ChkWorld {
        $global:HVPlan = @{ Computers = @(); Dns = @{}; Answers = @{}; Paths = @($script:Place); Azure = @{}; Window = $true; Down = ''; Silent = @() }
    }
    function script:Install-ChkMocks {
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
        Mock Test-ChapterTwoComputerThere {
            if ($global:HVPlan.Down -eq 'directory') { throw 'The server is not operational' }
            $global:HVPlan.Computers -contains $Name
        }
        Mock Test-ChapterTwoDirectoryPath {
            if ($global:HVPlan.Down -eq 'directory') { throw 'The server is not operational' }
            $global:HVPlan.Paths -contains $Path
        }
        Mock Get-ChapterTwoDnsRecords {
            if ($global:HVPlan.Down -eq 'dns') { throw 'This operation returned because the timeout period expired' }
            @($global:HVPlan.Dns[$Name] | Where-Object { $_ })
        }
        Mock Get-ChapterTwoAddressAnswer { "$($global:HVPlan.Answers[$Address])" }
        Mock Test-ChapterTwoTimeAnswer { $global:HVPlan.Silent -notcontains $Server }
        Mock Test-ChapterTwoAzureWindow { [bool]$global:HVPlan.Window }
        Mock Get-ChapterTwoAzureNameState {
            if ($global:HVPlan.Down -eq 'azure') { throw 'Azure answered 503 to a question about checkNameAvailability' }
            if ($global:HVPlan.Azure[$Name]) { return "$($global:HVPlan.Azure[$Name])" }
            return 'free'
        }
    }
    function script:Invoke-ChkRun { return (Invoke-HVEntryRun -Key 9 -Ids '9.3') }
    function script:Get-ChkText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
}
AfterAll {
    Remove-Variable -Name HVWho, HVPlan -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, task 9.3: the parameters are read against what is there today' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-ChkWorld
        Install-ChkMocks
    }

    # Given parameters whose names and addresses nobody holds, and an install image that is there; When task 9.3 runs;
    # Then every line reads OK, nothing is asked and nothing is changed; So that the people who must agree know that
    # the plan can be deployed as it stands; As measured by the ten lines, the row and the questions.
    It 'S-PCHK-1: with every name and address free and the image there, all eleven lines read OK; nothing is asked or changed' {
        $iso = New-HVIso -Dir (Get-HVFolder) -Name 'AzureLocal.iso'
        Set-ChkFile -Image $iso
        $before = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'))
        $run = Invoke-ChkRun
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be '11 of 11 lines are OK'
        $text = Get-ChkText
        $text | Should -Match 'OK P-1 25 values were read through their rules\.'
        $text | Should -Match 'OK P-3 no computer account and no DNS record has it \(AZN-01, AZN-02\)\.'
        $text | Should -Match 'OK P-5 no machine answers at 10\.10\.50\.60 to 10\.10\.50\.65, and no DNS record names one of them\.'
        $text | Should -Match 'OK P-8 Azure has the name azl-new-kv free\.'
        @($global:HVCalls | Where-Object { $_ -eq 'Read-Answer' }).Count | Should -Be 0
        [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json')) | Should -Be $before
        @($global:HVWho.Changes).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_ -eq 'INFO The parameters of AZL-NEW are read against Active Directory, DNS, the network and Azure.' }).Count |
            Should -Be 1
        # No line is longer than the console is wide; the line of the image holds the path of this test's own folder.
        @($global:HVLines | Where-Object { $_.Length -gt 100 -and $_ -notlike '*AzureLocal.iso*' }).Count | Should -Be 0
    }

    # Given the name of the cluster has a computer account, and the name of a server stands in DNS; When task 9.3 runs;
    # Then both lines read MISSING, each names what holds the name and what sets it right, the row reads GAPS and the
    # step goes on; So that a name that is taken is found before the deployment; As measured by the lines and the row.
    It 'S-PCHK-2: a name that Active Directory or DNS holds is MISSING, with what holds it; the row reads GAPS' {
        Set-ChkFile
        $global:HVPlan.Computers = @('AZL-NEW')
        $global:HVPlan.Dns['AZN-02.corp.example'] = @('10.10.50.99')
        $run = Invoke-ChkRun
        $run.Exit | Should -Be 1
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '8 of 11 lines are OK; MISSING: P-2, P-3; NOT CHECKED: P-10'
        $text = Get-ChkText
        $do = 'Choose another name in task 9\.2, or remove what holds the name\.'
        $text | Should -Match "FAIL P-2 MISSING: AZL-NEW has a computer account in Active Directory\. $do"
        $text | Should -Match "FAIL P-3 MISSING: AZN-02 stands in DNS \(10\.10\.50\.99\)\. $do"
    }

    # Given one of the six addresses answers a ping and another stands in DNS, and the address of a server answers; When
    # task 9.3 runs; Then the six read MISSING with each address named, and the address of the server reads NOT
    # CHECKED because the machine there may be the server itself; a DNS record for the address of a server is MISSING;
    # So that an address in use is never taken as free; As measured by the lines.
    It 'S-PCHK-3: one of the six that answers or stands in DNS is MISSING; the address of a server that answers is NOT CHECKED' {
        Set-ChkFile
        $global:HVPlan.Answers['10.10.50.61'] = 'a ping'
        $global:HVPlan.Answers['10.10.50.63'] = 'its hardware address in the neighbour table'
        $global:HVPlan.Dns['10.10.50.64'] = @('printer.corp.example')
        $global:HVPlan.Answers['10.10.50.11'] = 'a ping'
        $run = Invoke-ChkRun
        $run.Rows[0].Detail | Should -Be '8 of 11 lines are OK; MISSING: P-5; NOT CHECKED: P-4, P-10'
        $text = Get-ChkText
        $six = '10\.10\.50\.61 answers \(a ping\); 10\.10\.50\.63 answers \(its hardware address in the neighbour table\); 10\.10\.50\.64 stands in DNS'
        $text | Should -Match "FAIL P-5 MISSING: $six \(printer\.corp\.example\)\. Choose six other addresses in task 9\.2, or free these\."
        $own = 'it cannot be told from here whether that is the server itself, before its install, or another machine'
        $text | Should -Match "WARN P-4 NOT CHECKED: 10\.10\.50\.11 answers \(a ping\): $own\. Step 13 reads the address on the server itself\."
        $global:HVLines.Clear()
        $global:HVPlan.Dns['10.10.50.12'] = @('old-node.corp.example')
        $null = Invoke-ChkRun
        $record = 'FAIL P-4 MISSING: 10\.10\.50\.12 stands in DNS \(old-node\.corp\.example\)\. Remove the record, or choose another address'
        (Get-ChkText) | Should -Match $record
    }

    # Given the unit is there already, the place of the unit is gone, or the directory has an account of the name of the
    # deployment account; When task 9.3 runs; Then the line of the unit or of the account reads MISSING with what is
    # in the way; So that a unit or an account that an earlier try left is found; As measured by the lines.
    It 'S-PCHK-4: a unit that is there already, a place that is gone, or an account of that name is MISSING' {
        Set-ChkFile -Deploy 'helper'
        $global:HVPlan.Paths = @($script:Place, "OU=AZL-NEW,$($script:Place)")
        $null = Invoke-ChkRun
        $text = Get-ChkText
        $text | Should -Match "FAIL P-6 MISSING: the unit OU=AZL-NEW,$([regex]::Escape($script:Place)) is there already\. Task 7\.2 names the place"
        $text | Should -Match 'FAIL P-7 MISSING: Active Directory has an account helper already\. Choose another name in task 9\.2, or remove the account'
        $global:HVLines.Clear()
        $global:HVPlan.Paths = @()
        Set-ChkFile
        $null = Invoke-ChkRun
        $text = Get-ChkText
        $text | Should -Match "FAIL P-6 MISSING: the place $([regex]::Escape($script:Place)) is not there\."
        $text | Should -Match 'OK P-7 Active Directory has no account azl-new-deploy\.'
    }

    # Given Azure has the name of the vault taken, and the storage account of the witness lies in the resource group of
    # the new cluster already; When task 9.3 runs; Then the vault reads MISSING and the witness OK as there already;
    # and Given this window is not signed in to the subscription; Then both read NOT CHECKED with what signs in; and a
    # cluster of one server has no line for a witness; So that Azure is asked only with the sign-in of this window, and
    # a name that somebody else holds is found; As measured by the lines.
    It 'S-PCHK-5: a vault name that Azure has taken is MISSING; a witness of our own is OK; without the sign-in both are NOT CHECKED' {
        Set-ChkFile
        $global:HVPlan.Azure = @{ 'azl-new-kv' = 'taken'; 'azlnewwitness' = 'ours' }
        $null = Invoke-ChkRun
        $text = Get-ChkText
        $text | Should -Match 'FAIL P-8 MISSING: Azure has the name azl-new-kv taken: by another vault, or by a deleted one that still holds its name\.'
        $text | Should -Match 'OK P-9 the storage account azlnewwitness is there already, in the resource group of the new cluster\.'
        $global:HVLines.Clear()
        $global:HVPlan.Window = $false
        $out = Invoke-ChkRun
        $out.Rows[0].Detail | Should -Be '8 of 11 lines are OK; NOT CHECKED: P-8, P-9, P-10'
        $said = 'this window is not signed in to the subscription of the new cluster\. Choose step 7 \(task 7\.2 signs in\), then this step again\.'
        (Get-ChkText) | Should -Match "WARN P-8 NOT CHECKED: $said"
        Should -Invoke Get-ChapterTwoAzureNameState -Times 2 -Exactly
        $global:HVPlan.Window = $true
        Set-ChkFile -Servers 1
        $one = Invoke-ChkRun
        $one.Rows[0].Detail | Should -Be '8 of 10 lines are OK; MISSING: P-8; NOT CHECKED: P-10'
    }

    # Given the directory, DNS or Azure does not answer; When task 9.3 runs; Then every line that needed that read is
    # NOT CHECKED with the reason, the other lines are read, and the step goes on; So that a read that failed is
    # never taken for a name that is free; As measured by the lines and the rows.
    It 'S-PCHK-6: when the directory, DNS or Azure does not answer, its lines are NOT CHECKED with the reason, never OK' {
        Set-ChkFile
        $global:HVPlan.Down = 'directory'
        $ad = Invoke-ChkRun
        $ad.Exit | Should -Be 1
        $ad.Rows[0].Detail | Should -Be '7 of 11 lines are OK; NOT CHECKED: P-2, P-3, P-6, P-10'
        (Get-ChkText) | Should -Match 'WARN P-2 NOT CHECKED: it could not be read: The server is not operational\.'
        $global:HVPlan.Down = 'dns'
        $dns = Invoke-ChkRun
        $dns.Rows[0].Detail | Should -Be '6 of 11 lines are OK; NOT CHECKED: P-2, P-3, P-4, P-5, P-10'
        $global:HVPlan.Down = 'azure'
        $global:HVLines.Clear()
        $azure = Invoke-ChkRun
        $azure.Rows[0].Detail | Should -Be '8 of 11 lines are OK; NOT CHECKED: P-8, P-9, P-10'
        (Get-ChkText) | Should -Match 'WARN P-9 NOT CHECKED: it could not be read: Azure answered 503 to a question about checkNameAvailability\.'
    }

    # Given a parameters file that was changed by hand so that a value breaks its rule, or a count is no number; When
    # task 9.3 runs; Then the first line reads MISSING and names the value in words with the reason, every other line
    # reads NOT CHECKED, and no directory, network or cloud is asked; So that a value that cannot be used is never
    # sent into a question; As measured by the lines and the reads that were not made.
    It 'S-PCHK-7: a value of the file that breaks its rule is named in words; nothing is asked about any value until it is right' {
        Set-ChkFile
        $path = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        $text = [System.IO.File]::ReadAllText($path)
        $changed = $text -replace '"address":\s*"10\.10\.50\.12"', '"address": "10.10.51.12"' -replace '"vault":\s*"azl-new-kv"', '"vault": "kv"'
        [System.IO.File]::WriteAllText($path, $changed)
        $run = Invoke-ChkRun
        $run.Rows[0].Result | Should -Be 'GAPS'
        $run.Rows[0].Detail | Should -Be '0 of 11 lines are OK; MISSING: P-1; NOT CHECKED: P-2, P-3, P-4, P-5, P-6, P-7, P-8, P-9, P-10, P-11'
        $said = Get-ChkText
        $said | Should -Match 'FAIL P-1 MISSING: the name of the vault \(kv\): the name of a vault has 3 to 24 letters'
        $said | Should -Match 'the address of server 2 \(10\.10\.51\.12\): it is no address of a machine in the management network 10\.10\.50\.0/24'
        $said | Should -Match 'WARN P-2 NOT CHECKED: a value of the file cannot be used \(P-1\)\. Set it right in task 9\.2 first\.'
        Should -Invoke Test-ChapterTwoComputerThere -Times 0 -Exactly
        Should -Invoke Get-ChapterTwoAzureNameState -Times 0 -Exactly
        [System.IO.File]::WriteAllText($path, ($text -replace '"serversInTheEnd":\s*2', '"serversInTheEnd": "many"'))
        $global:HVLines.Clear()
        $shape = Invoke-ChkRun
        $shape.Rows[0].Result | Should -Be 'GAPS'
        (Get-ChkText) | Should -Match 'FAIL P-1 MISSING: the count of servers in the end: it is a number\. Task 9\.2 asks each value again\.'
    }

    # Given task 9.2 has not written the parameters, or the commands for Active Directory are not on the server; When
    # task 9.3 comes up; Then it is left out with the reason; and Given no install image is named; Then its line reads
    # NOT CHECKED, never OK; and the step names task 9.3 among its real tasks; So that nobody takes a task that did
    # not read for one that did; As measured by the rows, the line and the head of the step.
    It 'S-PCHK-8: without the parameters or the tool the task is left out; no image named is NOT CHECKED; the step names the task as real' {
        Set-HVGiveFile
        $none = Invoke-ChkRun
        $none.Rows[0].Result | Should -Be 'SKIP'
        $none.Rows[0].Detail | Should -Be 'task 9.2 has not written the parameters of the new cluster yet: they are what this task reads'
        Set-ChkFile
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'missing'; Text = 'missing' } }) }
        $tool = Invoke-ChkRun
        $tool.Rows[0].Detail | Should -Be 'a tool for it is not on this server (RSAT-AD-PowerShell): task 7.1 installs it'
        Mock Get-ChapterTwoToolState { @($script:ChapterTwoTools | ForEach-Object { @{ Tool = $_; State = 'there'; Text = 'there' } }) }
        $null = Invoke-ChkRun
        (Get-ChkText) | Should -Match 'WARN P-10 NOT CHECKED: no install image is named yet\. Task 9\.2 asks for it once it is on this server\.'
        $global:HVLines.Clear()
        Set-HVCanAsk $false
        $null = Invoke-ChapterTwoEntry -Key 9
        @(Get-HVLineMatch '^WARN IN THIS VERSION tasks 9\.1, 9\.2 and 9\.3 do their work for real, each after its own questions\.').Count | Should -Be 1
        @($global:HVLines | Where-Object { $_ -eq 'INFO 9.3 Check the values (real in this version): it reads' }).Count | Should -Be 1
    }

    # Given time servers in the parameters that all answer a time query from this server; When task 9.3 runs; Then the
    # line reads OK and names them; Given one that does not answer; Then it is MISSING and says which, and what sets it
    # right; Given a parameters file that names none (written by an earlier version); Then it is MISSING and task 9.2
    # is named; So that a new server never comes up without a clock that Azure and the directory accept; As measured by
    # the lines and the rows.
    It 'S-PCHK-10: every time server answers, or the line names the silent one; a file that names none is MISSING' {
        Set-ChkFile
        $null = Invoke-ChkRun
        (Get-ChkText) | Should -Match 'OK P-11 2 time server\(s\) answer: dc01\.corp\.example, dc02\.corp\.example'
        $global:HVPlan.Silent = @('dc02.corp.example')
        $global:HVLines.Clear()
        $one = Invoke-ChkRun
        $one.Rows[0].Result | Should -Be 'GAPS'
        (Get-ChkText) | Should -Match 'FAIL P-11 MISSING: dc02\.corp\.example does not answer a time query\. Name time servers that answer in task 9\.2'
        Set-ChkWorld
        Set-ChkFile -Time @()
        $global:HVLines.Clear()
        $null = Invoke-ChkRun
        (Get-ChkText) | Should -Match 'FAIL P-11 MISSING: the parameters name no time server\. Task 9\.2 asks them\.'
        (Get-ChkText) | Should -Match 'OK P-1 23 values were read through their rules\.' -Because 'a file of an earlier version keeps its rules'
        Set-ChkFile -Time @('time_a!')
        $global:HVLines.Clear()
        $null = Invoke-ChkRun
        (Get-ChkText) | Should -Match 'FAIL P-1 MISSING: the time servers \(time_a!\): time_a! is no name and no address of a server'
    }
}
