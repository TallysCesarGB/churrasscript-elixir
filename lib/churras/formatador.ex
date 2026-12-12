defmodule Churras.Formatador do
  @moduledoc """
  Transforma dados em texto, sem imprimir nada (funções puras):

    * `relatorio/1` — o resumo do interpretador em tabelas;
    * `arvore/1`    — a AST indentada, no estilo do `pretty()` do Lark;
    * `erro_sintaxe/2` e `erros_tipo/2` — mensagens com a linha marcada.
  """

  # ------------------------------------------------------------------
  # Relatório do evento
  # ------------------------------------------------------------------

  def relatorio(resumo) do
    [
      secao("DADOS DO CHURRASCO", ["Informação", "Detalhe"], [
        ["Evento", resumo.evento],
        ["Local", resumo.local || "Não informado"],
        ["Data", resumo.data || "Não informada"],
        ["Horário", resumo.horario || "Não informado"]
      ]),
      secao(
        "ITENS POR PARTICIPANTE",
        ["Participante", "Item", "Quantidade", "Unidade", "Preço"],
        Enum.map(
          resumo.itens,
          &[&1.pessoa, &1.item, numero(&1.quantidade), &1.unidade, dinheiro(&1.centavos)]
        )
      ),
      secao(
        "LISTA DE COMPRAS",
        ["Item", "Total", "Quem leva"],
        Enum.map(
          resumo.compras,
          &[&1.item, "#{numero(&1.quantidade)} #{&1.unidade}", Enum.join(&1.quem, ", ")]
        )
      ),
      secao("PROIBIÇÕES", ["Regra"], Enum.map(resumo.proibicoes, &[&1])),
      custos(resumo.custos)
    ]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("\n\n")
  end

  defp custos(nil), do: nil

  defp custos(c) do
    tabela =
      secao(
        "CUSTOS (total #{dinheiro(c.total)})",
        ["Participante", "Pagou", "Cota", "Saldo"],
        Enum.map(
          c.por_pessoa,
          &[&1.pessoa, dinheiro(&1.pagou), dinheiro(&1.cota), dinheiro(&1.pagou - &1.cota)]
        )
      )

    acertos =
      case c.acertos do
        [] ->
          "Ninguém deve nada a ninguém."

        lista ->
          Enum.map_join(lista, "\n", &"#{&1.de} paga #{dinheiro(&1.centavos)} para #{&1.para}")
      end

    tabela <> "\n" <> acertos
  end

  defp secao(_titulo, _colunas, []), do: nil
  defp secao(titulo, colunas, linhas), do: titulo <> "\n" <> tabela(colunas, linhas)

  @doc "Monta uma tabela ASCII ajustada ao conteúdo (como na fase 1)."
  def tabela(colunas, linhas) do
    larguras =
      Enum.reduce(linhas, Enum.map(colunas, &String.length/1), fn linha, acc ->
        Enum.zip_with(acc, linha, &max(&1, String.length(to_string(&2))))
      end)

    separador = "+-" <> Enum.map_join(larguras, "-+-", &String.duplicate("-", &1)) <> "-+"

    formatar = fn linha ->
      "| " <>
        (Enum.zip(linha, larguras)
         |> Enum.map_join(" | ", fn {v, l} -> String.pad_trailing(to_string(v), l) end)) <> " |"
    end

    Enum.join(
      [separador, formatar.(colunas), separador] ++ Enum.map(linhas, formatar) ++ [separador],
      "\n"
    )
  end

  defp numero(n) when is_float(n) do
    if n == Float.round(n),
      do: Integer.to_string(trunc(n)),
      else: :erlang.float_to_binary(n, [:compact, decimals: 3])
  end

  defp numero(n), do: Integer.to_string(n)

  defp dinheiro(nil), do: "-"

  defp dinheiro(centavos) do
    sinal = if centavos < 0, do: "-", else: ""
    abs = Kernel.abs(centavos)
    reais = div(abs, 100)
    cent = abs |> rem(100) |> Integer.to_string() |> String.pad_leading(2, "0")
    "#{sinal}R$ #{reais},#{cent}"
  end

  # ------------------------------------------------------------------
  # Árvore (AST) indentada
  # ------------------------------------------------------------------

  def arvore(no), do: no |> linhas(0) |> Enum.join("\n")

  defp linhas(%{no: :churrasco} = n, nivel),
    do: [ind(nivel, "churrasco") | filhos([n.nome | n.declaracoes], nivel)]

  defp linhas(%{no: :participante} = n, nivel),
    do: [ind(nivel, "participante") | filhos([n.nome | n.itens], nivel)]

  defp linhas(%{no: :item} = n, nivel),
    do: [
      ind(nivel, "item") | filhos(Enum.reject([n.nome, n.quantidade, n.preco], &is_nil/1), nivel)
    ]

  defp linhas(%{no: no, valor: %{no: _} = v}, nivel),
    do: [ind(nivel, Atom.to_string(no)) | filhos([v], nivel)]

  defp linhas(%{no: :texto, valor: v}, nivel), do: [ind(nivel, "texto #{inspect(v)}")]
  defp linhas(%{no: :numero, valor: v}, nivel), do: [ind(nivel, "numero #{v}")]

  defp linhas(%{no: :quantidade} = q, nivel),
    do: [ind(nivel, "quantidade #{q.valor} #{q.unidade}")]

  defp linhas(%{no: :hora, texto: t}, nivel), do: [ind(nivel, "hora #{t}")]
  defp linhas(%{no: :data, texto: t}, nivel), do: [ind(nivel, "data #{t}")]

  defp filhos(lista, nivel), do: Enum.flat_map(lista, &linhas(&1, nivel + 1))
  defp ind(nivel, texto), do: String.duplicate("  ", nivel) <> texto

  # ------------------------------------------------------------------
  # Erros com a linha do código marcada
  # ------------------------------------------------------------------

  def erro_sintaxe(fonte, erro), do: "Erro de sintaxe\n" <> marcar(fonte, erro)

  def erros_tipo(fonte, erros) do
    "Erros de tipo (#{length(erros)})\n" <> Enum.map_join(erros, "\n", &marcar(fonte, &1))
  end

  defp marcar(fonte, %{linha: l, coluna: c, erro: msg}) do
    codigo = fonte |> String.split("\n") |> Enum.at(l - 1, "")
    margem = String.duplicate(" ", String.length(Integer.to_string(l)))

    """
    linha #{l}, coluna #{c}: #{msg}
     #{l} | #{codigo}
     #{margem} | #{String.duplicate(" ", c - 1)}^\
    """
  end
end
