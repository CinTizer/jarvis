#requires -RunAsAdministrator
<#
  Включает OpenSSH-сервер на Windows и разрешает push ключ jarvisos-build.
  Запускать на ЦЕЛЕВОЙ Windows-машине (ноутбук) от администратора PowerShell.
#>
$ErrorActionPreference = "Stop"

Write-Host "==> Installing OpenSSH Server capability"
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Out-Null

Write-Host "==> Starting sshd"
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic

Write-Host "==> Firewall rule TCP 22"
New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd)" `
  -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 `
  -ErrorAction SilentlyContinue | Out-Null

$user = $env:USERNAME
$sshDir = Join-Path $env:USERPROFILE ".ssh"
$auth = Join-Path $sshDir "authorized_keys"
New-Item -ItemType Directory -Force -Path $sshDir | Out-Null
$key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINt33d0wCI6S+PdDOobdZ/O0Bon8S6kmYpP4xMkkY2o/ jarvisos-build"
if (-not (Test-Path $auth) -or -not (Select-String -Path $auth -SimpleMatch $key -Quiet)) {
    Add-Content -Path $auth -Value $key
}

Write-Host "==> Done. user=$user  ssh=$env:COMPUTERNAME@$([System.Net.Dns]::GetHostAddresses('')[0].IPAddressToString)"
Write-Host "Connect from Jarvis host:  ssh $user@<windows-tailscale-ip>"
