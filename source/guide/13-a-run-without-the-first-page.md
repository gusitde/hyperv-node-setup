## A run without the first page

For a scheduled task or another script, the wizard can run one thing and end, without the first page. There are two switches for this. They cannot be used together.

| Command | What it does |
|---------|--------------|
| `.\Setup-HyperVNode.ps1 -Step 3` | Runs step 3 (scan) and ends. |
| `.\Setup-HyperVNode.ps1 -Step 4` | Runs step 4 (report) and ends. |
| `.\Setup-HyperVNode.ps1 -Step 1` | Runs step 1 and ends. |
| `.\Setup-HyperVNode.ps1 -Step 2` | Runs step 2 and ends. |
| `.\Setup-HyperVNode.ps1 -Step 5` | Runs step 5 (move VMs) and ends. In a session that cannot ask it reads and reports, and moves nothing. |
| `.\Setup-HyperVNode.ps1 -CheckReady` | Prints the readiness list of the test VM and of this host. It changes nothing. |

`-Phase` takes a number from 1 to 5.

In every example below, add `-NonInteractive` to the command line of PowerShell. It tells the wizard that nobody can answer: the wizard then never asks. This counts in the console window (powershell.exe, a scheduled task). An editor that starts its own console with `-NonInteractive` can still ask, so the wizard does not take it as a sign that nobody answers. Steps 1 and 2 show their dry run and change nothing, and the transfer test of step 3 is left out. Without it, a run that has a console could wait at a question. The last line of the log names the exit code ("Exit code 0: done."). After a failed task the line before it says how to send the logs to support: start the wizard again and choose L on the first page.

### Steps 3 and 4

They have no dry run and ask nothing, except the transfer test of step 3, so they run unattended. Step 3 does not do the transfer test in a session that cannot ask: it never confirms anything by itself. Task 3.4 says "3.4 Transfer test: not done, this session cannot ask, and the test writes files only after a yes. Nothing was changed by this task." and its row is SKIP. The move time in the report then rests on an assumption. Step 4 needs the saved scan of step 3. Both steps note their result for the first page.

At a console, `-Step 3` asks "Measure the transfer rate?" in task 3.4, as it does from the first page.

### A window over SSH

A window that you open over SSH from another computer can ask: `ssh -t <account>@<server>`, then `powershell`, then the wizard as at the console. This is the way to a server without a desktop (Server Core). No window opens there: ports, disks and VMs are marked with the keys of their lines, a path is typed, and a page is only named. Sign in with a password. After a sign-in with a key, Windows does not let the account sign in to other servers from there, so the wizard cannot read the cluster. A command that ssh runs without a terminal (`ssh <server> <command>`) cannot ask, as a scheduled task cannot. Move VMs at the console or over Remote Desktop: when the connection of SSH breaks, the wizard can end with it, and a VM that is being copied then stays off until you put the move right.

### Steps 1 and 2

In a session that cannot ask (a scheduled task, for example), they show their dry run only and change nothing. The wizard says: "DRY RUN: nothing was changed. This session cannot ask: to make the changes, start Setup-HyperVNode.ps1 at the console of the server and choose step 1." Changes are made at the console, where each one is asked. The exit code of step 1 is 0, or 1 when something stops the step (a FAIL line, or a missing setting). Step 2 needs the cluster name in the settings, because it cannot ask for it. Without a name it says "No cluster is named: there is nothing to link. Give ClusterName in the settings file or on the command line, or start the wizard at the console to be asked." and ends with exit code 1.

Step 2 in such a session gives these codes. When its dry run has accounts to change, it ends with exit code 0, also when a node was left out as well: nothing is changed, and the dry run shows the WARN line of the node. When the only thing left is a node that could not be asked (a node that is down, or one that Kerberos could not ask), nothing is to change, and step 2 ends with exit code 1: it runs task 2.6, which only reads, and ends with the WARN "Step 2 is not complete for ...". That WARN says what to check or what to wait for. When the cluster cannot be confirmed (the cluster has no account in Active Directory, or it could not be asked itself with Kerberos, or it is not the cluster that was named), step 2 ends with exit code 1 and a FAIL line. So a scheduled check reads the code and the last lines of the log together: 0 can be a dry run with changes still to make.

