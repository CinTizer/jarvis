#requires -Version 5.1
<#  Сборка JarvisPC.exe под Windows. На машине с Windows + Visual Studio (Desktop C++).  #>
$ErrorActionPreference = "Stop"
Set-Location "$PSScriptRoot\..\..\windows\JarvisPC"
flutter config --enable-windows-desktop
flutter pub get
flutter build windows --release
Write-Host "Built: $PWD\build\windows\x64\runner\Release\"
