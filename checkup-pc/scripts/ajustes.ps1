# Ajustes reversiveis do usuario atual (sem administrador). Guarda copia do estado anterior para desfazer.
# Rode pelo terminal da maquina (no app Claude Desktop para Windows, a ferramenta interna isola HKCU).
# Texto sem acentos de proposito: o PowerShell 5.1 le .ps1 sem BOM como ANSI.
#   ajustes.ps1                                              so mostra o estado
#   ajustes.ps1 -Desligar Jogos,Sugestoes                    desliga gravacao de jogos e sugestoes do Windows
#   ajustes.ps1 -DesativarInicio "Spotify,OneDrive"          desativa itens de inicializacao do usuario
#   ajustes.ps1 -DesativarLimpadores                         desativa otimizadores/limpadores de RAM detectados
#   ajustes.ps1 -DesativarSuplemento "Excel:PDFMaker.OfficeAddin"  desliga suplemento do Office
#   ajustes.ps1 -Energia Equilibrado                         coloca plano e modo de energia em Equilibrado
#   ajustes.ps1 -RestaurarTudo                               volta tudo ao estado guardado antes das mudancas
param(
  [string]$Desligar = '',
  [string]$Religar = '',
  [string]$DesativarInicio = '',
  [string]$ReativarInicio = '',
  [switch]$DesativarLimpadores,
  [string]$DesativarSuplemento = '',
  [string]$ReativarSuplemento = '',
  [ValidateSet('', 'Equilibrado', 'Restaurar')][string]$Energia = '',
  [switch]$RestaurarTudo,
  [string]$PastaEstado = ''
)
$ErrorActionPreference = 'Stop'

$regexLimpadores = '(?i)(^|[\\/"''\s_-])((Edge|Fire|Chrome|Opera|Brave|Vivaldi|Water|Pale|Libre|Thunder|Browser)min|Chromin|memreduct|CleanMem|ISLC|Intelligent.*standby|WiseMemoryOptim|ReduceMemory|WinMemoryCleaner|MemoryCleaner|SmartRAM|RAMSaver|RAMRush|SuperRam|MemBoost|MemoryBooster|MemoryOptimizer|RamCleaner|RamBooster|MemDefrag|EmptyStandbyList|FreeRAM|MzRamBooster|AutoRamCleaner)'

$cv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'
$cdm = "$cv\ContentDeliveryManager"
$saBase = "$cv\Explorer\StartupApproved"
$uwpBase = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
if (-not $PastaEstado) { $PastaEstado = Join-Path $env:USERPROFILE '.checkup-pc' }
$arquivoBackup = Join-Path $PastaEstado 'ajustes-antes.json'

# Ajustes gerais do Windows: lista de (chave, valor, desligado, ligado)
$itens = [ordered]@{
  Jogos     = @(
    @('HKCU:\System\GameConfigStore', 'GameDVR_Enabled', 0, 1),
    @("$cv\GameDVR", 'AppCaptureEnabled', 0, 1)
  )
  Sugestoes = @(
    @($cdm, 'SilentInstalledAppsEnabled', 0, 1),
    @($cdm, 'SoftLandingEnabled', 0, 1),
    @($cdm, 'SystemPaneSuggestionsEnabled', 0, 1),
    @($cdm, 'SubscribedContent-338388Enabled', 0, 1),
    @($cdm, 'SubscribedContent-338389Enabled', 0, 1),
    @($cdm, 'SubscribedContent-353694Enabled', 0, 1),
    @($cdm, 'SubscribedContent-353696Enabled', 0, 1),
    @($cdm, 'SubscribedContent-310093Enabled', 0, 1)
  )
}

function ConvertTo-Hashtable($obj) {
  $h = [ordered]@{}
  if ($null -eq $obj) { return $h }
  if ($obj -is [System.Collections.IDictionary]) {
    foreach ($k in $obj.Keys) { $h[$k] = $obj[$k] }
    return $h
  }
  foreach ($p in $obj.PSObject.Properties) { $h[$p.Name] = $p.Value }
  $h
}

