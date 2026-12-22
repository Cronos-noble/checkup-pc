# Medicao do computador Windows. SOMENTE LEITURA: nao apaga, nao encerra e nao muda configuracao.
# Texto sem acentos de proposito: o PowerShell 5.1 le .ps1 sem BOM como ANSI.
#   medir.ps1                      mede e mostra
#   medir.ps1 -Salvar C:\x\a.json  tambem guarda a medicao
#   medir.ps1 -Base C:\x\a.json    compara com uma medicao guardada
#   medir.ps1 -Arquivos            inclui tamanho de caches, Downloads e lixeira (mais lento)
#   medir.ps1 -Anonimizar          oculta modelo, usuario e nomes de instaladores para compartilhar
param(
  [int]$Amostras = 6,
  [int]$Dias = 30,
  [string]$Salvar,
  [string]$Base,
  [switch]$Arquivos,
  [switch]$Anonimizar
)
$ErrorActionPreference = 'SilentlyContinue'

# Padrao amplo de otimizadores/limpadores de RAM para navegadores e sistema.
$regexLimpadores = '(?i)(^|[\\/"''\s_-])((Edge|Fire|Chrome|Opera|Brave|Vivaldi|Water|Pale|Libre|Thunder|Browser)min|Chromin|memreduct|CleanMem|ISLC|Intelligent.*standby|WiseMemoryOptim|ReduceMemory|WinMemoryCleaner|MemoryCleaner|SmartRAM|RAMSaver|RAMRush|SuperRam|MemBoost|MemoryBooster|MemoryOptimizer|RamCleaner|RamBooster|MemDefrag|EmptyStandbyList|FreeRAM|MzRamBooster|AutoRamCleaner)'

function Get-Reg($caminho, $nome) {
  if (-not (Test-Path -LiteralPath $caminho)) { return $null }
  (Get-ItemProperty -LiteralPath $caminho -Name $nome -ErrorAction SilentlyContinue).$nome
}

