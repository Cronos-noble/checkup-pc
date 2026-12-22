# Medicao do notebook. SOMENTE LEITURA: nao apaga, nao encerra e nao muda configuracao.
# Texto sem acentos de proposito: o PowerShell 5.1 le .ps1 sem BOM como ANSI.
#   medir.ps1                      mede e mostra
#   medir.ps1 -Salvar C:\x\a.json  tambem guarda a medicao
#   medir.ps1 -Base C:\x\a.json    compara com uma medicao guardada
#   medir.ps1 -Arquivos            inclui tamanho de caches, Downloads e lixeira (mais lento)
param([int]$Amostras = 6, [int]$Dias = 30, [string]$Salvar, [string]$Base, [switch]$Arquivos)
$ErrorActionPreference = 'SilentlyContinue'

function Get-Reg($caminho, $nome) { (Get-ItemProperty -LiteralPath $caminho).$nome }
function Get-PastaMB($p) {
  if (-not (Test-Path -LiteralPath $p)) { return $null }
  [math]::Round((Get-ChildItem -LiteralPath $p -Recurse -Force -File | Measure-Object Length -Sum).Sum / 1MB)
}

$agora = Get-Date
$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$horas = ($agora - $os.LastBootUpTime).TotalHours

# CPU, velocidade e disco em algumas amostras
$uso = @(); $clock = @(); $ocioso = @()
1..$Amostras | ForEach-Object {
  Start-Sleep -Seconds 2
  $c = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'"
  $d = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'"
  $uso += [int]$c.PercentProcessorTime
  $clock += [int]($c.PercentProcessorPerformance * $cpu.MaxClockSpeed / 100)
  $ocioso += [int]$d.PercentIdleTime
}

$procs = Get-CimInstance Win32_Process | Where-Object ProcessId -ne 0 | Group-Object Name | ForEach-Object {
  $k = ($_.Group | Measure-Object KernelModeTime -Sum).Sum + ($_.Group | Measure-Object UserModeTime -Sum).Sum
  [pscustomobject]@{
    Nome = $_.Name; N = $_.Count
    MemMB = [math]::Round(($_.Group | Measure-Object PrivatePageCount -Sum).Sum / 1MB)
    CpuMin = [math]::Round($k / 6e8, 2)
  }
}
$comp = ($procs | Where-Object Nome -eq 'Memory Compression').CpuMin
if ($null -eq $comp) { $comp = 0 }

# Falhas
$desde = $agora.AddDays(-$Dias)
$falhas = @(Get-WinEvent -FilterHashtable @{LogName = 'Application'; ProviderName = 'Application Error', 'Application Hang'; StartTime = $desde } | ForEach-Object {
  [pscustomobject]@{ Quando = $_.TimeCreated.ToString('s'); App = [string]$_.Properties[0].Value; Tipo = $(if ($_.Id -eq 1000) { 'fechou' } else { 'travou' }) }
})
$quedas = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $desde } | ForEach-Object { $_.TimeCreated.ToString('s') })
$disco = @(Get-WinEvent -FilterHashtable @{LogName = 'System'; ProviderName = 'disk', 'Ntfs'; Level = 1, 2, 3; StartTime = $desde }).Count

# Inicializacao: no StartupApproved, primeiro byte par = ativo, impar = desativado.
# So conta quando a entrada ainda existe; o Windows deixa registros orfaos de programas removidos.
$sa = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$inicio = @()
foreach ($h in 'HKCU:', 'HKLM:') {
  foreach ($par in @('Run', "$h\Software\Microsoft\Windows\CurrentVersion\Run"), @('Run32', "$h\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run")) {
    $ap = Get-Item -LiteralPath "$h\$sa\$($par[0])"; $rk = Get-Item -LiteralPath $par[1]
    foreach ($n in $rk.Property) { $b = $null; if ($ap) { $b = $ap.GetValue($n) }; if (-not $b -or $b[0] % 2 -eq 0) { $inicio += $n } }
  }
  $pasta = [Environment]::GetFolderPath($(if ($h -eq 'HKCU:') { 'Startup' } else { 'CommonStartup' }))
  $ap = Get-Item -LiteralPath "$h\$sa\StartupFolder"
  Get-ChildItem -LiteralPath $pasta -File | Where-Object Name -ne 'desktop.ini' | ForEach-Object { $b = $null; if ($ap) { $b = $ap.GetValue($_.Name) }; if (-not $b -or $b[0] % 2 -eq 0) { $inicio += $_.Name } }
}

