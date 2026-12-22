# checkup-pc

Uma skill para fazer um checkup completo no seu computador Windows. Ela mede o que está pesando, explica em português simples e só muda o que você autorizar — sempre guardando o estado anterior para poder desfazer.

Foi feita pensando em notebooks e PCs modestos: a medição é leve, funciona sem administrador e não instala nada.

![Antes e depois do checkup em um notebook com Intel i3 e 12 GB de memória](imagens/antes-e-depois.png)

## Exemplo em um caso real

Notebook com Intel i3 de 2 núcleos, 12 GB de memória e SSD de 240 GB, em dezembro de 2026:

| | Antes | Depois |
|---|---|---|
| Arquivos sem necessidade | 6,9 GB ocupados | 6,9 GB liberados |
| Velocidade do processador com o PC quase parado | 3,4 GHz | 1,1 GHz em média |

O processador mais lento em repouso é bom: ele descansa, esquenta menos e acelera quando precisa. Não medimos se os programas abrem mais rápido, e o resultado varia em cada PC.

## O que ela verifica

- **Espaço em disco (todas as unidades locais):** caches de Edge, Chrome, Brave, Opera, Opera GX, Vivaldi e Firefox (em todos os perfis), caches de dev (`npm`, `pip`, `yarn`, `uv`), temporários, `CrashDumps`, restos de atualizadores, instaladores em Downloads, lixeira e tamanho informativo de `hiberfil.sys` / `pagefile.sys`
- **Processador, disco e memória:** amostras com média de uso de CPU, clock em MHz, disco ocioso, pressão de memória (commit) e os processos que mais consumiram desde que o PC ligou
- **Otimizadores e limpadores de RAM:** detecta ferramentas que forçam navegadores ou o Windows a soltar memória (como Firemin, Edgemin, Chromemin, Operamin, Bravemin, Vivaldimin, MemReduct, CleanMem, ISLC, Wise Memory Optimizer, ReduceMemory, WinMemoryCleaner, SmartRAM, RAMSaver e similares) — tanto rodando agora quanto na inicialização ou no Agendador de Tarefas
- **Inicialização completa:** entradas em `Run`/`Run32`, pastas de Inicialização, aplicativos da Microsoft Store (`StartupTask`) e tarefas agendadas no logon
- **Falhas e saúde:** programas que fecham ou travam, desligamentos inesperados, detalhes dos últimos avisos de disco (para diferenciar pendrive de SSD interno) e se há reinicialização pendente do Windows
- **Energia e bateria:** plano de energia, modo na tomada e na bateria, Inicialização Rápida e saúde estimada da bateria
- **Suplementos do Office:** lista suplementos ativos no Excel, Word, PowerPoint e Outlook (`HKCU` e `HKLM`) para ajudar quando algum deles fecha sozinho
- **Ajustes do Windows:** efeitos visuais, transparência, gravação de jogos e aplicativos sugeridos

Ela também guarda cada medição em JSON e compara com a próxima (`-Base`), mostrando o antes e depois de CPU, clock, espaço livre, pastas e novas falhas.

## O que ela pode mudar, se você autorizar

| Mudança | Dá para desfazer? |
|---|---|
| Limpar caches de navegadores (fechados), caches de dev, temporários antigos, `CrashDumps`, restos de atualizadores e instaladores escolhidos | Não, mas os caches se recriam e os instaladores podem ser baixados de novo (há modo `-Simular` antes) |
| Colocar plano e modo de energia em Equilibrado | Sim, volta ao plano e modo salvos |
| Desativar otimizadores/limpadores de RAM da inicialização e encerrar o processo | Sim, volta ao estado salvo |
| Desativar itens escolhidos da inicialização do usuário (incluindo apps da Store) | Sim, volta ao estado salvo |
| Desligar suplementos suspeitos do Office (Excel, Word, PowerPoint, Outlook) | Sim, volta ao `LoadBehavior` salvo |
| Desligar a gravação de jogos do Xbox (`Game DVR`) | Sim, volta ao estado salvo |
| Desligar sugestões e aplicativos instalados pelo Windows sem pedir | Sim, volta ao estado salvo |
| Desligar animações, sombras e transparência (**opcional**) | Sim, volta ao estado salvo |

