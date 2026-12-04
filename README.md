# Hyper-V node setup

`Setup-HyperVNode.ps1` turns a Dell server (C: plus one PERC virtual disk of about 7 TB) into a
Hyper-V host with one Generation 2 VM that is ready for a shared-nothing live migration to a
Windows Server 2022 (or later) cluster. Constrained delegation is left for later, by design.

## Download

The latest release holds `HyperV-Node-Setup-<version>.zip` with everything below. Its SHA-256 is in
the release notes.

| File | What it is |
|---|---|
| `Setup-HyperVNode.ps1` | the script (Windows PowerShell 5.1, run as Administrator on the server) |
| `Setup-HyperVNode.ps1.txt` | the same script as text, for mail filters that block .ps1 |
| `HyperV-Node.example.json` | the settings file for way 2 |
| `GUIDE.html` | the step-by-step guide: open it in a browser first |
| `WIZARD-MOCKUP.html` | each of the 15 questions, what it does and what it changes |

## In short

1. Copy the folder to C: on the server, open PowerShell as Administrator,
   `Set-ExecutionPolicy -Scope Process Bypass`.
2. `.\Setup-HyperVNode.ps1` is a dry run: it shows the plan and changes nothing.
3. Way 1: `.\Setup-HyperVNode.ps1 -Apply` asks the settings. Way 2:
   `.\Setup-HyperVNode.ps1 -Apply -ConfigFile .\HyperV-Node.json` reads them from a file.
4. Type YES. After the Hyper-V restart (exit code 10) run the same command again.
5. After the OS is installed in the VM: `-PrepareMove -Apply`, then `-CheckReady`.

Run it from the iDRAC console: creating the switch drops the network on its card for a few seconds.
Not yet run on real hardware; the first real run should be a dry run.
