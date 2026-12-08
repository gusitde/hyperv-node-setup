## Undo, per phase

The wizard has no undo command. This chapter says how to take each phase back by hand. Do it in this order: phase 2 first (it is the part that changes the domain), then phase 1 from the last step to the first. Phases 3 and 4 change nothing on a server.

### Prepare the test VM

- M.1 took the ISO out of the DVD drive. To put it back: `Set-VMDvdDrive -VMName VM01 -Path V:\ISO\<file>.iso`. The ISO file is still on the data volume.
- M.2 made the disk the first boot device. Nothing needs to be undone.

### Phase 2: the link with the cluster (Active Directory)

The undo must take back exactly what the wizard wrote, and nothing else. A name that was in the list before the wizard stays. "Any authentication protocol" goes off again only on the accounts where the wizard switched it on. The wizard keeps what it wrote in `HyperV-Node.delegation-record.json` next to the script, so use that file.

A domain administrator does this, in PowerShell with the ActiveDirectory module (a domain controller has it). Start in the folder of the script, or give the full path of the record.

1. Print the undo commands from the record. This prints and changes nothing:

```powershell
$record = Get-Content .\HyperV-Node.delegation-record.json -Raw | ConvertFrom-Json
foreach ($e in @($record)) {
    $names = (@($e.added) | ForEach-Object { "'$_'" }) -join ', '
    if (@($e.added).Count -gt 0) {
        "Set-ADComputer -Identity '$($e.account)`$' -Remove @{ 'msDS-AllowedToDelegateTo' = $names }"
    }
    if ($e.flagSet) {
        "Set-ADAccountControl -Identity '$($e.account)`$' -TrustedToAuthForDelegation `$false"
    }
}
```

2. Read the lines. There is one `Set-ADComputer` line for every account the wizard wrote to, with exactly the names it added. For example:

```powershell
Set-ADComputer -Identity 'AZL-N1$' -Remove @{ 'msDS-AllowedToDelegateTo' = 'Microsoft Virtual System Migration Service/HV-NODE-01', 'Microsoft Virtual System Migration Service/hv-node-01.corp.example', 'cifs/HV-NODE-01', 'cifs/hv-node-01.corp.example' }
Set-ADAccountControl -Identity 'AZL-N1$' -TrustedToAuthForDelegation $false
```

3. Run the lines. The `Set-ADAccountControl` line appears only for an account where the record says `flagSet` is true: the wizard switched "any authentication protocol" on there, so it was off before. Switch it off again on that account **even when the account is still trusted for other services**. Those services were "Kerberos only" before the wizard (the dry run said "changes from 'Kerberos only' to 'any authentication protocol'" for such an account). After this line they are "Kerberos only" again. An account whose record says `flagSet` false had the setting before the wizard: it stays on. One caution: on the account of a cluster node the setting is shared by every host that is linked with that node. If another Hyper-V host was linked with the same cluster after this one, leave the setting on: the moves to that host need it. The record holds what each write really changed, read at the moment of the write: a name that was there already, or a setting that was on already, is not in it.
4. Check one account:

```powershell
Get-ADComputer -Identity 'AZL-N1$' -Properties msDS-AllowedToDelegateTo, TrustedToAuthForDelegation
```

5. On this server, refresh the Kerberos tickets so that the change is used at once:

```powershell
klist.exe -li 0x3e7 purge
```

If the record file is not there (it could not be saved, or the wizard shows a WARN about it), use the log of the run: the account steps print the names they add and "written to <account>", and the dry run names every account that changes from "Kerberos only". If a domain administrator made the changes from `HyperV-Node.delegation-commands.txt`, use that file: take each `Set-ADComputer ... -Add` line and run it with `-Remove`, and each `Set-ADAccountControl ... $true` line with `$false`.

An account that was already right when phase 2 ran has no entry in the record and needs no undo.

### Phase 1: this server (last step first)

1. **The VM (1.8).** Remove the VM. Its files stay in `V:\Hyper-V\VM01` until you delete them:

```powershell
Stop-VM -Name VM01 -TurnOff
Remove-VM -Name VM01 -Force
```

2. **The ISO copy (1.7).** Delete the copy in `V:\ISO`, but only if the log says "Copying the ISO ... to V:\ISO\...". An ISO that was already there (for example in D:\ISO before D: became V:) was used where it was, and is your original.
3. **The switch (1.6).** Run this from the iDRAC virtual console: the network on its ports drops, and the address of the host may go with it. First note the VLAN of the host's card, then remove the switch:

```powershell
Get-VMNetworkAdapterVlan -ManagementOS
Remove-VMSwitch -Name '<SwitchName>' -Force
```

   If the wizard had set a port's driver VLAN to 0, put each VLAN back on its own port. The log line "The driver VLAN is 0 now on Port6 (was 125), Port5 (was 50)" names every port and its old VLAN. Use the keyword that `Get-NetAdapterAdvancedProperty -Name Port1` shows for the VLAN ID (VlanID, VLanID or *VlanID), once for each port:

```powershell
Set-NetAdapterAdvancedProperty -Name Port1 -RegistryKeyword VlanID -RegistryValue <VLAN>
```

   Check the addresses of the host with `ipconfig`. If one is gone (a second address of a team was on its own host card), set it again on its port.
4. **The host settings (1.5).** The wizard changed Hyper-V's default folders, live migration, the sign-in method, the transport, the number of live migrations and the migration network. It does not keep the values it replaced. `Set-VMHost` shows the present values and sets them again.
5. **The firewall rules (1.3):**

```powershell
Remove-NetFirewallRule -Name HVNode-LiveMigration-TCP-6600, HVNode-SMB-TCP-445
```

6. **The Hyper-V role (1.4)** (Windows restarts):

```powershell
Uninstall-WindowsFeature -Name Hyper-V -Restart
```

7. **The data volume (1.2).** The wizard never deletes a volume.
   - If it gave an existing volume a new letter (D: became V:), give it its old letter back in Disk Management, or run `Set-Partition -DriveLetter V -NewDriveLetter D`.
   - If it made a new volume in free space or on a RAW disk, delete that volume in Disk Management to free the space. A RAW disk was erased: what was on it cannot be restored by the wizard.
8. **The port names (1.1).** The ports keep their names Port1, Port2 and so on. `HyperV-Node.port-names.json` lists their old names. To give a port its old name back:

```powershell
Rename-NetAdapter -Name Port1 -NewName '<old name>'
```

### Phases 3 and 4

They change nothing on a server. If a WARN said that a transfer test file could not be deleted, delete `HVNode-speedtest-<8 characters>.tmp` by hand from the root of the data volume and from `\\<node>\ADMIN$\Temp`.

### Files left on the server

Delete them by hand when you do not need them. Delete `HyperV-Node.delegation-record.json` only after the undo of phase 2 is done.

- Next to the script: `HyperV-Node.answers.json`, `HyperV-Node.port-names.json`, `HyperV-Node.phases.json`, `HyperV-Node.delegation-record.json`, `HyperV-Node.delegation-commands.txt`, `HyperV-Node.scan.json`, `HyperV-Node.vms.csv`, `HyperV-Node.report.html` and the logs `HyperV-Node_<time>.log`.
- The folders `V:\Hyper-V` and `V:\ISO` on the data volume, when you do not need them.
