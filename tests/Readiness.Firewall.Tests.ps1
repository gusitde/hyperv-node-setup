# Readiness: the firewall as the live migration meets it. Test-InboundPortOpen is the product's own function
# (the cluster mocks replace it, so the tests load it again as Test-InboundPortOpenReal) and reads the rules in effect for the
# profiles that are live on the migration card; check 12 of the readiness list and the dry run of step 1.3 use it.
# Fictional names only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    Import-HVRealPortTest
}
AfterAll {
    Remove-Item -Path 'function:global:Test-InboundPortOpenReal' -ErrorAction SilentlyContinue
    Restore-HVEnvironment
}

Describe 'Firewall: Test-InboundPortOpen and the live profiles' {
    BeforeEach {
        Reset-HV -Kind 'running'
        Install-HVMocks
        Install-HVMocksExtraDisks
        $script:Cfg = New-HVCfg
    }

    It 'Test-PortInList: <List> has <Port> = <Want>' -ForEach @(
        @{ Port = 6600; List = '6600'; Want = $true }
        @{ Port = 6600; List = @('445', '6000-6700'); Want = $true }
        @{ Port = 6800; List = '6000-6700'; Want = $false }
        @{ Port = 445; List = 'Any'; Want = $false }
        @{ Port = 445; List = @(); Want = $false }
    ) { Test-PortInList -Port $Port -List $List | Should -Be $Want }
    It 'an Allow rule gives open, a range counts' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6000-6700'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'open'
    }
    It 'no rule, or only a disabled or outbound one, gives closed' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600' -Enabled 'False'), (New-HVPortFilter '6600' -Direction 'Outbound'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'closed'
        $global:HVWorld.PortFilters = @()
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'closed'
    }
    It 'a Block rule in effect gives blocked even next to an Allow rule' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600'), (New-HVPortFilter '6500-6700' -Action 'Block'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'blocked'
    }
    It 'Get-LiveFirewallProfiles: none = Domain, categories are mapped' {
        @(Get-LiveFirewallProfiles $script:Cfg) | Should -Be @('Domain')
        $global:HVWorld.Profiles = @((New-HVNetProfile 'DomainAuthenticated' 'a'), (New-HVNetProfile 'Private' 'b'))
        @(Get-LiveFirewallProfiles $script:Cfg) | Should -Be @('Domain', 'Private')
    }
    It 'Test-RuleProfileLive: <Prof> on <Live> = <Want>' -ForEach @(
        @{ Prof = 'Any'; Live = @('Public'); Want = $true }
        @{ Prof = ''; Live = @('Public'); Want = $true }
        @{ Prof = 'Domain, Private'; Live = @('Domain'); Want = $true }
        @{ Prof = 'Public'; Live = @('Domain'); Want = $false }
        @{ Prof = 'Domain'; Live = @('Public', 'Private'); Want = $false }
    ) { Test-RuleProfileLive -Rule ([pscustomobject]@{ Profile = $Prof }) -Live $Live | Should -Be $Want }
    It 'a Block rule for Public only does not block a Domain host' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600'), (New-HVPortFilter '6600' -Action 'Block' -Profile 'Public'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'open'
    }
    It 'a Block rule for Domain blocks a Domain host; for Public it blocks a Public host' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600'), (New-HVPortFilter '6600' -Action 'Block' -Profile 'Domain'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'blocked'
        $global:HVWorld.Profiles = @((New-HVNetProfile 'Public' 'x'))
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600' -Profile 'Public,Domain'), (New-HVPortFilter '6600' -Action 'Block' -Profile 'Public'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'blocked'
    }
    It 'an Allow rule for Private only is closed on a Domain host' {
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600' -Profile 'Private'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'closed'
    }
    It 'Get-MigrationInterfaceIndex: the card with an address in MigrationNetwork wins over the default route' {
        $global:HVWorld.Routes = @([pscustomobject]@{ InterfaceIndex = 6 })
        @(Get-MigrationInterfaceIndex (New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' })) | Should -Be @(5)
        @(Get-MigrationInterfaceIndex $script:Cfg) | Should -Be @(6)
        @(Get-MigrationInterfaceIndex (New-HVCfg -Extra @{ MigrationNetwork = '172.16.0.0/16' })) | Should -Be @(6)
    }
    It 'it asks the ActiveStore for TCP' {
        $null = Test-InboundPortOpenReal -Port 445 -Cfg $script:Cfg
        Should -Invoke Get-NetFirewallPortFilter -Times 1 -Exactly -ParameterFilter { $PolicyStore -eq 'ActiveStore' -and $Protocol -eq 'TCP' }
    }
}

Describe 'Firewall: the dry run of step 1.3 and check 12 of the readiness list' {
    BeforeEach {
        Reset-HV -Kind 'ended'
        Install-HVMocks
        Install-HVMocksExtraDisks
        Set-HVDefaultAnswer 'yes'
        $script:Cfg = New-HVCfg -Extra @{ MigrationNetwork = '10.10.50.0/24' }
        $script:Check12 = { @(Get-ReadinessReport $script:Cfg)[11] }
    }

    It 'the dry run warns when a policy ignores local firewall rules, and is silent when none does' {
        $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'False' })
        $null = Invoke-PhaseSetup -Cfg $script:Cfg
        (Get-HVLineMatch '^WARN 1\.3 Firewall: a domain policy ignores local').Count | Should -Be 1
        Reset-HV -Kind 'ended'
        $null = Invoke-PhaseSetup -Cfg $script:Cfg
        (Get-HVLineMatch 'domain policy ignores').Count | Should -Be 0
    }
    It 'a Public iDRAC-like card on another interface does not matter: check 12 stays PASS, a Domain-only rule is open' {
        $global:HVWorld.Profiles = @((New-HVNetProfile 'DomainAuthenticated' 'Port1' 5), (New-HVNetProfile 'Public' 'iDRAC' 9))
        @(Get-LiveFirewallProfiles $script:Cfg) | Should -Be @('Domain')
        $global:HVWorld.PortFilters = @((New-HVPortFilter '6600' -Profile 'Domain'))
        Test-InboundPortOpenReal -Port 6600 -Cfg $script:Cfg | Should -Be 'open'
        (& $script:Check12).Result | Should -Be 'PASS'
    }
    It 'the same Public card on the migration/route interface does turn check 12 into WARN' {
        $global:HVWorld.Profiles = @((New-HVNetProfile 'Public' 'Port1' 5))
        $r = & $script:Check12
        $r.Result | Should -Be 'WARN'
        $r.Detail | Should -Match 'Port1'
    }
    It 'check 12 is FAIL when 6600 is blocked, naming it' {
        $global:HVWorld.PortsBlocked = @(6600)
        $r = & $script:Check12
        $r.Result | Should -Be 'FAIL'
        $r.Detail | Should -Match 'TCP 6600 blocked'
    }
    It 'a policy that ignores local rules adds a hint to the FAIL' {
        $global:HVWorld.PortsClosed = @(445)
        $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'False' })
        $r = & $script:Check12
        $r.Result | Should -Be 'FAIL'
        $r.Detail | Should -Match 'domain policy ignores local firewall rules'
        $global:HVWorld.FwProfiles = @([pscustomobject]@{ AllowLocalFirewallRules = 'NotConfigured' })
        (& $script:Check12).Detail | Should -Not -Match 'domain policy'
    }
}
