## Copy the folder to the server

1. If you downloaded the zip file: right-click it > Properties > check **Unblock** if Windows shows it > OK. Do this before you unzip, so that no file in the folder is blocked.
2. Unzip the file and copy the whole folder `HyperV-Node-Setup` to the server, for example to `C:\Tools\HyperV-Node-Setup`. The folder must hold at least:
   - `Setup-HyperVNode.ps1`, the launcher
   - the folder `HyperVNode`, which holds the work. It must stay next to the launcher.
   - `REPORT-TEMPLATE.html`, the page that phase 4 fills in
   - `HyperV-Node.example.json`, the example of the settings file (way 2)

   Copy the whole folder, not the script alone. Without the folder `HyperVNode` the script stops at once with the message that the folder is not next to it. Without `REPORT-TEMPLATE.html` phase 4 warns and writes no report page.
3. Open PowerShell as Administrator: Start > type PowerShell > right-click > Run as administrator.
4. Change to the folder:

```powershell
cd C:\Tools\HyperV-Node-Setup
```

5. Allow the script to run in this session:

```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
```

If the folder was unzipped from a zip file that was still blocked, unblock its files once, in the folder: `Get-ChildItem -Recurse | Unblock-File`.

The wizard writes its files next to the script (see the chapter on the files). Use a folder where you may write. The log of a run goes to the TEMP folder when the script folder cannot be written.
