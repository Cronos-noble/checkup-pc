# checkup-pc

Uma skill para o Claude que faz um checkup no seu computador Windows. Ela mede o que está pesando, explica em português simples e só muda o que você autorizar.

Foi feita pensando em notebook fraco: a medição é leve e não instala nada.

![Antes e depois do checkup em um notebook com Intel i3 e 12 GB de memória](imagens/antes-e-depois.png)

## Resultado em um caso real

Notebook com Intel i3 de 2 núcleos, 12 GB de memória e SSD de 240 GB, em dezembro de 2026:

| | Antes | Depois |
|---|---|---|
| Arquivos sem necessidade | 6,9 GB ocupados | 6,9 GB liberados |
| Velocidade do processador com o PC quase parado | 3,4 GHz | 1,1 GHz em média |

O processador mais lento em repouso é bom: ele descansa e acelera quando precisa. Não medimos se os programas abrem mais rápido, e o resultado varia em cada PC.

## O que ela verifica

- **Espaço em disco:** caches de navegador, npm e pip, temporários, restos de atualizadores, instaladores em Downloads e lixeira
- **Processador e memória:** o que mais gastou desde que o PC ligou e o que está pesando agora
- **Falhas:** programas que fecham ou travam, desligamentos inesperados e avisos de disco
- **Inicialização:** o que abre junto com o Windows
- **Energia:** plano, modo de energia e se a bateria é detectada
- **Ajustes do Windows:** efeitos visuais, gravação de jogos e aplicativos sugeridos
- **Excel:** se o suplemento de PDF do Adobe está carregando, um suspeito quando o Excel fecha sozinho

Ela também guarda a medição e compara com a próxima, para você ver o que mudou.

## O que ela pode mudar, se você autorizar

| Mudança | Dá para desfazer? |
|---|---|
| Apagar caches, temporários, restos de atualizadores e instaladores usados | Não, mas os caches se recriam e os instaladores podem ser baixados de novo |
| Colocar a energia em Equilibrado | Sim |
| Tirar da inicialização o Edgemin e o Firemin, que forçam o navegador a soltar memória | Sim |
| Desligar o suplemento de PDF do Adobe no Excel | Sim |
| Desligar a gravação de jogos do Xbox | Sim |
| Desligar sugestões e aplicativos instalados pelo Windows sem pedir | Sim |
| Desligar animações, sombras e transparência (**opcional**) | Sim, volta ao estado guardado |

As animações são uma escolha separada, porque é questão de gosto. O Windows parece mais rápido, mas os programas não ficam.

## O que ela é orientada a não fazer

- Apagar lixeira, backups, documentos ou dados de conversas sem a sua revisão
- Fechar o navegador por conta própria
- Mexer em senhas, favoritos ou histórico
- Desligar antivírus, atualizações ou proteções do Windows
- Usar "limpadores de registro"

## Como instalar

**Pelo aplicativo do Claude:** baixe o [checkup-pc.skill](checkup-pc.skill) e envie o arquivo na área de Skills das configurações. O nome do menu pode variar conforme a versão.

**No Claude Code:** copie a pasta [`checkup-pc`](checkup-pc) para `C:\Users\SEU_USUARIO\.claude\skills\`.

Você precisa de Windows e de uma sessão do Claude com acesso ao computador, como a aba Code do aplicativo. Foi testada no Windows 11.

## Como usar

Escreva para o Claude, por exemplo:

- "Dá uma olhada no meu notebook, ele está lento"
- "O que está pesando no processador?"
- "Desliga as animações do Windows"
- "Compara com o último checkup"

## Usar os scripts sem o Claude

Abra o PowerShell na pasta do repositório. Estes comandos só leem, não mudam nada:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\medir.ps1 -Arquivos
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\ajustes.ps1
```

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\checkup-pc\scripts\efeitos-visuais.ps1 -Modo Ver
```

Para desligar as animações use `-Modo Leve`, e para voltar, `-Modo Restaurar`.

## O que tem aqui

| Arquivo | Para quê |
|---|---|
| [`checkup-pc.skill`](checkup-pc.skill) | pacote pronto para instalar |
| [`checkup-pc/SKILL.md`](checkup-pc/SKILL.md) | instruções que o Claude segue |
| [`medir.ps1`](checkup-pc/scripts/medir.ps1) | mede, guarda e compara |
| [`ajustes.ps1`](checkup-pc/scripts/ajustes.ps1) | liga e desliga os ajustes reversíveis |
| [`efeitos-visuais.ps1`](checkup-pc/scripts/efeitos-visuais.ps1) | animações, sombras e transparência |

## Avisos

- Faça backup do que é importante antes de apagar qualquer coisa.
- Por enquanto, foi testada em um único computador. Se algo der errado no seu, abra uma issue contando o que aconteceu.
- Não publique o resultado completo do checkup: ele mostra o modelo do PC, os programas usados e os nomes de instaladores em Downloads.
- Projeto independente, sem vínculo com a Anthropic ou a Microsoft.
