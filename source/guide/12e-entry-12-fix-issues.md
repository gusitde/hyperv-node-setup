## Entry 12: fix issues of the VMs before a move

The report of phase 4 lists what stands in the way of a move: processor compatibility, an attached ISO, checkpoints. Entry **12** of the first page has a helper for each of these. Type `12`. The page reads the VMs on the nodes now (the report may be days old) and lists each helper with the number of VMs that have its issue:

```
    12.1  Processor compatibility is off                         44 VM(s)
    12.2  Processor compatibility is in the cluster's own mode    6 VM(s)
    12.3  An ISO is attached                                      3 VM(s)
    12.4  Checkpoints that a person made                          7 VM(s)
```

Type the number of a helper (12.1, or only 1). It lists the VMs with that issue. Type their numbers with commas, or `a` for all of them; Enter chooses none. Then the helper goes through one step for each chosen VM. Every step says what it does, why, its risk and the command behind it, and asks. It makes the change on the node that holds the VM, and reads the result back.

| Helper | What it changes | The risk of the fix | The question |
|--------|-----------------|---------------------|--------------|
| 12.1 Processor compatibility is off | Turns it on, in the mode for moves to other servers (MinimumFeatureSet, where the node has modes). | The setting cannot change while the VM runs. **A running VM is shut down by its own shut-down, changed and started again: its guest is down for some minutes.** A VM that is off is not started. Afterwards the guest sees fewer processor features. | The typed word `yes` for a running VM; y for a VM that is off. |
| 12.2 The cluster's own mode | Sets the mode for moves to other servers (MinimumFeatureSet). | As for 12.1: a running VM is shut down and started again. | As for 12.1. |
| 12.3 An ISO is attached | Takes the ISO out of the drive. The drive stays, the ISO file is not touched. | No restart. The guest loses the disc at once: a setup that runs from it stops. | y |
| 12.4 Checkpoints | Deletes the checkpoints that a person made. Hyper-V then merges their files into the disks, while the VM keeps running. A checkpoint of a backup or of Hyper-V Replica is left alone. | **It cannot be taken back.** The merge needs free room on the volume and loads the storage. No restart. | The typed word `yes` |

Things to know:

- **You need processor compatibility only for a move while the VM runs.** A move by copy, which is how this wizard moves a VM between Windows Server and Azure Local, shuts the VM down anyway. Use 12.1 and 12.2 when you plan live moves between servers with different processors.
- **A VM that is saved or paused is not listed for 12.1 and 12.2.** The setting can change only on a VM that is running or off. The page counts such VMs apart ("and 2 more that are saved or paused"), and the helper names them: start them or turn them off first, then choose the helper again.
- **A guest that does not shut down fails the step.** The VM is started again as it was, and nothing is changed. Shut the guest down yourself, then answer `r` to try the step again.
- **A step that fails does not stop the others.** The helper goes on with the next VM; its results table shows FAIL for the one, and the exit code is 3.
- **The changes are made from this server, on the node that holds the VM, as your account.** They use the Hyper-V commands of this server pointed at the node, as phase 5 does, so Hyper-V must be on this server (phase 1). Your account must be an administrator of the node (the validation of the first day checks that). No setting of a node is changed: only the VM you chose.
- **What has no helper.** A configuration version that this server does not run (a version is never lowered: see the validation of the first day), a shared virtual disk of a guest cluster, a virtual TPM, a pass-through disk, an assigned device, Hyper-V Replica. Each needs a decision of yours. The report names the VMs and says what to plan.

The report of phase 4 names the helper next to each finding, with the risk of the fix.
