# Inicia MySQL, backend y frontend, y abre la tienda en el navegador.
# Se puede ejecutar con doble clic en iniciar.cmd.
# Requiere Windows 10/11, PowerShell 5.1+, Docker Desktop, JDK 17+ y Node 20+.
$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $raiz

function Fallar($mensaje) {
    Write-Host $mensaje -ForegroundColor Red
    exit 1
}

function Esperar-Url($url, $intentos = 60) {
    for ($i = 0; $i -lt $intentos; $i++) {
        try {
            Invoke-WebRequest -UseBasicParsing $url -TimeoutSec 2 | Out-Null
            return $true
        } catch {
            Start-Sleep -Seconds 2
        }
    }
    return $false
}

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

function Puerto-Ocupado($puerto) {
    $conexion = Get-NetTCPConnection -LocalPort $puerto -State Listen -ErrorAction SilentlyContinue |
        Select-Object -First 1
    return [bool]$conexion
}

# Devuelve el numero mayor de "17.0.21", "1.8.0_402" o "openjdk 21.0.2".
function Version-Java($texto) {
    if ($texto -match '(?:version|openjdk)\s+"?(\d+)(?:\.(\d+))?') {
        $mayor = [int]$Matches[1]
        if ($mayor -eq 1 -and $Matches[2]) { $mayor = [int]$Matches[2] }
        return $mayor
    }
    return 0
}

Write-Host "== Canela & Miel ==" -ForegroundColor Yellow

if ([System.Environment]::OSVersion.Platform -ne [System.PlatformID]::Win32NT) {
    Fallar "Este script es para Windows 10/11. En Linux o macOS usa los comandos manuales del README."
}
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Fallar "Se necesita PowerShell 5.1 o superior."
}

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    Fallar "No se encontro Docker. Instala Docker Desktop y vuelve a intentar."
}
if (-not (Get-Command java -ErrorAction SilentlyContinue)) {
    Fallar "No se encontro Java. Instala JDK 17 o superior."
}
if (-not (Get-Command node -ErrorAction SilentlyContinue)) {
    Fallar "No se encontro Node.js. Instala Node 20 o superior."
}
if (-not (Get-Command npm.cmd -ErrorAction SilentlyContinue)) {
    Fallar "No se encontro npm. Reinstala Node.js."
}

