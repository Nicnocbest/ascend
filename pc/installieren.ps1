# Spielt Ascend auf das angeschlossene iPhone. Läuft mit Windows PowerShell 5.1.
# Anmeldung und Signieren macht plumesign (github.com/bitxeno/PlumeImpactor), das Passwort geht nur an Apple.
# -Health: mit neuer Anmeldung, damit Ascend an Apple Health darf
# -Still: läuft ohne Fragen, für das automatische Verlängern
param([switch]$Probe, [switch]$Still, [switch]$Health)
$ErrorActionPreference = 'Stop'
$me = $MyInvocation.MyCommand.Path
$here = Split-Path -Parent $me
$tool = Join-Path $here 'plumesign.exe'
# plumesign mit einem Befehl mehr: schaltet Apple Health frei, ohne dass es dafür ein Zertifikat braucht
$opener = Join-Path $here 'freischalten.exe'
$ipa = Join-Path $here 'Ascend.ipa'
$log = Join-Path $here $(if ($Still) { 'Protokoll automatisch.txt' } else { 'Protokoll.txt' })
$stamp = Join-Path $here 'Zuletzt.txt'
$task = 'Ascend verlaengern'
$base = $env:LOCALAPPDATA
if (-not $base) { $base = $here }
$iloader = Join-Path (Join-Path $base 'iloader') 'iloader.exe'
$roaming = $env:APPDATA
# Eigener Ordner für die Anmeldung, getrennt von anderen Programmen
$env:APPDATA = Join-Path $base 'Ascend'
$env:RUST_LOG = 'info'
New-Item -ItemType Directory -Force -Path $env:APPDATA | Out-Null
$accounts = Join-Path (Join-Path $env:APPDATA 'PlumeImpactor') 'accounts.json'
$utf8 = New-Object System.Text.UTF8Encoding($false)
# Hat Apple die Anmeldung beim letzten Mal abgewiesen und die Kennung liegt noch da? Dann muss sie erst weg.
$last = if (Test-Path $log) { [IO.File]::ReadAllText($log) } else { '' }
$stale = $last -match '-29004' -and $last -notmatch 'anisette remove'
$refused = $false
$way = ''
[IO.File]::WriteAllText($log, "Ascend installieren, $(Get-Date -Format 'dd.MM.yyyy HH:mm')`r`n", $utf8)

function Say([string]$t, [string]$c = 'Gray') { if ($Still) { Note $t } else { Write-Host "  $t" -ForegroundColor $c } }
# Im Protokoll steht nie eine E-Mail-Adresse
$mask = '[^\s''"]+@[^\s''"]+'
function Note([string]$t) { [IO.File]::AppendAllText($log, ($t -replace $mask, '***') + "`r`n", $utf8) }

