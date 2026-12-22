# Limpeza segura com lista fechada de alvos (sem administrador).
# Nunca fecha navegadores, nunca apaga senhas/favoritos/historico/Documentos/Lixeira.
# Texto sem acentos de proposito: o PowerShell 5.1 le .ps1 sem BOM como ANSI.
#   limpar.ps1                                                   lista os alvos validos (nao apaga nada)
#   limpar.ps1 -Alvos CacheEdge,Temp,Npm -Simular                mostra o que seria apagado, sem apagar
#   limpar.ps1 -Alvos CacheEdge,Temp,Npm                         executa a limpeza nos alvos autorizados
#   limpar.ps1 -Instaladores "setup.exe,app.msi" -Simular        simula remocao de instaladores em Downloads
param(
  [string]$Alvos = '',
  [string[]]$Instaladores = @(),
  [switch]$Simular,
  [int]$HorasTemp = 24
)
$ErrorActionPreference = 'SilentlyContinue'

$l = $env:LOCALAPPDATA
$u = $env:USERPROFILE
$sysDrive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd(':') } else { 'C' }

$alvosValidos = @(
  'CacheEdge', 'CacheChrome', 'CacheBrave', 'CacheOpera', 'CacheOperaGX', 'CacheVivaldi', 'CacheFirefox',
  'Temp', 'Npm', 'Pip', 'Yarn', 'Uv', 'CrashDumps', 'Atualizadores'
)

$alvosLista = @($Alvos -split ',' | ForEach-Object Trim | Where-Object { $_ })
$instLista = @($Instaladores | ForEach-Object { $_ -split ',' } | ForEach-Object Trim | Where-Object { $_ })

if ($alvosLista.Count -eq 0 -and $instLista.Count -eq 0) {
  'Nenhum alvo informado; nada foi alterado.'
  "Alvos validos para -Alvos: $($alvosValidos -join ', ')"
  'Use -Simular para ver quanto seria liberado antes de apagar.'
  return
}

function Test-ReparsePoint($item) {
  ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0
}

function Get-PastaBytesSegura($p) {
  if (-not $p -or -not (Test-Path -LiteralPath $p)) { return [int64]0 }
  $soma = [int64]0
  $pilha = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
  try { $pilha.Push((New-Object System.IO.DirectoryInfo($p))) } catch { return [int64]0 }
  while ($pilha.Count -gt 0) {
    $dir = $pilha.Pop()
    if (Test-ReparsePoint $dir) { continue }
    try {
      foreach ($f in $dir.EnumerateFiles()) { $soma += $f.Length }
      foreach ($sub in $dir.EnumerateDirectories()) { $pilha.Push($sub) }
    } catch { }
  }
  $soma
}

function Remove-ConteudoPasta($pasta, [switch]$DryRun, [datetime]$AntesDe = [datetime]::MaxValue, [string[]]$IgnorarPrefixo = @()) {
  if (-not $pasta -or -not (Test-Path -LiteralPath $pasta)) {
    return [pscustomobject]@{ Bytes = [int64]0; Arquivos = 0; Ignorados = 0 }
  }
  $root = Get-Item -LiteralPath $pasta -Force -ErrorAction SilentlyContinue
  if (-not $root -or (Test-ReparsePoint $root)) {
    return [pscustomobject]@{ Bytes = [int64]0; Arquivos = 0; Ignorados = 0 }
  }

  $bytes = [int64]0; $arqs = 0; $ign = 0
  $filhos = @(Get-ChildItem -LiteralPath $pasta -Force -ErrorAction SilentlyContinue)
  foreach ($item in $filhos) {
    if (Test-ReparsePoint $item) { $ign++; continue }
    $pular = $false
    foreach ($pref in $IgnorarPrefixo) {
      if ($item.Name -like "$pref*") { $pular = $true; break }
    }
    if ($pular) { $ign++; continue }
    if ($AntesDe -ne [datetime]::MaxValue -and $item.LastWriteTime -gt $AntesDe) { $ign++; continue }

    if ($item.PSIsContainer) {
      $tam = Get-PastaBytesSegura $item.FullName
      if ($DryRun) {
        $bytes += $tam; $arqs++
      } else {
        Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
        $restante = if (Test-Path -LiteralPath $item.FullName) { Get-PastaBytesSegura $item.FullName } else { [int64]0 }
        $ganho = [math]::Max([int64]0, $tam - $restante)
        $bytes += $ganho
        if (-not (Test-Path -LiteralPath $item.FullName)) { $arqs++ } else { $ign++ }
      }
    } else {
      $tam = $item.Length
      if ($DryRun) {
        $bytes += $tam; $arqs++
      } else {
        Remove-Item -LiteralPath $item.FullName -Force -ErrorAction SilentlyContinue
        if (-not (Test-Path -LiteralPath $item.FullName)) { $bytes += $tam; $arqs++ } else { $ign++ }
      }
    }
  }
  [pscustomobject]@{ Bytes = $bytes; Arquivos = $arqs; Ignorados = $ign }
}

