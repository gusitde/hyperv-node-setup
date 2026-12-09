# The certificate of the iDRAC. An iDRAC carries a certificate that it signed itself, unless it was
# given one: Windows cannot say whose it is. The wizard shows its SHA-256 fingerprint and asks.
# After a yes it talks only to the computer that shows that same certificate, in this run. Nothing
# is added to the certificate stores of Windows, and no other connection of this server is touched:
# the check below is given to the wizard's own requests only (Idrac/Request.ps1).

# The check, in C#: Windows calls it while the connection is made, on a thread that runs no
# PowerShell. It keeps the fingerprint it saw and what Windows said about the certificate, and
# lets the connection through when Windows trusts the certificate or it is the accepted one.
$script:CertPinSource = @'
using System;
using System.Net.Security;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
public static class HvnCertPin
{
    public static string Seen = "";
    public static string Errors = "";
    public static string Allowed = "";
    public static bool Check(object sender, X509Certificate cert, X509Chain chain, SslPolicyErrors errors)
    {
        if (cert == null) { return false; }
        using (SHA256 sha = SHA256.Create())
        {
            Seen = BitConverter.ToString(sha.ComputeHash(cert.GetRawCertData())).Replace("-", "");
        }
        Errors = errors.ToString();
        if (errors == SslPolicyErrors.None) { return true; }
        return Allowed.Length > 0 && string.Equals(Seen, Allowed, StringComparison.OrdinalIgnoreCase);
    }
    public static RemoteCertificateValidationCallback Callback
    {
        get { return new RemoteCertificateValidationCallback(Check); }
    }
}
'@

# Loads the check, once in a session of PowerShell. Throws with a plain sentence when this server
# does not let PowerShell compile it (a server locked down to Constrained Language Mode).
function Initialize-CertPin {
    if ('HvnCertPin' -as [type]) { return }
    try { Add-Type -TypeDefinition $script:CertPinSource -Language CSharp -ErrorAction Stop }
    catch { throw "the check of the iDRAC's certificate could not be loaded on this server ($(("$($_.Exception.Message)" -split "`r?`n")[0]))" }
}

# What the check holds: @{ Seen; Errors }, the fingerprint of the last certificate it saw and what
# Windows said about it (None: Windows trusts it).
function Get-CertPinSeen {
    return @{ Seen = "$([HvnCertPin]::Seen)"; Errors = "$([HvnCertPin]::Errors)" }
}

# Sets the one certificate that is let through, by its fingerprint; '' lets none through that
# Windows does not trust. What the check saw before is forgotten.
function Set-CertPinAllowed {
    param([string]$Print)
    [HvnCertPin]::Allowed = "$Print"
    [HvnCertPin]::Seen = ''
    [HvnCertPin]::Errors = ''
}

# The certificate that the computer at the place of the session shows: @{ Seen; Errors }. One
# request is sent for it, to the start page of the Redfish service, which asks for no sign-in.
function Read-IdracCertificate {
    param($Session)
    Initialize-CertPin
    Set-CertPinAllowed -Print ''
    $null = Invoke-IdracRequest -Session $Session -Path '/redfish/v1'
    return (Get-CertPinSeen)
}

# A fingerprint as it is shown: pairs with a colon between them.
function Format-CertPrint {
    param([string]$Print)
    return ("$Print" -replace '(..)(?=.)', '$1:')
}

# Shows the fingerprint of the iDRAC's certificate and asks. Returns '' to go on, or the reason to
# stop. A certificate that Windows trusts is not asked.
function Confirm-IdracCertificate {
    param($Session)
    $cert = Read-IdracCertificate -Session $Session
    $where = "$($Session.Address):$($Session.Port)"
    if (-not $cert.Seen) { return "the computer at $where showed no certificate (no HTTPS service answers there)" }
    if ($cert.Errors -eq 'None') { Write-Line 'OK' 'Windows trusts the certificate of the iDRAC.'; return '' }
    $why = @("Windows cannot check this certificate ($($cert.Errors)): an iDRAC signs its own unless it was given one.",
        "SHA-256 fingerprint: $(Format-CertPrint $cert.Seen)",
        "The same fingerprint is in the certificate that a browser shows on the iDRAC's own page: compare the two where you can.",
        'After a yes the wizard talks only to the computer that shows this certificate, in this run. Nothing is saved, and',
        'the certificates that Windows trusts are not changed.')
    if (-not (Read-YesNo -Question "Go on with this certificate of the iDRAC at $where`?" -Why $why)) { return 'its certificate was not accepted' }
    Set-CertPinAllowed -Print $cert.Seen
    return ''
}
