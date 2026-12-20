# The stand-in for task 7.7 of chapter 2, the other requirements of the work: which ports answer from this server,
# how far its clock is from each time server, and the install image that the plan names. The tool state and the old
# cluster are the stand-ins of their own tasks (Extra.Drain.ps1 for the cluster). No test reaches a server.
# Fictional names only. ASCII only.

$global:HVOtherImage = 'D:\Images\AzureLocal24H2.26100.32230.LCM.12.2610.0.3098.x64.en-us.iso'

# Sets the world up afresh: every port answers, both time servers answer 0.2 and 0.3 s off, the image is there, 7 GB,
# under Microsoft's name, and no proxy is set. Missing: tools of task 7.1 that are not there. Tried: every port that
# was tried, as "[server] name:port" ([] is this server). Image $null: not found; ImageFails: the reason a read of the
# image gives; FolderFails: the reason a read of its folder gives. Proxy, Script: the proxy, the proxy script.
function global:Set-HVOtherWorld {
    $global:HVOther = @{ Missing = @(); Closed = @{}; Offsets = @{ 'dc01.corp.example' = 0.2; 'dc02.corp.example' = 0.3 }
        Image = [pscustomobject]@{ Name = (Split-Path $global:HVOtherImage -Leaf); Length = 7GB }; Tried = [System.Collections.Generic.List[string]]::new()
        Proxy = ''; Script = ''; ImageFails = ''; FolderFails = ''; Unknown = @() }
}

# The mocks of the reads of task 7.7: the ports, the clock and the image.
function global:Install-HVOtherMocks {
    Mock Get-ChapterTwoReachable {
        $said = @{}
        foreach ($t in @($Targets)) {
            $key = "$($t.Name):$($t.Port)"
            $global:HVOther.Tried.Add("[$Server] $key")
            $said[$key] = 'ok'
            if ($global:HVOther.Closed.ContainsKey($key)) { $said[$key] = "$($global:HVOther.Closed[$key])" }
        }
        $said
    }
    Mock Get-ChapterTwoClockOffset { $global:HVOther.Offsets[$Server] }
    Mock Get-ChapterTwoProxyState { @{ Proxy = "$($global:HVOther.Proxy)"; SignIn = ''; Script = "$($global:HVOther.Script)" } }
    Mock Get-ChildItem {
        if ("$($global:HVOther.FolderFails)") { throw "$($global:HVOther.FolderFails)" }
        @()
    } -ParameterFilter { "$LiteralPath" -like '?:\Images' }
    Mock Get-Item {
        if ("$($global:HVOther.ImageFails)") { throw "$($global:HVOther.ImageFails)" }
        if (-not $global:HVOther.Image) { throw [System.Management.Automation.ItemNotFoundException]::new("Cannot find path '$LiteralPath'.") }
        $global:HVOther.Image
    } -ParameterFilter { "$LiteralPath" -like '*.iso' }
}

# The plan as step 9 leaves it, for task 7.7: two servers with their iDRACs, two time servers and the image.
# -Old: the old cluster as task 7.6 leaves it too, AZL-RUN read through RUN-N1.
function global:Set-HVOtherPlan {
    param([string]$Image = $global:HVOtherImage, [switch]$Old)
    $servers = @(1, 2 | ForEach-Object {
            [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" } })
    $sections = [ordered]@{ cluster = [ordered]@{ name = 'AZL-NEW'; installImage = $Image }; servers = $servers
        network = [ordered]@{ timeServers = @('dc01.corp.example', 'dc02.corp.example') } }
    if ($Old) { $sections.oldCluster = [ordered]@{ name = 'AZL-RUN'; node = 'RUN-N1' } }
    Save-ChapterTwoParameters -Sections $sections
}