function Get-PastasCacheChromium($basePerfis) {
  $res = @()
  if (-not (Test-Path -LiteralPath $basePerfis)) { return $res }
  $perfis = @(Get-ChildItem -LiteralPath $basePerfis -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -eq 'Guest Profile' })
  if ($perfis.Count -eq 0 -and (Test-Path -LiteralPath (Join-Path $basePerfis 'Cache'))) {
    $perfis = @(Get-Item -LiteralPath $basePerfis)
  }
  foreach ($pf in $perfis) {
    foreach ($sub in 'Cache', 'Code Cache', 'Service Worker\CacheStorage', 'GPUCache') {
      $p = Join-Path $pf.FullName $sub
      if (Test-Path -LiteralPath $p) { $res += $p }
    }
  }
  $res
}

function Clear-Navegador($nome, $procNome, $pastas) {
  $rodando = @(Get-Process -Name $procNome -ErrorAction SilentlyContinue).Count -gt 0
  if ($rodando) {
    return [pscustomobject]@{ Bytes = [int64]0; Mensagem = "PULADO ($nome): navegador esta aberto ($procNome). Feche-o antes de limpar o cache." }
  }
  if (-not $pastas -or $pastas.Count -eq 0) {
    return [pscustomobject]@{ Bytes = [int64]0; Mensagem = "${nome}: nenhuma pasta de cache encontrada." }
  }
  $tot = [int64]0; $ign = 0
  foreach ($p in $pastas) {
    $r = Remove-ConteudoPasta $p -DryRun:$Simular
    $tot += $r.Bytes; $ign += $r.Ignorados
  }
  $mb = [math]::Round($tot / 1MB, 1)
  $verb = if ($Simular) { 'seriam liberados' } else { 'liberados' }
  $extra = if ($ign -gt 0) { " ($ign itens em uso/ignorados)" } else { '' }
  [pscustomobject]@{ Bytes = $tot; Mensagem = "${nome}: $mb MB ${verb}${extra}" }
}

$livreAntes = [math]::Round((Get-PSDrive $sysDrive).Free / 1GB, 2)
if ($Simular) { '== SIMULACAO (nada sera apagado)' } else { '== LIMPEZA' }
"Espaco livre antes em ${sysDrive}: $livreAntes GB"

$totalBytes = [int64]0

