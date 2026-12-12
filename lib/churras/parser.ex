defmodule Churras.Parser do
  @moduledoc """
  Parser da ChurrasScript: uma função por regra da gramática EBNF.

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

  Nas posições de valor a sintaxe é propositalmente permissiva (aceita
  qualquer `valor`): quem garante que `horario` recebe uma Hora é o
  verificador de tipos (`Churras.Tipos`). Assim `horario 2 kg` é um programa
  sintaticamente válido com erro de tipo, como no documento da fase 1.
  """

  import Churras.Combinadores

  @doc """
  Analisa o código-fonte. Devolve `{:ok, ast}` ou
  `{:erro, %{erro: "esperava ...", pos: offset, linha: l, coluna: c}}`.
  Nunca lança exceção.
  """
  def parse(fonte) do
    case rodar(start(), fonte) do
      {:ok, ast, _estado, _falha} -> {:ok, ast}
      {:erro, falha} -> {:erro, erro_de(falha, fonte)}
    end
  end

  # start ::= churrasco      (com espaços iniciais e fim de arquivo)
  def start do
    p_seq([p_spaces(), churrasco(), p_fim()])
    |> p_map(fn [_, churrasco, _] -> churrasco end)
  end

  # churrasco ::= "churrasco" valor "{" declaracao { declaracao } "}"
  def churrasco do
    p_seq([p_keyword("churrasco"), valor(), p_simbolo("{"), p_many1(declaracao()), p_simbolo("}")])
    |> p_no(fn [_, nome, _, declaracoes, _], pos ->
      %{no: :churrasco, nome: nome, declaracoes: declaracoes, pos: pos}
    end)
  end

  # declaracao ::= participante | local | horario | data | proibicao
  def declaracao, do: p_or([participante(), local(), horario(), data(), proibicao()])

  # participante ::= "pessoa" valor "leva" item { "," item }
  # A fase 1 já usava repetição em vez de recursão à esquerda
  # (itens: itens "," item | item), que entraria em laço nos combinadores.
  def participante do
    p_seq([p_keyword("pessoa"), valor(), p_keyword("leva"), p_sep_by1(item(), p_simbolo(","))])
    |> p_no(fn [_, nome, _, itens], pos ->
      %{no: :participante, nome: nome, itens: itens, pos: pos}
    end)
  end

  # item ::= valor valor [ "por" valor ]
  def item do
    preco = p_seq([p_keyword("por"), valor()]) |> p_map(fn [_, v] -> v end)

    p_seq([valor(), valor(), p_optional(preco)])
    |> p_no(fn [nome, quantidade, preco], pos ->
      %{no: :item, nome: nome, quantidade: quantidade, preco: preco, pos: pos}
    end)
  end

  # local ::= "local" valor  (e as outras declarações de uma palavra + valor)
  def local, do: declaracao_simples("local", :local)
  def horario, do: declaracao_simples("horario", :horario)
  def data, do: declaracao_simples("data", :data_evento)
  def proibicao, do: declaracao_simples("proibido", :proibicao)

  # função de alta ordem reaproveitada pelas quatro regras acima
  defp declaracao_simples(palavra, no) do
    p_seq([p_keyword(palavra), valor()])
    |> p_no(fn [_, v], pos -> %{no: no, valor: v, pos: pos} end)
  end

  # valor ::= DATA | HORA | quantidade | NUMERO | STRING
  # A ORDEM IMPORTA: com NUMERO antes de HORA, "18:30" casaria só "18".
  def valor do
    p_or([data_lit(), hora(), quantidade(), numero(), texto()])
    |> p_label("um valor (texto, número, quantidade, hora ou data)")
  end

  # quantidade ::= NUMERO UNIDADE
  def quantidade do
    p_seq([numero(), unidade()])
    |> p_no(fn [n, u], pos -> %{no: :quantidade, valor: n.valor, unidade: u, pos: pos} end)
  end

  # UNIDADE ::= "kg" | "g" | "l" | "ml" | "unidade" | "pacote"
  def unidade do
    ~w(kg g l ml unidade pacote)
    |> Enum.map(&p_keyword/1)
    |> p_or()
    |> p_label("uma unidade (kg, g, l, ml, unidade, pacote)")
  end

  # NUMERO: /[0-9]+(\.[0-9]+)?/
  def numero do
    token(p_regex("[0-9]+(?:\\.[0-9]+)?", "um número"))
    |> p_no(fn texto, pos -> %{no: :numero, valor: para_numero(texto), pos: pos} end)
  end

  # HORA: HH:MM (a faixa 00-23 / 00-59 é checada pelo verificador de tipos)
  def hora do
    token(p_regex("[0-9]{2}:[0-9]{2}(?![0-9])", "uma hora (HH:MM)"))
    |> p_no(fn texto, pos ->
      [h, m] = texto |> String.split(":") |> Enum.map(&String.to_integer/1)
      %{no: :hora, valor: {h, m}, texto: texto, pos: pos}
    end)
  end

  # DATA: DD/MM/AAAA
  def data_lit do
    token(p_regex("[0-9]{2}/[0-9]{2}/[0-9]{4}", "uma data (DD/MM/AAAA)"))
    |> p_no(fn texto, pos ->
      [d, m, a] = texto |> String.split("/") |> Enum.map(&String.to_integer/1)
      %{no: :data, valor: {d, m, a}, texto: texto, pos: pos}
    end)
  end

  # STRING: texto entre aspas duplas, com escapes \" e \\
  def texto do
    token(p_regex(~S'"(?:\\.|[^"\\\n])*"', "um texto entre aspas"))
    |> p_no(fn bruto, pos -> %{no: :texto, valor: sem_aspas(bruto), pos: pos} end)
  end

  # ------------------------------------------------------------------
  # Auxiliares puras
  # ------------------------------------------------------------------

  defp para_numero(texto) do
    if String.contains?(texto, "."), do: String.to_float(texto), else: String.to_integer(texto)
  end

  defp sem_aspas(bruto) do
    bruto
    |> String.slice(1..-2//1)
    |> String.replace("\\\"", "\"")
    |> String.replace("\\\\", "\\")
  end

  @doc "Converte a falha mais distante em um mapa de erro com posição."
  def erro_de(falha, fonte) do
    %{
      erro:
        "esperava " <>
          juntar_esperados(falha.esperado) <> ", encontrou " <> encontrado(fonte, falha.offset),
      pos: falha.offset,
      linha: falha.linha,
      coluna: falha.coluna
    }
  end

  defp juntar_esperados([unico]), do: unico

  defp juntar_esperados(lista) do
    {inicio, [ultimo]} = Enum.split(lista, -1)
    Enum.join(inicio, ", ") <> " ou " <> ultimo
  end

  defp encontrado(fonte, offset) do
    resto = binary_part(fonte, offset, byte_size(fonte) - offset)

    case Regex.run(~r/\A(?:"[^"\n]*"?|[^\s]+)/u, resto) do
      nil -> "fim do arquivo"
      [trecho] -> "'" <> String.slice(trecho, 0, 20) <> "'"
    end
  end
end
