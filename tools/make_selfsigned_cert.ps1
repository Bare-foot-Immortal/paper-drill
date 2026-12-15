# ============================================================
#  PaperDrill - self-signed code-signing certificate (LOCAL TEST ONLY)
#
#  What it does:
#    1) creates a Code Signing certificate in CurrentUser\My
#    2) exports the public part  <Name>.cer
#    3) exports a password-protected <Name>.pfx (optional)
#    4) optionally installs the public cert into CurrentUser\TrustedPublisher
#       (and prints how to install the root for a local trust test)
#
#  IMPORTANT:
#    * A self-signed certificate is ONLY trusted on machines where you install
#      its root. It does NOT remove "unknown publisher" warnings on other PCs
#      and does NOT guarantee antivirus whitelisting. For public distribution
#      buy a CA-issued code signing certificate.
#    * Adding a root certificate is a trust-anchor change. Only do it on test
#      machines, and remove it afterwards (certutil -delstore Root <thumbprint>).
#    * On this project's test machine, a self-signed + locally trusted
#      certificate did NOT bypass Huorong's block; see
#      docs\18-Windows代码签名指南.md.
# ============================================================
param(
    [string]$Subject = 'CN=PaperDrill Local Test, O=PaperDrill',
    [string]$Name = 'PaperDrillLocalTest',
    [string]$OutDir = 'build\signing',
    [string]$PfxPassword = '',
    [switch]$InstallCurrentUser
)

$ErrorActionPreference = 'Stop'

$outFull = [IO.Path]::GetFullPath((Join-Path (Get-Location).Path $OutDir))
New-Item -ItemType Directory -Force -Path $outFull | Out-Null

Write-Host "creating self-signed code-signing certificate..."
$cert = New-SelfSignedCertificate `
    -Type CodeSigningCert `
    -Subject $Subject `
    -CertStoreLocation 'Cert:\CurrentUser\My' `
    -NotAfter (Get-Date).AddYears(3) `
    -KeyExportPolicy Exportable
Write-Host "  thumbprint = $($cert.Thumbprint)"
Write-Host "  subject    = $($cert.Subject)"
Write-Host "  not after  = $($cert.NotAfter)"

$cerPath = Join-Path $outFull "$Name.cer"
Export-Certificate -Cert $cert -FilePath $cerPath -Force | Out-Null
Write-Host "  public cert -> $cerPath"

$pfxPath = Join-Path $outFull "$Name.pfx"
if ($PfxPassword) {
    $secure = ConvertTo-SecureString -String $PfxPassword -AsPlainText -Force
    Export-PfxCertificate -Cert $cert -FilePath $pfxPath -Password $secure | Out-Null
} else {
    $secure = ConvertTo-SecureString -String 'PaperDrill-local-test' -AsPlainText -Force
    Export-PfxCertificate -Cert $cert -FilePath $pfxPath -Password $secure | Out-Null
    Write-Host "  [warn] no -PfxPassword given, pfx password = PaperDrill-local-test" -ForegroundColor Yellow
}
Write-Host "  pfx         -> $pfxPath"

if ($InstallCurrentUser) {
    try {
        Import-Certificate -FilePath $cerPath -CertStoreLocation 'Cert:\CurrentUser\TrustedPublisher' | Out-Null
        Write-Host "  installed public cert into CurrentUser\TrustedPublisher"
    } catch {
        Write-Host "  [warn] TrustedPublisher install failed: $($_.Exception.Message)" -ForegroundColor Yellow
    }
    Write-Host "  To trust this certificate as a root (local test only), run one of:"
    Write-Host "    (admin)  certutil -addstore -f Root `"$cerPath`""
    Write-Host "    (UI)     double-click the .cer -> Install Certificate -> Local Machine -> Trusted Root Certification Authorities"
    Write-Host "  Remove it later with:"
    Write-Host "    (admin)  certutil -delstore Root $($cert.Thumbprint)"
}

Write-Host ""
Write-Host "Next: sign the exe with tools\sign_exe.ps1, for example:"
Write-Host "  powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 -File dist\PaperDrill.exe -CertThumbprint $($cert.Thumbprint)"
Write-Host "or with the exported pfx:"
Write-Host "  powershell -ExecutionPolicy Bypass -File tools\sign_exe.ps1 -File dist\PaperDrill.exe -PfxPath `"$pfxPath`" -PfxPassword ..."
