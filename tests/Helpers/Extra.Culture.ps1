# A server in another language: the culture of the running thread is changed for one scriptblock and always put back.
# ASCII only.

function global:Invoke-HVInCulture {
    param([string]$Culture, [scriptblock]$Script)
    $thread = [System.Threading.Thread]::CurrentThread
    $old = $thread.CurrentCulture
    try {
        $thread.CurrentCulture = [System.Globalization.CultureInfo]::GetCultureInfo($Culture)
        return (& $Script)
    }
    finally { $thread.CurrentCulture = $old }
}

# The year of today as four digits, the way the invariant calendar writes it (the Thai calendar says 2569).
function global:Get-HVThisYear {
    return (Get-Date).ToString('yyyy', [System.Globalization.CultureInfo]::InvariantCulture)
}
