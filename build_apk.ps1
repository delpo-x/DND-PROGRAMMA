# Builds the signed Android app: build\DnD_Tavolo_Master.apk
# It asks for the password of the signing key, which is not saved anywhere.
# Run: powershell -ExecutionPolicy Bypass -File build_apk.ps1
# Password lost: add -NewKey. It makes a second key with a password chosen on
# the spot and leaves the old one where it is. Android takes the new APK only
# after the app signed with the old key has been removed from the tablet.
param([string]$Alias = "", [switch]$NewKey, [string]$KeyFile = "", [string]$Out = "build\DnD_Tavolo_Master.apk")
$ErrorActionPreference = "Stop"
Set-Location $PSScriptRoot
$java = Join-Path $PSScriptRoot ".tools\jdk17"
$old = Join-Path $PSScriptRoot ".tools\master_release.keystore"
$second = Join-Path $PSScriptRoot ".tools\master_release_2.keystore"
$key = $KeyFile
if ($key -eq "") { if ($NewKey -or (Test-Path $second)) { $key = $second } else { $key = $old } }

function Read-Secret([string]$text) {
	(New-Object System.Net.NetworkCredential("", (Read-Host $text -AsSecureString))).Password
}

if ($NewKey -and (Test-Path $key)) { Write-Host "La chiave nuova esiste gia': $key. Rilancia senza -NewKey."; exit 1 }
if (-not $NewKey -and -not (Test-Path $key)) { Write-Host "Manca la chiave di firma: $key"; exit 1 }
$ErrorActionPreference = "Continue"
try {
	if ($NewKey) {
		Write-Host "Scegli una password per la chiave nuova: almeno 6 caratteri, senza lettere accentate."
		Write-Host "Scrivila subito in un posto sicuro: serve a ogni aggiornamento e non si recupera."
		while ($true) {
			$one = Read-Secret "Password nuova"
			if ($one -cnotmatch '^[\x21-\x7e]{6,}$') { Write-Host "Servono almeno 6 caratteri, senza spazi ne' accenti."; continue }
			if ($one -cne (Read-Secret "Ripeti la password")) { Write-Host "Le due password sono diverse, riprova."; continue }
			break
		}
		$env:DND_KS_PASS = $one
		& "$java\bin\keytool.exe" -J"-Duser.language=en" -genkeypair -keystore $key -storetype PKCS12 -storepass:env DND_KS_PASS -alias tavolo -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=DnD Tavolo, O=Tavolo, C=IT"
		if ($LASTEXITCODE -ne 0) { Write-Host "Chiave non creata."; exit 1 }
		Write-Host "Chiave nuova creata: $key"
	} else {
		$env:DND_KS_PASS = Read-Secret "Password della chiave di firma"
		if (-not $env:DND_KS_PASS) { Write-Host "Nessuna password scritta."; exit 1 }
	}
	# the key's name inside the file, also a check of the password
	$list = & "$java\bin\keytool.exe" -J"-Duser.language=en" -list -keystore $key -storepass:env DND_KS_PASS
	if ($LASTEXITCODE -ne 0) { Write-Host "Password sbagliata. Se e' persa: build_apk.ps1 -NewKey"; exit 1 }
	if ($Alias -eq "") {
		$row = $list | Where-Object { $_ -match "PrivateKeyEntry" } | Select-Object -First 1
		$Alias = ($row -split ",")[0].Trim()
	}
	$env:JAVA_HOME = $java
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $key
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = $Alias
	$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $env:DND_KS_PASS
	$godot = (Get-ChildItem ".tools\godot\*console*.exe" | Select-Object -First 1).FullName
	# the last APK signed with the old key cannot be made again: keep it
	$kept = "build\DnD_Tavolo_Master-chiave-vecchia.apk"
	if ($NewKey -and (Test-Path $Out) -and -not (Test-Path $kept)) { Copy-Item $Out $kept }
	$start = Get-Date
	Write-Host "Costruisco l'APK, attendi..."
	& $godot --headless --path . --export-release "Android" $Out | Out-File "$env:TEMP\dnd_apk.log" -Encoding utf8
	if ((Test-Path $Out) -and (Get-Item $Out).LastWriteTime -gt $start) {
		& "$java\bin\java.exe" -jar ".tools\android-sdk\build-tools\34.0.0\lib\apksigner.jar" verify $Out
		if ($LASTEXITCODE -eq 0) { Write-Host "Fatto: $((Resolve-Path $Out).Path)"; exit 0 }
	}
	Write-Host "Non riuscito. Dettagli in $env:TEMP\dnd_apk.log"
	exit 1
} finally {
	Remove-Item Env:DND_KS_PASS, Env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD -ErrorAction SilentlyContinue
}
