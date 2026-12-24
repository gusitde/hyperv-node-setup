#Requires -Version 5.1

<#
.SYNOPSIS
    A wizard that turns a Dell server into a Hyper-V node with one test VM, links it with an
    Azure Local cluster, scans both sides and writes a sizing report: do the VMs of the cluster
    fit on this node? Step 5 then moves the VMs, one at a time, each only after your yes.

.DESCRIPTION
    Run it on the server itself, in Windows PowerShell 5.1 as Administrator, from the unzipped folder (the folder HyperVNode must be next to this file):

        .\Setup-HyperVNode.ps1

    Keep the folder on the server's own disk, where only administrators write, for example
    under C:\Program Files: what the wizard saves next to itself is trusted at the next run.
    The start says so when the folder is on a file share or on a drive that is not fixed (a
    mapped drive, a USB stick), or when accounts other than the administrators group, the
    system and the account that runs the wizard may add files to it. Step 1, step 2, step 5, the RAID page, "Prepare
    the test VM" and the steps of chapter 2 that change something do not start from such a folder. The wizard does not
    start in PowerShell 7 (pwsh), and not when a file of the folder HyperVNode is missing or a script was added to it.

    THE FIRST PAGE lists what the wizard does, in three groups. You type a letter or a number.
    A chapter has steps, and a step has tasks: task 1.3 is the third task of step 1. Helpers:
      R  Day 0: validate this server and this account before anything else (it only reads)
      D  Storage: make a RAID drive for the VMs (before step 1, only where it is needed)
      T  Check the test VM: is it ready to move?
      P  Prepare the test VM for a move (the ISO leaves it)
      F  Fix issues: helpers for what the report found on the VMs (each is explained and asked)
      S  Settings: show them, or have the questions asked again
      L  Logs: collect them in one zip for support (it only reads, and writes one zip file)
      U  Update: put a newer version of the wizard into this folder (what you have done stays)
      I  Import: bring what an earlier install saved into this folder (its folder is not changed)
      C  Catch up: read a cluster that was built without this wizard, and show what is left
      X  Exit
    Chapter 1 - The loaner (the steps 1 to 6):
      1  Step 1 - Set up this node      2  Step 2 - Link with the cluster   3  Step 3 - Scan both sides
      4  Step 4 - Create the report     5  Step 5 - Move VMs                6  Step 6 - Migration report
    Chapter 2 - The new cluster (when the folder AzureLocalCluster is in the kit): the steps 7 to 18.
    The page shows how the last run of each step ended, and offers the next step to do (Enter
    never offers step 5: you type its number, and that of step 6). A step can be chosen again at any time:
    it reads the server first and does only what is still to do.

    NOTHING IS CHANGED WITHOUT SHOWING YOU FIRST AND ASKING. A step that changes something
    shows a dry run first. Then it goes through its tasks one by one: each task says what it
    does, why, and the command behind it, and asks yes or no (the typed word yes before a disk
    is erased). After the change the task reads the result back: it is done when the server
    shows it. A results table ends the step: OK, DONE (it was so already), FAIL, SKIP, STOP
    or LEFT (not reached).

    STEP 1 - SET UP THIS NODE (changes this server only; it does not run on a server that
    is itself a node of a failover cluster)
      1.1 Ports         every physical network port is renamed Port1, Port2 ... in hardware
                        order, so the names have no spaces and the switch ports are chosen by
                        number. The iDRAC USB card and other USB cards keep their names.
      1.2 Storage       the place for the VMs gets the drive letter (V: by default). While V:
                        does not exist, the STORAGE list shows the places, each with a key:
                          D: or Disk1Part3  an existing NTFS or ReFS volume: it gets the new
                                            letter; nothing on it is erased
                          keep D:           the same volume used as it is, under its own
                                            letter (the only line for a volume in use)
                          Disk0Free         the free space on a GPT disk, also on the disk of
                                            C:: a new volume (NTFS, 64 KB clusters) is made
                                            there; the other partitions stay as they are
                          Disk2             a RAW disk: ERASED, then GPT with one NTFS volume
                        The place is marked in a window or a console list, never typed. Never
                        listed: C:, the Windows, boot, system, EFI and recovery partitions,
                        USB, SD, virtual, iSCSI and Fibre Channel disks, clustered, offline
                        and read-only disks, and places under 100 GB; a "Not listed" line says
                        why for each big disk. Right before the change the wizard checks again
                        that the place is the one that was shown.
      1.3 Firewall      two inbound rules of its own (TCP 6600 live migration, TCP 445 SMB).
      1.4 Hyper-V role  installs the role with its tools. Windows must restart: the step
                        ends with exit code 10; after the restart choose step 1 again.
      1.5 Host settings Hyper-V's folders on the data volume, live migration on, Kerberos
                        sign-in, SMB transport, the migration network.
      1.6 Switch        an external virtual switch. Its name MUST be the name of the switch
                        on the cluster nodes. One or two marked ports; two always make one
                        team (SET). The host's VLAN moves from the port's driver to the host's
                        card on the switch. The network on those ports drops for some seconds:
                        run the wizard from the iDRAC virtual console, not over RDP. When the
                        host's network does not come back, the switch is removed again.
      1.7 ISO           the installation ISO is copied to V:\ISO (a copy that is there is kept
                        only when it is the same file and only administrators can change it;
                        an ISO given at its place gets the same checks). A copy that fails is
                        removed again, and the error says so.
      1.8 Test VM       a Generation 2 VM at the configuration version of the destination,
                        with processor compatibility on, Secure Boot, its disk on V:, the ISO
                        in its DVD drive. No virtual TPM (its keys would have to move too).
      1.9 System        Windows goes from the ISO onto the VM's disk and starts; dhcp or a fixed address.
      1.10 Verify       the readiness list of the test VM and of this host.

    STEP 2 - LINK WITH THE CLUSTER (changes Active Directory and refreshes this host's
    Kerberos tickets, never a cluster node; the cluster must be in the Active Directory
    domain of this server)
    What the link means: after it, whoever controls this host can act on every node as any
    domain user that is not marked sensitive, an administrator too, and the other way round.
    The cluster is asked itself, over a connection that demands Kerberos, and must be the
    cluster that was named; its own list of nodes is the list of the link. Each node must
    say itself that it belongs to it. A node that cannot be asked, or that the cluster does
    not show as Up and that says no, is left out: nothing is written for it, the step ends
    with exit code 1, and the others are written. Read every account name before you say
    yes. A link that would reach a domain controller or a protected account is refused, and
    nothing is written.
      2.1 Find the cluster   by its name or the name of one node; the cluster names its nodes.
      2.2 Check the nodes    state, TCP 6600 and 445, live-migration settings.
      2.3 Account of this host, 2.4 one task per node account: constrained delegation for
          the file service (cifs) and the Microsoft Virtual System Migration Service, both
          ways, with "use any authentication protocol". Each account is its own task: the
          names that are added are shown, the change is asked, and the account is read back
          from the domain controller it was written to. Nothing is removed from an account.
          What was written is kept in HyperV-Node.delegation-record.json, for an exact undo.
          It needs a domain account that may set delegation (Domain Admins may). When Active
          Directory refuses, the commands for a domain administrator are saved in
          HyperV-Node.delegation-commands.txt, with only the changes that are still open.
          Its top names the time, the cluster and the nodes of that run, and it holds for
          that run only: the next run of step 2 that checks the cluster renames it to a
          file that ends in .old. Never run that one.
      2.5 Tickets            this host's Kerberos tickets are refreshed.
      2.6 Verify             every account and every node is read again.

    STEP 3 - SCAN BOTH SIDES (reads; the one task that writes test files is asked)
      3.1 This host, 3.2 The cluster (every node that is up: hardware, VMs with their
      processors, memory and disks, storage health), 3.3 The path between the two sides.
      3.4 Transfer test, only if you say yes: a 1 GB test file is written to this host's
          data volume and to the temp folder of one node, read back and deleted. A test
          that does not work fails this task only: the scan is saved all the same.
      3.5 Save: HyperV-Node.scan.json and HyperV-Node.vms.csv (opens in Excel).

    STEP 4 - CREATE THE REPORT (reads the saved scan, touches no server)
      4.1 Sizing, 4.2 Move time, 4.3 Checks, 4.4 Report page: HyperV-Node.report.html, one
      page with tabs that needs no internet: how many VMs fit comfortably, processors,
      memory and disk, an estimate of the move time, the path, and what stops a VM or needs
      a task first. It can be made again at any time from the saved scan.

    STEP 5 - MOVE VMS (moves VMs between the cluster and this server, running or shut down)
    Microsoft does not support live migration between Windows Server and Azure Local, in either
    direction. A running VM is moved only after your yes to that, asked once in each run. The VMs
    are marked in a list; each is checked, explained and asked on its own. A cluster role is taken
    away (Remove-ClusterGroup) or made again (Add-ClusterVirtualMachineRole) only after your yes,
    with the command shown. Nothing else on the cluster is changed. A VM of Azure Local itself is
    never moved; where Azure Local's cloud layer runs, each VM is confirmed as not made in Azure.
      Prove the path   a rehearsal: a small test VM is made in the cluster and moved to this server.
      Move VMs         from the cluster to this server, and from this server to the cluster. With a
                       new cluster noted (step 15, helper C) it asks first which one is meant.
      Finish what was left   puts a VM back under the cluster's care after a run that ended early.
    The cluster commands come with the Windows feature RSAT-Clustering-PowerShell: step 5 offers to
    install it (no cluster service, no restart). The moves are recorded in HyperV-Node.moves.json:
    keep it, and its .bak, with the script. A record that another computer wrote is copied to
    HyperV-Node.moves.<computer>.json before this server writes its own.

    STORAGE (helper D), before step 1 and only where it is needed. RAID drives, for a Dell server with
    a RAID controller, before step 1: the wizard signs in to the iDRAC of this server (the password
    is typed, not shown, not saved), shows its disks and RAID drives, and deletes a RAID drive or
    makes one from free disks only after the typed word yes. A new drive is left empty for step 1.

    THE SETTINGS COME FROM ONE OF TWO PLACES (a value given on the command line wins over both)
      1 Questions: step 1 asks what it needs, with the reason under each question and the
        default in [brackets] (Enter keeps it); step 2 asks for the cluster. The answers are
        saved next to the script in HyperV-Node.answers.json and used again in the next run.
      2 A JSON file: -ConfigFile <file>. Start from HyperV-Node.example.json. No setting is
        asked; every change is still asked. A required setting that is missing stops the step.

    A RUN WITHOUT THE FIRST PAGE, for a scheduled task or another script (-Phase is the older name of -Step). Start PowerShell
    with -NonInteractive for such a run (powershell.exe -NonInteractive -File ...): the wizard
    then never asks, also when the task runs in the session of a signed-in user.
      -Step 3, -Step 4     scan, and make the report. Unattended they only read: the
                           transfer test is left out when nobody can answer.
      -Step 1, -Step 2     in a session that cannot ask they show their dry run only. Changes
                           are made at the console, where each one is asked.
      -Step 5              in a session that cannot ask it reads and reports and moves nothing:
                           exit code 0, or 1 when something was left half done or a gate stops it.
      -Step 6              writes the migration report of what step 5 moved. It only reads.
      -CheckReady          the readiness list: exit code 0 without a FAIL, else 1.

    NOT done by this wizard: joining this server to the domain. What a step changes outside this
    server (Active Directory, a VM and its cluster role, in chapter 2 also a server of a cluster,
    the rights of an account, and Azure) is explained and asked first, every time.

    A log of every run is written next to the script, or to the TEMP folder when that is not
    writable (HyperV-Node_<time>.log). Its last line names the exit code.
    Exit codes: 0 done, 1 cannot go on, not complete, or nobody could answer a question
    (see the FAIL, WARN or STOP line: step 2 gives 1 also for a node that was left out), 2 stopped
    by you, 3 a task failed, 10 Windows must restart, then choose step 1 again. A run with
    the first page ends with the code of the last thing that was done in it.

