# Entry 27 of chapter 2, steps 27.1 and 27.2 for real: the sign-in to the iDRAC of the server that is installed, and
# the settings of that server with the mirror of its boot card (S-IDR-1 to S-IDR-9). Both only read the server. The
# stand-in is Helpers/Extra.Idrac.ps1: no test reaches a real iDRAC. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    function script:Invoke-IdrRun {
        param([string[]]$Answers = @('y', 'root'), [string[]]$Ids = @('27.1', '27.2'))
        return (Invoke-HVEntryRun -Key 27 -Ids $Ids -Answers $Answers)
    }
    function script:Get-IdrText { return (($global:HVLines -join ' ') -replace '\s+', ' ') }
    function script:Get-IdrAll { return ((@($global:HVLines) + @($global:HVConsole) + @($global:HVPrompts)) -join "`n") }
}
AfterAll {
    Remove-Variable -Name HVWho, HVIdrac -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Entry 27, steps 27.1 and 27.2: the iDRAC of the server that is installed, its settings and its boot mirror' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        Reset-HVGive
        Install-HVWhoMocks
        Set-HVPlanFile -Servers 1
        Set-HVIdrac
        Install-HVIdracMocks
    }

    # Given the iDRAC of the server that the parameters name, with a certificate that Windows cannot check; When step
    # 27.1 runs and the person accepts the certificate and signs in; Then the certificate is shown by its fingerprint
    # and only that one is let through, the service tag is proven before the password is asked, the server is shown,
    # the password stands in no line, and the entry signs out at its end; So that every later step acts on the server
    # that was meant; As measured by the order of the requests, the row, the lines and the sign-out.
    It 'S-IDR-1: the certificate is asked, the service tag is proven before the password, the sign-in is given back at the end' {
        $run = Invoke-IdrRun -Ids '27.1'
        $run.Exit | Should -Be 0
        $run.Rows[0].Result | Should -Be 'OK'
        $run.Rows[0].Detail | Should -Be 'the iDRAC at 10.10.60.11 is that of server 1: tag ABC1231, power On, health OK'
        $asked = @($global:HVIdrac.Asked)
        $asked[0] | Should -Be 'GET /redfish/v1'
        $asked.IndexOf('POST /redfish/v1/SessionService/Sessions') | Should -BeGreaterThan 0
        $global:HVIdrac.Pinned | Should -Be ('AB' * 32)
        @($global:HVIdrac.Users) | Should -Be @('root')
        @($global:HVLines | Where-Object { $_ -eq 'OK It is the iDRAC of the server with the service tag ABC1231.' }).Count | Should -Be 1
        (Get-IdrAll) | Should -Match 'SHA-256 fingerprint: AB:AB:AB'
        (Get-IdrAll) | Should -Match 'iDRAC\s+10\.10\.60\.11, firmware 7\.00\.00\.181'
        (Get-IdrAll) | Should -Not -Match 'a-word-of-the-test|key-of-the-test'
        $global:HVIdrac.SignedOut | Should -Be 1
        $asked[-1] | Should -Be 'DELETE /redfish/v1/SessionService/Sessions/7'
        @($global:HVLines | Where-Object { $_ -eq 'INFO Signed out of the iDRAC.' }).Count | Should -Be 1
        @($asked | Where-Object { $_ -notmatch '\A(GET|DELETE) ' -and $_ -ne 'POST /redfish/v1/SessionService/Sessions' }).Count | Should -Be 0
    }

    # Given an address at which the iDRAC of another server answers, or a computer that is no iDRAC; When step 27.1
    # runs; Then the step fails with both service tags, no password is asked, nothing is signed in to, and no later
    # step runs; So that a wrong address never leads to the wrong server; As measured by the row, the questions that
    # were not asked and the requests that were not sent.
    It 'S-IDR-2: the iDRAC of another server, or a computer that is no iDRAC, fails the step before a password is asked' {
        $global:HVIdrac.RootTag = 'XYZ9999'
        $run = Invoke-IdrRun
        $run.Exit | Should -Be 3
        $run.Rows[0].Result | Should -Be 'FAIL'
        $run.Rows[0].Detail | Should -Match 'is not used: the iDRAC there belongs to the server with the service tag XYZ9999; the parameters name ABC1231'
        $global:HVIdrac.PasswordsAsked | Should -Be 0
        @($global:HVIdrac.Users).Count | Should -Be 0
        @($global:HVIdrac.Asked | Where-Object { $_ -ne 'GET /redfish/v1' }).Count | Should -Be 0
        @($run.Rows | Where-Object { $_.Id -eq '27.2' -and $_.Result -in 'OK', 'GAPS' }).Count | Should -Be 0
        # The server's own page names another tag than its start page: caught after the sign-in, and signed out again.
        Set-HVIdrac
        $global:HVIdrac.Tag = 'XYZ9999'
        $late = Invoke-IdrRun -Ids '27.1'
        $late.Rows[0].Detail | Should -Match 'the iDRAC shows the server with the service tag XYZ9999; the parameters name ABC1231'
        $global:HVIdrac.SignedOut | Should -Be 1
    }

    # Given a certificate that the person does not accept, or a sign-in that the iDRAC refuses; When step 27.1 runs;
    # Then the step fails with the reason and can be tried again in place, and after a certificate that was not
    # accepted no password is asked; So that a refusal is said in one sentence and costs nothing; As measured by the
    # rows and the questions.
    It 'S-IDR-3: a certificate that is not accepted, or a sign-in that is refused, fails the step with the reason' {
        $no = Invoke-IdrRun -Answers @('n', '') -Ids '27.1'
        $no.Rows[0].Result | Should -Be 'FAIL'
        $no.Rows[0].Detail | Should -Match 'is not used: its certificate was not accepted\. Nothing was changed'
        $global:HVIdrac.PasswordsAsked | Should -Be 0
        Set-HVIdrac
        $global:HVIdrac.Refuse = $true
        $refused = Invoke-IdrRun -Answers @('y', 'root', '') -Ids '27.1'
        $refused.Rows[0].Detail | Should -Match 'is not used: the iDRAC refused the user name or the password\. Nothing was changed'
        @($global:HVPrompts | Where-Object { $_ -match 'try this step again' }).Count | Should -BeGreaterThan 0
    }

    # Given a server with the settings a node needs and a boot card whose two drives are a mirror that is whole; When
    # step 27.2 runs after the sign-in; Then six lines read OK, the card is named with its kind and firmware, the
    # mirror with its level, its drives and its size, and only pages are read; So that the drive of the system is
    # known to be a whole mirror before anything is installed; As measured by the lines, the row and the requests.
    It 'S-IDR-4: UEFI, Secure Boot, TPM 2.0, virtualization, a boot card with two healthy drives and a whole mirror: every line OK' {
        $run = Invoke-IdrRun
        $run.Exit | Should -Be 0
        $run.Rows[1].Detail | Should -Be '7 of 7 lines are OK'
        $text = Get-IdrText
        $text | Should -Match 'OK B-1 the boot mode is Uefi\.'
        $text | Should -Match 'OK B-2 Secure Boot is Enabled\.'
        $text | Should -Match 'OK B-3 the TPM is on \(Type: 2\.0-NTC\)\.'
        $text | Should -Match 'OK B-4 Virtualization Technology is Enabled\.'
        $text | Should -Match 'OK B-5 BOSS-S1, firmware 2\.5\.13\.3024, with 2 healthy drives of 240 GB \(EXAMPLE M2 240\)\.'
        $text | Should -Match 'OK B-6 VD_R1_1: RAID 1 of 2 drive\(s\), 240 GB, online\.'
        @($global:HVIdrac.Asked | Where-Object { $_ -match '\A(PATCH|PUT) ' }).Count | Should -Be 0
        @($global:HVLines | Where-Object { $_.Length -gt 100 }).Count | Should -Be 0
    }

    # Given a boot card of another kind (BOSS-S2, BOSS-N1 with NVMe drives, a later one), or a server with no boot
    # card; When step 27.2 runs; Then every card that calls itself BOSS is read as the boot card, without a list of
    # kinds, and a server without one reads MISSING with what that means; So that the check holds for every boot card
    # from the first kind on; As measured by the lines.
    It 'S-IDR-5: every card that calls itself BOSS is the boot card, whatever its kind; a server without one is MISSING' {
        foreach ($kind in 'BOSS-S2', 'BOSS-N1 Monolithic', 'Dell BOSS-N1 DC-MHS') {
            Set-HVIdrac
            $global:HVIdrac.Card = $kind
            $global:HVIdrac.CardId = 'BOSS.SL.12-1'
            $global:HVLines.Clear()
            $run = Invoke-IdrRun
            $run.Rows[1].Detail | Should -Be '7 of 7 lines are OK' -Because $kind
            (Get-IdrText) | Should -Match ([regex]::Escape("OK B-5 $kind, firmware 2.5.13.3024, with 2 healthy drives")) -Because $kind
        }
        Set-HVIdrac
        $global:HVIdrac.Card = ''
        $global:HVLines.Clear()
        $none = Invoke-IdrRun
        $none.Rows[1].Result | Should -Be 'GAPS'
        $none.Rows[1].Detail | Should -Be '5 of 7 lines are OK; MISSING: B-5; NOT CHECKED: B-6'
        (Get-IdrText) | Should -Match 'FAIL B-5 MISSING: the iDRAC shows no boot card: no storage controller of the server calls itself BOSS\.'
    }

    # Given a boot card whose drives are no mirror: no virtual disk, one drive alone as RAID 0, a mirror that runs on
    # one drive, a drive that is not healthy, or one drive only; When step 27.2 runs; Then the line reads MISSING,
    # says what is behind the one disk that Windows shows, and what sets it right; the row reads GAPS; So that a
    # system is never installed on a drive without a second copy; As measured by the lines.
    It 'S-IDR-6: no virtual disk, RAID 0, a degraded mirror, an unhealthy drive or one drive only is MISSING with what sets it right' {
        $global:HVIdrac.Volume = $null
        $null = Invoke-IdrRun
        (Get-IdrText) | Should -Match 'FAIL B-6 MISSING: the card holds no virtual disk: its drives are no mirror, and Windows would see them as two disks\.'
        Set-HVIdrac
        $global:HVIdrac.Volume.RAIDType = 'RAID0'
        $global:HVIdrac.Volume.VolumeType = 'NonRedundant'
        $global:HVIdrac.Volume.Drives = 1
        $global:HVLines.Clear()
        $null = Invoke-IdrRun
        (Get-IdrText) | Should -Match 'FAIL B-6 MISSING: VD_R1_1: RAID 0 of 1 drive\(s\), 240 GB; it is no mirror \(RAID0\): one drive holds the system alone'
        Set-HVIdrac
        $global:HVIdrac.Volume.Raid = 'Degraded'
        $global:HVIdrac.Drives[1].Health = 'Critical'
        $global:HVLines.Clear()
        $bad = Invoke-IdrRun
        $bad.Rows[1].Detail | Should -Be '5 of 7 lines are OK; MISSING: B-5, B-6'
        (Get-IdrText) | Should -Match 'FAIL B-5 MISSING: BOSS-S1, firmware 2\.5\.13\.3024: drive Disk\.Direct\.1-1 \(EXAMPLE M2 240\): health Critical\.'
        (Get-IdrText) | Should -Match 'FAIL B-6 MISSING: VD_R1_1: RAID 1 of 2 drive\(s\), 240 GB; it is Degraded, not whole\. Replace the drive that failed'
        Set-HVIdrac
        $global:HVIdrac.Drives = @((New-HVIdracDrive -Slot 0))
        $global:HVIdrac.Volume = $null
        $global:HVLines.Clear()
        $null = Invoke-IdrRun
        (Get-IdrText) | Should -Match 'FAIL B-5 MISSING: BOSS-S1, firmware 2\.5\.13\.3024 holds 1 drive\(s\): a mirror needs two\.'
    }

    # Given a server that starts in BIOS mode, with Secure Boot off, a TPM that is off or of version 1.2, or
    # virtualization off; or an iDRAC that names a setting not at all, or gives no BIOS page; When step 27.2 runs; Then
    # a wrong setting is MISSING with where it is set, a setting that is not named or not read is NOT CHECKED with
    # the reason, and the boot card is still read; So that a read that did not happen is never taken for a setting
    # that is right; As measured by the lines.
    It 'S-IDR-7: a wrong setting is MISSING with where it is set; a setting that is not named or not read is NOT CHECKED, never OK' {
        $global:HVIdrac.Bios = [ordered]@{ BootMode = 'Bios'; SecureBoot = 'Disabled'; TpmSecurity = 'Off'; TpmInfo = 'Type: 2.0-NTC' }
        $run = Invoke-IdrRun
        $run.Rows[1].Detail | Should -Be '3 of 7 lines are OK; MISSING: B-1, B-2, B-3; NOT CHECKED: B-4'
        $text = Get-IdrText
        $text | Should -Match 'FAIL B-1 MISSING: the boot mode is Bios\. Set it to Uefi in System Setup \(System BIOS, Boot Settings\)\.'
        $text | Should -Match 'FAIL B-2 MISSING: Secure Boot is Disabled\. Set it to Enabled in System Setup \(System BIOS, System Security\)\.'
        $text | Should -Match 'FAIL B-3 MISSING: the TPM is switched off \(TpmSecurity is Off\)\. Switch it on in System Setup'
        $text | Should -Match 'WARN B-4 NOT CHECKED: the iDRAC names no setting ProcVirtualization for this server\.'
        Set-HVIdrac
        $global:HVIdrac.Bios.TpmInfo = 'Type: 1.2-NTC'
        $global:HVLines.Clear()
        $null = Invoke-IdrRun
        (Get-IdrText) | Should -Match 'FAIL B-3 MISSING: the TPM is not of version 2\.0 \(Type: 1\.2-NTC\)\. Azure Local needs a TPM 2\.0 module'
        # A TPM that is on, of a version that the iDRAC does not name: the line asks for 2.0, so it is not OK.
        foreach ($blank in '', $null) {
            Set-HVIdrac
            $global:HVIdrac.Bios.TpmInfo = $blank
            $global:HVLines.Clear()
            $kind = Invoke-IdrRun
            $kind.Rows[1].Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: B-3'
            (Get-IdrText) | Should -Match 'WARN B-3 NOT CHECKED: the TPM is on, and the iDRAC does not name its version \(TpmInfo is empty\)\.'
        }
        Set-HVIdrac
        $global:HVIdrac.BiosFails = $true
        $global:HVLines.Clear()
        $unread = Invoke-IdrRun
        $unread.Rows[1].Detail | Should -Be '3 of 7 lines are OK; NOT CHECKED: B-1, B-2, B-3, B-4'
        (Get-IdrText) | Should -Match 'WARN B-1 NOT CHECKED: it could not be read: the iDRAC did not give /redfish/v1/Systems/System\.Embedded\.1/Bios'
        (Get-IdrText) | Should -Match 'OK B-6 VD_R1_1: RAID 1 of 2 drive\(s\), 240 GB, online\.'
    }

    # Given a run in which step 27.1 did not sign in, a session that cannot ask, a plan without servers, or a server
    # whose health the iDRAC does not read as OK; When the steps come up; Then a step is left out with its reason, a
    # health that is not OK makes the row of step 27.1 read GAPS and the entry goes on; and the entry names its five
    # real steps; So that nobody takes a step that did not read for one that did; As measured by the rows and the head.
    It 'S-IDR-8: without the sign-in of step 27.1 a step is left out; a health that is not OK reads GAPS; the entry names its real steps' {
        $alone = Invoke-IdrRun -Ids '27.2' -Answers @()
        $alone.Rows[0].Result | Should -Be 'SKIP'
        $alone.Rows[0].Detail | Should -Be 'step 27.1 has not signed in to the iDRAC in this run: this step reads through that sign-in'
        $global:HVIdrac.Health = 'Warning'
        $warn = Invoke-IdrRun
        $warn.Exit | Should -Be 1
        $warn.Rows[0].Result | Should -Be 'GAPS'
        $warn.Rows[0].Detail | Should -Match 'tag ABC1231, power On, health Warning\z'
        $warn.Rows[1].Result | Should -Be 'OK'
        Reset-HVGive
        Set-HVGiveFile
        $none = Invoke-IdrRun -Ids '27.1' -Answers @()
        $none.Rows[0].Detail | Should -Be 'step 22.2 has not named the servers of the new cluster yet: one of them is what this entry installs'
        Set-HVPlanFile
        Set-HVCanAsk $false
        $global:HVLines.Clear()
        $global:HVIdrac.Asked.Clear()
        $null = Invoke-ChapterTwoEntry -Key 27
        $head = '^WARN IN THIS VERSION steps 27\.1, 27\.2, 27\.3, 27\.4 and 27\.5 do their work for real, each after its own questions\.'
        @(Get-HVLineMatch $head).Count | Should -Be 1
        @($global:HVIdrac.Asked).Count | Should -Be 0
    }

    # Given two servers that start a cluster together; When step 27.2 reads the firmware of the first, then of the
    # second; Then every installed part is listed and kept per server in one file, the line of the comparison is NOT
    # CHECKED until both are read, reads OK when the shared parts carry the same firmware, and MISSING with the part
    # and both versions when an adapter of one server is older; and a list that cannot be read is NOT CHECKED; So
    # that an adapter whose firmware does not fit its twin is found before the install; As measured by the lines,
    # the rows and the file.
    It 'S-IDR-9: the firmware of every part is kept per server; a part with another firmware on the two servers of one start is MISSING' {
        Set-HVPlanFile
        $plan = Join-Path (Get-HVFolder) 'HyperV-Node.newcluster.json'
        [System.IO.File]::WriteAllText($plan, ([System.IO.File]::ReadAllText($plan) -replace '"serversAtStart":\s*1', '"serversAtStart": 2'))
        $first = Invoke-IdrRun -Answers @('1', 'y', 'root')
        $first.Rows[1].Detail | Should -Be '7 of 8 lines are OK; NOT CHECKED: B-8'
        (Get-IdrText) | Should -Match 'OK B-7 7 parts, kept in the file HyperV-Node\.firmware\.json\.'
        (Get-IdrText) | Should -Match 'WARN B-8 NOT CHECKED: the firmware of AZN-02 is not read yet\. Choose this entry for that server too'
        ($global:HVConsole -join "`n") | Should -Match '(?m)^BIOS\s+2\.24\.0\s*$'
        ($global:HVConsole -join "`n") | Should -Not -Match '2\.25\.0'
        Set-HVIdrac -Number 2
        $global:HVLines.Clear()
        $same = Invoke-IdrRun -Answers @('2', 'y', 'root')
        $same.Rows[1].Detail | Should -Be '8 of 8 lines are OK'
        $read = 'the list of AZN-01 was read \d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ'
        (Get-IdrText) | Should -Match "OK B-8 the 5 kind\(s\) of part that this server shares with AZN-01 carry the same firmware \($read\)\."
        $kept = [System.IO.File]::ReadAllText((Join-Path (Get-HVFolder) 'HyperV-Node.firmware.json')) | ConvertFrom-Json
        @($kept.servers.PSObject.Properties.Name) | Should -Be @('ABC1231', 'ABC1232')
        @($kept.servers.ABC1232.parts | ForEach-Object { $_.name } | Select-Object -Unique) -join '|' |
            Should -Be 'BIOS|BOSS-S1|Disk on AHCI Controller in slot 2|Example 25Gb Adapter|Integrated Remote Access Controller'
        # One port of the adapter of the second server carries an older firmware than its twin and than the first server.
        Set-HVIdrac -Number 2
        $global:HVIdrac.Parts[3].Version = '20.08.04'
        $global:HVLines.Clear()
        $old = Invoke-IdrRun -Answers @('2', 'y', 'root')
        $old.Rows[1].Result | Should -Be 'GAPS'
        $old.Rows[1].Detail | Should -Be '7 of 8 lines are OK; MISSING: B-8'
        (Get-IdrText) | Should -Match "FAIL B-8 MISSING: 1 part\(s\) differ: Example 25Gb Adapter: 20\.08\.04 and 22\.5\.7 here, 22\.5\.7 on AZN-01 \($read\)\."
        (Get-IdrText) | Should -Match 'Bring both servers to the same firmware before the install'
        Set-HVIdrac -Number 2
        $global:HVIdrac.FirmwareFails = $true
        $global:HVLines.Clear()
        $unread = Invoke-IdrRun -Answers @('2', 'y', 'root')
        $unread.Rows[1].Detail | Should -Be '6 of 7 lines are OK; NOT CHECKED: B-7'
        (Get-IdrText) | Should -Match 'WARN B-7 NOT CHECKED: it could not be read: the iDRAC did not give /redfish/v1/UpdateService/FirmwareInventory'
        # A comparison that had nothing to compare is never OK: an empty list, or two lists that share no kind of part.
        Set-HVIdrac -Number 2
        $global:HVIdrac.Parts = @()
        $global:HVLines.Clear()
        $empty = Invoke-IdrRun -Answers @('2', 'y', 'root')
        $empty.Rows[1].Detail | Should -Be '6 of 8 lines are OK; NOT CHECKED: B-7, B-8'
        (Get-IdrText) | Should -Match 'WARN B-8 NOT CHECKED: the firmware of this server is not read, so nothing was compared\.'
        Set-HVIdrac -Number 2
        $global:HVIdrac.Parts = @(@{ Id = 'Installed-7-1.0__X.1'; Name = 'Another part'; Version = '1.0'; SoftwareId = '7' })
        $global:HVLines.Clear()
        $apart = Invoke-IdrRun -Answers @('2', 'y', 'root')
        $apart.Rows[1].Detail | Should -Be '7 of 8 lines are OK; NOT CHECKED: B-8'
        (Get-IdrText) | Should -Match 'WARN B-8 NOT CHECKED: this server shares no kind of part with AZN-01 by which their firmware can be compared\.'
    }
}
