# Detiene el backend, el frontend y MySQL. No borra los datos.
$ErrorActionPreference = "SilentlyContinue"
$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $raiz

# Lee una clave del .env sin ejecutar su contenido.
function Leer-Env($clave, $defecto) {
    if (-not (Test-Path ".env")) { return $defecto }
    $patron = "^\s*" + [regex]::Escape($clave) + "\s*="
    $linea = Get-Content ".env" -ErrorAction SilentlyContinue |
        Where-Object { $_ -match $patron } |
        Select-Object -Last 1
    if (-not $linea) { return $defecto }

    $valor = (($linea -split "=", 2)[1]).Trim()
    if ($valor.Length -ge 2 -and $valor.StartsWith('"') -and $valor.EndsWith('"')) {
        $valor = $valor.Substring(1, $valor.Length - 2)
    }
    return $valor
}

$puertoBackend = 8080
if (-not [int]::TryParse((Leer-Env "SERVER_PORT" "8080"), [ref]$puertoBackend)) {
    $puertoBackend = 8080
}
$puertoFrontend = 5173

foreach ($puerto in @($puertoBackend, $puertoFrontend)) {
    $conexion = Get-NetTCPConnection -LocalPort $puerto -State Listen | Select-Object -First 1
    if (-not $conexion) { continue }

    $proceso = Get-Process -Id $conexion.OwningProcess -ErrorAction SilentlyContinue
    if (-not $proceso) { continue }

    $linea = (Get-CimInstance Win32_Process -Filter "ProcessId=$($proceso.Id)").CommandLine
    $esDelProyecto = $linea -and ($linea.IndexOf($raiz, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)
    # Spring Boot arranca con un @argfile en Temp y su linea de comandos no incluye la ruta del proyecto.
    $esBackend = $linea -and ($linea.IndexOf("cl.canelaymiel.CanelaYMielApplication", [System.StringComparison]::OrdinalIgnoreCase) -ge 0)

    if ($proceso.ProcessName -in @("java", "node") -and ($esDelProyecto -or $esBackend)) {
        Stop-Process -Id $proceso.Id -Force
        Write-Host "Detenido $($proceso.ProcessName) en el puerto $puerto."
    } else {
        Write-Host "El puerto $puerto lo usa otro proceso; no se detuvo." -ForegroundColor Yellow
    }
}

docker compose down
if ($LASTEXITCODE -eq 0) {
    Write-Host "Listo. Los datos de MySQL se conservan en el volumen."
} else {
    Write-Host "No se pudo detener Docker (puede estar apagado). Los datos se conservan." -ForegroundColor Yellow
}
