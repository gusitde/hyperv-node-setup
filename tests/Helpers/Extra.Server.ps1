# The stand-in for step 13 of chapter 2: the parameters file with the servers of the plan, and the servers that a
# remote session reaches. No test reaches a real server: the one function that runs something on another server is
# replaced, and the two reads answer from the list below. Fictional names only. ASCII only.

# The parameters file as tasks 7.2 and 9.2 leave it, with $Servers servers: AZN-01, AZN-02 ... with the service
# tags ABC1231, ABC1232 ...
function global:Set-HVPlanFile {
    param([int]$Servers = 2)
    Set-HVGiveFile
    $cluster = [ordered]@{ name = 'AZL-NEW'; serversAtStart = 1; serversInTheEnd = $Servers; domain = 'corp.example'; unit = 'AZL-NEW'
        unitPath = 'OU=AZL-NEW,OU=Servers,DC=corp,DC=example'; deploymentAccount = 'azl-new-deploy'; vault = 'azl-new-kv'; witness = 'azlnewwitness'
        installImage = ''; timeZone = 'W. Europe Standard Time' }
    $list = @(1..$Servers | ForEach-Object {
            [ordered]@{ order = $_; name = "AZN-0$_"; serviceTag = "ABC123$_"; idrac = "10.10.60.1$_"; address = "10.10.50.1$_" }
        })
    $network = [ordered]@{ gateway = '10.10.50.1'; prefixLength = 24; dnsServers = @('10.10.50.2', '10.10.50.3'); servicesFirst = '10.10.50.60'
        servicesLast = '10.10.50.65' }
    Save-ChapterTwoParameters -Sections ([ordered]@{ cluster = $cluster; servers = $list; network = $network })
}

# The servers that a session reaches, by the name they have today: OLD-N1 is the server with the tag ABC1231,
# OLD-N2 the one with ABC1232. Each is a server with good hardware, no running cluster service and no VM, until a
# test changes it.
function global:Set-HVServers {
    $global:HVServers = @{}
    foreach ($n in 1, 2) { $global:HVServers["OLD-N$n"] = New-HVServer -Number $n }
    $global:HVServerReads = [System.Collections.Generic.List[string]]::new()
}

# One server of the list: who it is, and its hardware.
function global:New-HVServer {
    param([int]$Number)
    $ports = @(@{ Name = 'NIC1'; Description = 'Example 25Gb Adapter'; Status = 'Up'; Speed = '25 Gbps' },
        @{ Name = 'NIC2'; Description = 'Example 25Gb Adapter #2'; Status = 'Up'; Speed = '25 Gbps' },
        @{ Name = 'SLOT 1 Port 1'; Description = 'Example Gigabit Adapter'; Status = 'Up'; Speed = '1 Gbps' },
        @{ Name = 'SLOT 1 Port 2'; Description = 'Example Gigabit Adapter #2'; Status = 'Disconnected'; Speed = '0 bps' })
    $facts = @{ Name = "OLD-N$Number"; Domain = 'corp.example'; Maker = 'Example Inc.'; Model = 'Server R1'; Tag = "ABC123$Number"
        Windows = 'Windows Server 2025 Datacenter'; Build = '10.0.26100'; Cluster = 'Stopped'; Node = ''; VMs = 0 }
    $hardware = @{ SecureBoot = 'on'; TpmPresent = $true; TpmReady = $true; TpmSpec = '2.0'; Hypervisor = $true; VirtualizationInFirmware = $false
        MemoryGB = 256; Processors = 2; Processor = 'Example CPU 2.30GHz'; Ports = $ports }
    return @{ Facts = $facts; Hardware = $hardware }
}

# The mocks: a server of the list answers with what the list holds; any other name cannot be reached. The function
# that would run a script on a real server throws: no test may get there.
function global:Install-HVServerMocks {
    Install-HVGuardMocks
    Mock Invoke-ChapterTwoOnServer { throw "test guard: a test tried to reach the server $Server" }
    Mock Get-ChapterTwoServerFacts {
        $global:HVServerReads.Add("facts $Server")
        if (-not $global:HVServers.ContainsKey($Server)) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        return $global:HVServers[$Server].Facts
    }
    Mock Get-ChapterTwoServerHardware {
        $global:HVServerReads.Add("hardware $Server")
        if (-not $global:HVServers.ContainsKey($Server)) { throw "Connecting to remote server $Server failed: WinRM cannot complete the operation." }
        return $global:HVServers[$Server].Hardware
    }
}
