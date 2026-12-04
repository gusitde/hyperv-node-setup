# Hyper-V node setup: step by step

Setup-HyperVNode.ps1 turns the Dell server into a Hyper-V host with one VM that is ready for a shared-nothing live migration to the destination cluster. Without -Apply it changes nothing. It takes its settings in one of two ways: it asks you (way 1), or it reads a JSON file (way 2).

## What you need before you start

- iDRAC console access to the Dell server.
- One PERC virtual disk created in the PERC, empty, at least 5 TB.
- Windows Server 2022 (a plain install with the desktop) on the C: drive. Its own Windows PowerShell 5.1 is all the script needs: the first lines of every run check that the PowerShell modules it uses are there (Storage, NetAdapter, NetTCPIP, NetSecurity, NetConnection, CimCmdlets, ServerManager) and stop with a FAIL that names a missing one. The Hyper-V module comes with the Hyper-V role.
- Administrator rights on the server.
- The installation ISO for the guest OS.
- The exact name of the virtual switch used on the destination cluster nodes.
- Which network port(s) carry the switch. The script renames every port Port1, Port2 ... in hardware order and lists them by number, so you only pick the numbers.

## The questions, shown

Before you run the script, open [the wizard mock-up](WIZARD-MOCKUP.html) in the same folder. It shows each of the 16 questions as the console asks it, with its default, when it is asked, how the answer is checked and its key in the JSON file. Type an answer to see the script's check; a drawing of this server and of the destination cluster lights up what the answer changes. Below the drawing: in which run and step each answer is used, and your answers as the JSON file of way 2. It is a mock-up: it changes nothing on any server.

## Step 1: copy the folder to the server

1. Copy the `HYPERV-NODE-SCRIPT` folder to the server, for example to `C:\Tools\HYPERV-NODE-SCRIPT`.
2. Right-click `Setup-HyperVNode.ps1` > Properties > check **Unblock** if Windows shows it.
3. Open PowerShell as Administrator: Start > type PowerShell > right-click > Run as administrator.
4. Change to the folder:

```powershell
cd C:\Tools\HYPERV-NODE-SCRIPT
```

