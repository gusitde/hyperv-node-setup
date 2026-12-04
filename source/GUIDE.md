# Hyper-V node setup: step by step

Setup-HyperVNode.ps1 (version 1.3.2) turns the Dell server into a Hyper-V host with one VM that is ready for a shared-nothing live migration to the destination cluster. Without -Apply it changes nothing. It takes its settings in one of two ways: it asks you (way 1), or it reads a JSON file (way 2).

## What you need before you start

- iDRAC console access to the Dell server.
- A place for the VMs of at least 100 GB, normally the 7 TB of the PERC. It can be:
  - an existing volume, for example D:
  - free space on a disk, also on the disk of C:
  - an empty PERC virtual disk
  - a Storage Spaces disk, for example a RAID 5 built from single drives (its volume, often E:, is listed)

  The script lists every place it may use and you mark one. Nothing on an existing volume is erased.
- Windows Server 2022 (a plain install with the desktop) on the C: drive. Its own Windows PowerShell 5.1 is all the script needs.
  - The first lines of every run check that the PowerShell modules it uses are there (Storage, NetAdapter, NetTCPIP, NetSecurity, NetConnection, DnsClient, CimCmdlets, ServerManager). A missing one stops the run with a FAIL that names it.
  - The Hyper-V module comes with the Hyper-V role.
- Administrator rights on the server.
- The installation ISO for the guest OS.
- The exact name of the virtual switch used on the destination cluster nodes.
- Which network port(s) carry the switch. The script renames every port Port1, Port2 ... in hardware order and lists them by number, so you only mark the ports.

## The questions, shown

Before you run the script, open [the wizard mock-up](WIZARD-MOCKUP.html) in the same folder. It shows each of the 16 questions as the console asks it, with:

- its default and when it is asked
- how the answer is checked
- its key in the JSON file

Type an answer to see the script's check. A drawing of this server and of the destination cluster lights up what the answer changes. Below the drawing: in which run and step each answer is used, and your answers as the JSON file of way 2. It is a mock-up: it changes nothing on any server.

## Step 1: copy the folder to the server

1. Unzip `HyperV-Node-Setup-<version>.zip` and copy its folder `HyperV-Node-Setup` to the server, for example to `C:\Tools\HyperV-Node-Setup`.
2. Right-click `Setup-HyperVNode.ps1` > Properties > check **Unblock** if Windows shows it.
3. Open PowerShell as Administrator: Start > type PowerShell > right-click > Run as administrator.
4. Change to the folder:

```powershell
cd C:\Tools\HyperV-Node-Setup
```

