defmodule Churras.TiposTest do
  use ExUnit.Case, async: true
  alias Churras.{Parser, Tipos}

  defp erros(corpo) do
    {:ok, ast} = Parser.parse("churrasco \"Teste\" {\n" <> corpo <> "\n}")
    ast |> Tipos.check(Tipos.env_padrao()) |> Enum.map(& &1.erro)
  end

  @pessoa ~S|pessoa "Rangel" leva "carne" 2 kg|

  test "programa bem tipado não tem erros" do
    assert erros(
             ~s|local "Casa"\nhorario 18:30\ndata 19/12/2026\n#{@pessoa} por 50\nproibido "x"|
           ) == []
  end

  # Exemplos válidos do documento de tipos da fase 1
  test "carne em Peso e refrigerante em Volume" do
    assert erros(~S|pessoa "R" leva "carne" 2 kg, "refrigerante" 3 l|) == []
  end

  # Exemplo inválido 1 da fase 1
  test "horario 2 kg: esperado Hora, recebido Peso" do
    assert erros("horario 2 kg\n" <> @pessoa) == [
             "Esperado tipo Hora para horario, recebido tipo Peso."
           ]
  end

  # Exemplo inválido 2 da fase 1
  test "pessoa 15: esperado Texto, recebido Numero" do
    assert erros(~S|pessoa 15 leva "carne" 2 kg|) == [
             "Esperado tipo Texto para o nome do participante, recebido tipo Numero."
           ]
  end

  test "quantidade sem unidade sugere a correção" do
    assert [msg] = erros(~S|pessoa "R" leva "carne" 2|)
    assert msg =~ "recebido tipo Numero. Faltou a unidade?"
  end

  test "catálogo do ambiente: item medido no tipo errado" do
    assert erros(~S|pessoa "R" leva "refrigerante" 2 kg|) == [
             ~S|O item "refrigerante" deve ser medido em Volume, recebido Peso.|
           ]
  end

  test "o ambiente é um parâmetro: outro catálogo, outro resultado" do
    {:ok, ast} = Parser.parse(~S|churrasco "A" { pessoa "R" leva "refrigerante" 2 kg }|)
    assert Tipos.check(ast, %{catalogo: %{}}) == []
  end

  test "hora e data fora da faixa" do
    assert erros("horario 25:00\n" <> @pessoa) == ["Hora inválida: 25:00 (use 00:00 a 23:59)."]
    assert erros("data 31/02/2026\n" <> @pessoa) == ["Data inválida: 31/02/2026."]
  end

  test "declarações únicas e participantes repetidos" do
    assert erros(~s|local "A"\nlocal "B"\n#{@pessoa}|) == [
             "A declaração 'local' aparece mais de uma vez."
           ]

    assert erros(@pessoa <> "\n" <> @pessoa) == [
             ~S|Participante "Rangel" declarado mais de uma vez.|
           ]
  end

  test "quantidade zero, preço com tipo errado e churrasco sem pessoas" do
    assert erros(~S|pessoa "R" leva "carne" 0 kg|) == ["A quantidade deve ser maior que zero."]
    assert [msg] = erros(~S|pessoa "R" leva "carne" 1 kg por "caro"|)
    assert msg =~ "Esperado tipo Numero para o preço"
    assert erros(~S|local "Casa"|) == ["O churrasco precisa de pelo menos uma pessoa."]
  end

  test "erros vêm ordenados e com posição" do
    {:ok, ast} = Parser.parse("churrasco 1 {\n  horario \"tarde\"\n  pessoa 2 leva \"c\" 1 kg\n}")
    assert [{1, 11}, {2, 11}, {3, 10}] == Enum.map(Tipos.check(ast), &{&1.linha, &1.coluna})
  end
end
