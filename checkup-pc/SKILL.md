---
name: checkup-pc
description: Faz um checkup de um computador ou notebook Windows e melhora o desempenho sem sobrecarregar a máquina — espaço em disco, arquivos desnecessários, erros do Windows, programas que fecham sozinhos, inicialização, otimizadores/limpadores de RAM, processos, memória, energia, navegadores, suplementos do Office e, só se a pessoa quiser, animações e transparência. Use sempre que a pessoa disser que o PC está lento, travando, esquentando ou cheio, pedir varredura, limpeza, otimização ou "dá uma olhada no notebook", perguntar o que está pesando no processador, quiser mudar as animações do Windows, ou pedir para comparar com um checkup anterior.
---

# Checkup do PC

O caminho é **medir, explicar, pedir autorização, mudar e conferir**. A pessoa pode não ser técnica: fale na língua dela, sem jargão, e diga o que cada mudança faz e como desfazer.

## Onde rodar: isto decide se funciona

Se você estiver rodando pelo **aplicativo Claude Desktop para Windows**, a ferramenta interna de PowerShell pode gravar e ler `HKCU` e pastas novas em `AppData` numa cópia isolada do app: a mudança parece feita, mas o Windows real não a vê e tudo "volta" ao reiniciar.

Por isso, no Claude Desktop para Windows, rode os scripts pelo **terminal da pessoa** (`run_in_terminal`, ou peça para ela colar o comando no PowerShell) e leia o resultado ali também. Em terminais locais diretos (Claude Code, PowerShell local, etc.), os scripts já rodam no ambiente real do usuário.

Depois que a pessoa reiniciar, confira de novo pelo terminal. Só então diga que o ajuste ficou.

## 1. Medir (não muda nada)

O PowerShell da máquina pode bloquear scripts, então rode assim, trocando `<skill>` pela pasta desta skill:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\medir.ps1" -Arquivos
```

| Opção | Para quê |
|---|---|
| `-Arquivos` | mede caches (Edge, Chrome, Brave, Opera, Opera GX, Vivaldi, Firefox, npm, pip, yarn, uv), Temp, CrashDumps, Downloads, lixeira e arquivos grandes do sistema (mais lento) |
| `-Dias 30` | período das falhas e avisos |
| `-Salvar <arquivo.json>` | guarda a medição |
| `-Base <arquivo.json>` | compara com uma medição guardada (inclui médias de CPU, MHz, disco e diferença das pastas) |
| `-Anonimizar` | oculta modelo do PC, caminhos de usuário e nomes de instaladores para compartilhar com segurança |

Guarde as medições em `%USERPROFILE%\.checkup-pc\`, uma por data (ex.: `2026-12-22.json`). Se já houver uma medição ali, use a mais recente como `-Base`.

Se a queixa for lentidão com um programa específico, meça com ele aberto. Medir com tudo fechado mostra uma máquina folgada e não explica nada.

## 2. Interpretar

- **Velocidade do processador alta com pouco uso:** olhe o plano *e* os modos de energia (na tomada e na bateria). São configurações separadas, e trocar só o plano pode não ter efeito.
- **Compressão de memória com muitos minutos de CPU (ou commit alto):** sinal de pouca memória ou de um "otimizador/limpador de RAM" para navegador ou Windows (como Firemin, Edgemin, Chromemin, Operamin, Bravemin, MemReduct, CleanMem, ISLC, Wise Memory Optimizer, ReduceMemory, WinMemoryCleaner, SmartRAM e parecidos) forçando os programas a soltar memória o tempo todo — verifique tanto os processos rodando quanto a inicialização e o Agendador de Tarefas. Compare por hora ligado, porque o contador zera ao reiniciar.
- **Muitos dias ligado ou reinício pendente:** se `InicializacaoRapida` estiver ligada (`1`), *Desligar* não limpa tudo — sugira **Reiniciar**. Se `ReinicioPendente` for `True`, atualizações do Windows podem estar segurando CPU/disco até reiniciar.
- **Desligamentos inesperados (`Kernel-Power 41`) e nenhuma bateria detectada (ou bateria muito degradada):** pode ser queda de energia ou mau contato na fonte. É hipótese, então diga isso.
- **Programa que fecha ou trava sozinho:** em aplicativos do Office (Excel, Word, PowerPoint, Outlook), confira `Suplementos Office ativos` e desligue um suspeito por vez para testar.
- **Aviso de disco (`disk`/`Ntfs`/`storahci`/`stornvme`):** leia os detalhes mostrados em `-- Ultimos avisos de disco` para ver se é pendrive/HD externo ou o disco interno. Se for o interno, recomende **backup** antes de qualquer outra coisa.
- **Item de inicialização desativado que volta a abrir:** confira pelo terminal se a mudança foi gravada no Windows real. Depois verifique se o item também existe em `HKLM`, como app da Store (`StoreApp`), em tarefa agendada ou se o próprio programa se recadastra.

Separe o que foi medido do que é suspeita. Não prometa ganho que não mediu.

## 3. Propor e pedir autorização

Mostre uma lista curta, do que mais ajuda ao que menos ajuda, em três grupos:

1. **Baixo risco:** caches de navegadores instalados, npm/pip/yarn/uv, temporários com mais de 24 horas, `CrashDumps`, restos de atualizadores (`*-updater`) e instaladores já usados em Downloads.
2. **Precisa de revisão da pessoa:** lixeira, backups, Documentos, arquivos grandes em Downloads, dados de aplicativos de conversa, perfis de navegador.
3. **Ajustes reversíveis:** energia equilibrada, desativar otimizadores/limpadores de RAM, desativar itens desnecessários da inicialização, desligar suplementos problemáticos do Office, gravação de jogos, sugestões do Windows e — sempre em separado — animações.

Só mude o que a pessoa autorizar. "Pode limpar" vale para o grupo 1, nunca para o grupo 2.

## 4. Mudar com cuidado

### Limpeza segura (use `limpar.ps1`, evite `Remove-Item` improvisado)

Sempre rode primeiro com `-Simular` para conferir os valores, e só depois sem `-Simular` para os alvos autorizados:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\limpar.ps1" -Alvos "CacheChrome,Temp,Npm,Atualizadores" -Simular
```