$plano = (powercfg /getactivescheme) -join ' '
$modo = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' 'ActiveOverlayAcPowerScheme'
$modoNome = switch ($modo) { 'ded574b5-45a0-4f42-8737-46345c09c238' { 'Melhor desempenho' } '961cc777-2547-4f9d-8174-7d86181b8a7a' { 'Melhor eficiencia' } default { 'Equilibrado' } }

$r = [ordered]@{
  Quando = $agora.ToString('s')
  Modelo = "$($cs.Manufacturer) $($cs.Model)"; Processador = $cpu.Name.Trim(); Nucleos = $cpu.NumberOfCores
  RamGB = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1); RamLivreGB = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
  Discos = @(Get-PhysicalDisk | ForEach-Object { "$($_.FriendlyName) $($_.MediaType) $($_.HealthStatus)" })
  DiscoGB = [math]::Round((Get-Volume C).Size / 1GB, 1); DiscoLivreGB = [math]::Round((Get-PSDrive C).Free / 1GB, 1)
  LigadoDesde = $os.LastBootUpTime.ToString('s'); HorasLigado = [math]::Round($horas, 1)
  UsoCpu = $uso; ClockMHz = $clock; DiscoOcioso = $ocioso
  CompressaoMin = $comp; CompressaoMinPorHora = [math]::Round($comp / [math]::Max($horas, 0.01), 2)
  MaisCpu = @($procs | Sort-Object CpuMin -Descending | Select-Object -First 10)
  MaisMemoria = @($procs | Sort-Object MemMB -Descending | Select-Object -First 10)
  LimpadoresMemoria = @($procs | Where-Object Nome -match '^(Edgemin|Firemin|memreduct|CleanMem|ISLC).*\.exe$' | ForEach-Object Nome)
  FalhasDias = $Dias; Falhas = $falhas; Quedas = $quedas; AvisosDisco = $disco
  Inicializacao = @($inicio | Select-Object -Unique)
  PlanoEnergia = $plano; ModoEnergia = $modoNome
  BateriasDetectadas = @(Get-CimInstance Win32_Battery).Count
  EfeitosVisuais = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting'
  Transparencia = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency'
  GravacaoJogos = Get-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'
  AppsSugeridos = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SilentInstalledAppsEnabled'
  ExcelPdfMaker = Get-Reg 'HKCU:\Software\Microsoft\Office\Excel\Addins\PDFMaker.OfficeAddin' 'LoadBehavior'
}

if ($Arquivos) {
  $l = $env:LOCALAPPDATA; $u = $env:USERPROFILE
  $r.PastasMB = [ordered]@{
    'Lixeira' = Get-PastaMB 'C:\$Recycle.Bin'; 'Temp' = Get-PastaMB "$l\Temp"
    'Cache Edge' = (Get-PastaMB "$l\Microsoft\Edge\User Data\Default\Cache") + (Get-PastaMB "$l\Microsoft\Edge\User Data\Default\Code Cache") + (Get-PastaMB "$l\Microsoft\Edge\User Data\Default\Service Worker\CacheStorage")
    'Cache Chrome' = (Get-PastaMB "$l\Google\Chrome\User Data\Default\Cache") + (Get-PastaMB "$l\Google\Chrome\User Data\Default\Code Cache")
    'Cache npm' = Get-PastaMB "$l\npm-cache\_cacache"; 'Cache pip' = Get-PastaMB "$l\pip\Cache"
    'Downloads' = Get-PastaMB "$u\Downloads"
  }
  $r.RestosAtualizadores = @(Get-ChildItem -LiteralPath $l -Directory -Filter '*-updater' | ForEach-Object { "$($_.Name): $(Get-PastaMB $_.FullName) MB" })
  $r.Instaladores = @(Get-ChildItem -LiteralPath "$u\Downloads" -File | Where-Object Extension -in '.exe', '.msi', '.msix' | ForEach-Object { "$($_.Name): $([math]::Round($_.Length/1MB)) MB" })
}

