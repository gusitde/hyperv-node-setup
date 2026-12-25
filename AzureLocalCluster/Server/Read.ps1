# What step 13 reads on a server that becomes a node of the new cluster, from the loaner, through a remote session
# with the account that runs the wizard. The session is made with Kerberos: the server is reached by its name, and
# no password is asked or sent. Every script here only reads. A read that fails throws: nothing is taken as read.

# Runs a script on a server and gives back what it returns. It is the one place of chapter 2 that runs something on
# another server. $Seconds: how long a server that does not answer is waited for (0: as long as Windows does by itself).
function Invoke-ChapterTwoOnServer {
    param([string]$Server, [scriptblock]$Script, [object[]]$Arguments = @(), [int]$Seconds = 0)
    $more = @{}
    if ($Seconds -gt 0) {
        $wait = $Seconds * 1000
        $more.SessionOption = New-PSSessionOption -OpenTimeout $wait -OperationTimeout $wait -CancelTimeout $wait -MaxConnectionRetryCount 1
    }
    return (Invoke-Command -ComputerName $Server -Authentication Kerberos -ScriptBlock $Script -ArgumentList $Arguments -ErrorAction Stop @more)
}

# Who the server is: its name, its domain, its maker and model, its service tag (the serial number its BIOS names),
# the Windows that runs, whether the cluster service runs, what state the server has as a node of its cluster (Up,
# Paused; '' when it is no node of a running cluster), whether it carries the database of a cluster (every node does,
# also when its cluster service has stopped), and how many VMs it has.
function Get-ChapterTwoServerFacts {
    param([string]$Server)
    $read = {
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $os = Get-CimInstance -ClassName Win32_OperatingSystem -ErrorAction Stop
        $cluster = Get-Service -Name ClusSvc -ErrorAction SilentlyContinue
        # A server without Hyper-V has no such list: that is no VM. Any other failure of the read is one. A VM is an
        # entry whose name is a GUID: the entry of the server itself has its computer name, and a caption is in the
        # language of Windows.
        $vms = 0
        $guid = '\A[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}\z'
        $list = @{ Namespace = 'root\virtualization\v2'; ClassName = 'Msvm_ComputerSystem' }
        try { $vms = @(Get-CimInstance @list -ErrorAction Stop | Where-Object { "$($_.Name)" -match $guid }).Count }
        catch { if ("$($_.Exception.NativeErrorCode)" -ne 'InvalidNamespace') { throw } }
        $tag = "$((Get-CimInstance -ClassName Win32_BIOS -ErrorAction Stop).SerialNumber)".Trim()
        $state = 'none'
        if ($cluster) { $state = "$($cluster.Status)" }
        $node = ''
        if ($state -eq 'Running') { try { $node = "$((Get-ClusterNode -Name $env:COMPUTERNAME -ErrorAction Stop).State)" } catch { $node = '' } }
        $database = [bool](Get-Item -LiteralPath (Join-Path $env:windir 'Cluster\CLUSDB') -Force -ErrorAction SilentlyContinue)
        @{ Name = "$($cs.Name)"; Domain = "$($cs.Domain)"; Maker = "$($cs.Manufacturer)"; Model = "$($cs.Model)"; Tag = $tag
            Windows = "$($os.Caption)"; Build = "$($os.Version)"; Cluster = $state; Node = $node; Database = $database; VMs = $vms }
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $read)
}

# What a node needs of its hardware, as the server itself reports it: the firmware (UEFI with Secure Boot on or
# off, or no UEFI), the TPM, virtualization, memory, processors, and the physical network ports.
function Get-ChapterTwoServerHardware {
    param([string]$Server)
    $read = {
        $secure = 'no UEFI'
        try { $secure = @('off', 'on')[[int][bool](Confirm-SecureBootUEFI -ErrorAction Stop)] } catch { $secure = 'no UEFI' }
        $tpm = Get-Tpm -ErrorAction SilentlyContinue
        $spec = "$((Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftTpm' -ClassName Win32_Tpm -ErrorAction SilentlyContinue).SpecVersion)"
        $cs = Get-CimInstance -ClassName Win32_ComputerSystem -ErrorAction Stop
        $cpu = @(Get-CimInstance -ClassName Win32_Processor -ErrorAction Stop)
        $ports = @()
        foreach ($port in @(Get-NetAdapter -Physical -ErrorAction Stop | Sort-Object Name)) {
            $ports += @{ Name = "$($port.Name)"; Description = "$($port.InterfaceDescription)"; Status = "$($port.Status)"; Speed = "$($port.LinkSpeed)" }
        }
        @{ SecureBoot = $secure; TpmPresent = [bool]$tpm.TpmPresent; TpmReady = [bool]$tpm.TpmReady; TpmSpec = (($spec -split ',')[0]).Trim()
            Hypervisor = [bool]$cs.HypervisorPresent; VirtualizationInFirmware = [bool]$cpu[0].VirtualizationFirmwareEnabled
            MemoryGB = [int][math]::Round($cs.TotalPhysicalMemory / 1GB); Processors = $cpu.Count; Processor = "$($cpu[0].Name)".Trim(); Ports = $ports }
    }
    return (Invoke-ChapterTwoOnServer -Server $Server -Script $read)
}
