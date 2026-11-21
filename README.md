# Chronus — Agente de IA para Rotina

<p align="center">
  <img src="img/exemplos/mockup.png" alt="Prévia do relatório semanal Chronus enviado pelo Telegram" width="720">
</p>

> Auditoria semanal de produtividade com **n8n**, **Notion**, IA e **Telegram**.

Chronus consolida as tarefas e os resumos diários registrados no Notion, identifica padrões de execução e procrastinação e entrega uma análise prática da semana. O resultado combina uma mensagem curta no Telegram com um relatório detalhado em PDF.

## O que a automação faz

- Executa semanalmente, aos domingos às 11:50.
- Calcula o intervalo da semana anterior, de domingo a sábado.
- Busca tarefas, status, horários e observações no Notion.
- Une esses dados aos resumos diários para formar um payload compacto.
- Pede ao agente Chronus uma auditoria baseada em dados, sem inventar justificativas ausentes.
- Gera um relatório em PDF e o envia para um tópico configurado do Telegram.

## Fluxo

```mermaid
flowchart LR
    A((Trigger)) -->|Domingo 11:50| B[Cálculo das datas]
    B --> C[Notion]
    C -->|Rotina diária| E[Tratamento dos dados]
    C -->|Análises diárias| E
    E --> F[Agente Chronus]
    F --> G[Geração do PDF]
    G --> H[Telegram]
```

O diagrama detalhado e a descrição de cada etapa estão em [docs/fluxo-geral.md](docs/fluxo-geral.md).

## Pré-requisitos

- Uma instância do [n8n](https://n8n.io/).
- Integração do Notion conectada ao n8n e acesso aos bancos de dados de rotina e análise.
- Um provedor de IA compatível com o nó de agente escolhido no n8n.
- Um bot do Telegram com acesso ao chat ou supergrupo de destino.
- Um nó ou serviço de conversão de Markdown/HTML para PDF.

## Configuração

1. No Notion, mantenha dois bancos de dados:
   - **Rotina Diária**: atividades, data, horário, status de conclusão, observações e significado da atividade.
   - **Análise**: um registro diário contendo progresso, total de atividades e resumo em Markdown.
2. Crie o workflow no n8n seguindo o [fluxo detalhado](docs/fluxo-geral.md). Configure o gatilho semanal para domingo às 11:50, no fuso horário desejado.
3. Adicione [scripts/analysis-date.js](scripts/analysis-date.js) a um nó **Code** antes das consultas ao Notion. Use `startDate` e `endDate` retornados para filtrar a semana anterior.
4. Após as consultas, adicione [scripts/data-parsing.js](scripts/data-parsing.js) a outro nó **Code**. Ele relaciona tarefas e análises pelo ID e entrega o payload consolidado ao agente.
5. Use [docs/system-prompt.md](docs/system-prompt.md) como a mensagem de sistema do agente. Configure uma saída estruturada com os campos `mensagem_telegram` e `relatorio_pdf_markdown`.
6. Converta `relatorio_pdf_markdown` em PDF e envie o documento junto de `mensagem_telegram` pelo nó do Telegram. Em supergrupos com tópicos, informe também o **Message Thread ID** correto.

> [!IMPORTANT]
> Este repositório contém os scripts, o prompt e a documentação do workflow, mas não inclui uma exportação do workflow n8n nem credenciais. Crie as credenciais diretamente no n8n e nunca versione tokens, IDs privados ou arquivos `.env`.

## Payload entregue à IA

O script de tratamento envia uma coleção semanal. Cada dia reúne a métrica de progresso, o resumo diário e as respectivas atividades:

```json
{
  "semana": [
    {
      "id": "id-da-analise",
      "name": "Segunda-feira",
      "progressoPuro": 80,
      "totalAtividades": 5,
      "resumoDia": "Resumo em Markdown",
      "atividades": [
        {
          "idAtividade": "id-da-atividade",
          "nomeAtividade": "Estudar programação",
          "foiConcluido": true,
          "data": "2026-11-15",
          "horarioExecucao": "19:00",
          "observacao": "",
          "significadoAtividade": "..."
        }
      ]
    }
  ]
}
```

O prompt instrui o agente a diferenciar:

- **Produtividade pura**: cumprimento objetivo das tarefas planejadas.
- **Produtividade real**: leitura qualitativa de observações e resumos, sem penalizar justificativas registradas e válidas.

Quando uma atividade não foi concluída e não há explicação registrada, Chronus deve sinalizar a lacuna em vez de supor uma causa.

## Estrutura do repositório

```text
docs/
  fluxo-geral.md       # Etapas e integrações do workflow
  system-prompt.md     # Persona e contrato de saída do agente
scripts/
  analysis-date.js     # Intervalo da semana anterior
  data-parsing.js      # Consolidação dos dados do Notion
mermaid/
  fluxo-geral.mmd      # Fonte do diagrama
img/
  exemplos/            # Prévia visual da entrega
```

## Material de referência

- [Fluxo geral](docs/fluxo-geral.md)
- [Prompt do agente Chronus](docs/system-prompt.md)
- [Diagrama Mermaid](mermaid/fluxo-geral.mmd)