5. Allow the script to run in this session:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
```

## Step 2: dry run

1. Run the script without `-Apply`:

```powershell
.\Setup-HyperVNode.ps1
```

2. Read the **PORTS** section. It lists every network port with:
   - its number and the new name it gets (Port1, Port2 ... in hardware order)
   - its present name, status, speed, VLAN ID and address

   The iDRAC USB card is not listed and keeps its name.
3. Read the **STORAGE** section (shown while the data volume V: does not exist yet). It lists every place the VMs can go, each with a key. See "Where the VMs go" below.
4. Read the **PLAN** section: it shows the steps that would run, starting with 0 Ports (the renaming). While no place is chosen, step 1 says "ASK 1 Storage".
5. Nothing changes. Nothing is asked. If an earlier run saved its answers next to the script, the dry run shows the plan for those answers.

## Step 3, way 1: answer the questions

1. Run the script with `-Apply`:

```powershell
.\Setup-HyperVNode.ps1 -Apply
```

2. Answer each question (the [wizard mock-up](WIZARD-MOCKUP.html) explains each one).
   - The default is shown in brackets. Press Enter to keep it.
   - Where there is no default, Enter cancels and nothing is changed.
   - A value you give on the command line is not asked.
   - If an earlier run saved its answers, the script offers to use them. Then it asks only what they do not hold, for example the place for the VMs after an update of the script.

| # | Question | Default | When asked |
|---|----------|---------|------------|
| 1 | Drive letter of the data volume: the place you mark gets it. If an NTFS or ReFS volume of 100 GB or more already has this letter, it is used as it is and question 2 is not asked; asked again only for a DVD, network or unusable drive. | V | Until the data volume exists |
| 2 | Mark where the VMs go: one line of the STORAGE list, in a window with check boxes or a check list in the console (press its key, then Enter). A "keep" line keeps its own drive letter; any other place gets the letter of question 1. Nothing is typed. | none | Until the data volume exists |
| 3 | Label of the data volume | HyperV-Data | Only for a new volume (free space or an empty disk) |
| 4 | Subnet for the live-migration traffic, e.g. 10.10.50.0/24 | empty = any network | Always |
| 5 | Live migrations at the same time | 2 | Always |
| 6 | Name of the virtual switch: EXACTLY the switch name on the destination cluster nodes | none | Always |
| 7 | Ports for the switch: mark 1 or 2 ports (two make one teamed switch, SET). A window with check boxes opens on a server with a desktop; without one, a check list in the console (press the port's key, 1 to 9 then a to z, to mark it; Enter takes the marked ports). Nothing is typed: where neither can be shown (a remote session), the run stops and you use a JSON file instead. | none | When the switch must still be created |
| 8 | Name of the VM | VM01 | Always |
| 9 | Virtual processors (asked again if more than this server has) | 4 | When the VM does not exist yet |
| 10 | Memory in GB (asked again if not less than this server has) | 8 | When the VM does not exist yet |
| 11 | System disk of the VM in GB | 127 | When the VM does not exist yet |
| 12 | Guest OS, Windows or Linux (chooses the Secure Boot template) | Windows | When the VM does not exist yet |
| 13 | VLAN ID for the VM network card (0 = no VLAN, untagged) | the VLAN ID of the marked ports (on an existing switch: of the host's card), else 0 | When the VM does not exist yet |
| 14 | Destination version: 8.0 = Windows Server 2016, 9.0 = 2019, 10.0 = 2022, 11.0 = newer Windows 11 and Azure Local builds, 12.0 = 2025 | 10.0 | When the VM does not exist yet |
| 15 | The installation ISO: a file window if the server has a desktop, otherwise the full path | none | When the VM does not exist yet |
| 16 | Restart Windows by itself after Hyper-V is installed? (y/n) | n | Before Hyper-V is installed |

3. Read the PLAN. Type **yes** (in English, in any case: YES, Yes or yes; also on a German Windows) to make the changes; anything else cancels.
4. The answers are saved in `HyperV-Node.answers.json` next to the script. You can use that file later as a JSON file (way 2).

### Where the VMs go

The place you mark gets the drive letter of question 1 (V: by default). Hyper-V's default folders for VMs and virtual disks go to `V:\Hyper-V`, and the ISO is copied to `V:\ISO`.

| Key in the STORAGE list | What it is | What the script does |
|-------------------------|------------|----------------------|
| D: (or Disk1Part3 when it has no letter) | An existing NTFS or ReFS volume | It gets the drive letter of question 1 (D: becomes V:). Nothing on it is erased. |
| keep D: | The same volume, used as it is | It keeps its letter and the VMs go on it: D: becomes the data volume, `D:\Hyper-V`. Nothing on it changes. Every volume with a letter has this line. |
| keep E: (listed as "in use, keeps the letter E:") | An existing volume that something uses by its letter: a share, a service, AD DS or SYSVOL, SQL Server, DHCP, WSUS, IIS, DFS Replication, the search index, a page file, the crash dump, a VM, or this script, its log and TEMP | Only the "keep" line is offered: a new letter would break those. The VMs go on it as it is. |
| Disk0Free | The free space on a GPT disk, also on the disk of C: | A new volume (NTFS, 64 KB clusters) is made there. The other partitions stay as they are. |
| Disk2 | A RAW disk: Windows reads no partitions on it | It is ERASED and becomes a GPT disk with one NTFS volume. Make sure no other system uses it. |

- **Never listed:**
  - C:, and the Windows, boot, system, EFI, reserved, recovery and hidden partitions
  - USB, SD, virtual, iSCSI and Fibre Channel disks (Storage Spaces disks are listed)
  - clustered disks, offline disks (they may belong to another host) and read-only disks
  - places under 100 GB

- **Why is a disk not listed?** Under the list, a line "Not listed: ..." names every disk or partition of 100 GB or more that gives no place, with the reason and what to do (for example an offline disk, with the command that brings it online).
- **Nothing is listed?** Read the "Not listed" lines. If C: fills a GPT virtual disk, shrink C: first (Disk Management: right-click C: > Shrink Volume): the freed space is then listed. On an MBR disk free space is not used: make a second virtual disk in the PERC (iDRAC: Storage > Virtual Disks).
- **A volume that changes letter:** if you mark D: and the letter is V:, the CONFIRM step warns that D: becomes V:. The script has looked for shares, service programs, AD DS, SQL Server, DHCP, WSUS, IIS, DFS Replication, the search index, page file and crash dump settings and VMs on D: (any of them makes D: "in use"), but not for the data of other programs: change their paths to V:. If the ISO of question 15 is on D:, the script reads it from V: afterwards and changes the saved answers with it.
- **The safety check:** the place you mark is saved with its identity (the disk's unique ID and the partition's position), so a later run finds it even when the disk numbers change, and refuses it when it is no longer the same place. If a saved key and the saved identity name different places (for example after the answers file was edited), the place is never guessed: the questions mark it again, and a settings file stops the run. Right before the change, the script checks again that the place is the one of the plan: same disk (unique ID and serial number), same partition, the same free space. If not, it stops before the storage change (the port names of step 0 may already be changed). A key you write yourself in a settings file names the place by its number: read the PLAN and CONFIRM lines, which name the disk with its size and serial number, before you type yes.
- **Little free space:** if the place has less free space than the VM disk plus 20 GB, the plan shows a WARN.

### Network ports and VLANs

- **Port names:** every physical port is renamed Port1, Port2 ... in hardware order (step 0 of the plan), so no name has a space.
  - A port that already has a PortN name keeps it, so the numbers stay the same on every run.
  - The old and new names are kept in `HyperV-Node.port-names.json` next to the script. An old name still works in a JSON file.
  - A port whose new name is held by another adapter keeps its old name, and the plan says so. To free the name: Device Manager > View > Show hidden devices, then uninstall the greyed-out adapter.
- **Which ports:** at most 2 ports carry the switch. Two marked ports always make one teamed switch (Switch Embedded Teaming, SET):
  - Their driver VLANs may differ: the host's card gets the VLAN of the port that carries the host's address, and the driver VLAN of both ports goes to 0 (the switch carries the VLANs).
  - If both ports carry an address, the port with the default gateway gives its address to the host's card on the switch, and the other port's address moves to its own host card, `vEthernet (Port5)` for example, with that port's VLAN: nothing is lost.
  - Two ports of different card models or speeds give a warning in the plan: Microsoft supports a SET team only on identical ports (two ports of the same card are best).
  - Ports in an old Windows NIC team (LBFO) are refused, because a Hyper-V switch cannot use one on Windows Server 2022: remove that team first (from the iDRAC console), give its address back to one port, then run again.
- **A VLAN on the ports:** if the marked ports carry a VLAN ID in their driver (the host's own network), the script moves it when it builds the switch:
  1. The host's virtual card on the switch gets that VLAN ID, and the ports' driver VLAN goes to 0.
  2. The script waits until the host's address is back and the default gateway answers.
  3. If they do not within 120 seconds, the script undoes the switch: it removes it, gives each port its own VLAN back, and puts the saved addresses, gateway and DNS back on their ports. It stops with a sentence that says exactly what came back. Then check that the physical switch ports carry those VLANs tagged.
- **The host's own network:** the host gets a virtual card on the switch only when the marked ports carry its address (a self-assigned 169.254.x.x address does not count).
  - The undo saves and restores the IPv4 settings only: put a static IPv6 setting back by hand if the port had one.
  - Because the switch step moves the server's own network, it is refused over RDP or PowerShell remoting: run it from the iDRAC virtual console or at the server.
- **The VM's VLAN:** question 13 gives the VM's own network card a VLAN ID. Its default is the VLAN of the port that carries the host's address (else the VLAN of the marked ports), because their driver tagged the VMs' traffic too. The destination cluster's switch must carry that VLAN; check 7 shows it.

## Step 3, way 2: fill in a JSON file

1. Run the dry run first (Step 2) and note the key of the place for the VMs in the STORAGE list, e.g. `D:` or `Disk0Free`.
2. Copy `HyperV-Node.example.json` to `HyperV-Node.json`.
3. Fill in the values:
   - Every backslash in a path is written twice. An empty value takes the default.
   - `DataTarget` is the key from the STORAGE list. Left empty, the script takes the one empty PERC virtual disk by itself, or the disk given by `DiskNumber`. For a "keep" line (a volume used as it is), leave `DataTarget` empty and set `DriveLetter` to its letter instead. The saved answers also hold `DataTargetId`, the identity of the marked place: leave it out of a file you write yourself.
   - `NetAdapterName` takes 1 or 2 port numbers from the PORTS list, e.g. `[1, 2]`.
   - `VMVlanId` left empty takes the VLAN of the marked ports; 0 means no VLAN.
   - Save the file as UTF-8 (Notepad: Save as > Encoding UTF-8).

```json
{
  "DataTarget": "D:",
  "DriveLetter": "V",
  "VolumeLabel": "HyperV-Data",
  "MigrationNetwork": "",
  "MaxMigrations": 2,
  "SwitchName": "ClusterSwitch",
  "NetAdapterName": [1, 2],
  "VMName": "VM01",
  "CpuCount": 4,
  "MemoryGB": 8,
  "DiskGB": 127,
  "GuestOS": "Windows",
  "VMVlanId": "",
  "TargetVersion": "10.0",
  "IsoPath": "C:\\ISO\\WS2022.iso",
  "RestartIfNeeded": false
}
```

4. Run the script with the file:

```powershell
.\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json
```

5. A value given on the command line wins over the file.
6. If IsoPath is on the volume that gets the new letter, change IsoPath in your file to the new letter before the run after the restart (the PLAN warns about it). The same for the settings file itself.
7. SwitchName, NetAdapterName (port numbers) and IsoPath have no default. If one of them is missing, or no place for the VMs is chosen, the script stops before it changes anything, also before Hyper-V is installed.

## Step 4: restart and run again

1. After the Hyper-V role is installed, the script ends with exit code 10. If you answered y to question 16, it restarts Windows by itself (the CONFIRM step says so before you type yes).
2. Restart Windows.
3. Run the same command again.
4. The script offers to use the saved answers from `HyperV-Node.answers.json`. With way 2 the same command uses your settings file again.

## Step 5: install the OS in the VM

1. Start the VM:

```powershell
Start-VM -Name VM01
```

2. Connect to it:

```powershell
vmconnect.exe localhost VM01
```

3. Install the operating system from the ISO.

## Step 6: prepare the move

If you used a settings file (way 2), add `-ConfigFile .\HyperV-Node.json` to both commands below: they then use your file, not saved answers.

1. Remove the ISO from the VM. If the VM is shut down, its disk also becomes the first boot device (while it runs, the empty DVD drive is simply skipped). The script shows what it will change and asks you to type yes:

```powershell
.\Setup-HyperVNode.ps1 -PrepareMove -Apply
```

2. Run the 12 readiness checks:

```powershell
.\Setup-HyperVNode.ps1 -CheckReady
```

3. Read the results. Each of the 12 checks shows one of three results:

| Result | Meaning |
|--------|---------|
| PASS | The check is met. |
| WARN | Not ideal, but it does not block the move. The WARN on check 10 (constrained delegation not set yet) is expected for now. |
| FAIL | It blocks the move. The line says what to do. |

The 12 checks:

1. configuration version
2. processor compatibility
3. all files on the data volume
4. no ISO attached
5. no checkpoints
6. no pass-through devices
7. switch name
8. live migration on
9. transport SMB
10. sign-in
11. migration network
12. firewall

## Optional parameters

| Parameter | What it does |
|-----------|--------------|
| -DataTarget D: | The place for the VMs, by its key in the STORAGE list (D:, Disk0Free, Disk2, Disk1Part3). |
| -DestinationHost node01.domain.local | With -CheckReady: also tests that this destination node answers on TCP 6600 and 445, and checks the delegation for that node. |
| -MinDiskTB 5 | Smallest empty PERC disk (in TB) that way 2 takes by itself when DataTarget is empty. A safety limit, never asked. |
| -DiskNumber 3 | Uses this empty disk for the data volume (see the DISKS table). |

## Later: the move

1. Constrained delegation on this host and on the destination is not done by the script. Set it later.
2. From this host, move the VM:

```powershell
Move-VM -Name VM01 -DestinationHost <node>.<domain> -IncludeStorage `
        -DestinationStoragePath 'C:\ClusterStorage\<volume>\VM01'
```