function Get-PastaBytes($p) {
  if (-not $p -or -not (Test-Path -LiteralPath $p)) { return $null }
  $soma = [int64]0
  $pilha = New-Object System.Collections.Generic.Stack[System.IO.DirectoryInfo]
  try { $pilha.Push((New-Object System.IO.DirectoryInfo($p))) } catch { return $null }
  while ($pilha.Count -gt 0) {
    $dir = $pilha.Pop()
    if (($dir.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { continue }
    try {
      foreach ($f in $dir.EnumerateFiles()) { $soma += $f.Length }
      foreach ($sub in $dir.EnumerateDirectories()) { $pilha.Push($sub) }
    } catch { }
  }
  $soma
}

function Get-PastaMB($p) {
  $b = Get-PastaBytes $p
  if ($null -eq $b) { return $null }
  [math]::Round($b / 1MB)
}

function Get-CacheChromiumMB($basePerfis) {
  if (-not (Test-Path -LiteralPath $basePerfis)) { return $null }
  $perfis = @(Get-ChildItem -LiteralPath $basePerfis -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' -or $_.Name -eq 'Guest Profile' })
  if ($perfis.Count -eq 0) {
    if (Test-Path -LiteralPath (Join-Path $basePerfis 'Cache')) { $perfis = @(Get-Item -LiteralPath $basePerfis) }
  }
  if ($perfis.Count -eq 0) { return $null }
  $total = [int64]0; $achou = $false
  foreach ($pf in $perfis) {
    foreach ($sub in 'Cache', 'Code Cache', 'Service Worker\CacheStorage', 'GPUCache') {
      $b = Get-PastaBytes (Join-Path $pf.FullName $sub)
      if ($null -ne $b) { $total += $b; $achou = $true }
    }
  }
  if (-not $achou) { return $null }
  [math]::Round($total / 1MB)
}

function Get-CacheFirefoxMB($basePerfis) {
  if (-not (Test-Path -LiteralPath $basePerfis)) { return $null }
  $perfis = @(Get-ChildItem -LiteralPath $basePerfis -Directory)
  if ($perfis.Count -eq 0) { return $null }
  $total = [int64]0; $achou = $false
  foreach ($pf in $perfis) {
    $b = Get-PastaBytes (Join-Path $pf.FullName 'cache2')
    if ($null -ne $b) { $total += $b; $achou = $true }
  }
  if (-not $achou) { return $null }
  [math]::Round($total / 1MB)
}

function Get-Media($arr) {
  if (-not $arr -or $arr.Count -eq 0) { return $null }
  [math]::Round((($arr | Measure-Object -Average).Average), 1)
}

function Get-NomeModoEnergia($guid) {
  if (-not $guid) { return 'Equilibrado (padrao)' }
  switch ($guid.ToLower()) {
    '00000000-0000-0000-0000-000000000000' { 'Equilibrado' }
    'ded574b5-45a0-4f42-8737-46345c09c238' { 'Melhor desempenho' }
    '961cc777-2547-4f9d-8174-7d86181b8a7a' { 'Melhor eficiencia' }
    '3af9b8d9-7c97-431d-ad78-34a8bfea439f' { 'Melhor eficiencia (bateria)' }
    default { "Personalizado ($guid)" }
  }
}

$agora = Get-Date
$os = Get-CimInstance Win32_OperatingSystem
$cs = Get-CimInstance Win32_ComputerSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
$horas = ($agora - $os.LastBootUpTime).TotalHours

# CPU, velocidade e disco em algumas amostras (evita zerar silenciosamente se o contador falhar)
$uso = @(); $clock = @(); $ocioso = @(); $contadoresOk = $true
1..$Amostras | ForEach-Object {
  Start-Sleep -Seconds 2
  $c = Get-CimInstance Win32_PerfFormattedData_Counters_ProcessorInformation -Filter "Name='_Total'"
  $d = Get-CimInstance Win32_PerfFormattedData_PerfDisk_PhysicalDisk -Filter "Name='_Total'"
  if ($null -ne $c -and $null -ne $c.PercentProcessorTime) {
    $uso += [int]$c.PercentProcessorTime
    if ($cpu -and $cpu.MaxClockSpeed -gt 0 -and $null -ne $c.PercentProcessorPerformance) {
      $clock += [int]($c.PercentProcessorPerformance * $cpu.MaxClockSpeed / 100)
    }
  } else {
    $contadoresOk = $false
  }
  if ($null -ne $d -and $null -ne $d.PercentIdleTime) {
    $ocioso += [int]$d.PercentIdleTime
  }
}

$procs = @(Get-CimInstance Win32_Process | Where-Object ProcessId -ne 0 | Group-Object Name | ForEach-Object {
  $k = ($_.Group | Measure-Object KernelModeTime -Sum).Sum + ($_.Group | Measure-Object UserModeTime -Sum).Sum
  [pscustomobject]@{
    Nome   = $_.Name
    N      = $_.Count
    MemMB  = [math]::Round(($_.Group | Measure-Object PrivatePageCount -Sum).Sum / 1MB)
    CpuMin = [math]::Round($k / 6e8, 2)
  }
})
$comp = ($procs | Where-Object Nome -eq 'Memory Compression').CpuMin
if ($null -eq $comp) { $comp = 0 }

# Falhas de aplicativos e sistema
$desde = $agora.AddDays(-$Dias)
$falhas = @(Get-WinEvent -FilterHashtable @{ LogName = 'Application'; ProviderName = 'Application Error', 'Application Hang'; Id = 1000, 1002; StartTime = $desde } | ForEach-Object {
  $app = if ($_.Properties -and $_.Properties.Count -gt 0) { [string]$_.Properties[0].Value } else { '(desconhecido)' }
  [pscustomobject]@{
    Quando = $_.TimeCreated.ToString('s')
    App    = $app
    Tipo   = $(if ($_.Id -eq 1000) { 'fechou' } else { 'travou' })
  }
})
$quedas = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-Kernel-Power'; Id = 41; StartTime = $desde } | ForEach-Object { $_.TimeCreated.ToString('s') })
$eventosDisco = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'disk', 'Ntfs', 'storahci', 'stornvme'; Level = 1, 2, 3; StartTime = $desde })
$detalhesDisco = @($eventosDisco | Select-Object -First 5 | ForEach-Object {
  $msg = ($_.Message -replace '\s+', ' ').Trim()
  if ($msg.Length -gt 140) { $msg = $msg.Substring(0, 140) + '...' }
  [pscustomobject]@{ Quando = $_.TimeCreated.ToString('s'); Origem = $_.ProviderName; Id = $_.Id; Resumo = $msg }
})

# Inicializacao: Run/Run32 (HKCU/HKLM), pastas Startup, Apps da Store (StartupTask) e tarefas no logon.
# No StartupApproved, primeiro byte par = ativo, impar = desativado.
$sa = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved'
$inicioDetalhes = @()
foreach ($h in 'HKCU:', 'HKLM:') {
  $escopo = if ($h -eq 'HKCU:') { 'HKCU' } else { 'HKLM' }
  foreach ($par in @('Run', "$h\Software\Microsoft\Windows\CurrentVersion\Run"), @('Run32', "$h\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run")) {
    $ap = Get-Item -LiteralPath "$h\$sa\$($par[0])"
    $rk = Get-Item -LiteralPath $par[1]
    if (-not $rk) { continue }
    foreach ($n in $rk.Property) {
      $b = $null; if ($ap) { $b = $ap.GetValue($n) }
      if (-not $b -or $b[0] % 2 -eq 0) {
        $cmd = [string]$rk.GetValue($n)
        $inicioDetalhes += [pscustomobject]@{ Nome = $n; Origem = "$escopo\$($par[0])"; Comando = $cmd }
      }
    }
  }
  $pasta = [Environment]::GetFolderPath($(if ($h -eq 'HKCU:') { 'Startup' } else { 'CommonStartup' }))
  $ap = Get-Item -LiteralPath "$h\$sa\StartupFolder"
  if ($pasta -and (Test-Path -LiteralPath $pasta)) {
    Get-ChildItem -LiteralPath $pasta -File | Where-Object Name -ne 'desktop.ini' | ForEach-Object {
      $b = $null; if ($ap) { $b = $ap.GetValue($_.Name) }
      if (-not $b -or $b[0] % 2 -eq 0) {
        $inicioDetalhes += [pscustomobject]@{ Nome = $_.Name; Origem = "$escopo\StartupFolder"; Comando = $_.FullName }
      }
    }
  }
}

# Apps da Microsoft Store (UWP/MSIX) com inicializacao ativa (State 2 = Enabled, 4 = EnabledByPolicy)
$uwpBase = 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\SystemAppData'
if (Test-Path -LiteralPath $uwpBase) {
  Get-ChildItem -LiteralPath $uwpBase -ErrorAction SilentlyContinue | ForEach-Object {
    $pkg = $_.PSChildName
    Get-ChildItem -LiteralPath $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
      $st = (Get-ItemProperty -LiteralPath $_.PSPath -Name 'State' -ErrorAction SilentlyContinue).State
      if ($st -eq 2 -or $st -eq 4) {
        $nomeCurto = ($pkg -split '_')[0]
        $inicioDetalhes += [pscustomobject]@{ Nome = "$nomeCurto/$($_.PSChildName)"; Origem = 'HKCU\StoreApp'; Comando = "$pkg\$($_.PSChildName)" }
      }
    }
  }
}

