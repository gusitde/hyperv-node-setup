# What the wizard needs on this server, one row each (read by Prereq/Read.ps1): PowerShell itself, every
# PowerShell module the code calls, the Windows features behind them, and the programs the code runs.
#   Probe    one command of the module: Get-Command looks for it, and that loads the module
#   Need     which phase or step needs it, in words
#   Phases   the phases that do not start while it is not usable (none: no phase stops for it)
#   When     the setting that must be on for the phases to need it (none: always)
#   Feature  the Windows feature that brings it (none: it comes with Windows Server)
#   By       the step of the wizard that installs it: such a thing never stops a phase
#   Folder   for a program: Windows when it is in the Windows folder (none: System32)
#   IfMissing for a program: what to do when it is missing, when that is not the rule of Get-PrereqDo
$script:PrereqModules = @(
    @{ Name = 'Storage'; Probe = 'Get-Disk'; Need = 'entry 0, phase 1 (the place for the VMs, 1.2; the system of the test VM, 1.9)'; Phases = @(1) }
    @{ Name = 'NetAdapter'; Probe = 'Get-NetAdapter'; Need = 'phase 1 (the ports, 1.1; the switch, 1.6), the readiness list'; Phases = @(1) }
    @{ Name = 'NetTCPIP'; Probe = 'Get-NetIPAddress'; Need = 'phase 1 (the switch, 1.6), the readiness list'; Phases = @(1) }
    @{ Name = 'DnsClient'; Probe = 'Get-DnsClientServerAddress'; Need = 'phase 1 (the switch, 1.6)'; Phases = @(1) }
    @{ Name = 'NetSecurity'; Probe = 'Get-NetFirewallRule'; Need = 'phase 1 (the firewall, 1.3), the readiness list'; Phases = @(1) }
    @{ Name = 'NetConnection'; Probe = 'Get-NetConnectionProfile'; Need = 'the readiness list (the network profiles)'; Phases = @() }
    @{ Name = 'CimCmdlets'; Probe = 'Get-CimInstance'; Need = 'every phase'; Phases = @(1, 2, 3, 4, 5, 6) }
    @{ Name = 'ServerManager'; Probe = 'Get-WindowsFeature'; Need = 'phase 1 (the Hyper-V role, 1.4), phase 5 (the cluster commands, C.1)'; Phases = @(1, 5) }
    @{ Name = 'Dism'; Probe = 'Get-WindowsImage'; Need = 'phase 1 (the system of the test VM, 1.9)'; Phases = @(1); When = 'VMInstallOS' }
    @{ Name = 'Hyper-V'; Probe = 'Get-VMHost'; Need = 'phase 1 from step 1.5, phases 3, 5 and 6, the entries of the test VM'; Phases = @()
        Feature = 'Hyper-V-PowerShell'; By = 'step 1.4' }
    @{ Name = 'FailoverClusters'; Probe = 'Get-ClusterGroup'; Need = 'phase 5 (the cluster role of a VM)'; Phases = @()
        Feature = 'RSAT-Clustering-PowerShell'; By = 'step C.1 of phase 5' }
)

# The Windows features the wizard installs itself, read with one Get-WindowsFeature in a run.
$script:PrereqFeatures = @(
    @{ Name = 'Hyper-V'; Need = 'phase 1 from step 1.5, phases 3, 5 and 6 (the role: the hypervisor and its service)'; By = 'step 1.4' }
    @{ Name = 'Hyper-V-PowerShell'; Need = 'the module Hyper-V'; By = 'step 1.4' }
    @{ Name = 'RSAT-Clustering-PowerShell'; Need = 'the module FailoverClusters'; By = 'step C.1 of phase 5' }
)

# The kinds of rows that the OK line at the start of a phase counts (Get-PrereqCheckedText), in its order.
# PowerShell itself is not counted: without it the wizard does not start at all.
$script:PrereqCountKinds = @('module', 'feature', 'program')

# The programs of Windows the code runs, in the folder System32 or the Windows folder.
$script:PrereqPrograms = @(
    @{ Name = 'bcdboot.exe'; Need = 'phase 1 (the boot files of the test VM, 1.9; the copy in the image is the other way)'; Phases = @() }
    @{ Name = 'klist.exe'; Need = 'phase 2 (the tickets, 2.5)'; Phases = @(2) }
    @{ Name = 'explorer.exe'; Need = 'phases 4 and 6 (to open the page they write; without it the page is only named)'; Phases = @()
        Folder = 'Windows'; IfMissing = 'A server without a desktop (Server Core) has none: open the page on a computer with a browser.' }
)
