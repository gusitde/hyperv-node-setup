# The three scripts of task 17.3 that run on a server of the old cluster (AzureLocalCluster/Down/ListRead.ps1; S-DOWN-55). They run here in the
# test world, with stand-ins that have the shape of the real commands. No test asks a real server. Fictional names only. ASCII only.

BeforeAll {
    . (Join-Path $PSScriptRoot 'Helpers/Load.ps1')
    $script:C2Root = Join-Path $global:HVRoot 'AzureLocalCluster'
    foreach ($part in @((Import-PowerShellDataFile -LiteralPath (Join-Path $script:C2Root 'Parts.psd1')).Parts)) { . (Join-Path $script:C2Root $part) }
    # A thing as the commands for clusters give it: its text is its name.
    function script:New-DlThing {
        param([string]$Name, [hashtable]$With = @{})
        $thing = [pscustomobject](@{ Name = $Name } + $With)
        return ($thing | Add-Member -MemberType ScriptMethod -Name ToString -Value { "$($this.Name)" } -Force -PassThru)
    }
    # A resource of the cluster, with all of its settings: also those that nobody may read here.
    function script:New-DlResource {
        param([string]$Name, [string]$Type, [string]$Group, [hashtable]$Settings)
        return (New-DlThing -Name $Name -With @{ ResourceType = (New-DlThing $Type); OwnerGroup = (New-DlThing $Group); Settings = $Settings })
    }
    # The keys of a table that a script gave back, in the order of the alphabet.
    function script:Get-DlKeys { param($Table) return (@($Table.Keys | Sort-Object) -join ' ') }
}
AfterAll { Restore-HVEnvironment }

