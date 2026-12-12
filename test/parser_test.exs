defmodule Churras.ParserTest do
  use ExUnit.Case, async: true
  import Churras.Combinadores
  alias Churras.Parser

  # Exemplos válidos do trabalho da fase 1 (seção 7) viram testes
  @exemplos_fase1 [
    ~S"""
    churrasco "Churrasco ADS" {
        pessoa "Rangel" leva "carne" 2 kg
    }
    """,
    ~S"""
    churrasco "Churrasco de Sabado" {
        local "Casa de Joao"
        horario 19:00
        pessoa "Rangel" leva "carne" 3 kg
        pessoa "Tallys" leva "refrigerante" 4 l
    }
    """,
    ~S"""
    churrasco "Fim do Semestre" {
        pessoa "Rangel" leva "carne" 2 kg, "refrigerante" 2 l, "gelo" 1 pacote
    }
    """,
    ~S"""
    churrasco "Churrasco da Turma" {
        local "Casa de Tallys"
        horario 18:30
        pessoa "Rangel" leva "carne" 2 kg, "refrigerante" 2 l
        pessoa "Enzo" leva "gelo" 2 pacote
        pessoa "Luis" leva "carvao" 3 kg
        proibido "chegar sem nada"
    }
    """
  ]

  test "todos os exemplos válidos da fase 1 são aceitos" do
    Enum.each(@exemplos_fase1, fn fonte ->
      assert {:ok, %{no: :churrasco}} = Parser.parse(fonte)
    end)
  end

  test "AST da string usada na derivação da fase 1" do
    {:ok, ast} = Parser.parse(~S|churrasco "ADS" { pessoa "Rangel" leva "carne" 2 kg }|)

    assert %{no: :churrasco, nome: %{no: :texto, valor: "ADS"}, declaracoes: [p]} = ast
    assert %{no: :participante, nome: %{valor: "Rangel"}, itens: [item]} = p

    assert %{
             nome: %{valor: "carne"},
             quantidade: %{no: :quantidade, valor: 2, unidade: "kg"},
             preco: nil
           } = item
  end

  test "novidades da fase 2: data, preço, decimais e comentários" do
    fonte = ~S"""
    # comentário no topo
    churrasco "Turma" {
        data 19/12/2026     # data do evento
        pessoa "Rangel" leva "carne" 2.5 kg por 89.90
    }
    """

    {:ok, %{declaracoes: [data, p]}} = Parser.parse(fonte)
    assert %{no: :data_evento, valor: %{no: :data, valor: {19, 12, 2026}}} = data
    assert [%{quantidade: %{valor: 2.5}, preco: %{no: :numero, valor: 89.9}}] = p.itens
  end

  test "posições ficam registradas nos nós" do
    {:ok, ast} =
      Parser.parse("churrasco \"A\" {\n  local \"B\"\n  pessoa \"C\" leva \"d\" 1 kg\n}")

    [local, _] = ast.declaracoes
    assert local.pos == %{linha: 2, coluna: 3}
    assert local.valor.pos == %{linha: 2, coluna: 9}
  end

  test "valores mal tipados são aceitos pela sintaxe (o verificador cuida deles)" do
    assert {:ok, _} = Parser.parse(~S|churrasco "A" { horario 2 kg pessoa 15 leva "carne" 2 kg }|)
  end

  describe "erros com posição, sem exceção" do
    test "falta a chave de fechamento" do
      assert {:erro, %{erro: msg, linha: 2, coluna: 1}} =
               Parser.parse(~s|churrasco "A" { pessoa "B" leva "c" 1 kg\n|)

      assert msg =~ "'}'"
      assert msg =~ "encontrou fim do arquivo"
    end

    test "falta a vírgula entre itens" do
      fonte = ~S|churrasco "A" { pessoa "B" leva "c" 1 kg "d" 2 l }|
      assert {:erro, %{erro: msg, pos: 41, coluna: 42}} = Parser.parse(fonte)
      assert msg =~ "','"
      assert msg =~ ~S|encontrou '"d"'|
    end

    test "unidade desconhecida" do
      assert {:erro, %{erro: msg}} = Parser.parse(~S|churrasco "A" { pessoa "B" leva "c" 1 kgs }|)
      assert msg =~ "unidade (kg, g, l, ml, unidade, pacote)"
    end

    test "falta a palavra leva" do
      assert {:erro, %{erro: msg, coluna: 28}} =
               Parser.parse(~S|churrasco "A" { pessoa "B" "c" 1 kg }|)

      assert msg =~ "'leva'"
    end

    test "texto sem aspas de fechamento" do
      assert {:erro, %{erro: msg, coluna: 23}} = Parser.parse(~s|churrasco "A" { local "Casa }|)
      assert msg =~ "valor"
    end

    test "nenhuma declaração" do
      assert {:erro, %{erro: msg}} = Parser.parse(~S|churrasco "A" { }|)
      assert msg =~ "'pessoa'"
    end
  end

  describe "ambiguidade: escolha ordenada" do
    test "com NUMERO antes de HORA, '18:30' casa só o 18" do
      ordem_ingenua = p_or([Parser.numero(), Parser.hora()])
      {:ok, v, estado, _} = rodar(ordem_ingenua, "18:30")
      assert v.no == :numero and v.valor == 18
      assert estado.resto == ":30"
    end

    test "com HORA antes (ordem usada na gramática), '18:30' é uma hora" do
      {:ok, v, estado, _} = rodar(Parser.valor(), "18:30")
      assert v.no == :hora and v.valor == {18, 30}
      assert estado.resto == ""
    end

    test "a ordem ingênua quebra o programa inteiro" do
      fonte = ~S|churrasco "A" { horario 18:30 pessoa "B" leva "c" 1 kg }|
      assert {:ok, _} = Parser.parse(fonte)

      horario_ingenuo =
        p_seq([p_keyword("horario"), p_or([Parser.numero(), Parser.hora()]), p_fim()])

      assert {:erro, _} = rodar(horario_ingenuo, "horario 18:30")
    end
  end
end
