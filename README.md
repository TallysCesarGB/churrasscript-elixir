# ChurrasScript — Fase 2 (Elixir + parser combinators)

Segunda fase da DSL **ChurrasScript** (Paradigmas de Linguagens de Programação — ADS/IFRN Pau dos Ferros, Profª Beatriz Soares).
Autores: **Tallys Cesar** e **Rangel Gomes**.

A gramática da fase 1 (Lark) foi reimplementada em **Elixir**, sem gerador de parser: cada regra EBNF virou uma função construída com combinadores.

## Como rodar

Requer Elixir ≥ 1.14 (sem dependências externas).

```bash
mix test                                   # 50 testes
mix churras exemplos/valido.churras        # relatório do evento
mix churras exemplos/erro_sintaxe.churras  # erro de sintaxe com linha/coluna
mix churras exemplos/erro_tipo.churras     # erros de tipo
mix churras exemplos/derivacao.churras --ast   # mostra a AST
```

## Estrutura

| Arquivo | Etapa | Conteúdo |
|---|---|---|
| `lib/churras/combinadores.ex` | 1 | `p_char`, `p_string`, `p_regex`, `p_seq`, `p_or`, `p_many`, `p_many1`, `p_optional`, `p_map`, `p_sep_by1`, `p_label`, `token`… |
| `lib/churras/parser.ex` | 2 e 5 | Uma função por regra EBNF; erros `{:erro, %{erro: "esperava ...", pos: 41, linha: 1, coluna: 42}}` |
| `lib/churras/tipos.ex` | 3 | `check(ast, env)` — verificador de tipos puro, devolve a lista de erros |
| `lib/churras/interpretador.ex` | 4 | `avaliar(ast)` — resumo, lista de compras consolidada e rateio de custos |
| `lib/churras/formatador.ex` | 4 | Tabelas, AST indentada e mensagens de erro (strings puras) |
| `lib/churras.ex` | — | Pipeline `parse → check → avaliar → formatar` |
| `lib/mix/tasks/churras.ex` | — | Única borda com entrada/saída (`mix churras`) |
| `test/` | — | Testes de cada combinador, do parser, dos tipos e do interpretador |

## Gramática (fase 2)

```
start        ::= churrasco
churrasco    ::= "churrasco" valor "{" declaracao { declaracao } "}"
declaracao   ::= participante | local | horario | data | proibicao
participante ::= "pessoa" valor "leva" item { "," item }
item         ::= valor valor [ "por" valor ]
local        ::= "local" valor
horario      ::= "horario" valor
data         ::= "data" valor
proibicao    ::= "proibido" valor
valor        ::= DATA | HORA | quantidade | NUMERO | STRING
quantidade   ::= NUMERO UNIDADE
UNIDADE      ::= "kg" | "g" | "l" | "ml" | "unidade" | "pacote"
```

Novidades em relação à fase 1: `data DD/MM/AAAA`, preço por item (`por 89.90`), comentários `#`, lista de compras consolidada e divisão de custos.

## Exemplo

```
churrasco "Churrasco da Turma" {
    local "Sitio de Tallys"
    data 19/12/2026
    horario 18:30
    pessoa "Rangel" leva "carne" 2 kg por 89.90, "refrigerante" 2 l por 12.00
    pessoa "Tallys" leva "linguiça" 1500 g por 37.50, "carvao" 3 kg por 25.00
    pessoa "Joao" leva "gelo" 2 pacote por 10.00
    proibido "chegar sem nada"
}
```