No question is put in such a session, so a scheduled task never waits for an answer. If a session stops being able to ask while the questions of step 1 run, step 1 ends with exit code 1 and says "The questions were not answered to the end: this session cannot ask. Nothing was changed. Start the wizard at the console of the server, or give the settings in a file (-ConfigFile)." A task that is declined because nobody can answer says "not done, nobody can answer. Nothing was changed by this task." and the step ends with exit code 1.

At a console, `-Step 1` or `-Step 2` works as the same choice on the first page, and then the wizard ends. If you start the wizard without a switch in a session that cannot ask, it says "This session cannot ask: the first page is left out, and step 1 shows its dry run."

### Step 5

Step 5 moves VMs, so nothing is moved in a session that cannot ask. It reads, says what it found and what is left, and ends. In order:

1. It shows its title, the explanation and the WARN line "Microsoft and live moves", and runs its gates. A gate is a FAIL line and ends the run with exit code 1: this server is a node of a cluster, the folder is open, Hyper-V is missing, no cluster is named ("No cluster is named: step 5 needs the cluster that the VMs move to and from. Give ClusterName in the settings file or on the command line, or answer the question at the console."; give `ClusterName` in the settings), the link with the cluster has an error, or no node is usable.
2. It reads the record of the moves. A record that cannot be read is a FAIL and exit code 1. It is never taken for empty and never written over.
3. When the cluster commands are not on this server, it installs nothing: task C.1 is not asked, and the run ends here with the INFO line of point 5 and exit code 0. Before it, an INFO line says "The cluster commands (the Windows feature RSAT-Clustering-PowerShell) are not on this server."
4. Otherwise it prints the warnings and the state of the run, and the VMs that were left half done, one line each (a WARN line, or an INFO line when the VM is settled). It writes nothing to the record.
5. It ends with this INFO line:

```
INFO  This session cannot ask: nothing is moved. Start Setup-HyperVNode.ps1 at the console of the server and choose step 5.
```

The exit code is 0, except when point 4 printed a WARN line for something that was left half done: then it is 1 (a VM that runs on a node without the cluster's care, for example). A scheduled task can read that as a signal. The moves themselves are made at the console, where each one is asked. At a console, `-Step 5` works as the same choice on the first page, and then the wizard ends.

### Where the settings come from

A run without the first page takes its settings from the saved answers, or from the file named with `-ConfigFile`. A value on the command line wins over both. It is checked by the same table as a settings file, so both ways take the same values: `-DataTarget D` is taken as D: and `-DriveLetter V:` as V. A value that is refused ends the run: "FAIL  The command line: <Setting>: <why>. Nothing was changed." (exit code 1). Only `-Phase` (1 to 5) and `-MinDiskTB` (1 to 1000) have limits of their own in the launcher. Nothing can be asked, so a setting that is missing is not asked: step 1 stops with "Missing setting(s)", and steps 3 and 4 use what the settings hold. Step 3 scans the cluster named in `ClusterName`; without one it scans this node only.

For example, a scheduled task can start the scan again each week and make a new report:

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Step 3
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Step 4
```

To make the report only when the scan worked, run step 4 only when step 3 ended with 0 (a step 3 that ended with 1 saved a scan that lacks a node):

```powershell
powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Step 3
if ($LASTEXITCODE -eq 0) {
    powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "C:\Program Files\HyperV-Node-Setup\Setup-HyperVNode.ps1" -Step 4
}
```

The account of the task must be able to read the cluster, as for step 3 at the console.

### The readiness list: -CheckReady and -DestinationHost

`-CheckReady` prints the READY TO MOVE? list and ends. The exit code is 0 without a FAIL, else 1. Hyper-V must run on this server.

`-DestinationHost <name>` goes with `-CheckReady` and adds a line "Destination answers": it tests that this node answers on TCP 6600 and 445 from this server. It also does this:

- When the settings name **no cluster**, check 10 (sign-in) looks at whether the constrained delegation of this server is set for that destination. Give the name of the destination, not its address: for an address, the check says that it cannot check the delegation for it.
- When the settings **name a cluster**, check 10 looks at the nodes of that cluster only. The name you give with `-DestinationHost` is then used for the port test alone, so a PASS in check 10 is not a statement about that destination.

```powershell
.\Setup-HyperVNode.ps1 -CheckReady -DestinationHost node01.corp.example
```