$o = [pscustomobject]$r
"== $($o.Quando) | $($o.Modelo) | $($o.Processador)"
"Ligado ha $($o.HorasLigado) h | RAM livre $($o.RamLivreGB) de $($o.RamGB) GB | C: livre $($o.DiscoLivreGB) de $($o.DiscoGB) GB | $($o.Discos -join '; ')"
"Uso CPU %: $($uso -join ', ') | MHz: $($clock -join ', ') | disco ocioso %: $($ocioso -join ', ')"
"Compressao de memoria: $($o.CompressaoMin) min de CPU ($($o.CompressaoMinPorHora) min por hora ligado)"
"Energia: $($o.PlanoEnergia) | modo na tomada: $($o.ModoEnergia) | baterias detectadas: $($o.BateriasDetectadas)"
"Limpadores de memoria rodando: $(if ($o.LimpadoresMemoria) { $o.LimpadoresMemoria -join ', ' } else { 'nenhum' })"
"Inicializacao ativa: $(if ($o.Inicializacao) { $o.Inicializacao -join ', ' } else { 'nenhuma' })"
"EfeitosVisuais=$($o.EfeitosVisuais) (1=aparencia 2=desempenho 3=personalizado) Transparencia=$($o.Transparencia) GravacaoJogos=$($o.GravacaoJogos) AppsSugeridos=$($o.AppsSugeridos) ExcelPdfMaker=$($o.ExcelPdfMaker) (3=carrega 2=nao)"
"-- Mais CPU desde que ligou"; ($o.MaisCpu | Format-Table Nome, N, CpuMin, MemMB -AutoSize | Out-String).Trim()
"-- Mais memoria"; ($o.MaisMemoria | Format-Table Nome, N, MemMB -AutoSize | Out-String).Trim()
"-- Falhas em $Dias dias: $($falhas.Count) | desligamentos inesperados: $($quedas.Count) $($quedas -join ', ') | avisos de disco: $disco"
$falhas | Group-Object App, Tipo | Sort-Object Count -Descending | ForEach-Object { "$($_.Count)x $($_.Name) (ultima $($_.Group[0].Quando))" }
if ($Arquivos) { '-- Pastas (MB)'; $o.PastasMB.GetEnumerator() | ForEach-Object { "$($_.Key): $($_.Value)" }; '-- Restos de atualizadores'; $o.RestosAtualizadores; '-- Instaladores em Downloads'; $o.Instaladores }

if ($Base) {
  $b = Get-Content -LiteralPath $Base -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $b) { "Base nao encontrada ou invalida: $Base" } else {
    "== Comparacao com $($b.Quando)"
    foreach ($c in 'HorasLigado', 'RamLivreGB', 'DiscoLivreGB', 'CompressaoMin', 'CompressaoMinPorHora', 'ModoEnergia', 'EfeitosVisuais', 'Transparencia', 'GravacaoJogos', 'AppsSugeridos', 'ExcelPdfMaker') { "${c}: $($b.$c) -> $($o.$c)" }
    "Limpadores: $($b.LimpadoresMemoria -join ', ') -> $($o.LimpadoresMemoria -join ', ')"
    "Inicializacao: $($b.Inicializacao -join ', ') -> $($o.Inicializacao -join ', ')"
    $novas = @($falhas | Where-Object { [datetime]$_.Quando -gt [datetime]$b.Quando })
    "Falhas depois da base: $($novas.Count)"; $novas | ForEach-Object { "$($_.Quando) $($_.App) $($_.Tipo)" }
    "Desligamentos inesperados depois da base: $(@($quedas | Where-Object { [datetime]$_ -gt [datetime]$b.Quando }).Count)"
    if ([datetime]$b.LigadoDesde -lt [datetime]$o.LigadoDesde) { 'ATENCAO: reiniciou depois da base; os minutos de CPU recomecaram do zero. Compare por hora ligado.' }
  }
}
if ($Salvar) {
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Salvar) | Out-Null
  $o | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $Salvar -Encoding utf8
  if (Test-Path -LiteralPath $Salvar) { "Guardado em $Salvar" } else { "FALHOU ao guardar em $Salvar" }
}