3. On the destination cluster, add the VM to the cluster:

```powershell
Add-ClusterVirtualMachineRole -VMName VM01
```

## Exit codes

| Code | Meaning |
|------|---------|
| 0 | Done (setup finished, or dry run OK); with -CheckReady: no FAIL |
| 1 | Cannot go on (see the FAIL line) |
| 2 | Cancelled |
| 3 | A change failed: read the FAIL line and fix its cause first, then run the same command again (finished steps are skipped) |
| 10 | Restart, then run again |

## If something goes wrong

- A FAIL line in the plan: read it and fix the cause, then run again.
- Exit code 3: read the FAIL line and fix its cause first, then run the same command again.
- The network drops when the switch is created: use the iDRAC console, not RDP on that card.
- The log file `HyperV-Node_<time>.log` is written next to the script, or to the TEMP folder when that is not writable.

## Undo

1. Remove the VM. Its files stay on V:\Hyper-V\VM01 until you delete them:

```powershell
Stop-VM -Name VM01 -TurnOff
Remove-VM -Name VM01 -Force
```

2. Remove the virtual switch. Run this from the iDRAC virtual console: the network on its ports drops, and the host's address may go with it. First note the VLAN of the host's card, then remove the switch:

```powershell
Get-VMNetworkAdapterVlan -ManagementOS
Remove-VMSwitch -Name '<SwitchName>' -Force
```

