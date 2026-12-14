## Later: the move

Phase 5 moves the VMs (see the chapter on phase 5). When phases 1 to 4 are done and the report says what fits, choose phase 5: prove the path first (the wizard makes a test VM in the cluster for it and moves it to this server), then mark the VMs and move them. Phase 5 shows every command before it runs it, and asks.

The commands below are the ones that phase 5 runs, given here for orientation. Use them by hand only when you cannot use the wizard, for example for a node that phase 5 cannot use, and only with the cluster's administrator. Read "What Microsoft supports" in the chapter on phase 5 first: Microsoft does not support live migration between Windows Server and Azure Local, and the move of a VM that is shut down is the way it names onto Azure Local; away from Azure Local it names none. A VM is found by its id, never by its name, because names repeat.

1. Constrained delegation is set by phase 2, both ways. Without the link, set it yourself before the move.
2. Ask the other side whether a VM could move there, without moving it:

```powershell
Compare-VM -VM (Get-VM -Id <id> -ComputerName <node>) -DestinationHost <other side>.<domain> -IncludeStorage `
           -DestinationStoragePath '<path on the other side>'
```

3. A VM of the cluster that is a role of the cluster leaves its role first, before it moves off the cluster. Phase 5 runs this on this server, with the cluster commands (the Windows feature `RSAT-Clustering-PowerShell`), never in a remote session:

```powershell
Remove-ClusterGroup -Cluster <cluster> -VMId <id> -RemoveResources -Force
```

   That the VM keeps running while its role is removed has not been seen on a real cluster yet (see the chapter on the lab run). The path proof of phase 5 tries it on the test VM first. After the removal the VM no longer has the cluster's care: it is not restarted when its node fails, and it stops when its node restarts for updates.

4. Move the VM from the cluster to this node:

```powershell
Get-VM -Id <id> -ComputerName <node>.<domain> | Move-VM -DestinationHost <this host>.<domain> -IncludeStorage `
        -DestinationStoragePath 'V:\Hyper-V\<vm>'
```

5. The other way, from this node to the cluster, for example the test VM:

```powershell
Get-VM -Id <id> | Move-VM -DestinationHost <node>.<domain> -IncludeStorage `
        -DestinationStoragePath 'C:\ClusterStorage\<volume>\VM01'
```

6. On the cluster, put the VM under the cluster's care again if it is to be a cluster role:

```powershell
Add-ClusterVirtualMachineRole -Cluster <cluster> -VMId <id> -Name '<old role name>'
```

   The new role has the cluster's defaults. Priority, preferred owners, anti-affinity classes, failover threshold and period and the failback setting are set again by the cluster's administrator (see the chapter on undo).
7. A VM that Azure manages on Azure Local (made in Azure) can become unmanageable from Azure when it is moved by hand, and cannot be made an Azure Local VM again: plan that with the cluster's owner. The platform VMs of Azure Local (the Arc resource bridge, AKS nodes) stay with the cluster.
8. Read the Checks tab of the report again before each move window. It lists what needs a step first: a virtual TPM, checkpoints, a switch name this node lacks, a configuration version this node cannot run.
9. After each move, check that the VM is gone from the side it left: one copy only. A copy left behind with the same network address takes the VM's traffic. See "What to check by hand after a move" in the chapter on phase 5.