function Get-Backup {
  if (Test-Path -LiteralPath $arquivoBackup) {
    $raw = Get-Content -LiteralPath $arquivoBackup -Raw -Encoding UTF8 | ConvertFrom-Json
    return [ordered]@{
      Registro    = ConvertTo-Hashtable $raw.Registro
      Inicio      = ConvertTo-Hashtable $raw.Inicio
      Suplementos = ConvertTo-Hashtable $raw.Suplementos
      Energia     = ConvertTo-Hashtable $raw.Energia
    }
  }
  [ordered]@{ Registro = [ordered]@{}; Inicio = [ordered]@{}; Suplementos = [ordered]@{}; Energia = [ordered]@{} }
}

function Save-Backup($bk) {
  New-Item -ItemType Directory -Force -Path $PastaEstado | Out-Null
  [pscustomobject]$bk | ConvertTo-Json -Depth 6 | Out-File -LiteralPath $arquivoBackup -Encoding utf8
}

function Get-RegVal($path, $name) {
  if (-not (Test-Path -LiteralPath $path)) { return $null }
  try { (Get-Item -LiteralPath $path).GetValue($name, $null) } catch { $null }
}

function Save-RegOriginal($bk, $path, $name) {
  $id = "$path|$name"
  if ($bk.Registro.Contains($id)) { return }
  $v = Get-RegVal $path $name
  $bk.Registro[$id] = [pscustomobject]@{ Path = $path; Name = $name; Existe = ($null -ne $v); Valor = $v }
}

function Restore-RegOriginal($entry) {
  if ($entry.Existe) {
    if (-not (Test-Path -LiteralPath $entry.Path)) { New-Item -Path $entry.Path -Force | Out-Null }
    Set-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -Value ([int]$entry.Valor) -Type DWord
  } else {
    if (Test-Path -LiteralPath $entry.Path) {
      Remove-ItemProperty -LiteralPath $entry.Path -Name $entry.Name -ErrorAction SilentlyContinue
    }
  }
}

function Get-InicioUsuario {
  $lista = @()
  foreach ($par in @('Run', "$cv\Run"), @('Run32', 'HKCU:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run')) {
    if (-not (Test-Path -LiteralPath $par[1])) { continue }
    $rk = Get-Item -LiteralPath $par[1]
    $ap = if (Test-Path -LiteralPath "$saBase\$($par[0])") { Get-Item -LiteralPath "$saBase\$($par[0])" } else { $null }
    foreach ($n in $rk.Property) {
      $b = if ($ap) { $ap.GetValue($n, $null) } else { $null }
      $ativo = (-not $b -or $b[0] % 2 -eq 0)
      $lista += [pscustomobject]@{
        Nome    = $n
        Tipo    = $par[0]
        Ativo   = $ativo
        Comando = [string]$rk.GetValue($n)
        Chave   = "$saBase\$($par[0])"
      }
    }
  }
  $pasta = [Environment]::GetFolderPath('Startup')
  $apSf = if (Test-Path -LiteralPath "$saBase\StartupFolder") { Get-Item -LiteralPath "$saBase\StartupFolder" } else { $null }
  if ($pasta -and (Test-Path -LiteralPath $pasta)) {
    Get-ChildItem -LiteralPath $pasta -File | Where-Object Name -ne 'desktop.ini' | ForEach-Object {
      $b = if ($apSf) { $apSf.GetValue($_.Name, $null) } else { $null }
      $ativo = (-not $b -or $b[0] % 2 -eq 0)
      $lista += [pscustomobject]@{
        Nome    = $_.Name
        Tipo    = 'StartupFolder'
        Ativo   = $ativo
        Comando = $_.FullName
        Chave   = "$saBase\StartupFolder"
      }
    }
  }
  if (Test-Path -LiteralPath $uwpBase) {
    Get-ChildItem -LiteralPath $uwpBase -ErrorAction SilentlyContinue | ForEach-Object {
      $pkg = $_.PSChildName
      $nomeCurto = ($pkg -split '_')[0]
      Get-ChildItem -LiteralPath $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
        $st = (Get-ItemProperty -LiteralPath $_.PSPath -Name 'State' -ErrorAction SilentlyContinue).State
        if ($null -ne $st) {
          $lista += [pscustomobject]@{
            Nome    = "$nomeCurto/$($_.PSChildName)"
            Tipo    = 'StoreApp'
            Ativo   = ($st -eq 2 -or $st -eq 4)
            Comando = $_.PSPath
            Chave   = $_.PSPath
            State   = [int]$st
          }
        }
      }
    }
  }
  $lista
}