3. If the script had set a port's driver VLAN to 0, put each VLAN back on its own port: the log line "The driver VLAN is 0 now on Port6 (was 125), Port5 (was 50)" names every port and its old VLAN (both ports of a team). Use the keyword that `Get-NetAdapterAdvancedProperty -Name Port1` shows for VLAN ID (VlanID, VLanID or *VlanID), once per port:

```powershell
Set-NetAdapterAdvancedProperty -Name Port1 -RegistryKeyword VlanID -RegistryValue <VLAN>
```

4. Check the host's addresses with `ipconfig`. If one is gone (a second address of a team was on its own host card), set it again on its port.
5. Remove the two firewall rules of the script:

```powershell
Remove-NetFirewallRule -Name HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445
```

6. Uninstall the Hyper-V role (Windows restarts):

```powershell
Uninstall-WindowsFeature -Name Hyper-V -Restart
```

7. The data volume is never deleted by the script.
   - If the script gave an existing volume a new letter (D: became V:), give it its old letter back in Disk Management, or run `Set-Partition -DriveLetter V -NewDriveLetter D`.
   - If it made a new volume in free space or on a RAW disk, delete that volume in Disk Management to free the space.
8. The ports keep their names Port1, Port2 ... `HyperV-Node.port-names.json` lists their old names. To give a port its old name back:

```powershell
Rename-NetAdapter -Name Port1 -NewName '<old name>'
```

9. Files left on the server, to delete by hand if you do not need them:
   - the ISO copy in V:\ISO, only if the log says "Copying the ISO ... to V:\ISO\...": an ISO that was already there (for example in D:\ISO before D: became V:) was used in place and is your original
   - next to the script: `HyperV-Node.answers.json` (the saved answers), `HyperV-Node.port-names.json` (the port names) and the logs `HyperV-Node_<time>.log`

   The host settings for live migration go away with the Hyper-V role.
