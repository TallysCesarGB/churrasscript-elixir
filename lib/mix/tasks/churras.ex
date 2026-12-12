defmodule Mix.Tasks.Churras do
  @moduledoc """
  Borda do programa (único lugar com entrada e saída).

      mix churras exemplos/valido.churras
      mix churras exemplos/valido.churras --ast
  """
  use Mix.Task

  @shortdoc "Executa um programa ChurrasScript"

  @impl true
  def run([caminho | opcoes]) do
    fonte = File.read!(caminho)

    case Churras.executar(fonte, ast: "--ast" in opcoes) do
      {:ok, saida} ->
        IO.puts(saida)

      {:erro, saida} ->
        IO.puts(:stderr, saida)
        exit({:shutdown, 1})
    end
  end

  def run([]), do: Mix.raise("uso: mix churras ARQUIVO.churras [--ast]")
end