function Set-InicioItem($bk, $item, $ativar) {
  $id = "$($item.Tipo)|$($item.Nome)"
  if ($item.Tipo -eq 'StoreApp') {
    if (-not $bk.Inicio.Contains($id)) {
      $bk.Inicio[$id] = [pscustomobject]@{ Tipo = 'StoreApp'; Nome = $item.Nome; Chave = $item.Chave; StateAntes = $item.State }
    }
    $novoState = if ($ativar) { 2 } else { 1 }
    Set-ItemProperty -LiteralPath $item.Chave -Name 'State' -Value $novoState -Type DWord
    "Inicio $($item.Nome) [StoreApp]: $(if ($ativar) { 'reativado' } else { 'desativado' })"
    return
  }
  if (-not (Test-Path -LiteralPath $item.Chave)) { New-Item -Path $item.Chave -Force | Out-Null }
  if (-not $bk.Inicio.Contains($id)) {
    $bAntes = Get-RegVal $item.Chave $item.Nome
    $bk.Inicio[$id] = [pscustomobject]@{
      Tipo   = $item.Tipo
      Nome   = $item.Nome
      Chave  = $item.Chave
      Existe = ($null -ne $bAntes)
      Bytes  = if ($null -ne $bAntes) { [Convert]::ToBase64String([byte[]]$bAntes) } else { $null }
    }
  }
  $bytes = if ($ativar) {
    [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
  } else {
    [byte[]]((3, 0, 0, 0) + [BitConverter]::GetBytes((Get-Date).ToFileTime()))
  }
  Set-ItemProperty -LiteralPath $item.Chave -Name $item.Nome -Value $bytes -Type Binary
  "Inicio $($item.Nome) [$($item.Tipo)]: $(if ($ativar) { 'reativado' } else { 'desativado' })"
}

function Find-InicioCorrespondente($lista, $busca) {
  $exatos = @($lista | Where-Object { $_.Nome -ieq $busca -or ($_.Nome -replace '\.(lnk|exe)$', '') -ieq $busca })
  if ($exatos.Count -gt 0) { return $exatos }
  @($lista | Where-Object { $_.Nome -like "*$busca*" })
}

function Get-SuplementosOffice {
  $res = @()
  foreach ($app in 'Excel', 'Word', 'PowerPoint', 'Outlook') {
    foreach ($esc in @(
      @('HKCU', "HKCU:\Software\Microsoft\Office\$app\Addins"),
      @('HKLM', "HKLM:\Software\Microsoft\Office\$app\Addins"),
      @('HKLM32', "HKLM:\Software\WOW6432Node\Microsoft\Office\$app\Addins")
    )) {
      if (-not (Test-Path -LiteralPath $esc[1])) { continue }
      Get-ChildItem -LiteralPath $esc[1] -ErrorAction SilentlyContinue | ForEach-Object {
        $lb = (Get-ItemProperty -LiteralPath $_.PSPath -Name 'LoadBehavior' -ErrorAction SilentlyContinue).LoadBehavior
        if ($null -ne $lb) {
          $res += [pscustomobject]@{ App = $app; Nome = $_.PSChildName; Escopo = $esc[0]; LoadBehavior = [int]$lb }
        }
      }
    }
  }
  $res
}

function Set-Suplemento($bk, $spec, $ativar) {
  if ($spec -notmatch '^(Excel|Word|PowerPoint|Outlook):(.+)$') {
    "Formato invalido para suplemento: $spec (use App:Nome, ex: Excel:PDFMaker.OfficeAddin)"
    return
  }
  $app = $Matches[1]; $nome = $Matches[2]
  $hkcuPath = "HKCU:\Software\Microsoft\Office\$app\Addins\$nome"
  $hklmPath = "HKLM:\Software\Microsoft\Office\$app\Addins\$nome"
  $hklm32Path = "HKLM:\Software\WOW6432Node\Microsoft\Office\$app\Addins\$nome"
  $existeAlgum = (Test-Path -LiteralPath $hkcuPath) -or (Test-Path -LiteralPath $hklmPath) -or (Test-Path -LiteralPath $hklm32Path)
  if (-not $existeAlgum) { "Suplemento nao encontrado: $spec"; return }

  $id = "${app}:${nome}"
  if (-not $bk.Suplementos.Contains($id)) {
    $vAntes = Get-RegVal $hkcuPath 'LoadBehavior'
    $bk.Suplementos[$id] = [pscustomobject]@{ Path = $hkcuPath; ExisteChave = (Test-Path -LiteralPath $hkcuPath); ExisteValor = ($null -ne $vAntes); Valor = $vAntes }
  }
  if ($ativar) {
    $orig = $bk.Suplementos[$id]
    if ($orig.ExisteValor) {
      if (-not (Test-Path -LiteralPath $hkcuPath)) { New-Item -Path $hkcuPath -Force | Out-Null }
      Set-ItemProperty -LiteralPath $hkcuPath -Name 'LoadBehavior' -Value ([int]$orig.Valor) -Type DWord
    } elseif (-not $orig.ExisteChave -and ((Test-Path -LiteralPath $hklmPath) -or (Test-Path -LiteralPath $hklm32Path))) {
      Remove-Item -LiteralPath $hkcuPath -Recurse -ErrorAction SilentlyContinue
    } else {
      if (-not (Test-Path -LiteralPath $hkcuPath)) { New-Item -Path $hkcuPath -Force | Out-Null }
      Set-ItemProperty -LiteralPath $hkcuPath -Name 'LoadBehavior' -Value 3 -Type DWord
    }
    "Suplemento ${id}: reativado"
  } else {
    if (-not (Test-Path -LiteralPath $hkcuPath)) { New-Item -Path $hkcuPath -Force | Out-Null }
    Set-ItemProperty -LiteralPath $hkcuPath -Name 'LoadBehavior' -Value 2 -Type DWord
    "Suplemento ${id}: desativado (LoadBehavior=2 em HKCU)"
  }
}

function Get-EnergiaAtual {
  $linha = (powercfg /getactivescheme) -join ' '
  $guidPlano = if ($linha -match '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})') { $Matches[1] } else { '' }
  $modoAc = Get-RegVal 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' 'ActiveOverlayAcPowerScheme'
  $modoDc = Get-RegVal 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' 'ActiveOverlayDcPowerScheme'
  [pscustomobject]@{ Linha = $linha; PlanoGuid = $guidPlano; ModoAc = $modoAc; ModoDc = $modoDc }
}

function Set-Energia($bk, $acao) {
  $atual = Get-EnergiaAtual
  if ($acao -eq 'Equilibrado') {
    if (-not $bk.Energia.Contains('Anterior')) {
      $bk.Energia['Anterior'] = $atual
    }
    $ErrorActionPreference = 'Continue'
    powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e | Out-Null
    powercfg /overlaysetactive 00000000-0000-0000-0000-000000000000 2>$null | Out-Null
    $ErrorActionPreference = 'Stop'
    "Energia ajustada para Equilibrado (plano e modo)."
  } elseif ($acao -eq 'Restaurar') {
    if (-not $bk.Energia.Contains('Anterior')) { 'Sem copia guardada da energia anterior.'; return }
    $ant = $bk.Energia['Anterior']
    $ErrorActionPreference = 'Continue'
    if ($ant.PlanoGuid) { powercfg /setactive $ant.PlanoGuid | Out-Null }
    if ($ant.ModoAc) { powercfg /overlaysetactive $ant.ModoAc 2>$null | Out-Null }
    $ErrorActionPreference = 'Stop'
    "Energia restaurada para $($ant.PlanoGuid) / modo $($ant.ModoAc)."
  }
}

function Show-Estado($titulo) {
  "== $titulo"
  foreach ($k in $itens.Keys) {
    $pares = @()
    foreach ($i in $itens[$k]) {
      $v = Get-RegVal $i[0] $i[1]
      $pares += "$($i[1])=$(if ($null -eq $v) { '(nao definido)' } else { $v })"
    }
    "${k}: $($pares -join ', ')"
  }
  $en = Get-EnergiaAtual
  "Energia: $($en.Linha) | ModoAC=$(if ($en.ModoAc) { $en.ModoAc } else { '(padrao)' }) | ModoDC=$(if ($en.ModoDc) { $en.ModoDc } else { '(padrao)' })"
  $inicio = Get-InicioUsuario
  $ativos = @($inicio | Where-Object Ativo)
  "Inicio do usuario ativos ($($ativos.Count)): $(if ($ativos.Count) { ($ativos | ForEach-Object { "$($_.Nome) [$($_.Tipo)]" }) -join ', ' } else { 'nenhum' })"
  $limpProc = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $regexLimpadores } | Select-Object -ExpandProperty ProcessName -Unique)
  $limpIni = @($ativos | Where-Object { ($_.Nome -replace '\.(lnk|exe)$', '') -match $regexLimpadores -or $_.Comando -match $regexLimpadores })
  "Limpadores de RAM rodando: $(if ($limpProc.Count) { $limpProc -join ', ' } else { 'nenhum' })"
  if ($limpIni.Count -gt 0) {
    "Limpadores de RAM no inicio do usuario: $(($limpIni | ForEach-Object { "$($_.Nome) [$($_.Tipo)]" }) -join ', ')"
  }
  $sups = @(Get-SuplementosOffice | Where-Object { ($_.LoadBehavior -band 3) -eq 3 -or $_.LoadBehavior -eq 1 -or $_.LoadBehavior -eq 9 })
  "Suplementos Office ativos: $(if ($sups.Count) { ($sups | ForEach-Object { "$($_.App):$($_.Nome) ($($_.Escopo), Load=$($_.LoadBehavior))" }) -join '; ' } else { 'nenhum' })"
}