Describe 'What the old cluster says of itself' {
    BeforeEach {
        Reset-HV
        Install-HVMocks
        $script:DlSecret = 'Example-Secret-Text'
        Mock Get-ChapterTwoFromNode { $script:DlNode = $Node; & $Script }
        # the command gives every setting when no name is said: a secret of the role is among them then
        function Get-ClusterParameter { [CmdletBinding()] param([Parameter(ValueFromPipeline)]$InputObject, [string]$Name)
            process {
                if (-not $Name) { throw 'test guard: every setting of a resource was asked for' }
                if ($InputObject.Settings.ContainsKey($Name)) { [pscustomobject]@{ Name = $Name; Value = $InputObject.Settings[$Name] } }
                else { Write-Error "The parameter $Name does not exist." }
            } }
    }

    # Given a cluster with its own name, a role with an address, a role that runs on every server and a VM, all with settings that hold a secret; When
    # the names are read on a server of it; Then each name comes with its account, its name in DNS and its role, and each address with its role
    # or its server, also for a server that is down; So that no name is forgotten and no secret leaves the server; As measured by the answer.
    It 'S-DOWN-55: the names and the addresses are read, and no other setting of a role' {
        function Get-ClusterResource { [CmdletBinding()] param()
            New-DlResource 'Cluster Name' 'Network Name' 'Cluster Group' @{ Name = 'AZL-OLD'; DnsName = 'AZL-OLD'; DnsSuffix = 'corp.example'
                ResourceData = $script:DlSecret }
            New-DlResource 'Cluster IP Address' 'IP Address' 'Cluster Group' @{ Address = '10.10.50.30'; Network = $script:DlSecret }
            New-DlResource 'Files' 'Distributed Network Name' 'Files' @{ DnsName = 'AZL-FS'; ResourceData = $script:DlSecret }
            New-DlResource 'APP-VM-03' 'Virtual Machine' 'APP-VM-03' @{ VmID = '1' } }
        function Get-ClusterNetworkInterface { [CmdletBinding()] param()
            [pscustomobject]@{ Node = (New-DlThing 'AZL-N1'); State = 'Unreachable'; Address = '10.10.50.21'; IPv4Addresses = @('10.10.50.21', '10.10.50.41') }
            [pscustomobject]@{ Node = (New-DlThing 'AZL-N2'); State = 'Up'; Address = ''; IPv4Addresses = $null } }
        $said = Get-DownListNames -Node 'AZL-N2.corp.example'
        $script:DlNode | Should -Be 'AZL-N2.corp.example'
        @($said.Names | ForEach-Object { "$($_.Name)|$($_.Dns)|$($_.Suffix)|$($_.Role)|$($_.Resource)" }) |
            Should -Be @('AZL-OLD|AZL-OLD|corp.example|Cluster Group|Cluster Name', '|AZL-FS||Files|Files')
        @($said.Addresses | ForEach-Object { "$($_.Node)|$($_.Role)|$($_.Address)" }) |
            Should -Be @('|Cluster Group|10.10.50.30', 'AZL-N1||10.10.50.21', 'AZL-N1||10.10.50.41')
        "$(Get-DlKeys $said) / $(Get-DlKeys $said.Names[0]) / $(Get-DlKeys $said.Addresses[0])" |
            Should -Be 'Addresses Names / Dns Name Resource Role Suffix / Address Node Role'
        ConvertTo-Json -InputObject $said -Depth 6 | Should -Not -Match $script:DlSecret
    }

    # Given the old cluster with a cloud witness, with a witness on a file share, and with none, registered with Azure, not registered, and with a
    # command that fails; When a server of it is asked who the cluster is; Then its id, the name of its witness and the exact id of its record
    # in Azure come back, or the reason; So that the list names the right things; As measured by the answer, without the key of the witness.
    It 'S-DOWN-55: the id of the cluster, its witness and its record in Azure are read' {
        $witness = { param($type, $settings) New-DlResource $type $type 'Cluster Group' $settings }
        $script:DlWitness = & $witness 'Cloud Witness' @{ AccountName = 'azloldwitness'; PrimaryAccountKey = $script:DlSecret }
        $script:DlAzure = { [pscustomobject]@{ ClusterStatus = 'Clustered'; RegistrationStatus = 'Registered'; AzureResourceUri = $global:HVDownOldId } }
        $script:DlData = [pscustomobject]@{ ClusterInstanceID = '{cccccccc-0000-0000-0000-00000000001d}' }
        $global:HVDownOldId = '/subscriptions/1/resourceGroups/rg-azl-old/providers/Microsoft.AzureStackHCI/clusters/AZL-OLD'
        Mock Get-ItemProperty -ParameterFilter { "$LiteralPath" -eq 'HKLM:\Cluster' } { $script:DlData }
        $script:DlCluster = [pscustomobject]@{ Name = 'AZL-OLD'; Domain = 'corp.example'; Id = 'dddddddd-0000-0000-0000-00000000002d' }
        function Get-Cluster { [CmdletBinding()] param() $script:DlCluster }
        function Get-ClusterQuorum { [CmdletBinding()] param() [pscustomobject]@{ Cluster = 'AZL-OLD'; QuorumResource = $script:DlWitness } }
        function Get-AzureStackHCI { [CmdletBinding()] param() & $script:DlAzure }
        $text = { param($said) $w = $said.Witness; $a = $said.Azure; "$($said.Id)|$($said.Domain)|$($w.Kind)|$($w.Name)|$($a.Status)|$($a.Id)|$($a.Why)" }
        $said = Get-DownListSelf -Node 'AZL-N2.corp.example'
        & $text $said | Should -Be "{cccccccc-0000-0000-0000-00000000001d}|corp.example|Cloud Witness|azloldwitness|Registered|$global:HVDownOldId|"
        "$(Get-DlKeys $said) / $(Get-DlKeys $said.Witness) / $(Get-DlKeys $said.Azure)" | Should -Be 'Azure Domain Id Witness / Kind Name / Id Status Why'
        ConvertTo-Json -InputObject $said -Depth 6 | Should -Not -Match $script:DlSecret
        $script:DlWitness = & $witness 'File Share Witness' @{ SharePath = '\\FS-01\witness'; UserName = $script:DlSecret }
        $script:DlAzure = { [pscustomobject]@{ RegistrationStatus = 'NotYet'; AzureResourceUri = $null } }
        $script:DlData = $null
        & $text (Get-DownListSelf -Node 'AZL-N2') | Should -Be 'dddddddd-0000-0000-0000-00000000002d|corp.example|File Share Witness|\\FS-01\witness|NotYet||'
        $script:DlWitness = $null
        $script:DlAzure = { throw 'The system is not ready.' }
        & $text (Get-DownListSelf -Node 'AZL-N2') | Should -Be 'dddddddd-0000-0000-0000-00000000002d|corp.example|||||The system is not ready'
        $script:DlAzure = { $null }
        (Get-DownListSelf -Node 'AZL-N2').Azure.Why | Should -Be 'the command Get-AzureStackHCI gave no answer'
        Mock Get-Command -ParameterFilter { "$Name" -eq 'Get-AzureStackHCI' } { $null }
        & $text (Get-DownListSelf -Node 'AZL-N2') | Should -Be 'dddddddd-0000-0000-0000-00000000002d|corp.example|||||'
        Remove-Variable -Name HVDownOldId -Scope Global
    }

    # Given a server whose agent is connected to Azure, one whose agent is not, one without an agent, and one whose agent gives no answer; When the
    # server is asked who it is; Then its service tag, its own addresses and the exact id of its machine come back, or the reason; So that the
    # right machine record is found, and not one that only bears the name; As measured by the answer.
    It 'S-DOWN-55: the service tag, the addresses and the machine in Azure of a server are read' {
        $script:DlAgent = '{ "status": "Connected", "subscriptionId": "1", "resourceGroup": "rg-azl-old", "resourceName": "AZL-N2", "tenantId": "9" }'
        function azcmagent { if ("$args" -ne 'show -j') { throw "test guard: azcmagent $args" }; $script:DlAgent }
        Mock Get-CimInstance { [pscustomobject]@{ SerialNumber = ' ABC1232 ' } }
        Mock Get-NetIPAddress { foreach ($one in '127.0.0.1', '10.10.50.22', '169.254.1.9') { [pscustomobject]@{ IPAddress = $one } } }
        $text = { param($said) "$($said.Name)|$($said.Tag)|$($said.Addresses -join ',')|$($said.Arc.Id)|$($said.Arc.Why)" }
        $said = Get-DownListServerSelf -Server 'AZL-N2.corp.example'
        $id = '/subscriptions/1/resourceGroups/rg-azl-old/providers/Microsoft.HybridCompute/machines/AZL-N2'
        & $text $said | Should -Be "$env:COMPUTERNAME|ABC1232|10.10.50.22|$id|"
        "$(Get-DlKeys $said) / $(Get-DlKeys $said.Arc)" | Should -Be 'Addresses Arc Name Tag / Id Why'
        $script:DlAgent = '{ "status": "Disconnected", "subscriptionId": "", "resourceGroup": "", "resourceName": "" }'
        & $text (Get-DownListServerSelf -Server 'AZL-N2') | Should -Be "$env:COMPUTERNAME|ABC1232|10.10.50.22||"
        $script:DlAgent = $null
        (Get-DownListServerSelf -Server 'AZL-N2').Arc.Why | Should -Be 'its agent of Azure Arc gave no answer'
        $script:DlAgent = 'error: the agent service is not running'
        (Get-DownListServerSelf -Server 'AZL-N2').Arc.Why | Should -Not -BeNullOrEmpty
        Mock Get-Command -ParameterFilter { "$Name" -eq 'azcmagent' } { $null }
        & $text (Get-DownListServerSelf -Server 'AZL-N2') | Should -Be "$env:COMPUTERNAME|ABC1232|10.10.50.22||"
    }
}
