# Step 9 of chapter 2, task 9.3: the reads themselves (S-PCHK-9, S-PCHK-11 and S-PCHK-16). What a read of the task takes as free, as taken,
# and as not read: DNS that says a name does not exist, holds a record, or does not answer; an address that answers a
# ping or shows in the neighbour table; Azure that is asked whether a name is free. No real network and no real cloud
# is asked: the commands are stand-ins (Helpers/Extra.Azure.ps1). Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
}
AfterAll {
    Remove-Variable -Name HVAsked -Scope Global -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Step 9, task 9.3: what its reads take as free, as taken, and as not read' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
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
        Mock Get-NetNeighbor { @([pscustomobject]@{ State = 'Stale'; LinkLayerAddress = '00-15-5D-01-02-03' }) }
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
    # point or, in some languages of Windows, with a comma) and an error line for one that does not; When the read
    # asks a server for the time; Then an offset in either writing is an answer and an error line is none; So that a
    # time server that answers is never called silent; As measured by what the read returns.
    It 'S-PCHK-11: a time server answers when the tool prints an offset, with a point or with a comma; an error line is no answer' {
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, +00.0123456s') }
        Test-ChapterTwoTimeAnswer -Server 'dc01.corp.example' | Should -BeTrue
        Mock w32tm.exe { @('Tracking dc01.corp.example [10.10.50.2:123].', '00:00:00, -00,0123456s') }
        Test-ChapterTwoTimeAnswer -Server 'dc01.corp.example' | Should -BeTrue
        Mock w32tm.exe { @('Tracking dc09.corp.example [10.10.50.9:123].', '00:00:00, error: 0x800705B4') }
        Test-ChapterTwoTimeAnswer -Server 'dc09.corp.example' | Should -BeFalse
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