$bk = Get-Backup
$mudou = $false
Show-Estado 'Antes'

if ($RestaurarTudo) {
  if (-not (Test-Path -LiteralPath $arquivoBackup)) {
    "Nenhuma copia guardada em $arquivoBackup."
  } else {
    foreach ($k in $bk.Registro.Keys) { Restore-RegOriginal $bk.Registro[$k] }
    foreach ($k in $bk.Inicio.Keys) {
      $in = $bk.Inicio[$k]
      if ($in.Tipo -eq 'StoreApp') {
        Set-ItemProperty -LiteralPath $in.Chave -Name 'State' -Value ([int]$in.StateAntes) -Type DWord
      } elseif ($in.Existe -and $in.Bytes) {
        if (-not (Test-Path -LiteralPath $in.Chave)) { New-Item -Path $in.Chave -Force | Out-Null }
        Set-ItemProperty -LiteralPath $in.Chave -Name $in.Nome -Value ([Convert]::FromBase64String($in.Bytes)) -Type Binary
      } else {
        if (Test-Path -LiteralPath $in.Chave) { Remove-ItemProperty -LiteralPath $in.Chave -Name $in.Nome -ErrorAction SilentlyContinue }
      }
    }
    foreach ($k in $bk.Suplementos.Keys) { Set-Suplemento $bk $k $true }
    if ($bk.Energia.Contains('Anterior')) { Set-Energia $bk 'Restaurar' }
    'Estado restaurado a partir da copia guardada.'
    $mudou = $true
  }
}

