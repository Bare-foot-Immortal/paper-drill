# ============================================================
#  PaperDrill - code signing helper (Windows Authenticode)
#
#  Usage:
#    # A) CA-issued certificate stored on a hardware token / in CurrentUser\My
#    powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 `
#        -File dist\PaperDrill.exe -CertThumbprint 0123456789ABCDEF...
#
#    # B) legacy/self-signed .pfx file
#    powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 `
#        -File dist\PaperDrill.exe -PfxPath build\signing\PaperDrill.pfx -PfxPassword ***
#
#  Notes:
#    * Prefer signtool.exe (from Windows SDK / Microsoft.Windows.SDK.BuildTools).
#      If it is not installed, this script falls back to PowerShell
#      Set-AuthenticodeSignature (no RFC3161 timestamp; fine for local tests).
#    * Public distribution requires a CA-issued certificate; a self-signed
#      certificate is only trusted on machines where you install its root.
#      See docs\18-Windows代码签名指南.md.
# ============================================================
param(
    [Parameter(Mandatory = $true)][string]$File,
    [string]$CertThumbprint = '',
    [string]$PfxPath = '',
    [string]$PfxPassword = '',
    [string]$TimestampUrl = 'http://timestamp.digicert.com',
    [switch]$NoTimestamp
)

$ErrorActionPreference = 'Stop'

$target = (Resolve-Path -LiteralPath $File).Path
Write-Host "target = $target"
Write-Host ("size   = {0:N0} bytes" -f (Get-Item -LiteralPath $target).Length)

function Find-SignTool {
    $cmd = Get-Command signtool.exe -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $kits = @('C:\Program Files (x86)\Windows Kits\10\bin',
              'C:\Program Files\Windows Kits\10\bin')
    $found = @()
    foreach ($root in $kits) {
        if (Test-Path $root) {
            $found += Get-ChildItem $root -Recurse -Filter signtool.exe -File -ErrorAction SilentlyContinue |
                Where-Object { $_.FullName -match '\\x64\\' } |
                Select-Object -ExpandProperty FullName
        }
    }
    if ($found.Count -gt 0) {
        return ($found | Sort-Object -Descending | Select-Object -First 1)
    }
    return $null
}

$signTool = Find-SignTool
if ($CertThumbprint -eq '' -and $PfxPath -eq '') {
    throw "Specify -CertThumbprint (store) or -PfxPath (file)."
}

if ($signTool) {
    Write-Host "signtool = $signTool"
    $args = @('sign', '/fd', 'SHA256')
    if ($CertThumbprint) {
        $args += @('/sha1', $CertThumbprint, '/s', 'My')
    } else {
        $args += @('/f', (Resolve-Path -LiteralPath $PfxPath).Path)
        if ($PfxPassword) { $args += @('/p', $PfxPassword) }
    }
    if (-not $NoTimestamp) {
        $args += @('/tr', $TimestampUrl, '/td', 'SHA256')
    }
    $args += $target
    Write-Host ("run: signtool " + ($args -join ' '))
    & $signTool @args
    if ($LASTEXITCODE -ne 0) { throw "signtool failed with exit code $LASTEXITCODE" }
} else {
    Write-Host "[warn] signtool.exe not found - falling back to Set-AuthenticodeSignature" -ForegroundColor Yellow
    Write-Host "[warn] For CA/token certificates please install the Windows SDK (signtool)." -ForegroundColor Yellow

    $cert = $null
    if ($CertThumbprint) {
        $cert = Get-ChildItem Cert:\CurrentUser\My -CodeSigningCert |
            Where-Object { $_.Thumbprint -eq $CertThumbprint } |
            Select-Object -First 1
        if (-not $cert) {
            $cert = Get-ChildItem Cert:\LocalMachine\My -CodeSigningCert |
                Where-Object { $_.Thumbprint -eq $CertThumbprint } |
                Select-Object -First 1
        }
        if (-not $cert) { throw "Code-signing certificate $CertThumbprint not found in CurrentUser\My / LocalMachine\My" }
    } else {
        $cert = Get-PfxCertificate -FilePath (Resolve-Path -LiteralPath $PfxPath).Path
    }

    Write-Host "certificate = $($cert.Subject) [$($cert.Thumbprint)]"
    $setArgs = @{
        FilePath     = $target
        Certificate  = $cert
        HashAlgorithm = 'SHA256'
    }
    if (-not $NoTimestamp) { $setArgs.TimestampServer = $TimestampUrl }
    $result = Set-AuthenticodeSignature @setArgs
    Write-Host "sign status = $($result.Status) / $($result.StatusMessage)"
}

$verify = Get-AuthenticodeSignature -FilePath $target
Write-Host ""
Write-Host "verify status  = $($verify.Status)"
Write-Host "verify message = $($verify.StatusMessage)"
if ($verify.SignerCertificate) {
    Write-Host "signer         = $($verify.SignerCertificate.Subject)"
    Write-Host "thumbprint     = $($verify.SignerCertificate.Thumbprint)"
}
if ($verify.TimeStamperCertificate) {
    Write-Host "timestamp      = $($verify.TimeStamperCertificate.Subject)"
}
if ($verify.Status -ne 'Valid') {
    Write-Host "[note] Status is not Valid. On the target machine the signing root must be trusted;" -ForegroundColor Yellow
    Write-Host "       use a CA-issued certificate for public distribution." -ForegroundColor Yellow
}