As animações são sempre oferecidas à parte, porque são questão de gosto. O Windows *parece* mais ágil, mas os programas não ficam mais rápidos. Fontes suaves, miniaturas e conteúdo da janela ao arrastar são sempre preservados.

## O que ela é orientada a não fazer

- Apagar lixeira, backups, documentos, perfis de navegador ou dados de conversas sem sua revisão
- Fechar o navegador por conta própria (o script de limpeza pula o cache se o navegador estiver aberto)
- Mexer em senhas, favoritos, histórico ou extensões
- Desligar antivírus, atualizações, arquivo de paginação, compressão de memória ou proteções do Windows
- Usar "limpadores de registro"

## Como instalar

**Pelo aplicativo do Claude:** baixe o [checkup-pc.skill](checkup-pc.skill) e envie o arquivo na área de Skills das configurações. O nome do menu pode variar conforme a versão.

**No Claude Code (ou outros agentes compatíveis com Agent Skills):** copie a pasta [`checkup-pc`](checkup-pc) para a pasta de skills do seu agente (por exemplo, `C:\Users\SEU_USUARIO\.claude\skills\`).

Você precisa de Windows e de uma sessão com acesso ao terminal do computador. Compatível com Windows PowerShell 5.1 e PowerShell 7+ (testado no Windows 11).

## Como usar

Escreva para o assistente, por exemplo:

- "Dá uma olhada no meu notebook, ele está lento"
- "O que está pesando no processador?"
- "Desliga as animações do Windows"
- "Compara com o último checkup"

## Usar os scripts sem IA

Abra o PowerShell na pasta do repositório. Estes comandos **só leem**, não mudam nada:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\medir.ps1 -Arquivos
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\ajustes.ps1
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\efeitos-visuais.ps1 -Modo Ver
```

Para simular uma limpeza sem apagar nada:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\limpar.ps1 -Alvos "CacheEdge,CacheChrome,Temp" -Simular
```

Para medir ocultando dados sensíveis (modelo do PC e nomes de instaladores) antes de compartilhar:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\medir.ps1 -Arquivos -Anonimizar
```

Para desligar as animações use `-Modo Leve`, e para voltar, `-Modo Restaurar`. Em `ajustes.ps1`, `-RestaurarTudo` desfaz tudo o que foi alterado usando a cópia salva em `%USERPROFILE%\.checkup-pc\`.

## O que tem aqui

| Arquivo | Para quê |
|---|---|
| [`checkup-pc.skill`](checkup-pc.skill) | pacote pronto para instalar |
| [`checkup-pc/SKILL.md`](checkup-pc/SKILL.md) | instruções que o assistente segue |
| [`medir.ps1`](checkup-pc/scripts/medir.ps1) | mede, guarda, anonimiza e compara |
| [`limpar.ps1`](checkup-pc/scripts/limpar.ps1) | limpeza segura por lista fechada com `-Simular` |
| [`ajustes.ps1`](checkup-pc/scripts/ajustes.ps1) | ajustes reversíveis (inicialização, limpadores de RAM, Office, energia, jogos e sugestões) com backup automático |
| [`efeitos-visuais.ps1`](checkup-pc/scripts/efeitos-visuais.ps1) | animações, sombras e transparência |

## Avisos

- Faça backup do que é importante antes de apagar qualquer coisa.
- Se algo der errado ou se um otimizador de RAM/navegador não for reconhecido no seu PC, abra uma issue contando o que aconteceu (use `-Anonimizar` se quiser anexar a saída do `medir.ps1`).
- Não publique o resultado completo do checkup sem `-Anonimizar`: ele mostra o modelo do PC, programas instalados e nomes de arquivos em Downloads.
- Projeto independente, sem vínculo com a Anthropic ou a Microsoft.