# Tarefas agendadas de terceiros (fora de \Microsoft\) ativas no logon ou periodicas suspeitas
$tarefasLogon = @()
$limpadoresTarefas = @()
$tarefas = @(Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\*' })
foreach ($t in $tarefas) {
  $acoes = @($t.Actions | ForEach-Object { "$($_.Execute) $($_.Arguments)".Trim() }) -join '; '
  $gatilhoLogon = @($t.Triggers | Where-Object { $_.CimClass.CimClassName -in 'MSFT_TaskLogonTrigger', 'MSFT_TaskBootTrigger' }).Count -gt 0
  if ($gatilhoLogon) {
    $tarefasLogon += [pscustomobject]@{ Nome = $t.TaskName; Origem = "Tarefa:$($t.TaskPath)"; Comando = $acoes }
  }
  $alvoTexto = "$($t.TaskName) $acoes"
  if ($t.TaskName -match $regexLimpadores -or $acoes -match $regexLimpadores) {
    $limpadoresTarefas += "$($t.TaskName) (Tarefa agendada)"
  }
}
$inicioDetalhes += $tarefasLogon
$inicioNomes = @($inicioDetalhes | ForEach-Object Nome | Select-Object -Unique)

# Limpadores/otimizadores de RAM rodando ou na inicializacao/tarefas
$limpadoresRodando = @($procs | Where-Object { ($_.Nome -replace '\.exe$', '') -match $regexLimpadores } | ForEach-Object Nome | Select-Object -Unique)
$limpadoresInicio = @($inicioDetalhes | Where-Object { ($_.Nome -replace '\.(lnk|exe)$', '') -match $regexLimpadores -or $_.Comando -match $regexLimpadores } | ForEach-Object { "$($_.Nome) ($($_.Origem))" } | Select-Object -Unique)
$limpadoresTodos = @($limpadoresInicio + $limpadoresTarefas | Select-Object -Unique)

# Suplementos ativos do Office (Excel, Word, PowerPoint, Outlook) em HKCU, HKLM e WOW6432Node
$suplementosOffice = @()
foreach ($appOffice in 'Excel', 'Word', 'PowerPoint', 'Outlook') {
  foreach ($baseReg in @(
    @('HKCU', "HKCU:\Software\Microsoft\Office\$appOffice\Addins"),
    @('HKLM', "HKLM:\Software\Microsoft\Office\$appOffice\Addins"),
    @('HKLM32', "HKLM:\Software\WOW6432Node\Microsoft\Office\$appOffice\Addins")
  )) {
    if (-not (Test-Path -LiteralPath $baseReg[1])) { continue }
    Get-ChildItem -LiteralPath $baseReg[1] -ErrorAction SilentlyContinue | ForEach-Object {
      $lb = (Get-ItemProperty -LiteralPath $_.PSPath -Name 'LoadBehavior' -ErrorAction SilentlyContinue).LoadBehavior
      if ($null -ne $lb -and (($lb -band 3) -eq 3 -or $lb -eq 1 -or $lb -eq 9)) {
        $suplementosOffice += [pscustomobject]@{
          App          = $appOffice
          Nome         = $_.PSChildName
          Escopo       = $baseReg[0]
          LoadBehavior = [int]$lb
        }
      }
    }
  }
}

# Energia, bateria, reinicio pendente e inicializacao rapida
$plano = (powercfg /getactivescheme) -join ' '
$modoAcGuid = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' 'ActiveOverlayAcPowerScheme'
$modoDcGuid = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Power\User\PowerSchemes' 'ActiveOverlayDcPowerScheme'
$modoAc = Get-NomeModoEnergia $modoAcGuid
$modoDc = Get-NomeModoEnergia $modoDcGuid
$fastStartup = Get-Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' 'HiberbootEnabled'

$baterias = @(Get-CimInstance Win32_Battery)
$saudeBateriaPct = $null
if ($baterias.Count -gt 0) {
  $capDesign = (Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryStaticData -ErrorAction SilentlyContinue | Select-Object -First 1).DesignedCapacity
  $capCheia = (Get-CimInstance -Namespace 'root\wmi' -ClassName BatteryFullChargedCapacity -ErrorAction SilentlyContinue | Select-Object -First 1).FullChargedCapacity
  if ($capDesign -gt 0 -and $capCheia -gt 0) {
    $saudeBateriaPct = [math]::Round(($capCheia / $capDesign) * 100, 1)
  }
}

$reinicioPendente = (
  (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
  (Test-Path -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
)

# Unidades locais fixas (C:, D:, etc.)
$unidades = @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | Sort-Object DeviceID | ForEach-Object {
  [pscustomobject]@{
    Unidade = $_.DeviceID
    TotalGB = [math]::Round($_.Size / 1GB, 1)
    LivreGB = [math]::Round($_.FreeSpace / 1GB, 1)
  }
})
$sysDrive = if ($env:SystemDrive) { $env:SystemDrive } else { 'C:' }
$uSys = $unidades | Where-Object Unidade -eq $sysDrive | Select-Object -First 1

$commitTotalGB = [math]::Round($os.TotalVirtualMemorySize / 1MB, 1)
$commitUsadoGB = [math]::Round(($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / 1MB, 1)
$commitPct = if ($os.TotalVirtualMemorySize -gt 0) { [math]::Round((($os.TotalVirtualMemorySize - $os.FreeVirtualMemory) / $os.TotalVirtualMemorySize) * 100) } else { $null }

$modeloStr = if ($Anonimizar) { '(oculto)' } else { "$($cs.Manufacturer) $($cs.Model)".Trim() }

$r = [ordered]@{
  Quando               = $agora.ToString('s')
  Modelo               = $modeloStr
  Processador          = if ($cpu) { $cpu.Name.Trim() } else { '(desconhecido)' }
  Nucleos              = if ($cpu) { $cpu.NumberOfCores } else { $null }
  RamGB                = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
  RamLivreGB           = [math]::Round($os.FreePhysicalMemory / 1MB, 1)
  RamCommitUsadoGB     = $commitUsadoGB
  RamCommitTotalGB     = $commitTotalGB
  RamCommitPct         = $commitPct
  Discos               = @(Get-PhysicalDisk | ForEach-Object { "$($_.FriendlyName) $($_.MediaType) $($_.HealthStatus)" })
  Unidades             = $unidades
  DiscoGB              = if ($uSys) { $uSys.TotalGB } else { $null }
  DiscoLivreGB         = if ($uSys) { $uSys.LivreGB } else { $null }
  LigadoDesde          = $os.LastBootUpTime.ToString('s')
  HorasLigado          = [math]::Round($horas, 1)
  InicializacaoRapida  = $fastStartup
  ReinicioPendente     = $reinicioPendente
  ContadoresOk         = $contadoresOk
  UsoCpu               = $uso
  UsoCpuMedia          = Get-Media $uso
  ClockMHz             = $clock
  ClockMHzMedio        = Get-Media $clock
  DiscoOcioso          = $ocioso
  DiscoOciosoMedio     = Get-Media $ocioso
  CompressaoMin        = $comp
  CompressaoMinPorHora = [math]::Round($comp / [math]::Max($horas, 0.01), 2)
  MaisCpu              = @($procs | Sort-Object CpuMin -Descending | Select-Object -First 10)
  MaisMemoria          = @($procs | Sort-Object MemMB -Descending | Select-Object -First 10)
  LimpadoresMemoria    = $limpadoresRodando
  LimpadoresAgendados  = $limpadoresTodos
  FalhasDias           = $Dias
  Falhas               = $falhas
  Quedas               = $quedas
  AvisosDisco          = $eventosDisco.Count
  AvisosDiscoDetalhes  = $detalhesDisco
  Inicializacao        = $inicioNomes
  InicializacaoDetalhes = if ($Anonimizar) { @($inicioDetalhes | ForEach-Object { [pscustomobject]@{ Nome = $_.Nome; Origem = $_.Origem } }) } else { $inicioDetalhes }
  SuplementosOffice    = $suplementosOffice
  PlanoEnergia         = $plano
  ModoEnergia          = $modoAc
  ModoEnergiaBateria   = $modoDc
  BateriasDetectadas   = $baterias.Count
  SaudeBateriaPct      = $saudeBateriaPct
  EfeitosVisuais       = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects' 'VisualFXSetting'
  Transparencia        = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'EnableTransparency'
  GravacaoJogos        = Get-Reg 'HKCU:\System\GameConfigStore' 'GameDVR_Enabled'
  AppsSugeridos        = Get-Reg 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager' 'SilentInstalledAppsEnabled'
}

if ($Arquivos) {
  $l = $env:LOCALAPPDATA; $a = $env:APPDATA; $u = $env:USERPROFILE
  $sid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  $lixeiraBytes = [int64]0; $achouLixeira = $false
  foreach ($un in $unidades) {
    $b = Get-PastaBytes "$($un.Unidade)\`$Recycle.Bin\$sid"
    if ($null -ne $b) { $lixeiraBytes += $b; $achouLixeira = $true }
  }
  $lixeiraMB = if ($achouLixeira) { [math]::Round($lixeiraBytes / 1MB) } else { Get-PastaMB "$sysDrive\`$Recycle.Bin" }

  $pastas = [ordered]@{
    'Lixeira'       = $lixeiraMB
    'Temp'          = Get-PastaMB "$l\Temp"
    'Cache Edge'    = Get-CacheChromiumMB "$l\Microsoft\Edge\User Data"
    'Cache Chrome'  = Get-CacheChromiumMB "$l\Google\Chrome\User Data"
    'Cache Brave'   = Get-CacheChromiumMB "$l\BraveSoftware\Brave-Browser\User Data"
    'Cache Opera'   = Get-CacheChromiumMB "$l\Opera Software\Opera Stable"
    'Cache OperaGX' = Get-CacheChromiumMB "$l\Opera Software\Opera GX Stable"
    'Cache Vivaldi' = Get-CacheChromiumMB "$l\Vivaldi\User Data"
    'Cache Firefox' = Get-CacheFirefoxMB "$l\Mozilla\Firefox\Profiles"
    'Cache npm'     = Get-PastaMB "$l\npm-cache\_cacache"
    'Cache pip'     = Get-PastaMB "$l\pip\Cache"
    'Cache yarn'    = Get-PastaMB "$l\Yarn\Cache"
    'Cache uv'      = Get-PastaMB "$l\uv\cache"
    'CrashDumps'    = Get-PastaMB "$l\CrashDumps"
    'WinUpdate'     = Get-PastaMB "$env:SystemRoot\SoftwareDistribution\Download"
    'Downloads'     = Get-PastaMB "$u\Downloads"
  }
  # Remove navegadores/ferramentas nao instalados (valor nulo) para manter o relatorio limpo
  $pastasFiltradas = [ordered]@{}
  foreach ($k in $pastas.Keys) {
    if ($null -ne $pastas[$k] -or $k -in 'Lixeira', 'Temp', 'Downloads') { $pastasFiltradas[$k] = $pastas[$k] }
  }
  $r.PastasMB = $pastasFiltradas

  # Arquivos grandes de sistema (somente informativo)
  $sysArqs = [ordered]@{}
  foreach ($nomeSys in 'hiberfil.sys', 'pagefile.sys') {
    $fi = Get-Item -LiteralPath "$sysDrive\$nomeSys" -Force -ErrorAction SilentlyContinue
    if ($fi) { $sysArqs[$nomeSys] = [math]::Round($fi.Length / 1GB, 1) }
  }
  $r.ArquivosSistemaGB = $sysArqs

  $r.RestosAtualizadores = @(Get-ChildItem -LiteralPath $l -Directory -Filter '*-updater' | ForEach-Object { "$($_.Name): $(Get-PastaMB $_.FullName) MB" })
  $insts = @(Get-ChildItem -LiteralPath "$u\Downloads" -File | Where-Object Extension -in '.exe', '.msi', '.msix', '.msp' | Sort-Object Length -Descending)
  $r.Instaladores = if ($Anonimizar) {
    @("($($insts.Count) instaladores, total $([math]::Round((($insts | Measure-Object Length -Sum).Sum) / 1MB)) MB - nomes ocultos)")
  } else {
    @($insts | ForEach-Object { "$($_.Name): $([math]::Round($_.Length / 1MB)) MB" })
  }
}

$o = [pscustomobject]$r
"== $($o.Quando) | $($o.Modelo) | $($o.Processador)"
$unStr = ($o.Unidades | ForEach-Object { "$($_.Unidade) $($_.LivreGB)/$($_.TotalGB) GB livres" }) -join ' | '
"Ligado ha $($o.HorasLigado) h (FastStartup=$($o.InicializacaoRapida), ReinicioPendente=$($o.ReinicioPendente)) | RAM livre $($o.RamLivreGB) de $($o.RamGB) GB (commit $($o.RamCommitPct)%)"
"Discos: $unStr | $($o.Discos -join '; ')"
if ($o.ContadoresOk) {
  "Uso CPU %: $($uso -join ', ') (media $($o.UsoCpuMedia)%) | MHz: $($clock -join ', ') (media $($o.ClockMHzMedio)) | disco ocioso %: $($ocioso -join ', ') (media $($o.DiscoOciosoMedio)%)"
} else {
  "Contadores de desempenho indisponiveis ou incompletos (Uso: $($uso -join ', ') | MHz: $($clock -join ', '))"
}
"Compressao de memoria: $($o.CompressaoMin) min de CPU ($($o.CompressaoMinPorHora) min por hora ligado)"
$batStr = if ($o.SaudeBateriaPct) { "$($o.BateriasDetectadas) (saude $($o.SaudeBateriaPct)%)" } else { "$($o.BateriasDetectadas)" }
"Energia: $($o.PlanoEnergia) | tomada: $($o.ModoEnergia) | bateria: $($o.ModoEnergiaBateria) | baterias: $batStr"
"Limpadores de RAM rodando: $(if ($o.LimpadoresMemoria) { $o.LimpadoresMemoria -join ', ' } else { 'nenhum' })"
if ($o.LimpadoresAgendados.Count -gt 0) { "Limpadores de RAM na inicializacao/tarefas: $($o.LimpadoresAgendados -join '; ')" }
"Inicializacao ativa ($($o.InicializacaoDetalhes.Count)): $(if ($o.InicializacaoDetalhes) { ($o.InicializacaoDetalhes | ForEach-Object { "$($_.Nome) [$($_.Origem)]" }) -join ', ' } else { 'nenhuma' })"
if ($o.SuplementosOffice.Count -gt 0) {
  "Suplementos Office ativos: $(($o.SuplementosOffice | ForEach-Object { "$($_.App):$($_.Nome) ($($_.Escopo), Load=$($_.LoadBehavior))" }) -join '; ')"
} else {
  'Suplementos Office ativos: nenhum detectado'
}
"EfeitosVisuais=$($o.EfeitosVisuais) (1=aparencia 2=desempenho 3=personalizado) Transparencia=$($o.Transparencia) GravacaoJogos=$($o.GravacaoJogos) AppsSugeridos=$($o.AppsSugeridos)"
"-- Mais CPU desde que ligou"; ($o.MaisCpu | Format-Table Nome, N, CpuMin, MemMB -AutoSize | Out-String).Trim()
"-- Mais memoria"; ($o.MaisMemoria | Format-Table Nome, N, MemMB -AutoSize | Out-String).Trim()
"-- Falhas em $Dias dias: $($falhas.Count) | desligamentos inesperados: $($quedas.Count) $($quedas -join ', ') | avisos de disco: $($o.AvisosDisco)"
$falhas | Group-Object App, Tipo | Sort-Object Count -Descending | ForEach-Object { "$($_.Count)x $($_.Name) (ultima $($_.Group[0].Quando))" }
if ($o.AvisosDiscoDetalhes.Count -gt 0) {
  '-- Ultimos avisos de disco'
  $o.AvisosDiscoDetalhes | ForEach-Object { "$($_.Quando) [$($_.Origem) #$($_.Id)] $($_.Resumo)" }
}
if ($Arquivos) {
  '-- Pastas (MB)'; $o.PastasMB.GetEnumerator() | ForEach-Object { "$($_.Key): $($_.Value)" }
  if ($o.ArquivosSistemaGB.Count -gt 0) {
    '-- Arquivos de sistema (GB, somente informativo)'
    $o.ArquivosSistemaGB.GetEnumerator() | ForEach-Object { "$($_.Key): $($_.Value)" }
  }
  '-- Restos de atualizadores'; $o.RestosAtualizadores
  '-- Instaladores em Downloads'; $o.Instaladores
}

if ($Base) {
  $b = Get-Content -LiteralPath $Base -Raw -Encoding UTF8 | ConvertFrom-Json
  if (-not $b) { "Base nao encontrada ou invalida: $Base" } else {
    "== Comparacao com $($b.Quando)"
    $bCpu = if ($null -ne $b.UsoCpuMedia) { $b.UsoCpuMedia } else { Get-Media $b.UsoCpu }
    $bClk = if ($null -ne $b.ClockMHzMedio) { $b.ClockMHzMedio } else { Get-Media $b.ClockMHz }
    $bDsk = if ($null -ne $b.DiscoOciosoMedio) { $b.DiscoOciosoMedio } else { Get-Media $b.DiscoOcioso }
    "UsoCpuMedia %: $bCpu -> $($o.UsoCpuMedia)"
    "ClockMHzMedio: $bClk -> $($o.ClockMHzMedio)"
    "DiscoOciosoMedio %: $bDsk -> $($o.DiscoOciosoMedio)"
    foreach ($c in 'HorasLigado', 'RamLivreGB', 'RamCommitPct', 'DiscoLivreGB', 'CompressaoMin', 'CompressaoMinPorHora', 'ModoEnergia', 'ModoEnergiaBateria', 'EfeitosVisuais', 'Transparencia', 'GravacaoJogos', 'AppsSugeridos') {
      "${c}: $($b.$c) -> $($o.$c)"
    }
    "Limpadores rodando: $($b.LimpadoresMemoria -join ', ') -> $($o.LimpadoresMemoria -join ', ')"
    "Inicializacao: $($b.Inicializacao -join ', ') -> $($o.Inicializacao -join ', ')"
    if ($b.PastasMB -and $o.PastasMB) {
      '-- Pastas (MB): antes -> depois'
      $chavesPastas = @($b.PastasMB.PSObject.Properties.Name) + @($o.PastasMB.Keys) | Select-Object -Unique
      foreach ($kp in $chavesPastas) {
        $va = $b.PastasMB.$kp; $vd = $o.PastasMB[$kp]
        if ($va -ne $vd) { "${kp}: $va -> $vd" }
      }
    }
    $novas = @($falhas | Where-Object { [datetime]$_.Quando -gt [datetime]$b.Quando })
    "Falhas depois da base: $($novas.Count)"; $novas | ForEach-Object { "$($_.Quando) $($_.App) $($_.Tipo)" }
    "Desligamentos inesperados depois da base: $(@($quedas | Where-Object { [datetime]$_ -gt [datetime]$b.Quando }).Count)"
    if ([datetime]$b.LigadoDesde -lt [datetime]$o.LigadoDesde) { 'ATENCAO: reiniciou depois da base; os minutos de CPU recomecaram do zero. Compare por hora ligado.' }
  }
}

if ($Salvar) {
  $dirSalvar = Split-Path -Parent $Salvar
  if ($dirSalvar) { New-Item -ItemType Directory -Force -Path $dirSalvar | Out-Null }
  $o | ConvertTo-Json -Depth 5 | Out-File -LiteralPath $Salvar -Encoding utf8
  if (Test-Path -LiteralPath $Salvar) { "Guardado em $Salvar" } else { "FALHOU ao guardar em $Salvar" }
}
