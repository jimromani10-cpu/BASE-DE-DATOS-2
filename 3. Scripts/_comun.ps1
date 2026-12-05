# =====================================================================
# EventoPe | _comun.ps1 - funciones compartidas por los scripts Ejecutar_*.ps1
# (Windows PowerShell 5.1 + Docker Desktop). No se ejecuta directamente.
# =====================================================================
$ErrorActionPreference = 'Continue'
$script:Scripts = $PSScriptRoot                                   # ...\3. Scripts
$script:Raiz    = Split-Path $PSScriptRoot -Parent                # ...\BASE DE DATOS 2
$script:Backups = Join-Path $script:Raiz '4. Backups'
$script:Evid    = Join-Path $script:Raiz '5. Evidencias'

function Initialize-Evidencia([string]$Motor) {
  $script:DirEvid = Join-Path $script:Evid $Motor
  New-Item -ItemType Directory -Force $script:DirEvid | Out-Null
  New-Item -ItemType Directory -Force $script:Backups | Out-Null
  Write-Host ("`n##### EventoPe - {0} - {1} #####" -f $Motor, (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')) -ForegroundColor Cyan
}

function Write-Titulo([string]$Texto) {
  Write-Host ("`n>>> {0}" -f $Texto) -ForegroundColor Yellow
}

# Prepara /tmp/s en el contenedor (escritura para cualquier usuario)
function Initialize-Contenedor([string]$Contenedor) {
  docker exec -u root $Contenedor sh -c 'mkdir -p /tmp/s && chmod 777 /tmp/s'
}

# Copia un script al contenedor con nombre simple (sin espacios) y finales LF
function Copy-Script([string]$Contenedor, [string]$RutaLocal, [string]$Nombre) {
  $txt = [IO.File]::ReadAllText($RutaLocal).Replace("`r`n", "`n")
  $tmp = Join-Path $env:TEMP ("eventope_" + $Nombre)
  [IO.File]::WriteAllText($tmp, $txt, (New-Object System.Text.UTF8Encoding($false)))
  docker cp $tmp ("{0}:/tmp/s/{1}" -f $Contenedor, $Nombre) | Out-Null
  docker exec -u root $Contenedor chmod 666 "/tmp/s/$Nombre"
}

# Ejecuta un comando sh dentro del contenedor; la salida completa (stdout+stderr)
# se guarda como evidencia en "5. Evidencias\<motor>\<Log>".
# IMPORTANTE: $Comando no debe contener comillas dobles (usar comillas simples).
function Invoke-Paso([string]$Contenedor, [string]$Comando, [string]$Log, [string]$Usuario = '') {
  Write-Titulo ("{0}  ->  {1}" -f $Log, $Contenedor)
  $salida = "/tmp/s/_salida_$([guid]::NewGuid().ToString('N').Substring(0,8)).log"
  $a = @('exec')
  if ($Usuario) { $a += @('-u', $Usuario) }
  $a += @($Contenedor, 'sh', '-c', ("{{ date; {0}; echo CODIGO_SALIDA=`$?; date; }} > {1} 2>&1" -f $Comando, $salida))
  $sw = [Diagnostics.Stopwatch]::StartNew()
  & docker @a
  $sw.Stop()
  $dest = Join-Path $script:DirEvid $Log
  docker cp ("{0}:{1}" -f $Contenedor, $salida) $dest | Out-Null
  Add-Content -Path $dest -Value ("[runner] duracion total: {0:N1} s" -f $sw.Elapsed.TotalSeconds)
  Get-Content $dest -Tail 12 | ForEach-Object { Write-Host "    $_" }
}

# Espera hasta que $Prueba (scriptblock) devuelva $true
function Wait-Hasta([string]$Descripcion, [scriptblock]$Prueba, [int]$MaxSegundos = 600) {
  Write-Host -NoNewline ("Esperando: {0} " -f $Descripcion)
  $t = 0
  while ($t -lt $MaxSegundos) {
    if (& $Prueba) { Write-Host ' OK' -ForegroundColor Green; return $true }
    Start-Sleep -Seconds 5; $t += 5; Write-Host -NoNewline '.'
  }
  Write-Host ' TIEMPO AGOTADO' -ForegroundColor Red
  return $false
}

# Copia una carpeta de respaldos del contenedor a "4. Backups\<Destino>"
function Copy-Respaldos([string]$Contenedor, [string]$RutaContenedor, [string]$Destino) {
  $d = Join-Path $script:Backups $Destino
  if (Test-Path $d) { Remove-Item -Recurse -Force $d }
  docker cp ("{0}:{1}" -f $Contenedor, $RutaContenedor) $d | Out-Null
  Write-Titulo ("Respaldos copiados a 4. Backups\{0}" -f $Destino)
  Get-ChildItem -Recurse -File $d | Select-Object @{n='Archivo';e={$_.FullName.Substring($d.Length + 1)}}, @{n='MB';e={[math]::Round($_.Length / 1MB, 2)}} | Format-Table -AutoSize | Out-String | Write-Host
}
