# Ajustes reversiveis do usuario atual. Rode pelo terminal, nao pela ferramenta interna do Claude:
# dentro do app, as gravacoes em HKCU ficam numa copia privada e o Windows nao as ve.
#   ajustes.ps1                                             so mostra
#   ajustes.ps1 -Desligar Edgemin,ExcelPdf,Jogos,Sugestoes  desliga os itens citados
#   ajustes.ps1 -Religar  ExcelPdf                          volta ao padrao ligado
param([string]$Desligar = '', [string]$Religar = '')
$ErrorActionPreference = 'Stop'
$cv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'
$cdm = "$cv\ContentDeliveryManager"
$sf = "$cv\Explorer\StartupApproved\StartupFolder"
# item = lista de (chave, valor, desligado, ligado)
$itens = [ordered]@{
  ExcelPdf  = @(, @('HKCU:\Software\Microsoft\Office\Excel\Addins\PDFMaker.OfficeAddin', 'LoadBehavior', 2, 3))
  Jogos     = @(@('HKCU:\System\GameConfigStore', 'GameDVR_Enabled', 0, 1), @("$cv\GameDVR", 'AppCaptureEnabled', 0, 1))
  Sugestoes = @(@($cdm, 'SilentInstalledAppsEnabled', 0, 1), @($cdm, 'SoftLandingEnabled', 0, 1), @($cdm, 'SystemPaneSuggestionsEnabled', 0, 1))
}
$atalhos = [ordered]@{ Edgemin = 'Edgemin.lnk'; Firemin = 'Firemin.lnk' }

function Show-Estado($t) {
  "== $t"
  foreach ($k in $itens.Keys) { foreach ($i in $itens[$k]) { $v = $null; if (Test-Path -LiteralPath $i[0]) { $v = (Get-Item -LiteralPath $i[0]).GetValue($i[1]) }; "${k}: $($i[1]) = $(if ($null -eq $v) { '(nao definido)' } else { $v })" } }
  foreach ($a in $atalhos.Keys) {
    $b = $null; if (Test-Path -LiteralPath $sf) { $b = (Get-Item -LiteralPath $sf).GetValue($atalhos[$a]) }
    $existe = Test-Path -LiteralPath (Join-Path ([Environment]::GetFolderPath('Startup')) $atalhos[$a])
    "${a}: atalho=$existe inicializacao=$(if ($b -and $b[0] % 2) { 'desativada' } else { 'ativa' }) rodando=$(@(Get-Process $a -ErrorAction SilentlyContinue).Count)"
  }
}
function Set-Item2($nome, $liga) {
  if ($itens.Contains($nome)) {
    foreach ($i in $itens[$nome]) {
      if (-not (Test-Path -LiteralPath $i[0])) { if ($nome -eq 'ExcelPdf') { 'ExcelPdf: suplemento nao existe neste usuario'; continue }; New-Item -Path $i[0] -Force | Out-Null }
      Set-ItemProperty -LiteralPath $i[0] -Name $i[1] -Value $(if ($liga) { $i[3] } else { $i[2] }) -Type DWord
    }
  } elseif ($atalhos.Contains($nome)) {
    if (-not (Test-Path -LiteralPath $sf)) { New-Item -Path $sf -Force | Out-Null }
    $b = if ($liga) { [byte[]](2, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) } else { [byte[]]((3, 0, 0, 0) + [BitConverter]::GetBytes((Get-Date).ToFileTime())) }
    Set-ItemProperty -LiteralPath $sf -Name $atalhos[$nome] -Value $b -Type Binary
    if (-not $liga) { Get-Process $nome -ErrorAction SilentlyContinue | Stop-Process -Force }
  } else { "Item desconhecido: $nome" }
}

Show-Estado 'Antes'
$d = @($Desligar -split ',' | ForEach-Object Trim | Where-Object { $_ }); $l = @($Religar -split ',' | ForEach-Object Trim | Where-Object { $_ })
$d | ForEach-Object { Set-Item2 $_ $false }
$l | ForEach-Object { Set-Item2 $_ $true }
if ($d.Count + $l.Count) { Show-Estado 'Depois' }
