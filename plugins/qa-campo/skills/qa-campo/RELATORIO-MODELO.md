# Modelo do relatório de QA

Salve como `RELATORIO-QA-CAMPO-<CHAVE>.md` na pasta dos prints. Imagens com link relativo (`![](01-nome.png)`). Seções sem conteúdo saem do relatório.

```markdown
# Relatório de QA do app Campo — <CHAVE>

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
Branch e commit de cada repositório testado, qual api (do dev na 9000, da branch na 9001) e migrations aplicadas, usuário (sem senha), emulador e versão do Android, versão da build instalada. Pendências ou modo offline achados no início e o que foi decidido. Decisões tomadas sozinho (ambiente, recompilação, contornos). O que ficou sem teste (ex.: iOS; parte de api/web, que é do `/qa-card:qa-card`).

## 3. Como funciona (regra)
Quando aparece, quando some, de onde vem a informação, onde fica na tela.

## 4. Resultado por item
| # | O que foi testado | Resultado | Evidência |
Depois, os detalhes dos itens principais, com prints.

## 5. ❌ Falhas encontradas
Para cada falha: passos para reproduzir, esperado, obtido, print.

## 6. ⚠️ Ressalvas
Comparações visuais em tabela (cor, formato, tamanho, posição, animação), com prints lado a lado e a decisão que o PO precisa tomar.

## 7. Observações para o PO / time
Coisas estranhas notadas fora da lista, comportamentos de regra discutíveis e erros que já existiam.

## 8. Como os cenários foram preparados
| Cenário | Como foi criado (tela, api ou SQL no banco local) | Desfeito? |   ← liste tudo do cenarios.sql e as migrations, e confirme a limpeza

## 9. Ferramentas criadas para este teste
| Arquivo (em ferramentas/) | O que faz | Vale virar script do plugin? |   ← diga por quê, para a pessoa decidir

## 10. Evidências
| Arquivo | O que mostra | Anexado no Jira? |
```
