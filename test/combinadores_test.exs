defmodule Churras.CombinadoresTest do
  use ExUnit.Case, async: true
  import Churras.Combinadores

  # executa o parser e devolve {valor, resto} ou {:erro, esperado, coluna}
  defp r(parser, texto) do
    case rodar(parser, texto) do
      {:ok, v, estado, _} -> {v, estado.resto}
      {:erro, f} -> {:erro, f.esperado, f.coluna}
    end
  end

  test "p_char reconhece um caractere" do
    assert r(p_char("{"), "{x") == {"{", "x"}
    assert r(p_char("{"), "x") == {:erro, ["'{'"], 1}
  end

  test "p_string reconhece uma string literal" do
    assert r(p_string("leva"), "leva x") == {"leva", " x"}
    assert {:erro, ["'leva'"], 1} = r(p_string("leva"), "levo")
  end

  test "p_regex é ancorado no início" do
    assert r(p_regex("[0-9]+", "número"), "42kg") == {"42", "kg"}
    assert r(p_regex("[0-9]+", "número"), "kg42") == {:erro, ["número"], 1}
  end

  test "p_seq encadeia e acumula valores" do
    assert r(p_seq([p_char("a"), p_char("b")]), "abc") == {["a", "b"], "c"}
    assert {:erro, ["'b'"], 2} = r(p_seq([p_char("a"), p_char("b")]), "ac")
  end

  test "p_or faz escolha ordenada e junta os esperados na falha" do
    assert r(p_or([p_char("a"), p_char("b")]), "b") == {"b", ""}
    assert r(p_or([p_char("a"), p_char("b")]), "c") == {:erro, ["'a'", "'b'"], 1}
  end

  test "p_or: a primeira alternativa que casar vence" do
    curto = p_or([p_string("g"), p_string("gelo")])
    longo = p_or([p_string("gelo"), p_string("g")])
    assert r(curto, "gelo") == {"g", "elo"}
    assert r(longo, "gelo") == {"gelo", ""}
  end

  test "p_many repete zero ou mais vezes" do
    assert r(p_many(p_char("a")), "aaab") == {["a", "a", "a"], "b"}
    assert r(p_many(p_char("a")), "b") == {[], "b"}
  end

  test "p_many não entra em laço com parser que não consome nada" do
    assert r(p_many(p_return(:x)), "abc") == {[], "abc"}
  end

  test "p_many1 exige ao menos uma ocorrência" do
    assert r(p_many1(p_char("a")), "aab") == {["a", "a"], "b"}
    assert {:erro, ["'a'"], 1} = r(p_many1(p_char("a")), "b")
  end

  test "p_optional devolve nil quando não casa" do
    assert r(p_optional(p_char("a")), "b") == {nil, "b"}
    assert r(p_optional(p_char("a")), "ab") == {"a", "b"}
  end

  test "p_map transforma o valor" do
    numero = p_regex("[0-9]+", "número") |> p_map(&String.to_integer/1)
    assert r(numero, "42") == {42, ""}
  end

  test "p_sep_by1 reconhece listas separadas" do
    lista = p_sep_by1(p_regex("[a-z]+", "palavra"), p_simbolo(","))
    assert r(lista, "a, b,c x") == {["a", "b", "c"], " x"}
  end

  test "p_keyword exige fronteira de palavra e consome espaços" do
    assert r(p_keyword("g"), "g  2") == {"g", "2"}
    assert {:erro, ["'g'"], 1} = r(p_keyword("g"), "gelo")
  end

  test "p_spaces ignora espaços e comentários" do
    assert r(p_spaces(), "  # comentário\n  x") == {"  # comentário\n  ", "x"}
  end

  test "posição: linha e coluna são atualizadas" do
    {:erro, f} = rodar(p_seq([p_string("a\nbb"), p_char("c")]), "a\nbbX")
    assert {f.linha, f.coluna} == {2, 3}
  end

  test "juntar: a falha mais distante vence" do
    f1 = %{offset: 3, linha: 1, coluna: 4, esperado: ["x"]}
    f2 = %{offset: 5, linha: 1, coluna: 6, esperado: ["y"]}
    assert juntar(f1, f2) == f2
    assert juntar(f1, %{f1 | esperado: ["z"]}).esperado == ["x", "z"]
  end
end