$javaTexto = ""
if ($env:JAVA_HOME) {
    $javaHome = $env:JAVA_HOME.Trim()
    if ($javaHome.EndsWith('\') -or $javaHome.EndsWith('/')) {
        $javaHome = $javaHome.Substring(0, $javaHome.Length - 1)
    }
    $javaCandidato = Join-Path $javaHome "bin\java.exe"
    $javacCandidato = Join-Path $javaHome "bin\javac.exe"
    if (-not (Test-Path $javaCandidato)) {
        Fallar "JAVA_HOME no apunta a una instalacion valida de Java: $javaHome"
    }
    if (-not (Test-Path $javacCandidato)) {
        Fallar "JAVA_HOME apunta a un JRE, no a un JDK. Instala un JDK 17 o superior."
    }
    $javaTexto = (& cmd /c "`"$javaCandidato`" -version 2>&1") -join "`n"
} else {
    $javaComando = Get-Command java -ErrorAction SilentlyContinue
    $javacCandidato = Join-Path (Split-Path $javaComando.Source) "javac.exe"
    if (-not (Test-Path $javacCandidato)) {
        Fallar "El 'java' del PATH no incluye javac. Instala un JDK 17 o configura JAVA_HOME."
    }
    $javaTexto = (& cmd /c "java -version 2>&1") -join "`n"
}
$javaMayor = Version-Java $javaTexto
if ($javaMayor -lt 17) {
    Fallar "Java $javaMayor detectado. Se necesita JDK 17 o superior (revisa JAVA_HOME y el PATH)."
}

$nodeTexto = (& node -v) -join ""
if ($nodeTexto -notmatch '^v?(\d+)') {
    Fallar "No se pudo leer la version de Node.js."
}
$nodeMayor = [int]$Matches[1]
if ($nodeMayor -lt 20) {
    Fallar "Node $nodeMayor detectado. Se necesita Node 20 o superior."
}

# "docker info" escribe en stderr cuando falla. Con Stop eso lanzaria una excepcion,
# por eso se ejecuta con Continue y se revisa el codigo de salida.
$ErrorActionPreference = "Continue"
docker info *> $null
$dockerListo = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = "Stop"
if (-not $dockerListo) {
    Fallar "Docker Desktop esta apagado o no responde. Abrelo, espera a que termine de iniciar y vuelve a ejecutar este script."
}

$ErrorActionPreference = "Continue"
docker compose version *> $null
$composeListo = ($LASTEXITCODE -eq 0)
$ErrorActionPreference = "Stop"
if (-not $composeListo) {
    Fallar "Docker Compose no esta disponible. Actualiza Docker Desktop."
}

if (-not (Test-Path ".env.example")) {
    Fallar "Falta .env.example en la raiz del proyecto."
}
if (-not (Test-Path ".env")) {
    Copy-Item ".env.example" ".env"
    Write-Host "Creado .env a partir de .env.example." -ForegroundColor Green
}

$clavesObligatorias = @(
    "MYSQL_ROOT_PASSWORD", "MYSQL_DATABASE", "MYSQL_USER", "MYSQL_PASSWORD",
    "DB_URL", "DB_USER", "DB_PASSWORD", "JWT_SECRET"
)
foreach ($clave in $clavesObligatorias) {
    if (-not (Leer-Env $clave "")) {
        Fallar "Falta $clave en .env. Revisa .env.example."
    }
}

$jwt = Leer-Env "JWT_SECRET" ""
if ($jwt.Length -lt 32) {
    Fallar "JWT_SECRET debe tener al menos 32 caracteres (tiene $($jwt.Length))."
}

if ((Leer-Env "MYSQL_PASSWORD" "") -ne (Leer-Env "DB_PASSWORD" "")) {
    Write-Host "Aviso: MYSQL_PASSWORD y DB_PASSWORD no coinciden. El backend no podra conectarse a MySQL." -ForegroundColor Yellow
}

$puertoBackend = 0
if (-not [int]::TryParse((Leer-Env "SERVER_PORT" "8080"), [ref]$puertoBackend)) {
    Fallar "SERVER_PORT en .env no es un numero valido."
}
$puertoFrontend = 5173

if (-not (Test-Path "backend\mvnw.cmd")) {
    Fallar "Falta backend\mvnw.cmd. El proyecto esta incompleto."
}
if (-not (Test-Path "frontend\package.json")) {
    Fallar "Falta frontend\package.json. El proyecto esta incompleto."
}

if (Puerto-Ocupado $puertoBackend) {
    Fallar "El puerto $puertoBackend ya esta ocupado. Cierra el proceso que lo usa o cambia SERVER_PORT en .env."
}
if (Puerto-Ocupado $puertoFrontend) {
    Fallar "El puerto $puertoFrontend ya esta ocupado. Cierra el proceso que lo usa (o ejecuta detener.cmd)."
}

Write-Host "Levantando MySQL..." -ForegroundColor Cyan
$ErrorActionPreference = "Continue"
docker compose up -d
$composeUp = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($composeUp -ne 0) {
    Write-Host "No se pudo levantar MySQL y Adminer. Ultimas lineas del log:" -ForegroundColor Red
    docker compose logs --tail=40 mysql
    Fallar "Revisa que los puertos 3306 y 8081 esten libres y que Docker Desktop tenga permisos."
}

$mysqlListo = $false
$ErrorActionPreference = "Continue"
for ($i = 0; $i -lt 60; $i++) {
    $estado = docker inspect --format "{{.State.Health.Status}}" canela-mysql 2>$null
    if ($estado -eq "healthy") {
        $mysqlListo = $true
        break
    }
    Start-Sleep -Seconds 2
}
$ErrorActionPreference = "Stop"
if (-not $mysqlListo) {
    Write-Host "MySQL no quedo healthy. Ultimas lineas del log:" -ForegroundColor Red
    docker compose logs --tail=40 mysql
    Fallar "Si el volumen es de una instalacion anterior, usa el .env original o elimina el volumen con 'docker compose down -v' (borra los datos)."
}

# Si node_modules se copio de otro PC puede estar incompleto: se comprueba el ejecutable de Vite.
if (-not (Test-Path "frontend\node_modules\.bin\vite.cmd")) {
    Write-Host "Instalando dependencias del frontend (solo la primera vez)..." -ForegroundColor Cyan
    Push-Location "frontend"
    $ErrorActionPreference = "Continue"
    & npm.cmd install
    $npmCodigo = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    Pop-Location
    if ($npmCodigo -ne 0) {
        Fallar "npm install fallo. Revisa la salida de arriba y tu conexion a internet."
    }
}

Write-Host "Iniciando backend en otra ventana..." -ForegroundColor Cyan
Start-Process powershell -WorkingDirectory (Join-Path $raiz "backend") -ArgumentList @(
    "-NoProfile",
    "-NoExit",
    "-Command",
    ".\mvnw.cmd spring-boot:run"
)

if (-not (Esperar-Url "http://localhost:$puertoBackend/api/v1/productos" 120)) {
    Fallar "El backend no respondio en http://localhost:$puertoBackend. Revisa su ventana."
}

Write-Host "Iniciando frontend en otra ventana..." -ForegroundColor Cyan
# Si SERVER_PORT cambia, el frontend apunta al puerto correcto.
$env:VITE_API_URL = "http://localhost:$puertoBackend/api/v1"
Start-Process powershell -WorkingDirectory (Join-Path $raiz "frontend") -ArgumentList @(
    "-NoProfile",
    "-NoExit",
    "-Command",
    "npm.cmd run dev -- --port $puertoFrontend --strictPort"
)

if (-not (Esperar-Url "http://localhost:$puertoFrontend" 90)) {
    Fallar "El frontend no respondio en http://localhost:$puertoFrontend. Revisa su ventana."
}

Start-Process "http://localhost:$puertoFrontend"

Write-Host ""
Write-Host "Todo listo:" -ForegroundColor Green
Write-Host "  Tienda:  http://localhost:$puertoFrontend"
Write-Host "  API:     http://localhost:$puertoBackend"
Write-Host "  Swagger: http://localhost:$puertoBackend/swagger-ui.html"
Write-Host "  Adminer: http://localhost:8081"
Write-Host ""
Write-Host "Usuarios: admin@canelaymiel.cl / Admin1234  y  cliente@canelaymiel.cl / Cliente1234"
exit 0
