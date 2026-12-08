## Later: the move

The wizard does not move VMs. When phase 1 to 4 are done and the report says what fits, the move is your work, with the cluster's administrator. The commands below are standard Hyper-V and cluster commands, given here for orientation. They are not run by the wizard.

1. Constrained delegation is set by phase 2, both ways. Without the link, set it yourself before the move.
2. Ask the other side whether a VM could move there, without moving it:

```powershell
Compare-VM -Name <vm> -DestinationHost <other side>.<domain> -IncludeStorage `
           -DestinationStoragePath '<path on the other side>'
```

3. A VM of the cluster that is a role of the cluster leaves its role first, before it moves off the cluster. This keeps the VM on its node. Run it on the node that holds the VM:

```powershell
Remove-ClusterGroup -Name <vm> -RemoveResources -Force
```

4. Move the VM from the cluster to this node. Run it on the node that holds the VM:

```powershell
Move-VM -Name <vm> -DestinationHost <this host>.<domain> -IncludeStorage `
        -DestinationStoragePath 'V:\Hyper-V\<vm>'
```

5. The other way, from this node to the cluster, for example the test VM:

```powershell
Move-VM -Name VM01 -DestinationHost <node>.<domain> -IncludeStorage `
        -DestinationStoragePath 'C:\ClusterStorage\<volume>\VM01'
```

6. On the cluster, add the VM to the cluster again if it is to be a cluster role:

```powershell
Add-ClusterVirtualMachineRole -VMName VM01
```

7. A VM that Azure manages on Azure Local leaves its Azure resource behind when it is moved by hand: plan that with the cluster's owner. The platform VMs of Azure Local (the Arc resource bridge, AKS nodes) stay with the cluster.
8. Read the Checks tab of the report again before each move window. It lists what needs a step first: a virtual TPM, checkpoints, a switch name this node lacks, a configuration version this node cannot run.
9. After each move, check that the VM is gone from the side it left: one copy only. A copy left behind with the same network address takes the VM's traffic.
