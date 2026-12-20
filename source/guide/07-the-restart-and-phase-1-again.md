## The restart, and step 1 again

1. Task 1.4 installs the Hyper-V role. Windows must then restart. The step ends with the results table, tasks 1.5 to 1.10 shown as LEFT, and the message "Windows must restart for Hyper-V". The exit code is 10.
2. If you answered y to question 16 (RestartIfNeeded), the wizard restarts Windows by itself 15 seconds after the results table. Ctrl+C stops it. This holds for the run that installed the role: your yes to task 1.4 covered that restart, and the task said so. When the role was installed earlier and only the restart is left, the wizard asks for the typed word yes before it restarts Windows.
3. Restart Windows.
4. Start the wizard again:

```powershell
.\Setup-HyperVNode.ps1
```

   With way 2, start it with the same `-ConfigFile` as before.
5. The first page now says for step 1: "waits for the restart of Windows". Choose 1. The saved answers are used, so only what is missing is asked. Step 1 reads the server again. Tasks 1.1 to 1.4 show as DONE, and it goes on with task 1.5.
6. Go through tasks 1.5 to 1.10. When Hyper-V runs without a restart (only its PowerShell commands were missing), step 1 goes on with tasks 1.5 to 1.10 by itself, in the same run.
7. When Windows has not restarted yet, the dry run shows "1.4 Hyper-V: installed, Windows must restart". If it stays like this after the restart, check that virtualization is on in the BIOS.

At the end step 1 says "Step 1 is complete: this server is a Hyper-V node, and the test VM VM01 is built."
