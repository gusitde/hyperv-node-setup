# The server that hands the install image to the iDRAC, on this server, for the time of one install. An iDRAC
# reads a virtual drive piece by piece, so the server answers requests for a part of the file. It serves one file,
# under a path that holds a word made for this run, to the addresses that are named and to no other, and it takes
# the sign of life of the new system on the same path. A request for probe.iso on that path is counted and refused
# (404): it proves that the iDRAC reaches this server, before the image is built. It is written in C#, because
# Windows calls it on threads that run no PowerShell. Nothing is kept after the run.

$script:MediaServerSource = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Threading;
public class HvnMediaServer
{
    private readonly HttpListener listener = new HttpListener();
    private readonly string file;
    private readonly string token;
    private readonly HashSet<string> allowed = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
    private readonly object gate = new object();
    private long served;
    private long reached;
    private long requests;
    private long refused;
    private long probed;
    private DateTime last = DateTime.MinValue;
    private string turned = "";
    private readonly List<string> signs = new List<string>();

    public HvnMediaServer(string prefix, string file, string token, string[] allowed)
    {
        this.file = file;
        this.token = token;
        foreach (string one in allowed) { this.allowed.Add(one); }
        this.listener.Prefixes.Add(prefix);
    }
    public long Served { get { return Interlocked.Read(ref served); } }
    public long Reached { get { return Interlocked.Read(ref reached); } }
    public long Requests { get { return Interlocked.Read(ref requests); } }
    public long Refused { get { return Interlocked.Read(ref refused); } }
    public long Probed { get { return Interlocked.Read(ref probed); } }
    public DateTime LastUtc { get { lock (gate) { return last; } } }
    public string[] Signs { get { lock (gate) { return signs.ToArray(); } } }
    public string LastRefused { get { lock (gate) { return turned; } } }

    public void Start()
    {
        listener.Start();
        Thread loop = new Thread(Run);
        loop.IsBackground = true;
        loop.Start();
    }
    public void Stop()
    {
        try { listener.Stop(); listener.Close(); } catch (Exception) { }
    }
    private void Run()
    {
        while (listener.IsListening)
        {
            HttpListenerContext context;
            try { context = listener.GetContext(); } catch (Exception) { return; }
            ThreadPool.QueueUserWorkItem(delegate { Answer(context); });
        }
    }
    private void Answer(HttpListenerContext context)
    {
        try
        {
            string from = context.Request.RemoteEndPoint.Address.ToString();
            if (allowed.Count > 0 && !allowed.Contains(from))
            {
                Interlocked.Increment(ref refused);
                lock (gate) { turned = from; }
                context.Response.StatusCode = 403;
                return;
            }
            string path = context.Request.Url.AbsolutePath;
            bool probe = string.Equals(path, "/" + token + "/probe.iso", StringComparison.Ordinal);
            if (probe) { Interlocked.Increment(ref probed); context.Response.StatusCode = 404; return; }
            if (string.Equals(path, "/" + token + "/alive", StringComparison.Ordinal)) { Note(context); return; }
            if (!string.Equals(path, "/" + token + "/media.iso", StringComparison.Ordinal)) { context.Response.StatusCode = 404; return; }
            Send(context);
        }
        catch (Exception) { try { context.Response.StatusCode = 503; } catch (Exception) { } }
        finally { try { context.Response.Close(); } catch (Exception) { } }
    }
    private void Note(HttpListenerContext context)
    {
        string text = context.Request.Url.Query;
        if (text.Length > 600) { text = text.Substring(0, 600); }
        lock (gate) { if (signs.Count < 50) { signs.Add(context.Request.RemoteEndPoint.Address + " " + text); } }
        context.Response.StatusCode = 200;
    }
    private void Send(HttpListenerContext context)
    {
        long size = new FileInfo(file).Length;
        long start = 0;
        long end = size - 1;
        bool part = false;
        string range = context.Request.Headers["Range"];
        if (range != null && range.StartsWith("bytes=", StringComparison.OrdinalIgnoreCase))
        {
            string[] ends = range.Substring(6).Split('-');
            long from;
            long to;
            if (ends.Length == 2 && long.TryParse(ends[0], out from))
            {
                start = from;
                if (ends[1].Length > 0 && long.TryParse(ends[1], out to)) { end = Math.Min(to, size - 1); }
                part = true;
            }
        }
        if (start < 0 || start > end) { context.Response.StatusCode = 416; context.Response.AddHeader("Content-Range", "bytes */" + size); return; }
        long length = end - start + 1;
        context.Response.AddHeader("Accept-Ranges", "bytes");
        context.Response.ContentType = "application/octet-stream";
        context.Response.ContentLength64 = length;
        if (part) { context.Response.StatusCode = 206; context.Response.AddHeader("Content-Range", "bytes " + start + "-" + end + "/" + size); }
        Interlocked.Increment(ref requests);
        lock (gate) { last = DateTime.UtcNow; }
        if (string.Equals(context.Request.HttpMethod, "HEAD", StringComparison.OrdinalIgnoreCase)) { return; }
        byte[] buffer = new byte[1048576];
        using (FileStream stream = new FileStream(file, FileMode.Open, FileAccess.Read, FileShare.Read))
        {
            stream.Seek(start, SeekOrigin.Begin);
            long left = length;
            while (left > 0)
            {
                int got = stream.Read(buffer, 0, (int)Math.Min(buffer.Length, left));
                if (got <= 0) { break; }
                context.Response.OutputStream.Write(buffer, 0, got);
                left -= got;
                Interlocked.Add(ref served, got);
                long at = start + (length - left) - 1;
                long seen = Interlocked.Read(ref reached);
                while (at > seen && Interlocked.CompareExchange(ref reached, at, seen) != seen) { seen = Interlocked.Read(ref reached); }
                lock (gate) { last = DateTime.UtcNow; }
            }
        }
    }
}
'@

