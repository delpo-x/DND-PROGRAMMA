# Builds the signed Android app: build\DnD_Tavolo_Master.apk
# It asks for the password of the signing key, which is not saved anywhere.
# Run: powershell -ExecutionPolicy Bypass -File build_apk.ps1
param([string]$Alias = "")
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$key = Join-Path $PSScriptRoot ".tools\master_release.keystore"
$java = Join-Path $PSScriptRoot ".tools\jdk17"
if (-not (Test-Path $key)) { Write-Host "Manca la chiave di firma: $key"; exit 1 }
$sec = Read-Host "Password della chiave di firma" -AsSecureString
$env:DND_KS_PASS = (New-Object System.Net.NetworkCredential("", $sec)).Password
$ErrorActionPreference = "Continue"
try {
	# the key's name inside the file, also a check of the password
	$list = & "$java\bin\keytool.exe" -J"-Duser.language=en" -list -keystore $key -storepass:env DND_KS_PASS
	if ($LASTEXITCODE -ne 0) { Write-Host "Password sbagliata."; exit 1 }
	if ($Alias -eq "") {
		$row = $list | Where-Object { $_ -match "PrivateKeyEntry" } | Select-Object -First 1
		$Alias = ($row -split ",")[0].Trim()
	}
	$env:JAVA_HOME = $java
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $key
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $Alias
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $env:DND_KS_PASS
	$godot = (Get-ChildItem ".tools\godot\*console*.exe" | Select-Object -First 1).FullName
	$apk = "build\DnD_Tavolo_Master.apk"
	$start = Get-Date
	Write-Host "Costruisco l'APK, attendi..."
	& $godot --headless --path . --export-release "Android" $apk | Out-File "$env:TEMP\dnd_apk.log" -Encoding utf8
	if ((Test-Path $apk) -and (Get-Item $apk).LastWriteTime -gt $start) {
		& "$java\bin\java.exe" -jar ".tools\android-sdk\build-tools\34.0.0\lib\apksigner.jar" verify $apk
		if ($LASTEXITCODE -eq 0) { Write-Host "Fatto: $PSScriptRoot\$apk"; exit 0 }
	}
	Write-Host "Non riuscito. Dettagli in $env:TEMP\dnd_apk.log"
	exit 1
} finally {
	Remove-Item Env:DND_KS_PASS, Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
}
