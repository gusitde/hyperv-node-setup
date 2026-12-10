# The settings table: one row per setting, with its default, its question and why it is asked.

# The settings, one row each: the wizard asks them in this order, the JSON file holds the same
# keys, and both check a value with Test-SettingValue. Why is shown under the question.
# A row with FileOnly is never asked and is no parameter of the launcher: it is a time the wizard
# waits, set in the settings file (or in the saved answers) by whoever needs another one.
$script:Settings = @(
    @{ Key = 'DiskNumber'; Type = 'int'; Min = -1; Max = 999; Default = -1; Required = $true
        Ask = 'Disk for the data volume (a USE number of the DISKS table)' }
    @{ Key = 'DiskUniqueId'; Type = 'text'; Default = ''; Required = $false
        Ask = 'UniqueId of the chosen disk (written by the questions, not asked)' }
    @{ Key = 'DataTargetId'; Type = 'text'; Default = ''; Required = $false
        Ask = 'Identity of the marked place (written by the questions, not asked)' }
    @{ Key = 'DataTarget'; Type = 'target'; Default = ''; Required = $false
        Ask = 'Where the VMs go (a key of the STORAGE list: D:, Disk0Free, Disk2 ...)' }
    @{ Key = 'DriveLetter'; Type = 'letter'; Default = 'V'; Required = $true
        Ask = 'Drive letter of the data volume'
        Why = 'The place you mark next gets this letter, and Hyper-V keeps its VMs there. C: is never used.' }
    @{ Key = 'VolumeLabel'; Type = 'label'; Default = 'HyperV-Data'; Required = $true
        Ask = 'Label of the data volume'
        Why = 'The name the new volume shows in Windows.' }
    @{ Key = 'MigrationNetwork'; Type = 'cidr'; Default = ''; Required = $false
        Ask = 'Subnet for the live-migration traffic, e.g. 10.10.50.0/24 (Enter = any network)'
        Why = 'With a subnet, a move uses only the network cards in it. With Enter, Hyper-V takes any network that reaches the other host. ' +
            'A move sends the memory and the disks of a VM as they are (not encrypted, unless SMB encryption is on): ' +
            'name a network kept for it where you can.' }
    @{ Key = 'MaxMigrations'; Type = 'int'; Min = 1; Max = 16; Default = 2; Required = $true
        Ask = 'Live migrations at the same time'
        Why = 'How many VMs this host sends or receives at once. 2 is what Windows uses by itself.' }
    @{ Key = 'SwitchName'; Type = 'switchname'; Default = ''; Required = $true
        Ask = 'Name of the virtual switch'
        Why = 'EXACTLY the switch name on the cluster nodes (Get-VMSwitch on a node shows it): a moved VM is connected again by that name.' }
    @{ Key = 'NetAdapterName'; Type = 'adapters'; Default = @(); Required = $true
        Ask = 'Ports for the switch, by number from the list (e.g. 1 or 1,2)' }
    @{ Key = 'VMName'; Type = 'vmname'; Default = 'VM01'; Required = $true
        Ask = 'Name of the test VM'
        Why = 'One small VM is built here to try a move with. It is not one of the workloads.' }
    @{ Key = 'CpuCount'; Type = 'int'; Min = 1; Max = 240; Default = 4; Required = $true
        Ask = 'Virtual processors of the test VM'
        Why = 'Not more than this host has logical processors.' }
    @{ Key = 'MemoryGB'; Type = 'int'; Min = 1; Max = 4096; Default = 8; Required = $true
        Ask = 'Memory of the test VM in GB'
        Why = 'Fixed memory, taken from this host while the VM runs.' }
    @{ Key = 'DiskGB'; Type = 'int'; Min = 20; Max = 65536; Default = 127; Required = $true
        Ask = 'System disk of the test VM in GB'
        Why = 'A dynamic disk: on the data volume it takes only the room that is written.' }
    @{ Key = 'GuestOS'; Type = 'choice'; Choices = @('Windows', 'Linux'); Default = 'Windows'; Required = $true
        Ask = 'Guest OS of the test VM: Windows or Linux'
        Why = 'It chooses the Secure Boot template; nothing is installed by this answer.' }
    @{ Key = 'VMVlanId'; Type = 'int'; Min = 0; Max = 4094; Default = 0; Required = $true
        Ask = 'VLAN ID for the network card of the test VM (0 = no VLAN, untagged)'
        Why = 'The VLAN the VM talks in. A value in brackets is the VLAN that the marked ports carried.' }
    @{ Key = 'TargetVersion'; Type = 'choice'; Choices = @('8.0', '9.0', '10.0', '11.0', '12.0'); Default = '10.0'; Required = $true
        Ask = 'Configuration version of the test VM: 9.0 = Windows Server 2019, 10.0 = 2022, 12.0 = 2025'
        Why = 'The oldest system the VM must still be able to move to: a VM moves to the same or a newer version, never to an older one.' }
    @{ Key = 'IsoPath'; Type = 'iso'; Default = ''; Required = $true
        Ask = 'Full path of the installation ISO (e.g. D:\ISO\WS2022.iso or \\server\share\WS2022.iso)'
        Why = 'The test VM starts from it to install its operating system.' }
    @{ Key = 'RestartIfNeeded'; Type = 'bool'; Default = $false; Required = $true
        Ask = 'Restart Windows by itself after the Hyper-V role is installed? (y/n)'
        Why = 'The role needs one restart. With n you restart the server yourself; then phase 1 is chosen again.' }
    @{ Key = 'VMInstallOS'; FileOnly = $true; Type = 'bool'; Default = $true; Required = $true
        Ask = 'Install the operating system into the test VM by itself, from the ISO? (y/n)'
        Why = 'With y the wizard puts Windows from the ISO onto the disk of the VM, starts the VM and gives it its address: nothing is typed ' +
            'inside the VM. With n the VM is built with the ISO in its DVD drive, and you install it yourself.' }
    @{ Key = 'VMImageName'; FileOnly = $true; Type = 'text'; Default = ''; Required = $false
        Ask = 'Edition of the ISO that the test VM gets (its name as the ISO lists it; the questions show the list)' }
    @{ Key = 'VMComputerName'; FileOnly = $true; Type = 'computer'; Default = ''; Required = $false
        Ask = 'Computer name of the test VM inside Windows (Enter = the name of the VM)'
        Why = 'At most 15 letters, digits or hyphens. It is the name the VM shows on the network.' }
    @{ Key = 'VMAddress'; FileOnly = $true; Type = 'address'; Default = 'dhcp'; Required = $true
        Ask = 'Address of the test VM: dhcp, or a fixed IPv4 address with its prefix (10.10.30.50/24)'
        Why = 'With dhcp the network behind the switch gives the address. A fixed address is set inside the VM once it runs; it must be free.' }
    @{ Key = 'VMGateway'; FileOnly = $true; Type = 'iplist'; Max = 1; Default = ''; Required = $false
        Ask = 'Default gateway of the test VM, for a fixed address (Enter = none)' }
    @{ Key = 'VMDns'; FileOnly = $true; Type = 'iplist'; Max = 4; Default = ''; Required = $false
        Ask = 'DNS servers of the test VM, for a fixed address, with commas (Enter = none)' }
    @{ Key = 'VMAdminUser'; FileOnly = $true; Type = 'text'; Default = 'Administrator'; Required = $false
        Ask = 'Name of the built-in administrator in the image of the ISO (not asked; another language names it otherwise)' }
    @{ Key = 'GuestWaitMinutes'; FileOnly = $true; Type = 'int'; Min = 1; Max = 240; Default = 30; Required = $false
        Ask = 'Minutes to wait for the test VM to finish its first start, and for its address (not asked)' }
    @{ Key = 'CopyVerify'; FileOnly = $true; Type = 'choice'; Choices = @('hash', 'size'); Default = 'hash'; Required = $false
        Ask = 'How a copied VM file is compared in phase 5: hash (the copy is read back, safe, takes the copy time once more) or size (not asked)' }
    @{ Key = 'GuestStopMinutes'; FileOnly = $true; Type = 'int'; Min = 1; Max = 240; Default = 10; Required = $false
        Ask = 'Minutes a VM may take to shut down, and to answer again after its start, in a move by copy (not asked)' }
    @{ Key = 'PollSeconds'; FileOnly = $true; Type = 'int'; Min = 1; Max = 300; Default = 5; Required = $false
        Ask = 'Seconds between two readings while the wizard waits for something to finish (not asked)' }
    @{ Key = 'SettleSeconds'; FileOnly = $true; Type = 'int'; Min = 0; Max = 600; Default = 15; Required = $false
        Ask = 'Seconds Windows may take to show a change it was just asked for: a DVD drive lets go of its ISO, a mounted ISO gets its letter (not asked)' }
    @{ Key = 'IdracTimeoutSeconds'; FileOnly = $true; Type = 'int'; Min = 5; Max = 600; Default = 30; Required = $false
        Ask = 'Seconds to wait for one answer of the iDRAC (Tools, RAID drives; not asked)' }
    @{ Key = 'RaidJobMinutes'; FileOnly = $true; Type = 'int'; Min = 1; Max = 720; Default = 20; Required = $false
        Ask = 'Minutes to wait for a RAID job of the iDRAC, and for Windows to show its result (not asked)' }
    @{ Key = 'EventLogs'; FileOnly = $true; Type = 'names'; Max = 40; Required = $false
        Default = @('System', 'Application', 'Microsoft-Windows-Hyper-V-VMMS-Admin', 'Microsoft-Windows-Hyper-V-VMMS-Operational',
            'Microsoft-Windows-Hyper-V-Worker-Admin', 'Microsoft-Windows-Hyper-V-Hypervisor-Admin', 'Microsoft-Windows-Hyper-V-VmSwitch-Operational',
            'Microsoft-Windows-FailoverClustering/Operational', 'Microsoft-Windows-FailoverClustering-Client/Diagnostic',
            'Microsoft-Windows-SMBClient/Security', 'Microsoft-Windows-SMBClient/Connectivity', 'Microsoft-Windows-SMBServer/Security',
            'Microsoft-Windows-WinRM/Operational', 'Microsoft-Windows-Kerberos/Operational', 'Microsoft-Windows-Dism-Api/Operational',
            'Microsoft-Windows-CodeIntegrity/Operational')
        Ask = 'The Windows event logs whose events of the run go into the detail log and the events file (not asked)' }
    @{ Key = 'EventMaxPerRead'; FileOnly = $true; Type = 'int'; Min = 10; Max = 100000; Default = 2000; Required = $false
        Ask = 'The most events read from one Windows event log in one read, for the detail log (not asked)' }
    @{ Key = 'ClusterName'; Type = 'cluster'; Default = ''; Required = $false
        Ask = 'Azure Local cluster to link this host with: its name, or the name of one of its nodes (Enter = none)'
        Why = 'The name as Failover Cluster Manager shows it. The cluster is asked for its nodes; this answer changes nothing.' }
)
# What a run can be given besides the settings: a phase for a run without the first page, the
# read-only checks, the settings file, the safety limit for a disk picked by itself, a node to test.
$script:Defaults = [ordered]@{ Phase = 0; CheckReady = $false; ConfigFile = ''; MinDiskTB = 5; DestinationHost = '' }
foreach ($s in $script:Settings) { $script:Defaults[$s.Key] = $s.Default }
$script:ModeKeys = @('Phase', 'CheckReady', 'ConfigFile', 'MinDiskTB', 'DestinationHost')
