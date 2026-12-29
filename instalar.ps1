# Instala o actualiza FRONTERA SURVIVAL para el lanzador oficial de Minecraft. Lo llama INSTALAR.bat.
# Usa una carpeta propia: no toca los mundos, mods ni ajustes que ya tengas en Minecraft.
param([string]$Minecraft = "$env:APPDATA\.minecraft", [string]$Juego = "$env:APPDATA\.frontera_survival", [switch]$SinPausa)
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = 'Tls12'
function Paso($t) { Write-Host ''; Write-Host "  $t" -ForegroundColor Yellow }
function Sha($f, $a) { (Get-FileHash -LiteralPath $f -Algorithm $a).Hash.ToLower() }
function Bajar($url, $a, $sha, $alg) {
    if ((Test-Path -LiteralPath $a) -and (Sha $a $alg) -eq $sha) { return }
    New-Item -ItemType Directory -Force (Split-Path $a) | Out-Null
    for ($i = 1; $i -le 4; $i++) {
        try {
            (New-Object Net.WebClient).DownloadFile($url, "$a.parte")
            if ((Sha "$a.parte" $alg) -ne $sha) { throw 'el archivo ha llegado incompleto' }
            Move-Item -LiteralPath "$a.parte" $a -Force; return
        } catch { if ($i -eq 4) { throw "No se pudo descargar $(Split-Path $a -Leaf): $($_.Exception.Message)" }; Start-Sleep (3 * $i) }
    }
}
$tmp = Join-Path $env:TEMP ('frontera_' + [guid]::NewGuid().ToString('N'))
try {
    Write-Host ''; Write-Host '  FRONTERA SURVIVAL' -ForegroundColor White; Write-Host '  Instalador. Tarda unos minutos segun tu conexion.'
    $perfiles = @("$Minecraft\launcher_profiles.json", "$Minecraft\launcher_profiles_microsoft_store.json") | Where-Object { Test-Path $_ }
    if (-not $perfiles) { throw 'No encuentro Minecraft Java. Instala el lanzador oficial, abrelo una vez con tu cuenta, cierralo y repite.' }
    while (-not $SinPausa -and (Get-Process MinecraftLauncher, Minecraft -ErrorAction SilentlyContinue)) {
        Read-Host '  Cierra el lanzador de Minecraft y pulsa Intro' | Out-Null
    }
    if ((Get-PSDrive (Split-Path $Juego -Qualifier).TrimEnd(':')).Free -lt 3GB) { throw 'Hacen falta al menos 3 GB libres en el disco.' }

    New-Item -ItemType Directory -Force $tmp, $Juego | Out-Null
    Copy-Item -LiteralPath "$PSScriptRoot\frontera.mrpack" "$tmp\p.zip"; Expand-Archive "$tmp\p.zip" "$tmp\p"
    $x = Get-Content "$tmp\p\modrinth.index.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    $nf = $x.dependencies.neoforge; $raiz = [IO.Path]::GetFullPath($Juego) + '\'

    Paso "1/4  Mods, graficos y texturas (version $($x.versionId))"
    $lista = @($x.files | Where-Object { $_.env.client -ne 'unsupported' }); $n = 0; $puestos = @()
    foreach ($f in $lista) {
        $n++; $a = [IO.Path]::GetFullPath((Join-Path $Juego $f.path)); $u = $f.downloads[0]
        if (-not $a.StartsWith($raiz) -or $u -notlike 'https://cdn.modrinth.com/*') { throw "Archivo no permitido: $($f.path)" }
        Write-Host ("  [{0,2}/{1}] {2}" -f $n, $lista.Count, (Split-Path $a -Leaf)); Bajar $u $a $f.hashes.sha512 'SHA512'; $puestos += $f.path
    }

    Paso '2/4  Ajustes'
    $ov = (Get-Item "$tmp\p\overrides").FullName
    foreach ($f in Get-ChildItem -LiteralPath $ov -Recurse -File) {
        $r = $f.FullName.Substring($ov.Length + 1); $a = Join-Path $Juego $r
        # Al actualizar se respetan tus teclas y ajustes.
        if (($r -eq 'options.txt' -or $r -eq 'config\iris.properties' -or $r -like 'shaderpacks\*.txt') -and (Test-Path -LiteralPath $a)) { continue }
        New-Item -ItemType Directory -Force (Split-Path $a) | Out-Null; Copy-Item -LiteralPath $f.FullName $a -Force; $puestos += $r.Replace('\', '/')
    }
    # Retira solo los mods de versiones anteriores que puso este instalador.
    $reg = "$Juego\instalado.txt"
    if (Test-Path $reg) { Get-Content $reg -Encoding UTF8 | Where-Object { $_ -like 'mods/*' -and $puestos -notcontains $_ } | ForEach-Object { Remove-Item -LiteralPath (Join-Path $Juego $_) -Force -ErrorAction SilentlyContinue } }
    $puestos | Set-Content $reg -Encoding UTF8

    Paso "3/4  NeoForge $nf"
    if (-not (Test-Path "$Minecraft\versions\neoforge-$nf\neoforge-$nf.json") -or -not (Test-Path "$Minecraft\libraries\net\neoforged\neoforge\$nf")) {
        $j = Invoke-RestMethod 'https://api.adoptium.net/v3/assets/latest/21/hotspot?architecture=x64&image_type=jre&os=windows&vendor=eclipse'
        $p = @($j)[0].binary.package; Bajar $p.link "$tmp\java.zip" $p.checksum 'SHA256'; Expand-Archive "$tmp\java.zip" "$tmp\java"
        $java = (Get-ChildItem "$tmp\java\*\bin\java.exe")[0].FullName
        $u = "https://maven.neoforged.net/releases/net/neoforged/neoforge/$nf/neoforge-$nf-installer.jar"
        $sha = (New-Object Net.WebClient).DownloadString("$u.sha256").Trim().ToLower(); Bajar $u "$tmp\nf.jar" $sha 'SHA256'
        # El instalador de NeoForge pide que exista el archivo del lanzador clasico.
        if (-not (Test-Path "$Minecraft\launcher_profiles.json")) { '{"profiles":{}}' | Set-Content "$Minecraft\launcher_profiles.json" -Encoding ascii }
        Push-Location $tmp; $ErrorActionPreference = 'Continue'
        & $java -jar nf.jar --installClient "$Minecraft" *> "$tmp\nf.txt"; $c = $LASTEXITCODE; $ErrorActionPreference = 'Stop'; Pop-Location
        if ($c -or -not (Test-Path "$Minecraft\versions\neoforge-$nf")) { throw "NeoForge no se ha instalado: $((Get-Content "$tmp\nf.txt" -Tail 2) -join ' ')" }
    }

    Paso '4/4  Perfil en el lanzador'
    $ram = [math]::Round((Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 1GB); $g = if ($ram -ge 12) { 4 } else { 3 }
    $ahora = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ')
    foreach ($f in $perfiles) {
        Copy-Item $f "$f.antes_de_frontera" -Force
        $d = [IO.File]::ReadAllText($f) | ConvertFrom-Json
        if (-not $d.profiles) { $d | Add-Member profiles ([pscustomobject]@{}) -Force }
        $d.profiles | Add-Member 'frontera_survival' ([pscustomobject]@{ created = $ahora; lastUsed = $ahora; icon = 'Furnace'; name = 'FRONTERA SURVIVAL'; type = 'custom'
            gameDir = $Juego; lastVersionId = "neoforge-$nf"; javaArgs = "-Xmx${g}G -XX:+UseG1GC" }) -Force
        [IO.File]::WriteAllText($f, ($d | ConvertTo-Json -Depth 30), (New-Object Text.UTF8Encoding($false)))
    }
    Write-Host ''; Write-Host '  LISTO' -ForegroundColor Green
    Write-Host '  Abre el lanzador de Minecraft, elige FRONTERA SURVIVAL junto al boton Jugar y pulsa Jugar.'; $sal = 0
} catch {
    Write-Host ''; Write-Host "  NO SE HA PODIDO INSTALAR: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host '  Vuelve a abrir INSTALAR.bat: sigue por donde iba. Si se repite, manda una foto de esta ventana.'; $sal = 1
} finally { if (Test-Path $tmp) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue } }
if (-not $SinPausa) { Write-Host ''; Read-Host '  Pulsa Intro para cerrar' | Out-Null }
exit $sal
