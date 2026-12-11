## Check and prepare the test VM

Two entries of the first page are for the test VM. Both need Hyper-V to run ("Hyper-V is not running on this host: phase 1 first."). Neither shows a dry run.

Entry 7 needs the VM to exist. Without it, it says "There is no VM named VM01: phase 1 builds it." and ends with exit code 1. Entry 6 runs without the VM too: the lines about the VM then show FAIL ("no VM named VM01 on this host").

### Prepare the test VM for a move (entry 7)

Choose this after the operating system is installed. It changes the test VM only. Like phase 1, it does not run on a server that is itself a node of a failover cluster (it stops with the FAIL line of the chapter on phase 1). It has three steps:

| Step | What it does | Why |
|------|--------------|-----|
| M.1 ISO out of the VM | Takes the ISO out of the DVD drive. The drive stays and the file stays on the data volume. | A VM with an ISO attached cannot move: Hyper-V stops the move with error 0xC03A0014. |
| M.2 Boot from the disk | Makes the disk of the VM its first boot device. Only when the VM is off and does not start from its disk already. For a VM that is running the step is not done, and its row reads SKIP: "not done, the VM is running: its boot order stays". After Windows is installed, the VM starts from its disk (the Windows Boot Manager on the disk comes first in its boot order), so the step is not asked and shows as DONE. Where the boot order cannot be read, the step is still offered. When the VM is running, its boot order stays (an empty DVD drive is skipped at start-up): the wizard says so. | The VM then starts from its installed system at once. |
| M.3 Verify | Reads the readiness list READY TO MOVE? | It says what still stops a move, if anything. |

Each of M.1 and M.2 asks yes or no and reads the result back. After M.2 the wizard may say that the boot order was set but could not be read back here. That is not a failure.

The result is 0 when no FAIL is left in the readiness list, and 1 when one is left.

### Check the test VM (entry 6)

This prints the readiness list for the test VM and for this host. It only reads. Each line has one of three results:

| Result | Meaning |
|--------|---------|
| PASS | The check is met. |
| WARN | Not ideal, but it does not block the move. Before phase 2, a WARN on check 10 (the constrained delegation is not set yet) is expected. |
| FAIL | It blocks the move. The line says what to do. |

The 12 checks:

1. Configuration version
2. Processor compatibility
3. All files on the data volume
4. No ISO attached
5. No checkpoints
6. No pass-through devices
7. Switch name
8. Live migration on
9. Transport SMB
10. Sign-in (Kerberos and constrained delegation)
11. Migration network
12. Firewall

After the last line the wizard says "No FAIL" or "n FAIL, n WARN: fix the FAIL lines before the move". The exit code is 0 without a FAIL, else 1.

When the settings name a cluster (phase 2), there is one more line for every node: the node is up, answers on TCP 6600 and 445, the delegation is set both ways, live migration is on with Kerberos, and the switch and the configuration version exist there. Check 10 then says whether the delegation from this host reaches every node. When this server and every node run two editions of Windows (Windows Server on one side, Azure Local on the other), VMs move between them by copy: check 10 is then a PASS that says the delegation is not needed, and the line of such a node names only what a copy needs (the node up, TCP 445, the switch and the configuration version). If the account you are signed in with can never be acted for (see the chapter on phase 2), check 10 shows a WARN.

Phase 5 reads the same list when you choose "Prove the path": a FAIL in the rows that matter for a move (configuration version, processor compatibility, files, ISO, checkpoints, pass-through devices, switch name, live migration, transport, migration network, firewall, destination) ends that flow. See the chapter on phase 5.

The readiness list is also printed by step 1.10 of phase 1 and by step M.3. The same list can be printed without the first page, with `-CheckReady` (see the chapter on a run without the first page).
