# The old cluster AZL-OLD while it still runs, for tasks 17.3 and 17.9: what task 17.1 found out about it, and what it says of itself. The three
# scripts that run on its servers have stand-ins here; a test of their own runs them (S-DOWN-55). Fictional names only. ASCII only.

# What the parts of tasks 17.3 and 17.9 bring for the guard of chapter 2 (S-C2DRY-8): both tasks do real work.
$global:HVRealMore += @('17.3', '17.9')

# The old cluster as it runs: AZL-N1 is down there, for it is AZN-01 of the new cluster by now; AZL-N2 is up, and AZL-N3 is paused. Run: what task
# 17.1 leaves in $Ctx.Down. Says: the names, the addresses and the cluster itself. Servers: each server that answers.
function global:Set-HVDownRunning {
    param([string]$Kind = '22H2')
    $row = { param($n, $state) @{ Name = "AZL-N$n"; Fqdn = "AZL-N$n.corp.example"; Tag = "ABC123$n"; State = $state; VMs = $(if ($n -eq 1) { -1 } else { 0 })
            Read = ($n -ne 1); Explained = ''; InNew = ($n -eq 1) } }
    $vm = { param($id, $name, $where, $on) @{ Id = "00000000-0000-0000-0000-0000000000$id"; Name = $name; From = @('scan'); Where = $where
            On = $on; Paths = @() } }
    $global:HVDown.Run = @{ Name = 'AZL-OLD'; Place = 'OU=Clusters,DC=corp,DC=example'; Node = 'AZL-N2.corp.example'; Kind = $Kind
        Nodes = @((& $row 1 'Down'), (& $row 2 'Up'), (& $row 3 'Paused'))
        Vms = @((& $vm '03' 'APP-VM-03' 'new' 'AZN-01'), (& $vm '01' 'PAYROLL-01' 'loaner' 'HV-NODE-01')) }
    $name = { param($n, $role) @{ Name = $n; Dns = $n; Suffix = 'corp.example'; Role = $role; Resource = $n } }
    $at = { param($node, $role, $address) @{ Node = $node; Role = $role; Address = $address } }
    $global:HVDown.Says = @{ Names = @((& $name 'AZL-OLD' 'Cluster Group'), (& $name 'CAU-AZL-OLD' 'CAU'), (& $name 'AZL-FS' 'Files'))
        Addresses = @((& $at '' 'Cluster Group' '10.10.50.30'), (& $at '' 'CAU' '10.10.50.31'), (& $at 'AZL-N1' '' '10.10.50.21'),
            (& $at 'AZL-N2' '' '10.10.50.22'), (& $at 'AZL-N3' '' '10.10.50.23')); NamesFail = ''; SelfFail = ''
        Self = @{ Id = $global:HVDownId; Domain = 'corp.example'; Witness = @{ Kind = 'Cloud Witness'; Name = 'azloldwitness' }
            Azure = @{ Status = 'Registered'; Id = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'cluster' -Name 'AZL-OLD'); Why = '' } } }
    $global:HVDown.Servers = @{}
    foreach ($n in 2, 3) {
        $global:HVDown.Servers["AZL-N$n"] = @{ Name = "AZL-N$n"; Tag = "ABC123$n"; Addresses = @("10.10.50.2$n")
            Arc = @{ Id = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name "AZL-N$n"); Why = '' } }
    }
}

# What the old cluster has in the directory, in DNS, in Entra ID and in its record in Azure besides its servers.
function global:Add-HVDownRunning {
    foreach ($name in 'CAU-AZL-OLD', 'AZL-FS') { Add-HVDownAccount -Name $name }
    $global:HVDown.Dns['CAU-AZL-OLD.corp.example'] = @('10.10.50.31')
    # a role that runs on every server: its name leads to all of them
    $global:HVDown.Dns['AZL-FS.corp.example'] = @('10.10.50.23', '10.10.50.21', '10.10.50.22')
    $global:HVDown.Apps = @(@{ Id = 'dddddddd-0000-0000-0000-0000000000a1'; Name = 'AZL-OLD' }
        @{ Id = 'dddddddd-0000-0000-0000-0000000000b2'; Name = 'Other' })
    $rows = @(1..3 | ForEach-Object { @{ name = "AZL-N$_"; arcInstance = (Get-HVDownIdOf -Group $global:HVDownOld -Kind 'machine' -Name "AZL-N$_") } })
    $cluster = Get-HVDownIdOf -Group $global:HVDownOld -Kind 'cluster' -Name 'AZL-OLD'
    Add-HVDownThing -Id "$cluster/arcSettings/default" -With @{ properties = @{ perNodeDetails = $rows } }
}

# The stand-ins: the three scripts, and task 17.1, which only fills $Ctx.Down. Everything that a browser would be opened for is noted.
function global:Install-HVDownRunMocks {
    Mock Get-DownListNames {
        if ($global:HVDown.Says.NamesFail) { throw "$($global:HVDown.Says.NamesFail)" }
        @{ Names = @($global:HVDown.Says.Names); Addresses = @($global:HVDown.Says.Addresses) }
    }
    Mock Get-DownListSelf { if ($global:HVDown.Says.SelfFail) { throw "$($global:HVDown.Says.SelfFail)" }; $global:HVDown.Says.Self }
    Mock Get-DownListServerSelf {
        $one = $global:HVDown.Servers[("$Server" -split '\.')[0]]
        if (-not $one) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        $one
    }
    Mock New-ChapterTwoFlowStep -ParameterFilter { "$($Data.Id)" -eq '17.1' } {
        $step = @{ Id = '17.1'; Name = 'Check'; Action = { param($c, $s) $null = $s; Set-HVDownCtx -Ctx $c }; Check = { New-StepCheck -Ok $true -Good 'read' } }
        New-FlowStep @step
    }
    Mock Show-ReportPages { $global:HVDown.Shown = @($Paths) }
    Mock Start-Sleep { $global:HVDown.Slept += $Seconds }
}

# What task 17.1 leaves for the tasks after it.
function global:Set-HVDownCtx {
    param($Ctx)
    $down = Get-DownRun -Ctx $Ctx
    foreach ($key in @($global:HVDown.Run.Keys)) { $down[$key] = $global:HVDown.Run[$key] }
}

# The whole world of tasks 17.3 and 17.9 in one go.
function global:Initialize-HVDownList {
    param([string]$Kind = '22H2')
    Reset-HV
    Install-HVMocks
    Reset-HVGive
    Install-HVWhoMocks
    Set-HVDownWorld
    Set-HVDownRunning -Kind $Kind
    Add-HVDownRunning
    Install-HVDownMocks
    Install-HVDownLiveMocks
    Install-HVDownRunMocks
}
