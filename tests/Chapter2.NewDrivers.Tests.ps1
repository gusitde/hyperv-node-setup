# Step 14 of chapter 2, task 14.8: the drivers of the new system (S-DRV-1 to S-DRV-4). After the install the wizard
# names every device that Windows cannot run, shows the driver of every network adapter and of the Intel chipset,
# and judges that no network adapter runs on the driver that came with Windows. This version installs no driver:
# it points to the maker's page. The stand-in is Helpers/Extra.NewSystem.ps1: no test reaches a real server.
# Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-DrvRun {
        $global:HVAnswers.Clear()
        return (Invoke-HVEntryRun -Key 14 -Ids '14.1', '14.8' -Answers @('y', 'root'))
    }
    function script:Get-DrvRow { param($Run) return @($Run.Rows | Where-Object { $_.Id -eq '14.8' })[0] }
    function script:Get-DrvAll { return (((@($global:HVLines) + @($global:HVConsole)) -join "`n") -replace '\s+', ' ') }
    $script:DrvPage = 'https://dell\.github\.io/azurestack-docs/docs/hci/supportmatrix/'
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac, HVInstall, HVNew, HVServers, HVServerReads -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 14, task 14.8: the drivers of the new system are named, and none is installed' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
        Set-HVServers
        Install-HVServerMocks
        Set-HVInstall
        Install-HVInstallMocks
        Set-HVNewSystem
        Install-HVNewSystemMocks
    }

    # Given a new system in which every device has its driver and both network adapters run on the driver of their
    # maker; When task 14.8 runs; Then line V-7 reads OK, the row reads OK with seven lines, and the table shows
    # each network adapter and the Intel chipset with who gave the driver, its version and its date; So that the
    # operator sees which drivers the server runs on before Azure validates it; As measured by the lines, the row
    # and the table.
    It 'S-DRV-1: with the maker''s drivers in place the line reads OK, and each adapter and the chipset are shown with their driver' {
        $run = Invoke-DrvRun
        (Get-DrvRow $run).Result | Should -Be 'OK'
        (Get-DrvRow $run).Detail | Should -Be '7 of 7 lines are OK'
        $all = Get-DrvAll
        $all | Should -Match 'OK V-7 2 adapter\(s\), each on the driver of its maker'
        $all | Should -Match 'Example 25G Adapter\s+network adapter\s+Example Maker 23\.0\.1\.5 of 2026-05-01'
        $all | Should -Match 'Intel chipset: 31 device\(s\)\s+chipset\s+INTEL 10\.1\.19\.4 of 2025-08-01'
        $all | Should -Not -Match 'The drivers for this server:'
    }

    # Given a new system with a device that has no driver and a network adapter on the driver that came with
    # Windows; When task 14.8 runs; Then lines V-5 and V-7 read MISSING, each device is named with what Windows says
    # of it and whose it is, the adapter is named, both lines and a closing line point to the maker's page and say
    # that this version installs no driver, the row reads GAPS, and the wizard only read; So that the operator knows
    # exactly which driver to fetch, and where; As measured by the lines, the table and the calls.
    It 'S-DRV-2: a device without a driver and an adapter on the driver of Windows are named, with the maker''s page; nothing is installed' {
        $global:HVNew.Verify.Broken = @('Ethernet Controller')
        $global:HVNew.Drivers.Devices = @(@{ Name = 'Ethernet Controller'; Class = ''; Id = 'PCI\VEN_8086&DEV_1572&SUBSYS_00011028'; Code = 28 },
            @{ Name = ''; Class = ''; Id = 'PCI\VEN_ABCD&DEV_0001'; Code = 99 })
        $global:HVNew.Drivers.Adapters[1].Provider = 'Microsoft'
        $global:HVNew.Drivers.Chipset += @{ Provider = 'Microsoft'; Version = '10.0.26100.1'; Date = '2006-06-21'; Count = 120 }
        $run = Invoke-DrvRun
        $run.Exit | Should -Be 1
        (Get-DrvRow $run).Result | Should -Be 'GAPS'
        (Get-DrvRow $run).Detail | Should -Be '5 of 7 lines are OK; MISSING: V-5, V-7'
        $all = Get-DrvAll
        $all | Should -Match 'V-5 MISSING: 1 in error: Ethernet Controller'
        $all | Should -Match 'V-7 MISSING: 1 of 2 on the driver of Windows itself: Example 25G Adapter #2'
        $all | Should -Match "Azure Local takes no such driver\. This version installs no driver\. Dell's support matrix for Azure Local"
        $all | Should -Match "$script:DrvPage Download and install them on the server, then choose this step again\."
        $all | Should -Match 'Ethernet Controller\s+DEVICE IN ERROR\s+no driver is installed \(code 28\)\s+Intel, VEN_8086 DEV_1572'
        $all | Should -Match 'a device without a name\s+DEVICE IN ERROR\s+Windows cannot run it \(code 99\)\s+VEN_ABCD DEV_0001'
        $ofWindows = 'the driver that came with Windows'
        $all | Should -Match "Example 25G Adapter #2\s+network adapter\s+Microsoft 23\.0\.1\.5 of 2026-05-01\s+$($ofWindows): Azure Local does not take it"
        $all | Should -Match 'Intel chipset: 120 device\(s\)\s+chipset\s+Microsoft 10\.0\.26100\.1 of 2006-06-21\s+the driver that came with Windows'
        $closing = "^INFO The drivers for this server: Dell's support matrix for Azure Local .*, $script:DrvPage`$"
        @($global:HVLines | Where-Object { $_ -match $closing }).Count | Should -Be 1
        @($global:HVNew.Calls) | Should -Be @('who', 'verify', 'drivers')
    }

    # Given a new system whose drivers cannot be read, or whose answer cannot be turned into lines, or one with no
    # network adapter that has a driver, or with an adapter that does not say who gave its driver; When task 14.8
    # runs; Then line V-7 reads NOT CHECKED with the reason, never OK, the other lines are judged as before and the
    # step goes on; So that an unread server is never taken as one with good drivers; As measured by the lines and
    # the row.
    It 'S-DRV-3: drivers that cannot be read, or no adapter with a driver, are NOT CHECKED with the reason, never OK' {
        $global:HVNew.DriversFail = 'Access denied'
        $run = Invoke-DrvRun
        (Get-DrvRow $run).Result | Should -Be 'GAPS'
        (Get-DrvRow $run).Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: V-7'
        (Get-DrvAll) | Should -Match 'V-7 NOT CHECKED: it could not be read: Access denied'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drivers.Adapters = @()
        $none = Invoke-DrvRun
        (Get-DrvRow $none).Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: V-7'
        (Get-DrvAll) | Should -Match 'V-7 NOT CHECKED: no network adapter with a driver was found in a PCI slot'
        # A code that is not a number does not stop the table: the device is shown, and its code is said as not read.
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drivers.Devices = @(@{ Name = 'Example Device'; Class = ''; Id = 'PCI\VEN_8086&DEV_0001'; Code = 'not a number' })
        $null = Invoke-DrvRun
        (Get-DrvAll) | Should -Match 'Example Device\s+DEVICE IN ERROR\s+Windows cannot run it \(its code was not read\)\s+Intel, VEN_8086 DEV_0001'
        (Get-DrvAll) | Should -Not -Match 'code 0'
        # A table that cannot be made does not stop the task: the six other lines stand, and a line that read OK is
        # not kept on half of what was read.
        Set-HVIdrac
        Set-HVNewSystem
        Mock Get-NewDriverRows { throw 'the rows could not be made' }
        $odd = Invoke-DrvRun
        (Get-DrvRow $odd).Result | Should -Be 'GAPS'
        (Get-DrvRow $odd).Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: V-7'
        @($global:HVLines | Where-Object { $_ -match '^OK V-[1-6] ' }).Count | Should -BeGreaterOrEqual 6
        # ... but a finding of the line is never lost with the table: MISSING stays MISSING, with the names of both
        # kinds of adapter, the one on the driver of Windows and the one that does not say.
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drivers.Adapters[0].Provider = 'Microsoft'
        $global:HVNew.Drivers.Adapters[1].Provider = ''
        $kept = Invoke-DrvRun
        (Get-DrvRow $kept).Detail | Should -Be '6 of 7 lines are OK; MISSING: V-7'
        $both = 'V-7 MISSING: 1 of 2 on the driver of Windows itself: Example 25G Adapter; 1 of 2 do not say who gave their driver: Example 25G Adapter #2'
        (Get-DrvAll) | Should -Match ([regex]::Escape($both))
        $why = 'WARN The table of the drivers could not be made (the rows could not be made): line V-7 stands as it was read.'
        @($global:HVLines | Where-Object { $_ -eq $why }).Count | Should -Be 1
        # An adapter that does not say who gave its driver was not seen on its maker's driver.
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.Drivers.Adapters[0].Provider = ' '
        $mute = Invoke-DrvRun
        (Get-DrvRow $mute).Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: V-7'
        (Get-DrvAll) | Should -Match 'V-7 NOT CHECKED: 1 of 2 do not say who gave their driver: Example 25G Adapter'
    }

    # Given a new system with a device that has no driver, whose name looks like a part of a page, and an adapter on
    # the driver of Windows; then one with good drivers; then one whose drivers cannot be read; When task 14.8 runs;
    # Then the drivers report is next to the script, named after the server: it holds lines V-5 and V-7 and no other
    # line, every row of the table with the name written as text, the maker's page, and reads not ready; with good
    # drivers it reads ready; with drivers that were not read it reads open, never ready; So that the person who
    # fetches the drivers has what is missing in one page; As measured by the file, its text and the lines.
    It 'S-DRV-4: the drivers report names what is missing, with the maker''s page; it reads ready only when the drivers were read and are right' {
        $path = [System.IO.Path]::Combine((Get-HVFolder), 'HyperV-Node.drivers-AZN-01.html')
        $global:HVNew.Verify.Broken = @('Ethernet <b>Controller</b>')
        $global:HVNew.Drivers.Devices = @(@{ Name = 'Ethernet <b>Controller</b>'; Class = ''; Id = 'PCI\VEN_8086&DEV_1572'; Code = 28 })
        $global:HVNew.Drivers.Adapters[1].Provider = 'Microsoft'
        $null = Invoke-DrvRun
        @($global:HVLines | Where-Object { $_ -eq "OK The drivers report is in $path" }).Count | Should -Be 1
        $said = 'INFO 14.8 Verify (real in this version): it writes one file, and changes nothing else'
        $page = [System.IO.File]::ReadAllText($path)
        $page | Should -Match 'HYPER-V NODE SETUP &middot; DRIVERS REPORT'
        $page | Should -Match '<h1>The drivers of AZN-01</h1>'
        $page | Should -Match 'service tag ABC1231, installed 2026-12-17 12:00 UTC\. Nothing was changed\.'
        $page | Should -Match '<span class="pill warn">not ready</span>'
        @([regex]::Matches($page, '<td class="num">V-\d</td>') | ForEach-Object { $_.Value -replace '<[^>]+>', '' }) | Should -Be @('V-5', 'V-7')
        $row = 'Ethernet &lt;b&gt;Controller&lt;/b&gt;</td><td>DEVICE IN ERROR</td><td>no driver is installed \(code 28\)</td><td>Intel, VEN_8086 DEV_1572</td>'
        $page | Should -Match $row
        $page | Should -Not -Match '<b>Controller'
        $page | Should -Match "<td>Example 25G Adapter #2</td><td>network adapter</td><td>Microsoft 23\.0\.1\.5 of 2026-05-01</td>"
        $page | Should -Match "Where the drivers are: Dell&#39;s support matrix for Azure Local .*$script:DrvPage This version of the wizard installs no driver"
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $null = Invoke-ChapterTwoEntry -Key 14
        @($global:HVLines | Where-Object { $_ -eq $said }).Count | Should -Be 1
        Set-HVCanAsk $true
        Set-HVIdrac
        Set-HVNewSystem
        $null = Invoke-DrvRun
        [System.IO.File]::ReadAllText($path) | Should -Match '<span class="pill ok">ready</span>'
        Set-HVIdrac
        Set-HVNewSystem
        $global:HVNew.DriversFail = 'Access denied'
        $null = Invoke-DrvRun
        $unread = [System.IO.File]::ReadAllText($path)
        $unread | Should -Match '<span class="pill info">open</span>'
        $unread | Should -Not -Match '<span class="pill ok">ready</span>'
        # A page that cannot be written is a warning: the lines of the task stand.
        Set-HVIdrac
        Set-HVNewSystem
        Mock Write-ReportPage { throw 'There is not enough space on the disk.' }
        $full = Invoke-DrvRun
        (Get-DrvRow $full).Result | Should -Be 'OK'
        (Get-DrvRow $full).Detail | Should -Be '7 of 7 lines are OK'
        @($global:HVLines | Where-Object { $_ -eq 'WARN The drivers report could not be written: There is not enough space on the disk.' }).Count | Should -Be 1
    }
}