foreach ($alvo in $alvosLista) {
  switch ($alvo) {
    'CacheEdge'    { $res = Clear-Navegador 'CacheEdge' 'msedge' (Get-PastasCacheChromium "$l\Microsoft\Edge\User Data"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheChrome'  { $res = Clear-Navegador 'CacheChrome' 'chrome' (Get-PastasCacheChromium "$l\Google\Chrome\User Data"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheBrave'   { $res = Clear-Navegador 'CacheBrave' 'brave' (Get-PastasCacheChromium "$l\BraveSoftware\Brave-Browser\User Data"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheOpera'   { $res = Clear-Navegador 'CacheOpera' 'opera' (Get-PastasCacheChromium "$l\Opera Software\Opera Stable"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheOperaGX' { $res = Clear-Navegador 'CacheOperaGX' 'opera' (Get-PastasCacheChromium "$l\Opera Software\Opera GX Stable"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheVivaldi' { $res = Clear-Navegador 'CacheVivaldi' 'vivaldi' (Get-PastasCacheChromium "$l\Vivaldi\User Data"); $res.Mensagem; $totalBytes += $res.Bytes }
    'CacheFirefox' {
      $ffPastas = @()
      if (Test-Path -LiteralPath "$l\Mozilla\Firefox\Profiles") {
        $ffPastas = @(Get-ChildItem -LiteralPath "$l\Mozilla\Firefox\Profiles" -Directory | ForEach-Object { Join-Path $_.FullName 'cache2' } | Where-Object { Test-Path -LiteralPath $_ })
      }
      $res = Clear-Navegador 'CacheFirefox' 'firefox' $ffPastas; $res.Mensagem; $totalBytes += $res.Bytes
    }
    'Temp' {
      $corte = (Get-Date).AddHours(-$HorasTemp)
      $r = Remove-ConteudoPasta "$l\Temp" -DryRun:$Simular -AntesDe $corte -IgnorarPrefixo @('claude', 'antigravity', 'checkup-pc')
      $totalBytes += $r.Bytes
      $mb = [math]::Round($r.Bytes / 1MB, 1)
      $verb = if ($Simular) { 'seriam liberados' } else { 'liberados' }
      "Temp (mais antigos que ${HorasTemp}h): $mb MB $verb ($($r.Ignorados) itens recentes/protegidos mantidos)"
    }
    'Npm' {
      $r = Remove-ConteudoPasta "$l\npm-cache\_cacache" -DryRun:$Simular
      $totalBytes += $r.Bytes
      "Npm (_cacache): $([math]::Round($r.Bytes / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    'Pip' {
      $r = Remove-ConteudoPasta "$l\pip\Cache" -DryRun:$Simular
      $totalBytes += $r.Bytes
      "Pip: $([math]::Round($r.Bytes / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    'Yarn' {
      $r = Remove-ConteudoPasta "$l\Yarn\Cache" -DryRun:$Simular
      $totalBytes += $r.Bytes
      "Yarn: $([math]::Round($r.Bytes / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    'Uv' {
      $r = Remove-ConteudoPasta "$l\uv\cache" -DryRun:$Simular
      $totalBytes += $r.Bytes
      "Uv: $([math]::Round($r.Bytes / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    'CrashDumps' {
      $r = Remove-ConteudoPasta "$l\CrashDumps" -DryRun:$Simular
      $totalBytes += $r.Bytes
      "CrashDumps: $([math]::Round($r.Bytes / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    'Atualizadores' {
      $pastasUpd = @(Get-ChildItem -LiteralPath $l -Directory -Filter '*-updater' -ErrorAction SilentlyContinue)
      $totUpd = [int64]0
      foreach ($pu in $pastasUpd) {
        $r = Remove-ConteudoPasta $pu.FullName -DryRun:$Simular
        $totUpd += $r.Bytes
      }
      $totalBytes += $totUpd
      "Atualizadores (*-updater, $($pastasUpd.Count) pastas): $([math]::Round($totUpd / 1MB, 1)) MB $(if ($Simular) { 'seriam liberados' } else { 'liberados' })"
    }
    default {
      "Alvo desconhecido ignorado: $alvo (validos: $($alvosValidos -join ', '))"
    }
  }
}

if ($instLista.Count -gt 0) {
  $dirDown = Join-Path $u 'Downloads'
  $extPermitidas = @('.exe', '.msi', '.msix', '.msp')
  foreach ($nomeArq in $instLista) {
    if ($nomeArq -match '[\\/:]' -or $nomeArq -eq '..' -or $nomeArq -like '*..*') {
      "BLOQUEADO (caminho invalido): $nomeArq"
      continue
    }
    $caminho = Join-Path $dirDown $nomeArq
    if (-not (Test-Path -LiteralPath $caminho -PathType Leaf)) {
      "Instalador nao encontrado em Downloads: $nomeArq"
      continue
    }
    $fi = Get-Item -LiteralPath $caminho -Force
    if ($fi.Extension.ToLower() -notin $extPermitidas) {
      "BLOQUEADO (nao e instalador permitido): $nomeArq"
      continue
    }
    $mb = [math]::Round($fi.Length / 1MB, 1)
    if ($Simular) {
      $totalBytes += $fi.Length
      "Instalador $nomeArq : $mb MB seriam liberados"
    } else {
      Remove-Item -LiteralPath $caminho -Force -ErrorAction SilentlyContinue
      if (-not (Test-Path -LiteralPath $caminho)) {
        $totalBytes += $fi.Length
        "Instalador $nomeArq : $mb MB liberados"
      } else {
        "NAO APAGADO (em uso ou sem permissao): $nomeArq"
      }
    }
  }
}

$totalMB = [math]::Round($totalBytes / 1MB, 1)
$totalGB = [math]::Round($totalBytes / 1GB, 2)
$livreDepois = [math]::Round((Get-PSDrive $sysDrive).Free / 1GB, 2)
if ($Simular) {
  "== Total estimado na simulacao: $totalMB MB ($totalGB GB)"
} else {
  "== Total efetivamente apagado pela limpeza: $totalMB MB ($totalGB GB)"
  "Espaco livre depois em ${sysDrive}: $livreDepois GB (variacao no disco: $([math]::Round($livreDepois - $livreAntes, 2)) GB)"
}
