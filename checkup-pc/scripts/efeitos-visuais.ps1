# Animacoes, sombras e transparencia do Windows (so o usuario atual, sem administrador).
# Texto sem acentos de proposito: o PowerShell 5.1 le .ps1 sem BOM como ANSI.
#   -Modo Ver        mostra o estado (nao muda nada)
#   -Modo Leve       guarda o estado atual e desliga animacoes, sombras e transparencia
#   -Modo Restaurar  volta ao estado guardado; sem copia guardada, liga tudo
# Nunca mexe em suavizacao de fontes, miniaturas ou conteudo da janela ao arrastar.
param(
  [ValidateSet('Ver', 'Leve', 'Restaurar')][string]$Modo = 'Ver',
  [string]$PastaEstado = ''
)
if (-not ('FxCheckup' -as [type])) {
  Add-Type @'
using System;using System.Runtime.InteropServices;
public static class FxCheckup{
[StructLayout(LayoutKind.Sequential)] public struct AI{public uint cb;public int min;}
[DllImport("user32.dll",EntryPoint="SystemParametersInfoW")] static extern bool SpiV(uint a,uint u,IntPtr v,uint f);
[DllImport("user32.dll",EntryPoint="SystemParametersInfoW")] static extern bool SpiG(uint a,uint u,out int v,uint f);
[DllImport("user32.dll",EntryPoint="SystemParametersInfoW")] static extern bool SpiA(uint a,uint u,ref AI v,uint f);
[DllImport("user32.dll",CharSet=CharSet.Unicode)] static extern IntPtr SendMessageTimeoutW(IntPtr h,uint m,IntPtr w,string l,uint f,uint t,out IntPtr r);
public static int Get(uint a){int v;return SpiG(a,0,out v,0)?v:-1;}
public static bool Set(uint a,int v){return SpiV(a,0,(IntPtr)v,3);}
public static int GetMin(){var x=new AI();x.cb=8;return SpiA(0x48,8,ref x,0)?x.min:-1;}
public static bool SetMin(int v){var x=new AI();x.cb=8;x.min=v;return SpiA(0x49,8,ref x,3);}
public static void Notify(string s){IntPtr r;SendMessageTimeoutW((IntPtr)0xffff,0x1A,IntPtr.Zero,s,2,2000,out r);}
}
'@
}

if (-not $PastaEstado) { $PastaEstado = Join-Path $env:USERPROFILE '.checkup-pc' }
$copia = Join-Path $PastaEstado 'efeitos-antes.json'
$copiaLegada = Join-Path $env:USERPROFILE '.claude\checkup-pc\efeitos-antes.json'

# codigo de leitura; o de gravacao e sempre o seguinte
$fx = [ordered]@{ MenuAnimado = 0x1002; CaixaAnimada = 0x1004; MenuFade = 0x1012; SelecaoFade = 0x1014; DicaAnimada = 0x1016; DicaFade = 0x1018; SombraPonteiro = 0x101A; SombraJanela = 0x1024; AnimacaoInterna = 0x1042 }
$cv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion'
$reg = [ordered]@{ TaskbarAnimations = "$cv\Explorer\Advanced"; ListviewShadow = "$cv\Explorer\Advanced"; EnableTransparency = "$cv\Themes\Personalize"; VisualFXSetting = "$cv\Explorer\VisualEffects" }

function Get-Estado {
  $e = [ordered]@{ MinimizarAnimado = [FxCheckup]::GetMin() }
  foreach ($k in $fx.Keys) { $e[$k] = [FxCheckup]::Get($fx[$k]) }
  foreach ($k in $reg.Keys) {
    $v = (Get-ItemProperty -LiteralPath $reg[$k] -ErrorAction SilentlyContinue).$k
    if ($null -eq $v) { $v = $(if ($k -eq 'VisualFXSetting') { 0 } else { 1 }) }
    $e[$k] = [int]$v
  }
  $e
}

function Set-Estado($e) {
  if ($null -ne $e.MinimizarAnimado -and [int]$e.MinimizarAnimado -ge 0) {
    if (-not [FxCheckup]::SetMin([int]$e.MinimizarAnimado)) { 'FALHOU: MinimizarAnimado' }
  }
  foreach ($k in $fx.Keys) {
    if ($null -ne $e.$k -and [int]$e.$k -ge 0) {
      if (-not [FxCheckup]::Set($fx[$k] + 1, [int]$e.$k)) { "FALHOU: $k" }
    }
  }
  foreach ($k in $reg.Keys) {
    if ($null -eq $e.$k -or [int]$e.$k -lt 0) { continue }
    if (-not (Test-Path -LiteralPath $reg[$k])) { New-Item -Path $reg[$k] -Force | Out-Null }
    Set-ItemProperty -LiteralPath $reg[$k] -Name $k -Value ([int]$e.$k) -Type DWord
  }
  [FxCheckup]::Notify('ImmersiveColorSet'); [FxCheckup]::Notify('TraySettings')
}

function New-Estado($liga, $visual) {
  $e = [ordered]@{ MinimizarAnimado = $liga }
  foreach ($k in $fx.Keys) { $e[$k] = $liga }
  foreach ($k in $reg.Keys) { $e[$k] = $liga }
  $e.VisualFXSetting = $visual
  $e
}

$antes = Get-Estado
if ($Modo -eq 'Leve') {
  $jaLeve = @($antes.Keys | Where-Object { $_ -ne 'VisualFXSetting' -and $antes[$_] -ne 0 }).Count -eq 0
  if ($jaLeve) {
    'Ja estava no modo leve; a copia guardada nao foi alterada.'
  } else {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $copia) | Out-Null
    [pscustomobject]$antes | ConvertTo-Json | Out-File -LiteralPath $copia -Encoding utf8
    if (-not (Test-Path -LiteralPath $copia)) { throw 'Nao consegui guardar o estado atual; nada foi alterado.' }
    "Estado anterior guardado em $copia"
    Set-Estado (New-Estado 0 3)
  }
}
if ($Modo -eq 'Restaurar') {
  $origemRestaurar = if (Test-Path -LiteralPath $copia) { $copia } elseif (Test-Path -LiteralPath $copiaLegada) { $copiaLegada } else { $null }
  if ($origemRestaurar) {
    "Usando $origemRestaurar"
    Set-Estado (Get-Content -LiteralPath $origemRestaurar -Raw -Encoding UTF8 | ConvertFrom-Json)
  } else {
    'Sem copia guardada; ligando tudo.'
    Set-Estado (New-Estado 1 1)
  }
}

$d = Get-Estado
$d.Keys | ForEach-Object { if ($antes[$_] -ne $d[$_]) { "$_ : $($antes[$_]) -> $($d[$_])" } else { "$_ : $($d[$_])" } }
$iconsOnly = (Get-ItemProperty -LiteralPath "$cv\Explorer\Advanced" -Name 'IconsOnly' -ErrorAction SilentlyContinue).IconsOnly
$miniaturas = if ($iconsOnly -eq 1) { 0 } else { 1 }
"Mantidos: fontes suaves=$([FxCheckup]::Get(0x4A)) miniaturas=$miniaturas conteudo ao arrastar=$([FxCheckup]::Get(0x26))"
if ($Modo -ne 'Ver') { 'Sair da conta e entrar de novo completa a mudanca na barra de tarefas e nos icones.' }
