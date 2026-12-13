@echo off
rem ComfyUI chill en un solo archivo: doble clic y listo.
rem Comprueba ComfyUI en localhost:8188, arranca cloudflared,
rem captura la URL trycloudflare y la publica en comfy.txt del
rem repo PRIVADO web-tunel si hay token, o la copia al portapapeles.
rem El tunel queda vivo hasta Ctrl+C o cerrar esta ventana.
rem
rem Antes: ComfyUI encendido en localhost:8188 con
rem   --enable-cors-header "*"
rem y cloudflared instalado en el PATH.
rem
rem Token (opcional): fine-grained de GitHub, solo repo
rem aitob96/web-tunel (privado) con Contents read/write. El
rem token de rescate-tunel ya no sirve: la URL de tu PC no
rem debe ser publica porque ComfyUI no tiene contrasena.
rem Guardado en
rem tu PC (nunca en el repo): variable COMFY_GITHUB_TOKEN o
rem archivo comfy-token.txt junto a este bat.
setlocal
set "COMFY_BAT_PATH=%~f0"
rem El marcador se construye por trozos para que no aparezca
rem literal en esta linea: si apareciera, PowerShell empezaria
rem a ejecutar desde aqui y se comeria las lineas batch.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$m = '#PS' + 'START'; $c = Get-Content -LiteralPath $env:COMFY_BAT_PATH -Raw -Encoding UTF8; Invoke-Expression $c.Substring($c.IndexOf($m) + $m.Length)"
set "COMFY_EXIT=%ERRORLEVEL%"
if not "%COMFY_EXIT%"=="0" pause
exit /b %COMFY_EXIT%
#PSSTART
$ErrorActionPreference = "Stop"
$Puerto = 8188
$Api = "https://api.github.com/repos/aitob96/web-tunel/contents/comfy.txt"
$proc = $null
$codigo = 0

try {
    try {
        Invoke-RestMethod "http://localhost:$Puerto/system_stats" `
            -TimeoutSec 5 | Out-Null
    } catch {
        throw "ComfyUI no responde en localhost:$Puerto. Enciendelo con --enable-cors-header `"*`" y reintenta."
    }

    if (-not (Get-Command cloudflared -ErrorAction SilentlyContinue)) {
        throw "cloudflared no esta en el PATH. Instalalo y reintenta."
    }

    $log = Join-Path $env:TEMP ("comfy-cloudflared-" + $PID + ".log")
    $logOut = Join-Path $env:TEMP ("comfy-cloudflared-" + $PID + ".out.log")
    Remove-Item $log, $logOut -ErrorAction SilentlyContinue
    $proc = Start-Process cloudflared `
        -ArgumentList @("tunnel", "--url", "http://localhost:$Puerto") `
        -RedirectStandardError $log -RedirectStandardOutput $logOut `
        -NoNewWindow -PassThru

    $url = $null
    for ($i = 0; $i -lt 60 -and -not $url; $i++) {
        Start-Sleep -Seconds 1
        $proc.Refresh()
        if ($proc.HasExited) { break }
        try {
            if (Test-Path $log) {
                $texto = Get-Content $log -Raw -ErrorAction Stop
                if ($texto -match "https://[a-z0-9-]+\.trycloudflare\.com") {
                    $url = $Matches[0]
                }
            }
        } catch {
            # El log puede estar bloqueado un instante; siguiente vuelta.
        }
    }
    if (-not $url) {
        throw "cloudflared no dio URL. Mira el log: $log"
    }
    Write-Host "ComfyUI en $url"

    $token = $env:COMFY_GITHUB_TOKEN
    $archivoToken = Join-Path (Split-Path $env:COMFY_BAT_PATH) "comfy-token.txt"
    if (-not $token -and (Test-Path $archivoToken)) {
        $token = (Get-Content $archivoToken -Raw).Trim()
    }

    $publicado = $false
    if ($token) {
        try {
            $cabeceras = @{
                Authorization = "Bearer $token"
                Accept = "application/vnd.github+json"
                "X-GitHub-Api-Version" = "2022-11-28"
                "User-Agent" = "comfy-puntero"
            }
            $sha = $null
            try {
                $actual = Invoke-RestMethod "$Api`?ref=main" -Headers $cabeceras
                $sha = $actual.sha
            } catch {
                # Sin comfy.txt todavia: se crea sin sha.
            }
            $cuerpo = @{
                message = "Puntero ComfyUI: nueva URL"
                branch = "main"
                content = [Convert]::ToBase64String(
                    [Text.Encoding]::UTF8.GetBytes("$url`n"))
            }
            if ($sha) { $cuerpo.sha = $sha }
            Invoke-RestMethod $Api -Method Put -Headers $cabeceras `
                -ContentType "application/json" `
                -Body ($cuerpo | ConvertTo-Json -Compress) | Out-Null
            $publicado = $true
            Write-Host "Puntero comfy.txt publicado en web-tunel (privado)."
        } catch {
            Write-Host "No se pudo publicar el puntero: $($_.Exception.Message)"
        }
    }
    if (-not $publicado) {
        try {
            Set-Clipboard $url
            Write-Host "URL copiada al portapapeles. Pegala en el Estudio y pulsa Guardar."
        } catch {
            Write-Host "Copia la URL de arriba y pegala en el Estudio."
        }
    }

    Write-Host "Tunel vivo. Ctrl+C o cierra la ventana para parar."
    $proc.WaitForExit()
    $proc.Refresh()
    if ($proc.ExitCode -ne 0) {
        Write-Host "cloudflared termino con codigo $($proc.ExitCode). Mira el log: $log"
        $codigo = 1
    }
} catch {
    Write-Host $_.Exception.Message
    $codigo = 1
} finally {
    if ($proc) {
        $proc.Refresh()
        if (-not $proc.HasExited) {
            Stop-Process -Id $proc.Id -ErrorAction SilentlyContinue
        }
    }
}
exit $codigo
