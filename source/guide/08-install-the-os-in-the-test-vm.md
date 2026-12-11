## Install the operating system in the test VM

**Step 1.9 Operating system** does it for you. It runs in phase 1 when `VMInstallOS` is y (the default) and the disk of the test VM is still empty, right after step 1.8 has built the VM.

- **What it does.** It puts the edition `VMImageName` from the ISO onto the empty disk of the VM, without the pages of Windows Setup, writes the boot files, takes the ISO out of the DVD drive and starts the VM. Windows then finishes by itself, and the VM gets its address (`VMAddress`: DHCP or the address you gave, with `VMGateway` and `VMDns`).
- **What it asks.** First "Install the operating system into the VM now?". With y it asks for the password of the VM's administrator: typed twice, not shown, not written into any file or log.
- **How long.** Some minutes: the copy of the image onto the disk, then the first start of Windows inside the VM.
- **The boot files.** They are written in the first of three ways that works: with the bcdboot of this server and `/offline` (as for the disk of another computer), with the bcdboot of this server as it is (an older Windows does not know `/offline`), or with a copy of the bcdboot that the image itself holds, run on this server.

**With n**, or with `VMInstallOS` n, the VM stays as step 1.8 built it, with the ISO in its DVD drive, and you install the operating system yourself:

1. Start the VM:

```powershell
Start-VM -Name VM01
```

2. Connect to it:

```powershell
vmconnect.exe localhost VM01
```

3. Install the operating system from the ISO.
4. Shut the VM down if you want its boot order set as well: step M.2 of the next chapter is made only while the VM is off.

The same two commands are printed at the end of phase 1, with the name of your VM.

**Step 1.10 Verify** then reads the readiness list READY TO MOVE? of the test VM and of this host. It only reads.
