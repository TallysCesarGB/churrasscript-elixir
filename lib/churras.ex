defmodule Churras do
  @moduledoc """
  ChurrasScript em Elixir — fase 2.

  Pipeline puro: texto -> AST -> lista de erros de tipo -> resumo -> texto.

      fonte
      |> Churras.Parser.parse()       # {:ok, ast} | {:erro, %{erro, pos, linha, coluna}}
      |> Churras.Tipos.check(env)     # [] | [erros]
      |> Churras.Interpretador.avaliar()
      |> Churras.Formatador.relatorio()

  Nenhuma dessas funções imprime nada; a única borda com efeito colateral é
  a tarefa `mix churras` (`lib/mix/tasks/churras.ex`).
  """

  alias Churras.{Parser, Tipos, Interpretador, Formatador}

  @doc """
  Executa um programa e devolve `{:ok, texto}` ou `{:erro, texto}`.
  Opções: `ast: true` inclui a árvore sintática na saída.
  """
  def executar(fonte, opcoes \\ []) do
    with {:ok, ast} <- analisar(fonte),
         [] <- Tipos.check(ast, Keyword.get(opcoes, :env, Tipos.env_padrao())) do
      relatorio = ast |> Interpretador.avaliar() |> Formatador.relatorio()

      if Keyword.get(opcoes, :ast, false),
        do: {:ok, "ÁRVORE SINTÁTICA\n" <> Formatador.arvore(ast) <> "\n\n" <> relatorio},
        else: {:ok, relatorio}
    else
      {:erro_sintaxe, erro} -> {:erro, Formatador.erro_sintaxe(fonte, erro)}
      erros when is_list(erros) -> {:erro, Formatador.erros_tipo(fonte, erros)}
    end
  end

  defp analisar(fonte) do
    case Parser.parse(fonte) do
      {:ok, ast} -> {:ok, ast}
      {:erro, erro} -> {:erro_sintaxe, erro}
    end
  end
end
