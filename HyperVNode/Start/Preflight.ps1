# Before anything else: administrator, Windows Server, the PowerShell modules.

# The modules (with the missing commands) this computer lacks; empty when all are there.
function Get-MissingModules {
    param([System.Collections.IDictionary]$Required)
    $missing = @()
    foreach ($m in $Required.Keys) {
        $gone = @($Required[$m] | Where-Object { -not (Get-Command -Name $_ -ErrorAction SilentlyContinue) })
        if ($gone.Count -gt 0) { $missing += "$m ($($gone -join ', '))" }
    }
    return $missing
}

# What this server is to a failover cluster. Returns @{ State; Name; Why }. State:
#   none    no cluster service, or a disabled one (Windows disables it on a server in no cluster)
#   node    the cluster answered with its name (Name)
#   silent  the cluster service is there and not disabled, but no cluster answers: a node whose
#           service is stopped (maintenance, a crash), or a server that left its cluster without
#           being cleared
#   unread  the services of this server could not be read (Why): nothing is assumed then
function Get-LocalClusterState {
    $out = @{ State = 'none'; Name = ''; Why = '' }
    try { $services = @(Get-CimInstance -ClassName Win32_Service -Filter "Name='ClusSvc'" -ErrorAction Stop) }
    catch { $out.State = 'unread'; $out.Why = ("$($_.Exception.Message)" -split "`r?`n")[0]; return $out }
    $service = @($services | Where-Object { "$($_.Name)" -eq 'ClusSvc' }) | Select-Object -First 1
    if (-not $service -or "$($service.StartMode)" -eq 'Disabled') { return $out }
    $out.State = 'silent'
    try { $out.Name = "$(@(Get-CimInstance -Namespace 'root\MSCluster' -ClassName 'MSCluster_Cluster' -ErrorAction Stop)[0].Name)" }
    catch { $out.Name = '' }
    if ($out.Name) { $out.State = 'node' }
    return $out
}

# Says so and returns $true when this server is, or may be, a node of a failover cluster: phase 1
# and "Prepare the test VM for a move" do not run on it (they change the server; the entries that
# only read are not stopped). The wizard never changes a cluster node, so in doubt it does nothing.
function Test-ThisIsClusterNode {
    $cluster = Get-LocalClusterState
    if ($cluster.State -eq 'none') { return $false }
    $rule = 'The wizard never changes a cluster node'
    $said = "This server is a node of the failover cluster $($cluster.Name). $($rule): start it on the server that becomes the Hyper-V node."
    if ($cluster.State -eq 'silent') {
        $said = "This server has the cluster service of a failover cluster node, and no cluster answers on it (the service is stopped, " +
            "or the server left its cluster without being cleared). $rule. If this server is in no cluster any more, clear its old " +
            'cluster setup first (Clear-ClusterNode -Force), then start the wizard again.'
    }
    if ($cluster.State -eq 'unread') {
        $said = "It could not be read whether this server is a node of a failover cluster ($($cluster.Why)). $rule, " +
            'so nothing is done here until that can be read.'
    }
    Write-Line 'FAIL' $said
    return $true
}

# Says whether the PowerShell modules the script needs are on this computer.
# Returns $true when one is missing: the run cannot go on.
function Test-PreflightModulesMissing {
    $lacking = @(Get-MissingModules -Required $script:RequiredCommands)
    if ($lacking.Count -gt 0) {
        Write-Line 'FAIL' ('PowerShell modules missing on this computer: ' + ($lacking -join '; ') + '.')
        Write-Line 'INFO' ('They come with Windows Server. Run the script in Windows PowerShell 5.1 ' +
            '(Start > Windows PowerShell > Run as administrator), on Windows Server 2022 or 2025, ' +
            'not on a client Windows; ServerManager exists only on Windows Server.')
        return $true
    }
    Write-Line 'OK' ('PowerShell modules present: ' + (@($script:RequiredCommands.Keys) -join ', ') + " (PowerShell $($PSVersionTable.PSVersion))")
    return $false
}

# Without a running hypervisor: says what in the processor keeps Hyper-V from running.
# Returns $true when something does: the run cannot go on.
function Test-PreflightProcessorUnfit {
    $unfit = $false
    $cpu = @(Get-CimInstance -ClassName Win32_Processor)[0]
    if ($cpu -and $cpu.VirtualizationFirmwareEnabled -eq $false) {
        Write-Line 'FAIL' 'Virtualization is off in the BIOS. F2 System Setup > System BIOS > Processor Settings > Virtualization Technology: Enabled.'
        $unfit = $true
    }
    if ($cpu -and $cpu.SecondLevelAddressTranslationExtensions -eq $false) {
        Write-Line 'FAIL' 'The processor has no SLAT (EPT/RVI): Hyper-V cannot run on it.'
        $unfit = $true
    }
    return $unfit
}

# Says so and returns $true when the wizard was started in PowerShell 7: it is made for Windows
# PowerShell 5.1, and the Windows modules it uses behave differently in PowerShell 7 (some arrive
# there as copies of their objects). Nothing of it was ever run there, so it does not start there.
function Test-PreflightWrongEdition {
    if ((Get-PowerShellEdition) -ne 'Core') { return $false }
    Write-Line 'FAIL' ("This is PowerShell $($PSVersionTable.PSVersion) (pwsh). The wizard is made for Windows PowerShell 5.1: " +
        'start "Windows PowerShell" as administrator (powershell.exe) and run it there. Nothing was changed.')
    return $true
}

# Returns $true when the run cannot go on.
function Get-Preflight {
    $fail = $false
    Write-Section 'SERVER'
    if (-not (Test-IsAdmin)) { Write-Line 'FAIL' 'Run PowerShell as Administrator.'; return $true }
    if (Test-PreflightWrongEdition) { return $true }
    if (Test-PreflightModulesMissing) { return $true }
    Write-OpenFolderWarning
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    $bios = Get-CimInstance -ClassName Win32_BIOS -ErrorAction SilentlyContinue
    Write-Line 'INFO' ('{0} {1}   Service Tag: {2}   Host: {3}' -f $cs.Manufacturer, $cs.Model, $bios.SerialNumber, $env:COMPUTERNAME)
    Write-Line 'INFO' ('{0} (build {1})' -f $os.Caption, $os.BuildNumber)
    foreach ($c in @(Get-CimInstance -ClassName Win32_SCSIController -ErrorAction SilentlyContinue)) { Write-Line 'INFO' "Storage controller: $($c.Name)" }
    if ("$($cs.Manufacturer)" -notmatch 'Dell') { Write-Line 'WARN' 'This is not a Dell server. The script works the same way.' }
    if ([int]$os.ProductType -eq 1) {
        Write-Line 'FAIL' 'This is not Windows Server (it is a client Windows). The script needs Windows Server; 2022 or 2025 for a version 10.0 VM.'
        $fail = $true
    }
    elseif ("$($os.BuildNumber)" -match '\A\d+\z' -and [int]$os.BuildNumber -lt 20348) {
        Write-Line 'WARN' ("This Windows Server (build $($os.BuildNumber)) is older than Windows Server 2022. The wizard is made for " +
            '2022 and 2025, and nothing of it was tested on an older one: read every dry run with care.')
    }
    if ($cs.PartOfDomain) { Write-Line 'OK' "Member of the domain $($cs.Domain)" }
    else { Write-Line 'WARN' 'Not in a domain. Kerberos live migration needs both hosts in Active Directory: join the domain before the move.' }
    if (-not $cs.HypervisorPresent -and (Test-PreflightProcessorUnfit)) { $fail = $true }
    return $fail
}
