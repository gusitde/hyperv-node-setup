## Install the operating system in the test VM

The wizard does not install the operating system in the VM. You do it.

1. Start the VM:

```powershell
Start-VM -Name VM01
```

2. Connect to it:

```powershell
vmconnect.exe localhost VM01
```

3. Install the operating system from the ISO.
4. Shut the VM down if you want its boot order set as well: step M.2 of the next chapter is offered only while the VM is off.

The same two commands are printed at the end of phase 1, with the name of your VM.
