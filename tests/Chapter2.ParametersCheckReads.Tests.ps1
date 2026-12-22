# Step 9 of chapter 2, task 9.3: the reads themselves (S-PCHK-9, -11, -16 and -18 to -20). What a
# read of the task takes as free, as taken, and as not read: DNS that says a name does not exist, holds a record, or does not
# answer; an address that answers a ping or shows in the neighbour table; Azure that is asked whether a name is free. No real
# network and no real cloud is asked: the commands are stand-ins (Helpers/Extra.Azure.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVAsked, HVNear, HVLooks, HVBeside -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, task 9.3: what its reads take as free, as taken, and as not read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
    }

    # Given an address that answers no ping, and an entry of an earlier talk with it in the neighbour table; and what Windows shows
    # there in the seconds after the ping: Probe, and after five seconds Reachable (the machine is there, and silent); Probe, and
    # after eight seconds Unreachable (the machine is gone); or an entry that stays in doubt; When task 9.3 looks at the address,
    # and when task 15.3 does; Then both wait for the end of the doubt, and take the first and the last as held and the second as
    # free; an address without an entry is free at once; So that neither a silent machine gets a second owner of its address, nor
    # a free address is refused; As measured by what both answer, and by the number of looks.
    It 'S-PCHK-19: an entry of the neighbour table that is in doubt is looked at again until Windows knows whether the machine is there' {
        Mock Test-ChapterTwoPing { $false }
        Mock Test-Connection { $false }
        Mock Start-Sleep { }
        Mock Get-NetNeighbor {
            $state = $global:HVNear[[math]::Min($global:HVLooks, $global:HVNear.Count - 1)]
            $global:HVLooks++
            if (-not $state) { Write-Error -Message 'No matching MSFT_NetNeighbor objects found' -Category ObjectNotFound; return }
            return [pscustomobject]@{ State = $state; LinkLayerAddress = '00-15-5D-01-02-03' }
        }
        $cases = @(@('there, silent', (@('Probe') * 5 + 'Reachable'), $true, 6), @('gone', (@('Stale') + @('Probe') * 7 + 'Unreachable'), $false, 9),
            @('in doubt without end', @('Stale'), $true, 12), @('never met', @(''), $false, 1))
        foreach ($case in $cases) {
            foreach ($look in 'Get-ChapterTwoAddressAnswer', 'Test-FormAddressUsed') {
                $global:HVNear = @($case[1])
                $global:HVLooks = 0
                [bool](& $look -Address '10.10.50.61') | Should -Be $case[2] -Because "$($case[0]), $look"
                $global:HVLooks | Should -Be $case[3] -Because "$($case[0]), $look"
            }
        }
    }

    # Given a server that stands in one network with two ports, and an old entry for an address on both; the ping leaves through
    # the first port: its entry turns Unreachable after eight seconds (the machine is gone), or Reachable after five (it is there
    # and silent), while the entry of the second port stays Stale for good, because no ping renews it; or nobody answers behind the
    # first port, and the entry of the second one says that the machine is there now, or was written by hand; When task 9.3
    # looks at the address, and when task 15.3 does; Then the address is free in the first case and held in the others; So that an
    # old entry of the other port refuses no free address, and no machine gets a second owner of its address; As measured by what
    # both answer, and by the number of looks.
    It 'S-PCHK-20: of two ports in the same network, the one of the ping counts, and the other one when it says that the machine is there' {
        Mock Test-ChapterTwoPing { $false }
        Mock Test-Connection { $false }
        Mock Start-Sleep { }
        Mock Find-NetRoute { @([pscustomobject]@{ InterfaceIndex = 7 }, [pscustomobject]@{ InterfaceIndex = 7 }) }
        Mock Get-NetNeighbor {
            $state = $global:HVNear[[math]::Min($global:HVLooks, $global:HVNear.Count - 1)]
            $global:HVLooks++
            $mac = '00-15-5D-01-02-03'
            return @([pscustomobject]@{ InterfaceIndex = 12; State = $global:HVBeside; LinkLayerAddress = $mac },
                [pscustomobject]@{ InterfaceIndex = 7; State = $state; LinkLayerAddress = $mac })
        }
        $cases = @(@('gone', (@('Stale') + @('Probe') * 7 + 'Unreachable'), $false, 9, 'Stale'), @('silent', (@('Probe') * 5 + 'Reachable'), $true, 6, 'Stale'),
            @('behind the other port', @('Unreachable'), $true, 1, 'Reachable'), @('written by hand', @('Unreachable'), $true, 1, 'Permanent'))
        foreach ($case in $cases) {
            foreach ($look in 'Get-ChapterTwoAddressAnswer', 'Test-FormAddressUsed') {
                $global:HVNear = @($case[1])
                $global:HVBeside = $case[4]
                $global:HVLooks = 0
                [bool](& $look -Address '10.10.50.61') | Should -Be $case[2] -Because "$($case[0]), $look"
                $global:HVLooks | Should -Be $case[3] -Because "$($case[0]), $look"
            }
        }
    }

    # Given DNS answers that a name does not exist, holds a record, or does not answer; an address that answers a ping,
    # shows in the neighbour table with a hardware address, or shows there without one; and Azure that says a name is
    # free, is taken by a resource of our own group, or by somebody else; When a read of task 9.3 looks; Then "does
    # not exist" is free, a record is returned, no answer throws; a hardware address counts and an empty entry does
    # not; and Azure is asked with one question that only answers; So that nothing that failed is read as free; As
    # measured by what each read returns, and by the question that was sent.
    It 'S-PCHK-9: a name that DNS does not have is free and a DNS that does not answer throws; the neighbour table counts; Azure is only asked' {
        Mock Resolve-DnsName { throw (New-Object System.ComponentModel.Win32Exception 9003) }
        @(Get-ChapterTwoDnsRecords -Name 'azl-new.corp.example').Count | Should -Be 0
        Mock Resolve-DnsName { throw (New-Object System.ComponentModel.Win32Exception 1460) }
        { Get-ChapterTwoDnsRecords -Name 'azl-new.corp.example' } | Should -Throw
        $answer = [pscustomobject]@{ Section = 'Answer'; IPAddress = '10.10.50.99' }
        Mock Resolve-DnsName { @($answer, [pscustomobject]@{ Section = 'Authority'; IPAddress = '' }) }
        @(Get-ChapterTwoDnsRecords -Name 'azl-new.corp.example') | Should -Be @('10.10.50.99')
        Mock Resolve-DnsName { @([pscustomobject]@{ Section = 'Answer'; NameHost = 'old.corp.example' }) }
        @(Get-ChapterTwoDnsRecords -Name '10.10.50.12' -Type 'PTR') | Should -Be @('old.corp.example')
        Mock Test-ChapterTwoPing { $false }
        Mock Get-NetNeighbor { @([pscustomobject]@{ State = 'Reachable'; LinkLayerAddress = '00-15-5D-01-02-03' }) }
        (Get-ChapterTwoAddressAnswer -Address '10.10.50.61') | Should -Be 'its hardware address in the neighbour table'
        Mock Get-NetNeighbor { @([pscustomobject]@{ State = 'Unreachable'; LinkLayerAddress = '00-00-00-00-00-00' }) }
        (Get-ChapterTwoAddressAnswer -Address '10.10.50.61') | Should -Be ''
        Mock Get-NetNeighbor { @([pscustomobject]@{ State = 'Stale'; LinkLayerAddress = '00-00-00-00-00-00' }) }
        (Get-ChapterTwoAddressAnswer -Address '10.10.50.61') | Should -Be ''
        Mock Test-ChapterTwoPing { $true }
        (Get-ChapterTwoAddressAnswer -Address '10.10.50.61') | Should -Be 'a ping'
        # The neighbour table has no entry for the address: that is the usual answer, not a failure. Any other error is one.
        Mock Test-ChapterTwoPing { $false }
        Mock Get-NetNeighbor { Write-Error -Message 'No matching MSFT_NetNeighbor objects found' -Category ObjectNotFound }
        (Get-ChapterTwoAddressAnswer -Address '10.10.50.61') | Should -Be ''
        Mock Get-NetNeighbor { Write-Error -Message 'Access denied' -Category PermissionDenied }
        { Get-ChapterTwoAddressAnswer -Address '10.10.50.61' } | Should -Throw '*Access denied*'
        # Azure: one question whether the name is free; when it is not, one read of the own resource group.
        $global:HVAsked = @()
        $global:HVOwn = 404
        Mock Invoke-AzRestMethod {
            $global:HVAsked += "$Method $Path $Payload"
            if ("$Method" -eq 'POST') { return [pscustomobject]@{ StatusCode = 200; Content = '{"nameAvailable":false,"reason":"AlreadyExists"}' } }
            return [pscustomobject]@{ StatusCode = $global:HVOwn; Content = '{}' }
        }
        $with = @{ Subscription = '11111111-1111-1111-1111-111111111111'; Group = 'rg-azl-new' }
        (Get-ChapterTwoAzureNameState @with -Kind 'vault' -Name 'azl-new-kv') | Should -Be 'taken'
        $asked = '\APOST /subscriptions/11111111-1111-1111-1111-111111111111/providers/Microsoft\.KeyVault/checkNameAvailability\?api-version='
        $global:HVAsked[0] | Should -Match $asked
        $global:HVAsked[0] | Should -Match '"type":"Microsoft\.KeyVault/vaults"'
        $global:HVAsked[1] | Should -Match '\AGET /subscriptions/[-1]+/resourceGroups/rg-azl-new/providers/Microsoft\.KeyVault/vaults/azl-new-kv\?api-version='
        $global:HVOwn = 200
        (Get-ChapterTwoAzureNameState @with -Kind 'storage' -Name 'azlnewwitness') | Should -Be 'ours'
        # The look into the own resource group fails: the name is not said to be taken by somebody else.
        $global:HVOwn = 403
        { Get-ChapterTwoAzureNameState @with -Kind 'storage' -Name 'azlnewwitness' } | Should -Throw '*Azure answered 403*'
        Mock Invoke-AzRestMethod { [pscustomobject]@{ StatusCode = 200; Content = '{"nameAvailable":true}' } }
        (Get-ChapterTwoAzureNameState @with -Kind 'storage' -Name 'azlnewwitness') | Should -Be 'free'
        Mock Invoke-AzRestMethod { [pscustomobject]@{ StatusCode = 503; Content = '' } }
        { Get-ChapterTwoAzureNameState @with -Kind 'vault' -Name 'azl-new-kv' } | Should -Throw '*Azure answered 503*'
        Remove-Variable -Name HVOwn -Scope Global -ErrorAction SilentlyContinue
        Remove-Variable -Name HVAsked -Scope Global -ErrorAction SilentlyContinue
    }

    # Given the time tool of Windows, which prints the offset of the two clocks for a server that answers (with a
    # point or, in some languages of Windows, with a comma), an error line for one that does not, an error of another
    # kind for a name that nobody has, or nothing at all; When the read asks a server for the time; Then an offset in
    # either writing is an answer, and for each of the others the reason comes back in the words of the tool, without the
    # time of day; So that a time server that answers is never called silent, and a silent one is named with why; As
    # measured by what the read returns.
    It 'S-PCHK-11: a time server answers when the tool prints an offset, with a point or with a comma; else its last words are the reason' {
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, +00.0123456s') }
        Get-ChapterTwoTimeSilence -Server 'dc01.corp.example' | Should -Be ''
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, -00,0123456s') }
        Get-ChapterTwoTimeSilence -Server 'dc01.corp.example' | Should -Be ''
        Mock w32tm.exe { @('Tracking dc09.corp.example [10.10.50.9:123].', '9:05:07, error: 0x800705B4', '') }
        Get-ChapterTwoTimeSilence -Server 'dc09.corp.example' | Should -Be 'error: 0x800705B4'
        Mock w32tm.exe { 'The following error occurred: No such host is known. (0x80072AF9)' }
        Get-ChapterTwoTimeSilence -Server 'dc10.corp.example' | Should -Be 'The following error occurred: No such host is known. (0x80072AF9)'
        Mock w32tm.exe { }
        Get-ChapterTwoTimeSilence -Server 'dc11.corp.example' | Should -Be 'the time tool of Windows said nothing'
    }

    # Given this server has the address 10.10.50.20 of a /24, one of another network, one that it gave itself because no
    # DHCP server answered, and one that Windows found on another machine too; When the read asks for an address whether
    # this server stands in its network; Then it does for each address of the first two, and not for a neighbour of the
    # last two or for an address behind a gateway; and addresses that cannot be read throw; So that silence is judged only
    # where this server would see a machine; As measured by what the read returns.
    It 'S-PCHK-18: this server stands in the network of an address when one of its own addresses in use has it in its network' {
        Mock Get-NetIPAddress {
            @(@('10.10.50.20', 24, 'Preferred'), @('10.10.70.10', 26, 'Preferred'), @('169.254.10.10', 16, 'Preferred'), @('10.10.60.5', 24, 'Duplicate')) |
                ForEach-Object { [pscustomobject]@{ IPAddress = $_[0]; PrefixLength = $_[1]; AddressState = $_[2] } }
        }
        $says = [ordered]@{ '10.10.50.61' = $true; '10.10.70.60' = $true; '10.10.70.70' = $false; '10.10.51.61' = $false; '169.254.10.11' = $false
            '10.10.60.9' = $false }
        foreach ($address in $says.Keys) { Test-ChapterTwoOnNetwork -Address $address | Should -Be $says[$address] -Because $address }
        Mock Get-NetIPAddress { throw 'Access is denied' }
        { Test-ChapterTwoOnNetwork -Address '10.10.50.61' } | Should -Throw '*Access is denied*'
        (Get-CheckQuietLine -Id 'P-5' -Addresses '10.10.50.61' -Good 'free').Result | Should -Be 'NOT CHECKED'
    }

    # Given a DNS server that gives the records of the domain controllers, one that answers that the name does not
    # exist, and one that gives no answer; When the read of task 9.3 asks each; Then the first knows the domain, the
    # second does not, and the third throws; So that silence is never taken for an answer; As measured by what the read
    # returns.
    It 'S-PCHK-16: the read of a DNS server tells knowing, not knowing and silence apart' {
        Mock Resolve-DnsName {
            if ($Server -eq '10.10.50.2') { return @([pscustomobject]@{ Section = 'Answer'; Type = 'SRV'; NameTarget = 'dc01.corp.example' }) }
            if ($Server -eq '10.10.50.3') { $e = New-Object System.ComponentModel.Win32Exception 9003; throw $e }
            throw 'This operation returned because the timeout period expired'
        }
        Get-ChapterTwoDnsDomainState -Server '10.10.50.2' -Domain 'corp.example' | Should -Be 'knows'
        Get-ChapterTwoDnsDomainState -Server '10.10.50.3' -Domain 'corp.example' | Should -Be 'unknown'
        { Get-ChapterTwoDnsDomainState -Server '10.10.50.4' -Domain 'corp.example' } | Should -Throw '*timeout period expired*'
        Should -Invoke Resolve-DnsName -ParameterFilter { $Name -eq '_ldap._tcp.dc._msdcs.corp.example' -and $Type -eq 'SRV' } -Times 3 -Exactly
    }
}
