defmodule Churras.InterpretadorTest do
  use ExUnit.Case, async: true
  alias Churras.{Parser, Interpretador}

  defp avaliar(fonte) do
    {:ok, ast} = Parser.parse(fonte)
    Interpretador.avaliar(ast)
  end

  @fonte ~S"""
  churrasco "Turma" {
      local "Sitio"
      horario 18:30
      pessoa "Rangel" leva "carne" 2 kg por 90, "refrigerante" 500 ml por 6
      pessoa "Tallys" leva "carne" 500 g por 24, "refrigerante" 1.5 l por 10
      pessoa "Joao" leva "gelo" 2 pacote
      proibido "chegar sem nada"
  }
  """

  test "dados do evento" do
    r = avaliar(@fonte)
    assert {r.evento, r.local, r.horario, r.data} == {"Turma", "Sitio", "18:30", nil}
    assert r.participantes == ["Rangel", "Tallys", "Joao"]
    assert r.proibicoes == ["chegar sem nada"]
  end

  test "lista de compras soma g em kg e ml em l" do
    compras = avaliar(@fonte).compras |> Map.new(&{&1.item, {&1.quantidade, &1.unidade}})
    assert compras["carne"] == {2.5, "kg"}
    assert compras["refrigerante"] == {2.0, "l"}
    assert compras["gelo"] == {2, "pacote"}
  end

  test "rateio em centavos e acertos entre participantes" do
    custos = avaliar(@fonte).custos
    assert custos.total == 13_000
    assert Enum.map(custos.por_pessoa, & &1.cota) == [4334, 4333, 4333]

    # Rangel pagou 96,00, Tallys 34,00 e Joao 0,00
    assert custos.acertos == [
             %{de: "Tallys", para: "Rangel", centavos: 933},
             %{de: "Joao", para: "Rangel", centavos: 4333}
           ]
  end

  test "sem preços não há seção de custos" do
    assert avaliar(~S|churrasco "A" { pessoa "B" leva "c" 1 kg }|).custos == nil
  end

  test "acertos zera os saldos" do
    assert Interpretador.acertos([{"A", 30}, {"B", 20}], [{"C", 50}]) == [
             %{de: "A", para: "C", centavos: 30},
             %{de: "B", para: "C", centavos: 20}
           ]
  end
end
