# Modelo do relatório de QA

Salve como `RELATORIO-QA-<CHAVE>.md` na pasta dos prints. Imagens com link relativo (`![](01-nome.png)`). Seções sem conteúdo saem do relatório.

```markdown
# Relatório de QA — <CHAVE>

**Card:** <título>
**Data do teste:** <dd/mm/aaaa>
**Resultado geral:** ✅ Aprovado | ⚠️ Aprovado com <n> falha(s) e <n> ressalva(s) | ❌ Reprovado

| Resumo | Qtd. |
|---|---|
| Itens que passaram | |
| Itens que falharam | |
| Ressalvas para o PO decidir | |

## 1. Critérios de aceitação
| Critério | Situação |   ← um por linha, com ✅ ⚠️ ❌ e onde falha

## 2. Ambiente
Branch e commit, api usada (local ou homolog), endereço, usuário (sem senha), navegador e tamanhos de tela.

## 3. Como funciona (regra)
Quando aparece, quando some, de onde vem a informação, onde fica na tela.

## 4. Resultado por item
| # | O que foi testado | <layout A> | <layout B> |
Depois, os detalhes dos itens principais, com prints.

## 5. ❌ Falhas encontradas
Para cada falha: passos para reproduzir, esperado, obtido, print.

## 6. ⚠️ Ressalvas
Comparações visuais em tabela (cor, formato, tamanho, posição, animação), com prints lado a lado e a decisão que o PO precisa tomar.

## 7. Observações para o PO / time
Coisas estranhas notadas fora da lista, comportamentos de regra discutíveis e erros que já existiam.

## 8. Como os cenários foram preparados
| Cenário | Como foi criado |   ← deixar claro que nenhum dado do banco foi alterado

## 9. Evidências
| Arquivo | O que mostra |
```
