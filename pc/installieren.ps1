# Spielt Ascend auf das angeschlossene iPhone. Läuft mit Windows PowerShell 5.1.
# Anmeldung und Signieren macht plumesign (github.com/bitxeno/PlumeImpactor), das Passwort geht nur an Apple.
param([switch]$Probe)
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$tool = Join-Path $here 'plumesign.exe'
$ipa = Join-Path $here 'Ascend.ipa'
$log = Join-Path $here 'Protokoll.txt'
$base = $env:LOCALAPPDATA
if (-not $base) { $base = $here }
# Eigener Ordner für die Anmeldung, getrennt von anderen Programmen
$env:APPDATA = Join-Path $base 'Ascend'
$env:RUST_LOG = 'info'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
$accounts = Join-Path (Join-Path $env:APPDATA 'PlumeImpactor') 'accounts.json'
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText($log, "Ascend installieren, $(Get-Date -Format 'dd.MM.yyyy HH:mm')`r`n", $utf8)

function Say([string]$t, [string]$c = 'Gray') { Write-Host "  $t" -ForegroundColor $c }
function Note([string]$t) { [IO.File]::AppendAllText($log, "$t`r`n", $utf8) }

function Start-Tool([string]$arguments) {
    Note "> plumesign $($arguments -replace '\S+@\S+', '***')"
    $i = New-Object System.Diagnostics.ProcessStartInfo
    $i.FileName = $tool
    $i.Arguments = $arguments
    $i.WorkingDirectory = $here
    $i.UseShellExecute = $false
    $i.RedirectStandardInput = $true
    $i.RedirectStandardOutput = $true
    $i.RedirectStandardError = $true
    $i.StandardOutputEncoding = $utf8
    $i.StandardErrorEncoding = $utf8
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $i
    [void]$p.Start()
    return $p
}

function Send-Line($p, [string]$t) {
    $b = $utf8.GetBytes($t + "`n")
    $p.StandardInput.BaseStream.Write($b, 0, $b.Length)
    $p.StandardInput.BaseStream.Flush()
}

# Liest die Ausgabe Zeile für Zeile und gibt Ergebnis und Zeilen zurück
function Read-Tool($p, [scriptblock]$each) {
    $out = $p.StandardOutput.ReadToEndAsync()
    $lines = New-Object System.Collections.ArrayList
    while ($null -ne ($l = $p.StandardError.ReadLine())) {
        [void]$lines.Add($l)
        Note $l
        if ($each) { & $each $p $l }
    }
    $p.WaitForExit()
    $rest = $out.Result
    return New-Object PSObject -Property @{ Ok = ($p.ExitCode -eq 0); Lines = @($lines); Out = $rest }
}

function Find-Phone {
    while ($true) {
        $r = Read-Tool (Start-Tool 'device-id') $null
        $found = @($r.Out -split "`r?`n" | Where-Object { $_ -match '^[0-9A-Fa-f-]{20,}' })
        $usb = @($found | Where-Object { $_ -match 'USB' })
        if ($usb.Count) { return ($usb[0] -split ' ')[0] }
        if ($found.Count) { return ($found[0] -split ' ')[0] }
        Say 'Ich finde dein iPhone nicht. Steck das Kabel ein und entsperr das iPhone.' 'Yellow'
        Say 'Fragt es, ob du dem Computer vertraust, tipp auf "Vertrauen".'
        if ($Probe) { return $null }
        [void](Read-Host '  Dann hier Enter drücken')
    }
}

function Connect-Apple {
    Write-Host ''
    Say 'Melde dich mit deiner Apple-ID an, derselben wie bei iloader.' 'White'
    do { $mail = (Read-Host '  Apple-ID (E-Mail)').Trim().ToLower() } until ($mail -match '^[^\s"@]+@[^\s"@]+\.[^\s"@]+$')
    $secret = Read-Host '  Passwort (du siehst beim Tippen nur Sterne)' -AsSecureString
    Say 'Melde an ...'
    $p = Start-Tool "account login -u `"$mail`""
    Send-Line $p (New-Object System.Net.NetworkCredential('', $secret)).Password
    $r = Read-Tool $p {
        param($q, $l)
        if ($l -match 'Enter the code|Enter 2FA code') {
            Write-Host ''
            Say 'Auf deinem iPhone erscheint jetzt ein Code. Tipp dort auf "Erlauben".' 'White'
            $code = (Read-Host '  Code').Trim() -replace '\s', ''
            Send-Line $q $code
            Say 'Prüfe den Code ...'
        }
    }
    if ($r.Ok) { Say 'Angemeldet.' 'Green'; return $true }
    $why = [string](@($r.Lines | Where-Object { $_ -match '^Error|ERROR' })[-1])
    if ($why -match '-20101|-22406|password') { Say 'E-Mail oder Passwort stimmt nicht.' 'Yellow' }
    elseif ($why -match '2FA|-21669') { Say 'Der Code war falsch.' 'Yellow' }
    else { Say "Apple hat die Anmeldung abgelehnt: $($why -replace '^Error:\s*', '')" 'Yellow' }
    return $false
}

function Install-Ascend([string]$phone, [string]$more) {
    Write-Host ''
    Say 'Bereite Ascend vor. Lass das iPhone am Kabel und entsperrt.' 'White'
    $p = Start-Tool ("sign --package `"$ipa`" --apple-id --register-and-install --udid $phone $more").Trim()
    $r = Read-Tool $p {
        param($q, $l)
        if ($l -match 'Installation progress: (\d+)') { Write-Host -NoNewline ("`r  Installiere ... {0} %   " -f $Matches[1]) -ForegroundColor Gray }
    }
    Write-Host ''
    return $r
}