$dLista = @($Desligar -split ',' | ForEach-Object Trim | Where-Object { $_ })
foreach ($nome in $dLista) {
  if (-not $itens.Contains($nome)) { "Item desconhecido em -Desligar: $nome (validos: $($itens.Keys -join ', '))"; continue }
  foreach ($i in $itens[$nome]) {
    Save-RegOriginal $bk $i[0] $i[1]
    if (-not (Test-Path -LiteralPath $i[0])) { New-Item -Path $i[0] -Force | Out-Null }
    Set-ItemProperty -LiteralPath $i[0] -Name $i[1] -Value $i[2] -Type DWord
  }
  "${nome}: desligado"
  $mudou = $true
}

$rLista = @($Religar -split ',' | ForEach-Object Trim | Where-Object { $_ })
foreach ($nome in $rLista) {
  if (-not $itens.Contains($nome)) { "Item desconhecido em -Religar: $nome (validos: $($itens.Keys -join ', '))"; continue }
  foreach ($i in $itens[$nome]) {
    $id = "$($i[0])|$($i[1])"
    if ($bk.Registro.Contains($id)) {
      Restore-RegOriginal $bk.Registro[$id]
    } else {
      if (-not (Test-Path -LiteralPath $i[0])) { New-Item -Path $i[0] -Force | Out-Null }
      Set-ItemProperty -LiteralPath $i[0] -Name $i[1] -Value $i[3] -Type DWord
    }
  }
  "${nome}: restaurado/religado"
  $mudou = $true
}

