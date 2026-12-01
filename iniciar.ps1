# Inicia MySQL, backend y frontend, y abre la tienda en el navegador.
# Se puede ejecutar con doble clic en iniciar.cmd.
# Requiere Windows 10/11, PowerShell 5.1+, Docker Desktop, JDK 17+ y Node 20+.
$ErrorActionPreference = "Stop"
$raiz = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $raiz

$carpetaRun = Join-Path $raiz ".run"
$logBackend = Join-Path $carpetaRun "backend.log"
$logFrontend = Join-Path $carpetaRun "frontend.log"

function Fallar($mensaje) {
    Write-Host $mensaje -ForegroundColor Red
    exit 1
}

# Muestra las ultimas lineas de un log para poder ver el error sin abrir nada.
function Mostrar-Log($ruta, $lineas = 40) {
    if (-not (Test-Path $ruta)) { return }
    Write-Host ""
    Write-Host "Ultimas lineas de ${ruta}:" -ForegroundColor DarkGray
    Get-Content $ruta -Tail $lineas -ErrorAction SilentlyContinue
    Write-Host ""
}

# Espera a que una URL responda. Si el proceso que la sirve termina, corta de inmediato
# en vez de seguir esperando hasta el final.
function Esperar-Servicio($url, $proceso, $intentos = 90) {
    for ($i = 0; $i -lt $intentos; $i++) {
        if ($proceso -and $proceso.HasExited) { return "detenido" }
        try {
            Invoke-WebRequest -UseBasicParsing $url -TimeoutSec 2 | Out-Null
            return "ok"
        } catch {
            Start-Sleep -Seconds 2
        }
    }
    if ($proceso -and $proceso.HasExited) { return "detenido" }
    return "tiempo"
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

function Escapar-SQL($valor) {
    return $valor.Replace('\', '\\').Replace("'", "\'")
}

# Ejecuta SQL dentro del contenedor MySQL usando MYSQL_PWD (la clave no queda en el .env de Windows).
function Ejecutar-MySQL($usuario, $clave, $base, $sql) {
    $ErrorActionPreference = "Continue"
    $argumentos = @(
        "exec", "-e", "MYSQL_PWD=$clave", "canela-mysql",
        "mysql", "--host=127.0.0.1", "--user=$usuario"
    )
    if ($base) { $argumentos += "--database=$base" }
    $argumentos += "--execute=$sql"
    $salida = & docker @argumentos 2>&1
    $codigo = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    return @{ Codigo = $codigo; Salida = (($salida | ForEach-Object { "$_" }) -join "`n") }
}

function Probar-MySQL($usuario, $clave, $base) {
    if (-not $usuario) { return $false }
    $resultado = Ejecutar-MySQL $usuario $clave $base "SELECT 1"
    return ($resultado.Codigo -eq 0)
}

# El volumen de MySQL conserva la clave con la que se creo la primera vez. Si despues
# se edito el .env, el backend recibe "Access denied". Aqui se comprueba la clave del
# .env y, si no coincide, se corrige con la clave de root sin borrar los datos.
function Asegurar-MySQL($usuario, $clave, $base) {
    if (Probar-MySQL $usuario $clave $base) { return $true }

    $root = Leer-Env "MYSQL_ROOT_PASSWORD" ""
    if (-not $root) { return $false }
    if (-not (Probar-MySQL "root" $root "")) {
        Write-Host "La clave de root del .env tampoco coincide con la guardada en el volumen." -ForegroundColor Yellow
        return $false
    }

    $u = Escapar-SQL $usuario
    $p = Escapar-SQL $clave
    $b = Escapar-SQL $base
    $sql = "CREATE DATABASE IF NOT EXISTS ``$b`` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;" +
        " CREATE USER IF NOT EXISTS '$u'@'%' IDENTIFIED BY '$p';" +
        " ALTER USER '$u'@'%' IDENTIFIED BY '$p';" +
        " GRANT ALL PRIVILEGES ON ``$b``.* TO '$u'@'%';" +
        " FLUSH PRIVILEGES;"

    $resultado = Ejecutar-MySQL "root" $root "" $sql
    if ($resultado.Codigo -ne 0) {
        Write-Host $resultado.Salida -ForegroundColor DarkGray
        return $false
    }
    return (Probar-MySQL $usuario $clave $base)
}

# Detiene el arbol completo de un proceso lanzado por este script (cmd -> maven/java, cmd -> node).
function Detener-Proceso($proceso) {
    if (-not $proceso -or $proceso.HasExited) { return }
    $ErrorActionPreference = "Continue"
    & taskkill /PID $proceso.Id /T /F *> $null
    $ErrorActionPreference = "Stop"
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
    Write-Host "Aviso: MYSQL_PASSWORD y DB_PASSWORD no coinciden. El backend usara DB_PASSWORD." -ForegroundColor Yellow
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
    Fallar "El puerto $puertoBackend ya esta ocupado. Cierra el proceso que lo usa (o ejecuta detener.cmd) o cambia SERVER_PORT en .env."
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

# Comprueba que las claves del .env sirvan de verdad. El volumen guarda la clave de la
# primera inicializacion: si el .env cambio despues, aqui se corrigen sin perder datos.
Write-Host "Comprobando las claves de MySQL..." -ForegroundColor Cyan
$dbUsuario = Leer-Env "DB_USER" ""
$dbClave = Leer-Env "DB_PASSWORD" ""
$dbBase = Leer-Env "MYSQL_DATABASE" "canela_miel"
if ((Leer-Env "DB_URL" "") -match '/([^/?]+)(\?|$)') { $dbBase = $Matches[1] }

$dbOkAntes = Probar-MySQL $dbUsuario $dbClave $dbBase
if (-not $dbOkAntes) {
    Write-Host "La clave de MySQL no coincide con el .env. Intentando sincronizarla (los datos se conservan)..." -ForegroundColor Yellow
}
if (-not (Asegurar-MySQL $dbUsuario $dbClave $dbBase)) {
    Fallar @"
No se pudo conectar a MySQL con DB_USER/DB_PASSWORD del .env y tampoco se pudo corregir
la clave con MYSQL_ROOT_PASSWORD. El volumen de MySQL conserva las claves de la primera vez
que se creo (no cambian al editar .env).

Opciones:
  1) Pon en .env las claves originales del volumen y vuelve a ejecutar.
  2) Recrea la base con:  docker compose down -v
     (esto BORRA los datos: la app creara de nuevo usuarios y datos de demostracion).
"@
}
if (-not $dbOkAntes) {
    Write-Host "Claves de MySQL sincronizadas con el .env." -ForegroundColor Green
}

# Adminer usa MYSQL_USER/MYSQL_PASSWORD: si son distintos, tambien se dejan listos.
$mysqlUsuario = Leer-Env "MYSQL_USER" ""
$mysqlClave = Leer-Env "MYSQL_PASSWORD" ""
if ($mysqlUsuario -and ($mysqlUsuario -ne $dbUsuario -or $mysqlClave -ne $dbClave)) {
    Asegurar-MySQL $mysqlUsuario $mysqlClave $dbBase | Out-Null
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

# Los servicios se lanzan con la salida a archivos de log y ventanas ocultas. Asi no se
# quedan bloqueados escribiendo en la consola y, si algo falla, el error queda a la vista.
New-Item -ItemType Directory -Force $carpetaRun | Out-Null
Remove-Item $logBackend, $logFrontend -ErrorAction SilentlyContinue

$lanzadorBackend = Join-Path $carpetaRun "backend.cmd"
@(
    "@echo off",
    'cd /d "%~dp0..\backend"',
    'call .\mvnw.cmd spring-boot:run > "%~dp0backend.log" 2>&1'
) | Set-Content -Path $lanzadorBackend -Encoding ASCII

$lanzadorFrontend = Join-Path $carpetaRun "frontend.cmd"
$lineaViteApi = 'set "VITE_API_URL=http://localhost:' + $puertoBackend + '/api/v1"'
$lineaViteDev = 'call npm.cmd run dev -- --port ' + $puertoFrontend + ' --strictPort > "%~dp0frontend.log" 2>&1'
@(
    "@echo off",
    'cd /d "%~dp0..\frontend"',
    $lineaViteApi,
    $lineaViteDev
) | Set-Content -Path $lanzadorFrontend -Encoding ASCII

Write-Host "Iniciando backend..." -ForegroundColor Cyan
$procesoBackend = Start-Process -FilePath $lanzadorBackend -WorkingDirectory $raiz -WindowStyle Hidden -PassThru
$estadoBackend = Esperar-Servicio "http://localhost:$puertoBackend/api/v1/productos" $procesoBackend 150
if ($estadoBackend -ne "ok") {
    Mostrar-Log $logBackend
    Detener-Proceso $procesoBackend
    if (Test-Path $logBackend) {
        $textoLog = Get-Content $logBackend -Raw -ErrorAction SilentlyContinue
        if ($textoLog -match "Access denied") {
            Fallar "El backend no pudo entrar a MySQL (Access denied). Revisa DB_USER/DB_PASSWORD en .env y ejecuta de nuevo el script."
        }
        if ($textoLog -match "Port $puertoBackend was already in use|Web server failed to start") {
            Fallar "El puerto $puertoBackend estaba ocupado cuando arranco el backend. Ejecuta detener.cmd y vuelve a intentar."
        }
    }
    Fallar "El backend no respondio en http://localhost:$puertoBackend. El detalle esta en $logBackend."
}

Write-Host "Iniciando frontend..." -ForegroundColor Cyan
# Si SERVER_PORT cambia, el lanzador ya apunta el frontend al puerto correcto.
$procesoFrontend = Start-Process -FilePath $lanzadorFrontend -WorkingDirectory $raiz -WindowStyle Hidden -PassThru
$estadoFrontend = Esperar-Servicio "http://localhost:$puertoFrontend" $procesoFrontend 90
if ($estadoFrontend -ne "ok") {
    Mostrar-Log $logFrontend
    Detener-Proceso $procesoFrontend
    Detener-Proceso $procesoBackend
    Fallar "El frontend no respondio en http://localhost:$puertoFrontend. El detalle esta en $logFrontend."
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
Write-Host ""
Write-Host "Backend y frontend quedan en segundo plano. Para ver sus mensajes:" -ForegroundColor DarkGray
Write-Host "  Get-Content .run\backend.log -Wait" -ForegroundColor DarkGray
Write-Host "  Get-Content .run\frontend.log -Wait" -ForegroundColor DarkGray
Write-Host "Para detener todo usa detener.cmd." -ForegroundColor DarkGray
exit 0