.PARAMETER Phase
    Run one step of chapter 1 (1 to 6) without the first page, then end. Its other name is -Step.
.PARAMETER CheckReady
    Only print the readiness checks of the test VM and of this host. Changes nothing.
.PARAMETER ConfigFile
    A JSON file with the settings (see HyperV-Node.example.json). No setting is asked.
.PARAMETER DataTarget
    Where the VMs go: a key of the STORAGE list that step 1 prints. D: = the existing volume D:
    (it gets the drive letter DriveLetter, nothing on it is erased), Disk0Free = the free space
    on disk 0 (a new volume there), Disk2 = the RAW disk 2 (erased), Disk1Part3 = a volume
    without a letter. For a "keep D:" line, leave DataTarget empty and set DriveLetter to D.
    The questions have the place marked in a list instead.
.PARAMETER DiskNumber
    Older way to name an empty disk for the data volume (DataTarget Disk<N> does the same).
.PARAMETER DriveLetter
    Drive letter of the data volume. Default V.
.PARAMETER VolumeLabel
    Label of a data volume that is made new. Default HyperV-Data.
.PARAMETER MinDiskTB
    Smallest disk (in TB, 1 TB = 10^12 bytes) that may be picked as the data volume by itself.
    Default 5. A safety limit: never asked, command line only.
