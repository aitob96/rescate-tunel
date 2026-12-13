@echo off
rem ComfyUI chill en un solo archivo: doble clic y listo.
rem Comprueba ComfyUI en localhost:8188, arranca cloudflared,
rem captura la URL trycloudflare y la publica en comfy.txt del
rem repo rescate-tunel si hay token, o la copia al portapapeles.
rem
rem Antes: ComfyUI encendido en localhost:8188 con
rem   --enable-cors-header "*"
rem y cloudflared instalado en el PATH.
rem
rem Token (opcional): fine-grained de GitHub, solo repo
rem aitob96/rescate-tunel con Contents read/write, guardado en
rem tu PC (nunca en el repo): variable COMFY_GITHUB_TOKEN o
rem archivo comfy-token.txt junto a este bat.
setlocal
set "COMFY_BAT_PATH=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$c = Get-Content -LiteralPath $env:COMFY_BAT_PATH -Raw -Encoding UTF8; Invoke-Expression $c.Substring($c.IndexOf('#PSSTART'))"
pause
exit /b %ERRORLEVEL%

#PSSTART
$ErrorActionPreference = "Stop"
$Puerto = 8188
$Api = "https://api.github.com/repos/aitob96/rescate-tunel/contents/comfy.txt"

try {
    Invoke-RestMethod "http://localhost:$Puerto/system_stats" `
        -TimeoutSec 5 | Out-Null
} catch {
    Write-Host "ComfyUI no responde en localhost:$Puerto. Enciendelo con --enable-cors-header `"*`" y reintenta."
    exit 1
}

$log = Join-Path $env:TEMP "comfy-cloudflared.log"
Remove-Item $log -ErrorAction SilentlyContinue
$proc = Start-Process cloudflared `
    -ArgumentList "tunnel", "--url", "http://localhost:$Puerto" `
    -RedirectStandardError $log -NoNewWindow -PassThru

$url = $null
for ($i = 0; $i -lt 60 -and -not $url; $i++) {
    Start-Sleep -Seconds 1
    if (Test-Path $log) {
        $texto = Get-Content $log -Raw -ErrorAction SilentlyContinue
        if ($texto -match "https://[a-z0-9-]+\.trycloudflare\.com") {
            $url = $Matches[0]
        }
    }
}
if (-not $url) {
    Write-Host "cloudflared no dio URL. Mira $log"
    Stop-Process $proc -ErrorAction SilentlyContinue
    exit 1
}
Write-Host "ComfyUI en $url"

$token = $env:COMFY_GITHUB_TOKEN
$archivoToken = Join-Path (Split-Path $env:COMFY_BAT_PATH) "comfy-token.txt"
if (-not $token -and (Test-Path $archivoToken)) {
    $token = (Get-Content $archivoToken -Raw).Trim()
}

if ($token) {
    $cabeceras = @{
        Authorization = "Bearer $token"
        Accept = "application/vnd.github+json"
        "X-GitHub-Api-Version" = "2022-11-28"
        "User-Agent" = "comfy-puntero"
    }
    $sha = $null
    try {
        $actual = Invoke-RestMethod $Api -Headers $cabeceras
        $sha = $actual.sha
    } catch { }
    $cuerpo = @{
        message = "Puntero ComfyUI: nueva URL"
        content = [Convert]::ToBase64String(
            [Text.Encoding]::UTF8.GetBytes("$url`n"))
    }
    if ($sha) { $cuerpo.sha = $sha }
    Invoke-RestMethod $Api -Method Put -Headers $cabeceras `
        -ContentType "application/json" `
        -Body ($cuerpo | ConvertTo-Json) | Out-Null
    Write-Host "Puntero comfy.txt publicado en rescate-tunel."
} else {
    Set-Clipboard $url
    Write-Host "Sin token: URL copiada al portapapeles. Pegala en el Estudio y pulsa Guardar."
}

Write-Host "Tunel vivo. Ctrl+C para parar."
try { Wait-Process $proc } finally {
    Stop-Process $proc -ErrorAction SilentlyContinue
}
