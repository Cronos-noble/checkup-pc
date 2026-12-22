---
name: checkup-pc
description: Faz um checkup de um computador ou notebook Windows e melhora o desempenho sem sobrecarregar a máquina - espaço em disco, arquivos desnecessários, erros do Windows, programas que fecham sozinhos, inicialização, processos, memória, energia, Edge, Excel e, só se a pessoa quiser, animações e transparência. Use sempre que a pessoa disser que o PC está lento, travando, esquentando ou cheio, pedir varredura, limpeza, otimização ou "dá uma olhada no notebook", perguntar o que está pesando no processador, quiser mudar as animações do Windows, ou pedir para comparar com um checkup anterior.
---

# Checkup do PC

O caminho é medir, explicar, pedir autorização, mudar e conferir. A pessoa pode não ser técnica: fale na língua dela, sem jargão, e diga o que cada mudança faz e como desfazer.

## Onde rodar: isto decide se funciona

No aplicativo Claude para Windows, a ferramenta de PowerShell grava e lê `HKCU` numa cópia privada do app. A mudança parece feita, a releitura confirma, mas o Windows não a vê e tudo "volta" ao reiniciar. O mesmo vale para pastas novas em AppData.

Por isso, rode os três scripts pelo **terminal da pessoa** (`run_in_terminal`, ou peça para ela colar o comando no PowerShell). Leia o resultado ali também. Apagar arquivos e trocar a energia funcionam das duas formas.

Depois que a pessoa reiniciar, confira de novo pelo terminal. Só então diga que o ajuste ficou.

## 1. Medir (não muda nada)

O PowerShell da máquina pode bloquear scripts, então rode assim, trocando `<skill>` pela pasta desta skill:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\medir.ps1" -Arquivos
```

| Opção | Para quê |
|---|---|
| `-Arquivos` | mede caches, Downloads, lixeira e lista instaladores (mais lento) |
| `-Dias 30` | período das falhas |
| `-Salvar <arquivo.json>` | guarda a medição |
| `-Base <arquivo.json>` | compara com uma medição guardada |

Guarde as medições em `%USERPROFILE%\.claude\checkup-pc\`, uma por data. Se já houver uma ali, use a mais recente como base.

Se a queixa for lentidão com um programa específico, meça com ele aberto. Medir com tudo fechado mostra uma máquina folgada e não explica nada.

## 2. Interpretar

- **Velocidade do processador alta com pouco uso:** olhe o plano *e* o modo de energia. São duas configurações, e trocar só o plano pode não ter efeito.
- **Compressão de memória com muitos minutos de CPU:** sinal de pouca memória ou de um "limpador de memória" (Edgemin, Firemin e parecidos) forçando os programas a soltá-la. Compare por hora ligado, porque o contador zera ao reiniciar.
- **Muitos dias ligado:** sugira *Reiniciar*. Com a inicialização rápida, *Desligar* não limpa tudo.
- **Desligamentos inesperados e nenhuma bateria detectada:** pode ser queda de energia. É hipótese, então diga isso.
- **Programa que fecha sozinho:** veja quais suplementos ele carrega e desligue um por vez.
- **Aviso de disco:** confira qual disco foi; pode ser um pendrive. Se for o interno, recomende backup antes de qualquer outra coisa.
- **Item de inicialização desativado que volta a abrir:** primeiro confira pelo terminal se a mudança foi mesmo gravada. Depois procure atalho duplicado, tarefa agendada ou o próprio programa se recadastrando.

Separe o que foi medido do que é suspeita. Não prometa ganho que não mediu.

## 3. Propor e pedir autorização

Mostre uma lista curta, do que mais ajuda ao que menos ajuda, em três grupos:

1. **Baixo risco:** caches de navegador, npm e pip, temporários com mais de 24 horas, restos de atualizadores, instaladores já usados.
2. **Precisa de revisão da pessoa:** lixeira, backups, Documentos, dados de aplicativos de conversa, perfis de navegador.
3. **Ajustes reversíveis:** energia, inicialização, suplementos, gravação de jogos, sugestões do Windows, animações.

Só mude o que a pessoa autorizar. "Pode limpar" vale para o grupo 1, não para o 2.

### Inicialização, Excel, jogos e sugestões

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\ajustes.ps1" -Desligar "ExcelPdf,Jogos"
```

Itens: `Edgemin`, `Firemin`, `ExcelPdf`, `Jogos`, `Sugestoes`. Sem opções, só mostra o estado. `-Religar` desfaz. Desligar Edgemin ou Firemin também fecha o programa.

### Animações (opcional)

Ofereça como escolha separada e nunca aplique junto com o resto: é questão de gosto. Explique que o Windows *parece* mais rápido, mas os programas não ficam mais rápidos.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\efeitos-visuais.ps1" -Modo Leve
```

`-Modo Ver` mostra o estado, `-Modo Leve` guarda o estado atual e desliga, e `-Modo Restaurar` volta ao que era. Texto suave e miniaturas ficam sempre ligados.

## 4. Mudar com cuidado

- Olhe o conteúdo antes de apagar e use uma lista exata de alvos, nunca um padrão amplo.
- Antes de mexer no cache do navegador, a pessoa precisa fechá-lo. Não o encerre: pode haver um formulário aberto.
- No perfil do Edge ou Chrome, apague só `Cache`, `Code Cache` e `Service Worker\CacheStorage`. Senhas, favoritos e histórico ficam ao lado.
- No npm, apague só `_cacache`; `_npx` pode estar em uso.
- Na pasta Temp, pule a pasta `claude` e o que for recente.
- Zip de backup só é repetido se o conteúdo dele existir em outro lugar. Compare nome e tamanho dos arquivos antes de sugerir apagar.
- Anote o valor anterior de cada configuração para poder voltar.

Energia equilibrada, plano e modo:

```powershell
powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
powercfg /overlaysetactive 00000000-0000-0000-0000-000000000000
```

Não desligue antivírus, atualizações, arquivo de paginação, compressão de memória nem isolamento de núcleo, e não use "limpadores de registro": o risco é maior que o ganho.

## 5. Conferir e relatar

Meça de novo com `-Base` e conte: o que mudou, com antes e depois; o que não mudou; o que falta a pessoa fazer; o que ainda não dá para afirmar. Se o espaço livre cresceu mais do que você apagou, diga que o resto não veio da limpeza.