- Alvos válidos em `-Alvos`: `CacheEdge`, `CacheChrome`, `CacheBrave`, `CacheOpera`, `CacheOperaGX`, `CacheVivaldi`, `CacheFirefox`, `Temp`, `Npm`, `Pip`, `Yarn`, `Uv`, `CrashDumps`, `Atualizadores`.
- Para instaladores específicos em Downloads autorizados pela pessoa, use `-Instaladores "arquivo1.exe,arquivo2.msi"`.
- O script **nunca encerra navegadores**: se o navegador estiver aberto, ele pula aquele cache e avisa para a pessoa fechar o navegador antes.
- No perfil dos navegadores, limpa apenas pastas de cache (`Cache`, `Code Cache`, `Service Worker\CacheStorage`, `GPUCache`, `cache2`). Senhas, favoritos, histórico e extensões nunca são tocados.
- No `Temp`, pula arquivos modificados nas últimas 24 horas e pastas de agentes (`claude`, `antigravity`, `checkup-pc`). No `npm`, limpa só `_cacache` (nunca `_npx`).
- Para backups `.zip` ou arquivos do grupo 2, só sugira apagar depois de conferir se o conteúdo existe em outro lugar e obter aprovação explícita.

### Ajustes reversíveis (inicialização, limpadores de RAM, Office, jogos, sugestões e energia)

O script `ajustes.ps1` guarda automaticamente uma cópia do estado anterior em `%USERPROFILE%\.checkup-pc\ajustes-antes.json` antes de alterar qualquer coisa:

```powershell
# Somente leitura: mostra estado atual
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1"

# Exemplos de ajustes autorizados
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -Desligar "Jogos,Sugestoes" -Energia Equilibrado
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -DesativarLimpadores
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -DesativarInicio "Spotify,OneDrive"
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -DesativarSuplemento "Excel:PDFMaker.OfficeAddin"

# Desfazer tudo o que o script alterou
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -RestaurarTudo
```

Também existem `-Religar`, `-ReativarInicio`, `-ReativarSuplemento` e `-Energia Restaurar` para desfazer item por item. Se algum limpador de RAM ou item de inicialização estiver em `HKLM` ou no Agendador de Tarefas, o script avisa para desativar pelo Gerenciador de Tarefas / Agendador como administrador.

### Animações (opcional)

Ofereça como escolha separada e nunca aplique junto com o resto: é questão de gosto. Explique que o Windows *parece* mais ágil, mas os programas não ficam mais rápidos.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\efeitos-visuais.ps1" -Modo Leve
```

`-Modo Ver` mostra o estado, `-Modo Leve` guarda o estado atual em `%USERPROFILE%\.checkup-pc\efeitos-antes.json` e desliga animações, sombras e transparência, e `-Modo Restaurar` volta exatamente ao que era. Fontes suaves, miniaturas e conteúdo da janela ao arrastar ficam sempre ligados.

### Limites de segurança

Não desligue antivírus (Windows Defender), atualizações do Windows, arquivo de paginação (`pagefile.sys`), compressão de memória nem isolamento de núcleo, e nunca use "limpadores de registro": o risco é maior que o ganho.

## 5. Conferir e relatar

Meça de novo com `-Base` apontando para o JSON salvo antes das mudanças e conte de forma clara:
- o que mudou, com **antes e depois**;
- o que **não** mudou;
- o que falta a pessoa fazer (ex.: fechar o navegador para limpar cache, reiniciar o Windows, desativar item em `HKLM`/Agendador);
- o que ainda não dá para afirmar.

Se o espaço livre no disco cresceu mais do que o total efetivamente apagado pelo `limpar.ps1`, diga com transparência que a diferença veio do próprio Windows e não da limpeza.