function Start-Tool([string]$arguments, [string]$exe = $tool) {
    Note "> $([IO.Path]::GetFileNameWithoutExtension($exe)) $arguments"
    $i = New-Object System.Diagnostics.ProcessStartInfo
    $i.FileName = $exe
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

function Get-Phone {
    $r = Read-Tool (Start-Tool 'device-id') $null
    $found = @($r.Out -split "`r?`n" | Where-Object { $_ -match '^[0-9A-Fa-f-]{20,}' })
    $usb = @($found | Where-Object { $_ -match 'USB' })
    if ($usb.Count) { return ($usb[0] -split ' ')[0] }
    if ($found.Count) { return ($found[0] -split ' ')[0] }
    return $null
}

function Find-Phone {
    while ($true) {
        $id = Get-Phone
        if ($id) { return $id }
        Say 'Ich finde dein iPhone nicht. Steck das Kabel ein und entsperr das iPhone.' 'Yellow'
        Say 'Fragt es, ob du dem Computer vertraust, tipp auf "Vertrauen".'
        if ($Probe) { return $null }
        [void](Read-Host '  Dann hier Enter drücken')
    }
}

# Apple merkt sich, welche Gerätekennung es abgewiesen hat. Der Hersteller von plumesign empfiehlt dann, sie zu löschen
# und sich neu anzumelden. Das Passwort hat Apple bis dahin noch gar nicht geprüft.
function Clear-Identity([string]$mail) { [void](Read-Tool (Start-Tool "anisette remove -u `"$mail`"") $null) }

function Connect-Apple {
    Write-Host ''
    Say 'Melde dich mit deiner Apple-ID an, derselben wie bei iloader.' 'White'
    do { $mail = (Read-Host '  Apple-ID (E-Mail)').Trim().ToLower() } until ($mail -match '^[^\s"@]+@[^\s"@]+\.[^\s"@]+$')
    $secret = Read-Host '  Passwort (du siehst beim Tippen nur Sterne)' -AsSecureString
    if ($stale) { Clear-Identity $mail; $script:stale = $false }
    for ($n = 1; ; $n++) {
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
        if ($why -notmatch '-29004|environment mismatch') { break }
        Clear-Identity $mail
        Say 'Apple hat die Anmeldung abgewiesen, noch bevor dein Passwort geprüft wurde.' 'Yellow'
        Say 'Das passiert zurzeit etwa jedes zweite Mal und liegt nicht an dir.'
        if ($n -ge 3 -or (Read-Host '  Enter versucht es nochmal, mit "n" hörst du auf').Trim() -match '^n') { $script:refused = $true; return $false }
    }
    if ($why -match '-20101|-22406|password') { Say 'E-Mail oder Passwort stimmt nicht.' 'Yellow' }
    elseif ($why -match '2FA|-21669') { Say 'Der Code war falsch.' 'Yellow' }
    else { Say "Apple hat die Anmeldung abgelehnt: $($why -replace '^Error:\s*', '')" 'Yellow' }
    return $false
}

function Install-Ascend([string]$phone, [string]$more) {
    Say 'Bereite Ascend vor. Lass das iPhone am Kabel und entsperrt.' 'White'
    $p = Start-Tool ("sign --package `"$ipa`" --apple-id --register-and-install --udid $phone $more").Trim()
    $r = Read-Tool $p {
        param($q, $l)
        if (-not $Still -and $l -match 'Installation progress: (\d+)') { Write-Host -NoNewline ("`r  Installiere ... {0} %   " -f $Matches[1]) -ForegroundColor Gray }
    }
    if (-not $Still) { Write-Host '' }
    return $r
}

# Zertifikate sind bei Apple begrenzt. Was gelöscht wird, entscheidest du.
# Die von Xcode ("Apple Development") kann plumesign nicht löschen, deshalb stehen sie nicht zur Wahl.
$failed = @()
function Select-Certificate($lines) {
    $list = @()
    foreach ($l in $lines) {
        if ($l -match 'could be revoked: `(.*?)` \(serial `(.*?)`, expires (.*?), machine `(.*?)`\)') {
            $one = New-Object PSObject -Property @{ Name = $Matches[1]; Serial = $Matches[2]; Machine = $Matches[4]; Made = $null }
            # Ein Zertifikat gilt genau ein Jahr
            if ($Matches[3] -match '(\d{4})-(\d\d)-(\d\d)T') { $one.Made = New-Object DateTime(([int]$Matches[1] - 1), [int]$Matches[2], [int]$Matches[3]) }
            if ($one.Name -notmatch '^Apple Development' -and $failed -notcontains $one.Serial) { $list += $one }
        }
    }
    if (-not $list.Count) { Say 'Apple erlaubt kein weiteres Zertifikat, und von den vorhandenen lässt sich keins löschen.' 'Yellow'; return $null }
    Write-Host ''
    Say 'Apple erlaubt nur wenige Zertifikate gleichzeitig, eins muss dafür weg.' 'White'
    Say 'Apps, die damit aufgespielt wurden, starten danach nicht mehr.'
    for ($k = 0; $k -lt $list.Count; $k++) {
        $c = $list[$k]
        $text = $c.Machine
        if ($c.Made) { $text += ", vom $($c.Made.ToString('dd.MM.yyyy'))" }
        if ($c.Machine -eq 'iloader') { $text += '  (damit ist Ascend aufgespielt, das kommt gleich neu. Ohrwurm vielleicht auch)' }
        elseif ($c.Made -and ((Get-Date) - $c.Made).TotalDays -gt 8) { $text += '  (Apps davon sind meist schon abgelaufen, sie halten nur 7 Tage)' }
        Say ("{0}: {1}" -f ($k + 1), $text)
    }
    # Was beim Warten getippt wurde, darf hier nicht als Antwort gelten
    try { $Host.UI.RawUI.FlushInputBuffer() } catch { }
    $n = 0
    $a = (Read-Host '  Welche Nummer? (Enter bricht ab)').Trim()
    if ([int]::TryParse($a, [ref]$n) -and $n -ge 1 -and $n -le $list.Count) { return $list[$n - 1].Serial }
    return $null
}

function Test-Login { return (Test-Path $accounts) -and ((Get-Content -Raw $accounts) -match 'xcode_gs_token') }

# Tage seit dem letzten Aufspielen
function Get-Age {
    if (-not (Test-Path $stamp)) { return 99 }
    $t = [datetime]::MinValue
    if (-not [datetime]::TryParseExact(([IO.File]::ReadAllText($stamp)).Trim(), 's', [Globalization.CultureInfo]::InvariantCulture, 'None', [ref]$t)) { return 99 }
    return ((Get-Date) - $t).TotalDays
}

function Set-Stamp { [IO.File]::WriteAllText($stamp, (Get-Date).ToString('s'), $utf8) }

# Läuft im Hintergrund: verlängert, sobald das iPhone da ist und die letzten drei Tage nichts war
function Update-Quiet {
    $age = Get-Age
    if ($age -lt 3) { Note 'Noch frisch, nichts zu tun'; return }
    if (-not (Test-Login)) { Note 'Keine Anmeldung gespeichert'; return }
    $phone = Get-Phone
    if (-not $phone) {
        Note 'iPhone nicht verbunden'
        if ($age -ge 6 -and $age -lt 8) { Show-Hint 'Ascend läuft bald ab. Steck dein iPhone kurz an den PC, dann wird es verlängert.' }
        return
    }
    $r = Install-Ascend $phone ''
    $all = $r.Lines -join "`n"
    if ($r.Ok -and $all -match 'Installation complete') { Set-Stamp; Note 'FERTIG'; return }
    Note 'ABGEBROCHEN'
    if ($age -ge 5) { Show-Hint 'Ascend ließ sich nicht verlängern. Mach einen Doppelklick auf "Ascend installieren".' }
}

function Show-Hint([string]$t) {
    Note "Hinweis: $t"
    if ($Probe) { return }
    try { [void](New-Object -ComObject WScript.Shell).Popup($t, 600, 'Ascend', 64) } catch { Note "Hinweis ging nicht: $($_.Exception.Message)" }
}

function Test-Renew { return [bool](Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue) }

# Eine Aufgabe in Windows, die dreimal am Tag nachsieht. Braucht keine Administratorrechte.
function Set-Renew([bool]$on) {
    if (-not $on) { Unregister-ScheduledTask -TaskName $task -Confirm:$false; return }
    $do = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$me`" -Still"
    $when = @('16:00', '19:00', '21:30' | ForEach-Object { New-ScheduledTaskTrigger -Daily -At $_ })
    $how = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 15)
    [void](Register-ScheduledTask -TaskName $task -Action $do -Trigger $when -Settings $how -Description 'Verlängert Ascend auf dem iPhone, bevor es nach 7 Tagen abläuft.' -Force)
}

function Ask-Renew {
    try {
        if (Test-Renew) {
            Say 'Dein PC verlängert Ascend von selbst, wenn das iPhone am Kabel hängt.' 'White'
            if ((Read-Host '  Enter schließt das Fenster. Mit "aus" schaltest du das Verlängern ab').Trim() -eq 'aus') { Set-Renew $false; Note 'Automatik aus' }
            return
        }
        Say 'Ascend läuft mit deiner kostenlosen Apple-ID immer nur 7 Tage.' 'White'
        Say 'Dein PC kann es selbst verlängern, sobald das iPhone am Kabel hängt.'
        $a = (Read-Host '  Soll er das machen? (j oder n)').Trim().ToLower()
        if ($a -match '^(j|y)') { Set-Renew $true; Note 'Automatik an'; Say 'Eingerichtet. Du musst nichts mehr tun.' 'Green' }
        else { Note 'Automatik nein'; Say ("Dann bis spätestens {0} hier wieder doppelklicken." -f (Get-Date).AddDays(6).ToString('dd.MM.')) }
    } catch {
        Note "Automatik ging nicht: $($_.Exception.Message)"
        Say ("Das ging nicht. Bis spätestens {0} hier wieder doppelklicken." -f (Get-Date).AddDays(6).ToString('dd.MM.')) 'Yellow'
    }
    [void](Read-Host '  Enter schließt das Fenster')
}

# iloader hat schon ein Zertifikat, darf Apple Health aber nicht selbst beantragen. Ist es für Ascend einmal frei, übernimmt iloader es.
function Grant-Health {
    if (-not (Test-Path $opener)) { return $false }
    Say 'Schalte Apple Health für Ascend frei ...' 'White'
    $r = Read-Tool (Start-Tool 'account allow -i de.nicnocc.ascend -e com.apple.developer.healthkit' $opener) $null
    if ($r.Ok) { Say 'Apple Health ist frei.' 'Green'; return $true }
    Say 'Apple hat es nicht freigeschaltet.' 'Yellow'
    return $false
}

# In iloader ist die Anmeldung schon gespeichert
function Open-Iloader {
    Note 'Weg: iloader'
    $copied = $false
    try { Set-Clipboard -Value $ipa; $copied = $true } catch { Note "Zwischenablage ging nicht: $($_.Exception.Message)" }
    $env:APPDATA = $roaming
    Remove-Item Env:RUST_LOG -ErrorAction SilentlyContinue
    Start-Process $iloader
    Write-Host ''
    Say 'iloader geht jetzt auf. Klick dort:' 'White'
    Say '1. "Sign in"'
    if ($copied) { Say '2. "Import IPA". Im neuen Fenster drückst du Strg+V und dann Enter.' }
    else { Say '2. "Import IPA". Such dann im Ordner Ascend\Programm die Datei Ascend.ipa.' }
    Say 'Steht da "Operation completed", läuft Ascend wieder 7 Tage.'
    Write-Host ''
    if (-not $Probe) { [void](Read-Host '  Enter schließt das Fenster') }
}

function Main {
    $phone = Find-Phone
    if (-not $phone) { return $false }
    Say 'iPhone gefunden.' 'Green'
    $known = Test-Login
    if (-not $known) { for ($i = 0; $i -lt 3 -and -not $refused; $i++) { if (Connect-Apple) { $known = $true; break } } }
    if (-not $known) { return $false }
    $more = ''
    $freed = $false
    # So lange wartet es zwischen den Versuchen, zusammen gut 20 Minuten
    $pause = @(if ($env:PROBE_PAUSE) { 1, 1, 1 } else { 60, 60, 120, 180, 300, 300, 300 })
    for ($i = 0; $i -lt 8; $i++) {
        $r = Install-Ascend $phone $more
        $all = $r.Lines -join "`n"
        if ($r.Ok -and $all -match 'Installation complete') { return $true }
        if ($all -match 'certificate_reset_required') {
            # Kein Platz für ein eigenes Zertifikat. iloader hat schon eins, dann muss auch keins weg.
            if ((Test-Path $iloader) -and (Grant-Health)) { $script:way = 'iloader'; return $false }
            # Eins ist schon gelöscht, Apple zählt es aber noch mit: warten statt noch eins zu löschen
            if ($all -match 'Revoked certificate with serial') { $freed = $true }
            if ($freed -and $pause.Count) {
                Say ("Das alte Zertifikat ist gelöscht, Apple zählt es aber noch mit. Nächster Versuch um {0}." -f (Get-Date).AddSeconds($pause[0]).ToString('HH:mm'))
                Start-Sleep -Seconds $pause[0]
                $pause = @($pause | Select-Object -Skip 1)
                $more = ''
                $i--
                continue
            }
            $serial = Select-Certificate $r.Lines
            if (-not $serial) { return $false }
            $more = "--revoke-certificate $serial"
            continue
        }
        if ($all -match 'Failed to revoke certificate (\w+)') {
            $script:failed += $Matches[1]
            $more = ''
            Say 'Dieses Zertifikat lässt sich nicht löschen, nimm ein anderes.' 'Yellow'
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

if ($Still) {
    try { Update-Quiet } catch { Note "FEHLER $($_.Exception.Message)" }
    exit
}

Write-Host ''
Say 'Ascend auf dein iPhone spielen' 'White'
Say 'Deine Daten in der App bleiben dabei erhalten.'
if (-not $Health -and -not (Test-Login) -and (Test-Path $iloader)) { Open-Iloader; exit }

$ok = $false
try { $ok = Main } catch { Note "FEHLER $($_.Exception.Message)"; Say "Fehler: $($_.Exception.Message)" 'Yellow' }
Write-Host ''
if ($ok) {
    Set-Stamp
    Note 'FERTIG'
    Say 'Fertig! Ascend ist auf deinem iPhone.' 'Green'
    Write-Host ''
    if (-not $Probe -or $env:PROBE_ASK) { Ask-Renew }
} elseif ($way -eq 'iloader') {
    Open-Iloader
} elseif ($refused) {
    Note 'ABGEWIESEN'
    Say 'Probier es in ein paar Stunden nochmal. Ascend auf deinem iPhone läuft solange weiter.'
    Write-Host ''
    if (-not $Probe) { [void](Read-Host '  Enter schließt das Fenster') }
} else {
    Note 'ABGEBROCHEN'
    Say 'Nicht fertig geworden. Schreib Claude, dann schaut er ins Protokoll.' 'Yellow'
    Write-Host ''
    if (-not $Probe) { [void](Read-Host '  Enter schließt das Fenster') }
}
