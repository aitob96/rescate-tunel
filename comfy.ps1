# ComfyUI chill: expone tu ComfyUI local con un Quick Tunnel y
# publica la URL en comfy.txt del repo rescate-tunel, igual que
# url.txt con la web. Sin token, copia la URL al portapapeles
# para pegarla en el Estudio.
#
# Antes: ComfyUI encendido en localhost:8188 con
#   --enable-cors-header "*"
# y cloudflared instalado en el PATH.
#
# Token (opcional): fine-grained de GitHub, solo repo
# aitob96/rescate-tunel con Contents read/write, guardado en
# tu PC (nunca en este repo):
#   $env:COMFY_GITHUB_TOKEN = "github_pat_..."
# o en el archivo comfy-token.txt junto a este script.
#
# Uso:  powershell -ExecutionPolicy Bypass -File comfy.ps1

$ErrorActionPreference = "Stop"
$Puerto = 8188
$Api = "https://api.github.com/repos/aitob96/rescate-tunel/contents/comfy.txt"

try {
    Invoke-RestMethod "http://localhost:$Puerto/system_stats" `
        -TimeoutSec 5 | Out-Null
} catch {
    Write-Host "ComfyUI no responde en localhost:$Puerto. " +
        "Enciéndelo con --enable-cors-header `"*`" y reintenta."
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
$archivoToken = Join-Path $PSScriptRoot "comfy-token.txt"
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
    Write-Host "Sin token: URL copiada al portapapeles. " +
        "Pégala en el Estudio y pulsa Guardar."
}

Write-Host "Túnel vivo. Ctrl+C para parar."
try { Wait-Process $proc } finally {
    Stop-Process $proc -ErrorAction SilentlyContinue
}