$inicioAtual = Get-InicioUsuario

if ($DesativarLimpadores) {
  $alvosIni = @($inicioAtual | Where-Object { $_.Ativo -and ((($_.Nome -replace '\.(lnk|exe)$', '') -match $regexLimpadores) -or ($_.Comando -match $regexLimpadores)) })
  foreach ($it in $alvosIni) {
    Set-InicioItem $bk $it $false
    $mudou = $true
  }
  $procsLimp = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match $regexLimpadores })
  foreach ($p in $procsLimp) {
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
    "Processo encerrado: $($p.ProcessName) (PID $($p.Id))"
    $mudou = $true
  }
  # Avisa sobre limpadores em HKLM ou tarefas agendadas (exigem administrador ou Agendador)
  foreach ($hkPath in 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run', 'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run') {
    if (-not (Test-Path -LiteralPath $hkPath)) { continue }
    $rk = Get-Item -LiteralPath $hkPath
    foreach ($n in $rk.Property) {
      $cmd = [string]$rk.GetValue($n)
      if ($n -match $regexLimpadores -or $cmd -match $regexLimpadores) {
        "ATENCAO: limpador encontrado em HKLM ($n). Desative pelo Gerenciador de Tarefas ou como administrador."
      }
    }
  }
  $tarefasLimp = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\*' } | Where-Object {
    $ac = ($_.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)" }) -join ' '
    $_.TaskName -match $regexLimpadores -or $ac -match $regexLimpadores
  })
  foreach ($t in $tarefasLimp) {
    "ATENCAO: limpador encontrado no Agendador de Tarefas ($($t.TaskPath)$($t.TaskName)). Desative no Agendador de Tarefas."
  }
  if ($alvosIni.Count -eq 0 -and $procsLimp.Count -eq 0 -and $tarefasLimp.Count -eq 0) {
    'Nenhum otimizador/limpador de RAM encontrado para desativar.'
  }
}

foreach ($busca in @($DesativarInicio -split ',' | ForEach-Object Trim | Where-Object { $_ })) {
  $achados = Find-InicioCorrespondente $inicioAtual $busca
  if ($achados.Count -eq 0) { "Item de inicializacao nao encontrado no usuario atual: $busca"; continue }
  foreach ($it in $achados) { Set-InicioItem $bk $it $false; $mudou = $true }
}

foreach ($busca in @($ReativarInicio -split ',' | ForEach-Object Trim | Where-Object { $_ })) {
  $achados = Find-InicioCorrespondente $inicioAtual $busca
  if ($achados.Count -eq 0) { "Item de inicializacao nao encontrado no usuario atual: $busca"; continue }
  foreach ($it in $achados) { Set-InicioItem $bk $it $true; $mudou = $true }
}

foreach ($spec in @($DesativarSuplemento -split ',' | ForEach-Object Trim | Where-Object { $_ })) {
  Set-Suplemento $bk $spec $false
  $mudou = $true
}

foreach ($spec in @($ReativarSuplemento -split ',' | ForEach-Object Trim | Where-Object { $_ })) {
  Set-Suplemento $bk $spec $true
  $mudou = $true
}

if ($Energia) {
  Set-Energia $bk $Energia
  $mudou = $true
}

if ($mudou) {
  if (-not $RestaurarTudo) {
    Save-Backup $bk
    "Copia do estado anterior guardada em $arquivoBackup"
  }
  Show-Estado 'Depois'
}
