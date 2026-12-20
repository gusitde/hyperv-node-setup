# The stand-in for what a server reaches, for the tests of the way to Azure (task 13.4) and of its report: which
# addresses answer, to what the names of Azure Arc resolve, the time source, the proxy, and what Microsoft's checker
# says. No test reaches a real server or a real network. Fictional names only. ASCII only.

# What a server reaches: every address answers, the Arc names are public, the time source answers, no proxy; the
# checker gives 3 passes. A test changes what it needs.
function global:Set-FwWorld {
    $global:HVNet = @{ Closed = @{}; Private = @{}; Unresolved = @(); Time = @{ Source = 'dc01.corp.example'; Answers = $true }
        Proxy = @{ Proxy = ''; Script = '' }; Checker = @(); CheckerFails = ''; Asked = [System.Collections.Generic.List[string]]::new() }
    foreach ($n in 1..3) { $global:HVNet.Checker += [pscustomobject]@{ Name = "AzStackHci_Connectivity_Test$n"; Title = "Endpoint $n"; Status = 'SUCCESS'
            Severity = 'CRITICAL'; TargetResourceName = 'OLD-N1'; AdditionalData = @() } }
}
# The reads of the server as stand-ins: each answers from the world above, and says in Asked what it was asked.
function global:Install-FwMocks {
    Mock Get-Command { [pscustomobject]@{ Name = "$Name" } } -ParameterFilter { "$Name" -like 'Invoke-AzStackHci*Validation' }
    Mock Invoke-ChapterTwoChecker {
        $global:HVNet.Asked.Add("checker $Kind $($Servers -join '+') $Region $Proxy".Trim())
        if ($global:HVNet.CheckerFails) { throw "$($global:HVNet.CheckerFails)" }
        return @($global:HVNet.Checker)
    }
    Mock Get-ChapterTwoReachable {
        $global:HVNet.Asked.Add("reach $Server $(@($Targets).Count)")
        $said = @{}
        foreach ($t in @($Targets)) {
            $key = "$($t.Name):$($t.Port)"
            $said[$key] = 'ok'
            if ($global:HVNet.Closed[$key]) { $said[$key] = "$($global:HVNet.Closed[$key])" }
        }
        return $said
    }
    Mock Get-ChapterTwoResolved {
        $said = @{}
        foreach ($name in @($Names)) {
            $said[$name] = @('20.50.1.1')
            if ($global:HVNet.Private[$name]) { $said[$name] = @("$($global:HVNet.Private[$name])") }
        }
        foreach ($name in @($global:HVNet.Unresolved)) { $said[$name] = @() }
        return $said
    }
    Mock Get-ChapterTwoTimeState { $global:HVNet.Time }
    Mock Get-ChapterTwoProxyState { $global:HVNet.Proxy }
}