5. Allow the script to run in this session:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
```

## Step 2: dry run

1. Run the script without `-Apply`:

```powershell
.\Setup-HyperVNode.ps1
```

2. Read the **PORTS** section: every network port with its number, the new name it gets (Port1, Port2 ... in hardware order), its present name, status, speed, VLAN ID and address. The iDRAC USB card is not listed and keeps its name.
3. Read the **DISKS** section. USE = the empty PERC virtual disk the script takes by itself. CHOOSE = an empty disk on another bus, used only if you choose its number. SKIP = never used; the Reason column says why (C:, boot, offline, holds partitions, too small).
4. Read the **PLAN** section: it shows the steps that would run, starting with 0 Ports (the renaming).
5. Nothing changes. Nothing is asked.

## Step 3, way 1: answer the questions

1. Run the script with `-Apply`:

```powershell
.\Setup-HyperVNode.ps1 -Apply
```

2. Answer each question (the [wizard mock-up](WIZARD-MOCKUP.html) explains each one). The default is shown in brackets. Press Enter to keep it. Where there is no default, Enter cancels and nothing is changed. A value you give on the command line is not asked.

| # | Question | Default | When asked |
|---|----------|---------|------------|
| 1 | Drive letter of the data volume (asked again if the letter is taken) | V | Until the data volume exists |
| 2 | Label of the data volume | HyperV-Data | Until the data volume exists |
| 3 | Disk for the data volume (a USE or CHOOSE number of the DISKS table) | none | Only when the disk is not clear: several PERC disks qualify, or none does but a disk on another bus could be used |
| 4 | Subnet for the live-migration traffic, e.g. 10.10.50.0/24 | empty = any network | Always |
| 5 | Live migrations at the same time | 2 | Always |
| 6 | Name of the virtual switch: EXACTLY the switch name on the destination cluster nodes | none | Always |
| 7 | Ports for the switch: mark 1 or 2 ports (two make a teamed switch). A window with check boxes opens on a server with a desktop; without one, a check list in the console (press the port's key, 1 to 9 then a to z, to mark it; Enter takes the marked ports). Nothing is typed: where neither can be shown (a remote session), the run stops and you use a JSON file instead. | none | When the switch must still be created |
| 8 | Name of the VM | VM01 | Always |
| 9 | Virtual processors | 4 | When the VM does not exist yet |
| 10 | Memory in GB | 8 | When the VM does not exist yet |
| 11 | System disk of the VM in GB | 127 | When the VM does not exist yet |
| 12 | Guest OS, Windows or Linux (chooses the Secure Boot template) | Windows | When the VM does not exist yet |
| 13 | VLAN ID for the VM network card (0 = no VLAN, untagged) | the VLAN ID of the marked ports, else 0 | When the VM does not exist yet |
| 14 | Destination version: 9.0 = Windows Server 2019, 10.0 = 2022, 12.0 = 2025 | 10.0 | When the VM does not exist yet |
| 15 | The installation ISO: a file window if the server has a desktop, otherwise the full path | none | When the VM does not exist yet |
| 16 | Restart Windows by itself after Hyper-V is installed? (y/n) | n | Before Hyper-V is installed |

3. Read the PLAN. Type **YES** (in English, also on a German Windows) to make the changes; anything else cancels.
4. The answers are saved in `HyperV-Node.answers.json` next to the script. You can use that file later as a JSON file (way 2).

### Network ports and VLANs

- Every physical port is renamed Port1, Port2 ... in hardware order (step 0 of the plan), so no name has a space. A port that already has a PortN name keeps it, so the numbers stay the same on every run. The old and new names are kept in `HyperV-Node.port-names.json` next to the script, and an old name still works in a JSON file. A port whose new name is taken by another adapter keeps its old name; the plan says so.
- At most 2 ports carry the switch (two make a teamed switch). Ports in an old Windows NIC team (LBFO) are refused: remove that team first. A team in which both ports carry an address is refused too: the switch keeps only one address, so remove the other first.
- If the marked ports carry a VLAN ID in their driver (the host's own network), the script moves it when it builds the switch: the host's virtual card on the switch gets that VLAN ID, the ports' driver VLAN goes to 0, and the script waits until the host's address is back and the default gateway answers. If they do not within 120 seconds, the script removes the switch again, puts the VLAN back on the ports, puts the saved address, gateway and DNS back on the port, and stops with a sentence that says exactly what came back (check that the physical switch ports carry that VLAN tagged). Both ports of a team must carry the same VLAN ID, otherwise the run stops before any change.
- The host gets a virtual card on the switch only when the marked ports carry its address (a self-assigned 169.254.x.x address does not count). The undo saves and restores the IPv4 settings only; put a static IPv6 setting back by hand if the port had one. Because the switch step moves the server's own network, it is refused over RDP or PowerShell remoting: run it from the iDRAC virtual console or at the server.
- Question 13 gives the VM's own network card a VLAN ID. Its default is the VLAN of the marked ports, because their driver tagged the VMs' traffic too. The destination cluster's switch must carry that VLAN; check 7 shows it.

## Step 3, way 2: fill in a JSON file

1. Copy `HyperV-Node.example.json` to `HyperV-Node.json`.
2. Fill in the values. Every backslash in a path is written twice. An empty value takes the default. `DiskNumber` -1 means: the script picks the empty PERC disk itself. `NetAdapterName` takes 1 or 2 port numbers from the PORTS list, e.g. `[1, 2]`. Save the file as UTF-8 (Notepad: Save as > Encoding UTF-8).

```json
{
  "DiskNumber": -1,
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
  "VMVlanId": 20,
  "TargetVersion": "10.0",
  "IsoPath": "D:\\ISO\\WS2022.iso",
  "RestartIfNeeded": false
}
```

3. Run the script with the file:

```powershell
.\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json
```

4. A value given on the command line wins over the file.
5. SwitchName, NetAdapterName (port numbers) and IsoPath have no default. If one is missing, the script stops before it changes anything, also before Hyper-V is installed.

## Step 4: restart and run again

1. After the Hyper-V role is installed, the script ends with exit code 10. If you answered y to question 15, it restarts Windows by itself (the CONFIRM step says so before you type YES).
2. Restart Windows.
3. Run the same command again.
4. The script offers to use the saved answers from `HyperV-Node.answers.json`.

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

1. Remove the ISO from the VM. If the VM is shut down, its disk also becomes the first boot device (while it runs, the empty DVD drive is simply skipped). The script shows what it will change and asks you to type YES:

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

The 12 checks: configuration version, processor compatibility, all files on the data volume, no ISO attached, no checkpoints, no pass-through devices, switch name, live migration on, transport SMB, sign-in, migration network, firewall.

## Optional parameters

| Parameter | What it does |
|-----------|--------------|
| -DestinationHost node01.domain.local | With -CheckReady: also tests that this destination node answers on TCP 6600 and 445, and checks the delegation for that node. |
| -MinDiskTB 5 | Smallest disk (in TB) that may become the data volume. A safety limit, never asked. |
| -DiskNumber 3 | Uses this disk for the data volume (see the DISKS table). |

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
| 3 | A change failed |
| 10 | Restart, then run again |

## If something goes wrong

- A FAIL line in the plan: read it and fix the cause, then run again.
- Exit code 3: run the same command again.
- The network drops when the switch is created: use the iDRAC console, not RDP on that card.
- The log file `HyperV-Node_<time>.log` is written next to the script, or to the TEMP folder when that is not writable.

## Undo

1. Remove the VM. Its files stay on V:\Hyper-V\VM01 until you delete them:

```powershell
Stop-VM -Name VM01 -TurnOff
Remove-VM -Name VM01 -Force
```

2. Remove the virtual switch (the network on its card drops for a few seconds):

```powershell
Remove-VMSwitch -Name '<SwitchName>' -Force
```

3. Remove the two firewall rules of the script:

```powershell
Remove-NetFirewallRule -Name HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445
```

4. Uninstall the Hyper-V role (Windows restarts):

```powershell
Uninstall-WindowsFeature -Name Hyper-V -Restart
```

5. The script never deletes the data volume. To free the disk, delete the volume in Disk Management by hand.
6. Also left on the server: the ISO copy in V:\ISO and the saved answers `HyperV-Node.answers.json` next to the script. Delete them by hand if you do not need them. The host settings for live migration go away with the Hyper-V role.
