defmodule ChurrasTest do
  use ExUnit.Case, async: true

  defp exemplo(nome), do: File.read!(Path.join("exemplos", nome))

  test "programa válido gera o relatório" do
    assert {:ok, saida} = Churras.executar(exemplo("valido.churras"))
    assert saida =~ "DADOS DO CHURRASCO"
    assert saida =~ "Joao paga R$ 43,76 para Rangel"
  end

  test "programa com erro de sintaxe aponta linha e coluna" do
    assert {:erro, saida} = Churras.executar(exemplo("erro_sintaxe.churras"))
    assert saida =~ "Erro de sintaxe"
    assert saida =~ "linha 4, coluna 39"
  end

  test "programa com erro de tipo lista todos os erros" do
    assert {:erro, saida} = Churras.executar(exemplo("erro_tipo.churras"))
    assert saida =~ "Erros de tipo (3)"
    assert saida =~ "Esperado tipo Hora para horario, recebido tipo Peso."
  end

  test "opção ast mostra a árvore sintática" do
    assert {:ok, saida} = Churras.executar(exemplo("derivacao.churras"), ast: true)
    assert saida =~ "ÁRVORE SINTÁTICA\nchurrasco\n  texto \"ADS\"\n  participante"
  end
end