.PARAMETER SwitchName
    Name of the external virtual switch. Must equal the switch name on the cluster nodes.
.PARAMETER NetAdapterName
    Port(s) for the switch: numbers from the PORTS list (1, 2 ...) or port names (Port1 ...).
.PARAMETER MigrationNetwork
    Subnet that carries the live migration, e.g. 10.10.50.0/24. Empty: any network.
.PARAMETER MaxMigrations
    Live migrations at the same time. Default 2.
.PARAMETER VMName
    Name of the test VM. Default VM01.
.PARAMETER CpuCount
    Virtual processors of the test VM. Default 4.
.PARAMETER MemoryGB
    Memory of the test VM in GB (static). Default 8.
.PARAMETER DiskGB
    Size of the test VM's system disk in GB (dynamic VHDX). Default 127.
.PARAMETER GuestOS
    Windows (default) or Linux: chooses the Secure Boot template.
.PARAMETER VMVlanId
    VLAN ID of the test VM's network card. Default: the VLAN ID set in the chosen ports'
    drivers (or of the host's card on an existing switch); 0 = no VLAN (untagged).
.PARAMETER TargetVersion
    Configuration version of the test VM: 8.0, 9.0, 10.0, 11.0 or 12.0. Default 10.0 (a
    Windows Server 2022 destination). 8.0 = Windows Server 2016, 9.0 = Windows Server 2019,
    10.0 = Windows Server 2022, 12.0 = Windows Server 2025; 11.0 is a version of Azure Local
    and of Windows 11 builds. A host with Windows Server 2022 makes and runs VMs up to 10.0,
    a host with Windows Server 2025 all of them.
.PARAMETER IsoPath
    The installation ISO.
.PARAMETER RestartIfNeeded
    Restart Windows by itself after the Hyper-V role is installed.
.PARAMETER ClusterName
    The Azure Local cluster (or other failover cluster) for the steps 2, 3 and 5: its network
    name, as Failover Cluster Manager shows it, or the name of one of its nodes.
.PARAMETER DestinationHost
    With the readiness checks: also test that this node answers on TCP 6600 and 445.
.EXAMPLE
    .\Setup-HyperVNode.ps1
    The wizard: the first page, then the step you choose.
.EXAMPLE
    .\Setup-HyperVNode.ps1 -ConfigFile .\HyperV-Node.json
    The wizard with the settings from a JSON file: no setting is asked, every change is.
.EXAMPLE
    .\Setup-HyperVNode.ps1 -Step 3
    Scans this host and the cluster of the settings again, without the first page (-Step 4: the report).
.EXAMPLE
    .\Setup-HyperVNode.ps1 -CheckReady
    Prints the readiness list of the test VM and of this host.
#>
[CmdletBinding(DefaultParameterSetName = 'Wizard')]
param(
    [Parameter(ParameterSetName = 'Phase', Mandatory = $true)]
    [Alias('Step')]
    [ValidateRange(1, 6)]
    [int]$Phase,
    [Parameter(ParameterSetName = 'Check', Mandatory = $true)]
    [switch]$CheckReady,
    [string]$ConfigFile,
    [int]$DiskNumber,
    [string]$DataTarget,
    [string]$DriveLetter,
    [string]$VolumeLabel,
    [ValidateRange(1, 1000)]
    [int]$MinDiskTB,
    [string]$SwitchName,
    [string[]]$NetAdapterName,
    [string]$MigrationNetwork,
    [int]$MaxMigrations,
    [string]$VMName,
    [int]$CpuCount,
    [int]$MemoryGB,
    [int]$DiskGB,
    [string]$GuestOS,
    [int]$VMVlanId,
    [string]$TargetVersion,
    [string]$IsoPath,
    [switch]$RestartIfNeeded,
    [string]$ClusterName,
    [string]$DestinationHost
)

# This file only starts the run. The work is in the module next to it: the folder HyperVNode, one small file per
# subject (see HyperVNode\HyperVNode.psm1). The values of the settings are checked there, against the one settings
# table, for the command line and a settings file alike: so the parameters above carry a type and no limits of
# their own (MinDiskTB is no setting of the table: its limit is here).
$modulePath = Join-Path (Join-Path $PSScriptRoot 'HyperVNode') 'HyperVNode.psd1'
if (-not (Test-Path -LiteralPath $modulePath -PathType Leaf)) {
    Write-Host "The folder 'HyperVNode' is not next to this script. Copy the whole unzipped folder to the server, not this file alone." -ForegroundColor Red
    exit 3
}
try { Import-Module -Name $modulePath -Force -DisableNameChecking -ErrorAction Stop }
catch { Write-Host "FAILED: the module HyperVNode could not be loaded: $($_.Exception.Message)" -ForegroundColor Red; exit 3 }
exit (Start-HyperVNode -Bound $PSBoundParameters -ScriptRoot $PSScriptRoot)
