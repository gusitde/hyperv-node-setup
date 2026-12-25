## Undo, per step

The wizard has no undo command. This chapter says how to take each step back by hand. Do it in this order: step 5 first (it moves VMs and the cluster's care of them, and it needs the link of step 2 to bring them back), then step 2 (it is the part that changes the domain), then step 1 from the last task to the first. Steps 3 and 4 change nothing on a server.

### Prepare the test VM

- M.1 took the ISO out of the DVD drive. To put it back: `Set-VMDvdDrive -VMName VM01 -Path V:\ISO\<file>.iso`. The ISO file is still on the data volume.
- M.2 made the disk the first boot device. Nothing needs to be undone.

### Step 5: moved VMs, cluster roles, the record and the cluster commands

Do this part first. A move back needs what step 2 wrote, so the link must still be in place while VMs come back. A move of step 5 is not undone by the wizard by itself: you choose the way back, and each VM is asked again.

**A VM that was moved.** The way back is the other flow: "Move VMs from this server to the cluster" for a VM that came here, "Move VMs from the cluster to this server" for one that went to the cluster. Mark the VM (a VM with an entry that is still open is not offered: finish what was left first). The wizard takes it back to the folder and the switches that the record says it had. A VM that the record does not know goes, when it comes here, into a folder named after it under Hyper-V's folder of the settings (V:\Hyper-V by default), and when it goes to the cluster, into a folder named after it on the volume that you choose. Without the wizard, run on this server. For a VM that is on this server, to the cluster:

```powershell
Get-VM -Id '<id>' | Move-VM -DestinationHost <node>.<domain> -IncludeStorage -DestinationStoragePath 'C:\ClusterStorage\<volume>\<folder>'
```

For a VM that is on a node, to this server (its cluster role must be removed first, as the wizard does in task I.2):

```powershell
Get-VM -Id '<id>' -ComputerName <node>.<domain> | Move-VM -DestinationHost <this server>.<domain> -IncludeStorage -DestinationStoragePath '<folder>'
```

Take the id from the record (`id`), the folder from `fromFolder`. A VM is found by its id, never by its name. A VM that runs is then moved live, which Microsoft does not support between Windows Server and Azure Local: shut it down first when you want to stay as near as you can to what Microsoft names (it names the move of a shut-down VM onto Azure Local only; away from Azure Local it names none). A VM of Azure Local itself is never moved.

**A cluster role that must be made again by hand.** A VM that stands on a node without the cluster's care stops with its node. Make its role again, on this server with the cluster commands, or on the node that runs the VM:

```powershell
Add-ClusterVirtualMachineRole -Cluster '<cluster>' -VMId '<id>' -Name '<old role name>'
Add-ClusterVirtualMachineRole -VMId '<id>'
```

The first line runs on this server, the second on the node. Leave `-Name` out when the record holds no name: the cluster gives a default name. The record holds, for each VM that left the cluster, the facts of its role (`group`: `name`, `priority`, `preferred`, `antiAffinity`, `failoverThreshold`, `failoverPeriod`, `autoFailback`). Read them as data:

```powershell
(Get-Content .\HyperV-Node.moves.json -Raw | ConvertFrom-Json).moves | Where-Object { $_.vm -eq '<name>' } | Select-Object at, way, result, group
```

**What the role does not get back.** A new role starts with the cluster's defaults. Neither the wizard nor this undo sets again: the priority, the preferred owners, the anti-affinity classes, the failover threshold and period, and the failback setting. The cluster's administrator sets them in Failover Cluster Manager from the values in the record. The start action of the VM is not changed by a new role either: compare it with `startAction` in the record.

**The record of the moves and its backup.** The record is `HyperV-Node.moves.json`. `HyperV-Node.moves.json.bak` is the record as it was before the last save. `HyperV-Node.moves.<computer>.json` is the copy of a record that another computer wrote, made before this server wrote its own. When the record is broken and step 5 will not start, put the `.bak` in its place, or move the broken file away. Do not delete the record while a VM is left half done, or while you still need to know where a VM came from: without it the wizard does not know the folder or the switches a VM had, and the proof of the path must be made again. Delete it only when no VM of step 5 is left on the other side.

**Folders left behind.** A move may leave a folder on the side it came from, for example with a parent disk that is not the VM's own. The INFO lines name them. Remove them by hand. The folder `HVNode-PathTest` on the cluster volume is the one of the path proof; remove its test VM folder when the proof is no longer needed.

**The Windows feature for the cluster commands.** Task C.1 installed `RSAT-Clustering-PowerShell`, with the commands only: no cluster service and no restart. To take it off:

```powershell
Uninstall-WindowsFeature -Name RSAT-Clustering-PowerShell
```

Do it last, after the roles that must be made again from this server are made. Read the answer of the command: when it says that a restart is needed, restart.

### Step 2: the link with the cluster (Active Directory)

The undo must take back exactly what the wizard wrote, and nothing else. A name that was in the list before the wizard stays. "Any authentication protocol" goes off again only on the accounts where the wizard switched it on. The wizard keeps what it wrote in `HyperV-Node.delegation-record.json` next to the script, so use that file.

A domain administrator does this, in PowerShell with the ActiveDirectory module (a domain controller has it). Start in the folder of the script, or give the full path of the record. Do not paste command lines from anywhere else: the commands below take every value from the record.

1. Say what the undo would do. The record is read as data: the commands are called with its values, and `-WhatIf` makes each one only say what it would do. This changes nothing. The script checks each entry first: the account must be a computer name (letters, digits, hyphen and underscore, at most 15 characters), and each name must be the file service (cifs) or the Microsoft Virtual System Migration Service of a computer. An entry that does not fit is shown as a warning and skipped, with nothing removed for it:

```powershell
$w = @{ WhatIf = $true }
$record = Get-Content .\HyperV-Node.delegation-record.json -Raw | ConvertFrom-Json
$nameOk = '^(cifs|Microsoft Virtual System Migration Service)/[A-Za-z0-9][A-Za-z0-9._-]*$'
foreach ($e in @($record)) {
    $names = @($e.added)
    $bad = @($names | Where-Object { "$_" -cnotmatch $nameOk })
    if ("$($e.account)" -notmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,14}$' -or $bad.Count -gt 0) {
        Write-Warning "Skipped, does not fit: account '$($e.account)', names '$($names -join ', ')'"
        continue
    }
    $account = "$($e.account)`$"
    if ($names.Count -gt 0) {
        Set-ADComputer -Identity $account -Remove @{ 'msDS-AllowedToDelegateTo' = $names } @w
    }
    if ($e.flagSet) {
        Set-ADAccountControl -Identity $account -TrustedToAuthForDelegation $false @w
    }
}
```

2. Read what it says. There is one `Set-ADComputer` call for every account the wizard wrote to, and it takes away only the names that the record holds for that account. A `Set-ADAccountControl` call appears only for an account where the record says `flagSet` is true. Check the accounts and the names against the log of step 2 ("written to <account>"). If something is not as you expect, stop here.

3. Read the warnings too: a skipped entry is not undone. When one is skipped, look at the record and at the log before you go on. Run it for real: the same script with the first line changed to `$w = @{}`. Then `@w` adds nothing, and the commands act.

   The `Set-ADAccountControl` call runs only for an account where the record says `flagSet` is true: the wizard switched "any authentication protocol" on there, so it was off before. Switch it off again on that account **even when the account is still trusted for other services**. Those services were "Kerberos only" before the wizard (the dry run said "changes from 'Kerberos only' to 'any authentication protocol'" for such an account). After this line they are "Kerberos only" again. An account whose record says `flagSet` false had the setting before the wizard: it stays on. One caution: on the account of a cluster node the setting is shared by every host that is linked with that node. If another Hyper-V host was linked with the same cluster after this one, leave the setting on: the moves to that host need it. The record holds what each write really changed, read at the moment of the write: a name that was there already, or a setting that was on already, is not in it.
4. Check one account:

```powershell
Get-ADComputer -Identity 'AZL-N1$' -Properties msDS-AllowedToDelegateTo, TrustedToAuthForDelegation
```

5. On this server, refresh the Kerberos tickets so that the change is used at once:

```powershell
klist.exe -li 0x3e7 purge
```

If the record file is not there (it could not be saved, or the wizard shows a WARN about it), use the log of the run: the account tasks print the names they add and "written to <account>", and the dry run names every account that changes from "Kerberos only". If a domain administrator made the changes from `HyperV-Node.delegation-commands.txt`, use that file (after the next run of step 2 it is named `HyperV-Node.delegation-commands.txt.old`, or it is the copy you kept): take each `Set-ADComputer ... -Add` line and run it with `-Remove`, and each `Set-ADAccountControl ... $true` line with `$false`.

An account that was already right when step 2 ran has no entry in the record and needs no undo. The same holds for a node that was left out: nothing was written for it.

### Step 1: this server (last task first)

1. **The VM (1.8).** Remove the VM. Its files stay in `V:\Hyper-V\VM01` until you delete them:

```powershell
Stop-VM -Name VM01 -TurnOff
Remove-VM -Name VM01 -Force
```

2. **The ISO copy (1.7).** Delete the copy in `V:\ISO`, but only if the log says "Copying the ISO ... to V:\ISO\...". When the log says "A file named ... is there already: its content is compared with the ISO", the file was there before and is not yours to delete. An ISO that was already there (for example in D:\ISO before D: became V:) was used where it was, and is your original.
3. **The switch (1.6).** Run this from the iDRAC virtual console: the network on its ports drops, and the address of the host may go with it. First note the VLAN of the host's card, then remove the switch:

```powershell
Get-VMNetworkAdapterVlan -ManagementOS
Remove-VMSwitch -Name '<SwitchName>' -Force
```

   If the wizard had set a port's driver VLAN to 0, put each VLAN back on its own port. The log line "The driver VLAN is 0 now on Port6 (was 125), Port5 (was 50)" names every port and its old VLAN. Use the keyword that `Get-NetAdapterAdvancedProperty -Name Port1` shows for the VLAN ID (VlanID, VLanID or *VlanID), once for each port:

```powershell
Set-NetAdapterAdvancedProperty -Name Port1 -RegistryKeyword VlanID -RegistryValue <VLAN>
```

   Check the addresses of the host with `ipconfig`. If one is gone (a second address of a team was on its own host card), set it again on its port. The old addresses and VLANs of the ports are in the PORTS table at the top of the log of the run that made the switch.
4. **The host settings (1.5).** The wizard changed Hyper-V's default folders, live migration, the sign-in method, the transport, the number of live migrations and the migration network. Do this before the role is removed, while Hyper-V still runs. The old values are in the log of the run that did the task, in the line "Before this task: ..." (the line before "Host settings done"). Put them back with `Set-VMHost`, and take away a migration network that the line does not list with `Remove-VMMigrationNetwork`. For example, when the line says "live migration off ... on any network ... migration networks: none":

```powershell
Set-VMHost -VirtualMachinePath '<default VM folder>' -VirtualHardDiskPath '<default disk folder>' -VirtualMachineMigrationAuthenticationType <sign-in> -VirtualMachineMigrationPerformanceOption <transport> -MaximumVirtualMachineMigrations <n> -UseAnyNetworkForMigration $true
Remove-VMMigrationNetwork -Subnet <the subnet the wizard added>
Disable-VMMigration
```

   Without that log, `Get-VMHost` shows the present values only: the wizard did not keep the old ones anywhere else.

5. **The Hyper-V role (1.4)** (Windows restarts; do the tasks that follow after the restart):

```powershell
Uninstall-WindowsFeature -Name Hyper-V -IncludeManagementTools -Restart
```

6. **The firewall rules (1.3):**

```powershell
Remove-NetFirewallRule -Name HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445
```

7. **The data volume (1.2).** The wizard never deletes a volume.
   - If it gave an existing volume a new letter (D: became V:), give it its old letter back in Disk Management, or run `Set-Partition -DriveLetter V -NewDriveLetter D`.
   - If it made a new volume in free space or on a RAW disk, delete that volume in Disk Management to free the space. A RAW disk was erased: what was on it cannot be restored by the wizard.
8. **The port names (1.1).** The ports keep their names Port1, Port2 and so on. `HyperV-Node.port-names.json` lists their old names. To give a port its old name back:

```powershell
Rename-NetAdapter -Name Port1 -NewName '<old name>'
```

### Steps 3 and 4

They change nothing on a server. If a WARN said that a transfer test file could not be deleted, delete `HVNode-speedtest-<8 characters>.tmp` by hand from the root of the data volume and from `\\<node>\ADMIN$\Temp`.

### Files left on the server

Delete them by hand when you do not need them. Delete `HyperV-Node.delegation-record.json` only after the undo of step 2 is done, and `HyperV-Node.moves.json` only after the undo of step 5 is done.

- Next to the script: `HyperV-Node.answers.json`, `HyperV-Node.port-names.json`, `HyperV-Node.phases.json`, `HyperV-Node.helpers.json`, `HyperV-Node.delegation-record.json`, `HyperV-Node.delegation-commands.txt`, `HyperV-Node.delegation-commands.txt.old`, `HyperV-Node.moves.json`, `HyperV-Node.moves.json.bak`, `HyperV-Node.moves.<computer>.json`, `HyperV-Node.scan.json`, `HyperV-Node.vms.csv`, `HyperV-Node.report.html` and the logs `HyperV-Node_<time>.log`.
- The folders `V:\Hyper-V` and `V:\ISO` on the data volume, when you do not need them.