# Loads the server, once in a session of PowerShell.
function Initialize-MediaServer {
    if ('HvnMediaServer' -as [type]) { return }
    try { Add-Type -TypeDefinition $script:MediaServerSource -Language CSharp -ErrorAction Stop }
    catch { throw "the server for the install image could not be loaded on this server ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
}

# A port of this server that nothing listens on, between 47000 and 47999.
function Get-ChapterTwoFreePort {
    foreach ($try in 1..40) {
        $port = Get-Random -Minimum 47000 -Maximum 48000
        $probe = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $port)
        try { $probe.Start(); $probe.Stop(); return $port } catch { $null = $_ }
    }
    throw 'no free port was found on this server between 47000 and 47999'
}

# Opens the server for one image, and one port of the firewall of this server for the addresses that are named
# and no other. $Address: the address of this server that the iDRAC reads from. $Allowed: the iDRAC, and the
# address that the new system gets. The file need not be there yet: it is read when it is asked for. Returns
# @{ Server; Port; Rule; Url; Alive; Probe }: Url is what the iDRAC is given, Alive what the new system calls,
# Probe what the iDRAC is offered first to prove that it reaches this server.
function Open-ChapterTwoMediaServer {
    param([string]$File, [string]$Address, [string[]]$Allowed)
    Initialize-MediaServer
    $port = Get-ChapterTwoFreePort
    $word = [guid]::NewGuid().ToString('N')
    $server = New-Object HvnMediaServer("http://+:$port/", $File, $word, [string[]]@($Allowed))
    $server.Start()
    $rule = "HyperV-Node-Setup install image (port $port)"
    $open = @{ DisplayName = $rule; Direction = 'Inbound'; Action = 'Allow'; Protocol = 'TCP'; LocalPort = $port; RemoteAddress = @($Allowed) }
    try { $null = New-NetFirewallRule @open -ErrorAction Stop }
    catch { $server.Stop(); throw "the port $port could not be opened in the firewall of this server ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
    $base = "http://${Address}:$port/$word"
    return @{ Server = $server; Port = $port; Rule = $rule; Url = "$base/media.iso"; Alive = "$base/alive"; Probe = "$base/probe.iso" }
}

# Removes the firewall rule of one port: the rule of a run that was closed with its window, and left it.
function Close-ChapterTwoMediaRule {
    param([int]$Port)
    Remove-NetFirewallRule -DisplayName "HyperV-Node-Setup install image (port $Port)" -ErrorAction SilentlyContinue
}

# Closes the server and the port of the firewall again.
function Close-ChapterTwoMediaServer {
    param($Media)
    if (-not $Media) { return }
    try { $Media.Server.Stop() } catch { $null = $_ }
    Remove-NetFirewallRule -DisplayName "$($Media.Rule)" -ErrorAction SilentlyContinue
}