# Zertifikate sind bei Apple begrenzt. Was gelöscht wird, entscheidest du.
function Select-Certificate($lines) {
    $list = @()
    foreach ($l in $lines) {
        if ($l -match 'could be revoked: `(.*?)` \(serial `(.*?)`, expires (.*?), machine `(.*?)`\)') {
            $list += New-Object PSObject -Property @{ Serial = $Matches[2]; Machine = $Matches[4] }
        }
    }
    if (-not $list.Count) { return $null }
    Write-Host ''
    Say 'Apple erlaubt nur wenige Zertifikate gleichzeitig, eins muss dafür weg.' 'White'
    Say 'Apps, die damit aufgespielt wurden, starten danach nicht mehr.'
    for ($k = 0; $k -lt $list.Count; $k++) {
        $hint = ''
        if ($list[$k].Machine -eq 'iloader') { $hint = '  (von heute, damit läuft nur Ascend, das kannst du nehmen)' }
        Say ("{0}: {1}{2}" -f ($k + 1), $list[$k].Machine, $hint)
    }
    $n = 0
    $a = (Read-Host '  Welche Nummer? (Enter bricht ab)').Trim()
    if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $list.Count) { return $list[$n - 1].Serial }
    return $null
}

function Main {
    Write-Host ''
    Say 'Ascend auf dein iPhone spielen' 'White'
    Say 'Deine Daten in der App bleiben dabei erhalten.'
    $phone = Find-Phone
    if (-not $phone) { return $false }
    Say 'iPhone gefunden.' 'Green'
    $known = (Test-Path $accounts) -and ((Get-Content -Raw $accounts) -match 'xcode_gs_token')
    if (-not $known) { for ($i = 0; $i -lt 3; $i++) { if (Connect-Apple) { $known = $true; break } } }
    if (-not $known) { return $false }
    $more = ''
    for ($i = 0; $i -lt 4; $i++) {
        $r = Install-Ascend $phone $more
        $all = $r.Lines -join "`n"
        if ($r.Ok -and $all -match 'Installation complete') { return $true }
        if ($all -match 'certificate_reset_required') {
            $serial = Select-Certificate $r.Lines
            if (-not $serial) { return $false }
            $more = "--revoke-certificate $serial"
            continue
        }
        if ($all -match 'session has expired|error 1100|Please log in|HTTP Some\(401\)|error 401') {
            Say 'Deine Anmeldung ist abgelaufen.' 'Yellow'
            if (-not (Connect-Apple)) { return $false }
            continue
        }
        $why = [string](@($r.Lines | Where-Object { $_ -match '^Error|ERROR' })[-1])
        Say "Das hat nicht geklappt: $($why -replace '^Error:\s*', '')" 'Yellow'
        return $false
    }
    return $false
}

$ok = $false
try { $ok = Main } catch { Note "FEHLER $($_.Exception.Message)"; Say "Fehler: $($_.Exception.Message)" 'Yellow' }
Write-Host ''
if ($ok) {
    Note 'FERTIG'
    Say 'Fertig! Ascend ist auf deinem iPhone.' 'Green'
    Say ("Spätestens am {0} hier wieder doppelklicken, sonst läuft die App ab." -f (Get-Date).AddDays(6).ToString('dd.MM.'))
} else {
    Note 'ABGEBROCHEN'
    Say 'Nicht fertig geworden. Schreib Claude, dann schaut er ins Protokoll.' 'Yellow'
}
Write-Host ''
if (-not $Probe) { [void](Read-Host '  Enter schließt das Fenster') }
