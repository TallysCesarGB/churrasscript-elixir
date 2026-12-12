defmodule Churras.Interpretador do
  @moduledoc """
  Interpretador da ChurrasScript: transforma a AST (já verificada) em um
  resumo do evento. Função pura: não imprime nada, só devolve dados.

  O resumo traz:
    * dados do evento (nome, local, data, horário);
    * itens por participante;
    * lista de compras consolidada (g somado em kg, ml somado em l);
    * proibições;
    * custos (novo na fase 2): total, cota de cada um e quem paga a quem.

  Valores em dinheiro são tratados em centavos inteiros para evitar
  erros de arredondamento de ponto flutuante.
  """

  @doc "Avalia a AST e devolve o mapa de resumo."
  def avaliar(%{no: :churrasco} = ast) do
    decls = ast.declaracoes
    participantes = Enum.filter(decls, &(&1.no == :participante))
    itens = Enum.flat_map(participantes, &itens_de/1)
    nomes = Enum.map(participantes, & &1.nome.valor)

    %{
      evento: ast.nome.valor,
      local: valor_de(decls, :local),
      data: valor_de(decls, :data_evento),
      horario: valor_de(decls, :horario),
      participantes: nomes,
      itens: itens,
      compras: consolidar(itens),
      proibicoes: decls |> Enum.filter(&(&1.no == :proibicao)) |> Enum.map(& &1.valor.valor),
      custos: custos(nomes, itens)
    }
  end

  defp valor_de(decls, no) do
    case Enum.find(decls, &(&1.no == no)) do
      nil -> nil
      %{valor: %{texto: texto}} -> texto
      %{valor: %{valor: valor}} -> valor
    end
  end

  defp itens_de(participante) do
    Enum.map(participante.itens, fn item ->
      %{
        pessoa: participante.nome.valor,
        item: item.nome.valor,
        quantidade: item.quantidade.valor,
        unidade: item.quantidade.unidade,
        centavos: centavos(item.preco)
      }
    end)
  end

  defp centavos(nil), do: nil
  defp centavos(%{valor: v}), do: round(v * 100)

  # ------------------------------------------------------------------
  # Lista de compras: agrupa por item e soma na unidade-base
  # ------------------------------------------------------------------

  @doc "Converte uma quantidade para a unidade-base do seu tipo."
  def normalizar(q, "g"), do: {q / 1000, "kg"}
  def normalizar(q, "ml"), do: {q / 1000, "l"}
  def normalizar(q, unidade), do: {q, unidade}

  defp consolidar(itens) do
    itens
    |> Enum.map(fn i ->
      {q, u} = normalizar(i.quantidade, i.unidade)
      %{item: String.downcase(i.item), quantidade: q, unidade: u, pessoa: i.pessoa}
    end)
    |> Enum.group_by(&{&1.item, &1.unidade})
    |> Enum.map(fn {{item, unidade}, grupo} ->
      %{
        item: item,
        unidade: unidade,
        quantidade: grupo |> Enum.map(& &1.quantidade) |> Enum.sum(),
        quem: grupo |> Enum.map(& &1.pessoa) |> Enum.uniq()
      }
    end)
    |> Enum.sort_by(& &1.item)
  end

  # ------------------------------------------------------------------
  # Custos: rateio igual entre os participantes
  # ------------------------------------------------------------------

  defp custos(nomes, itens) do
    total = itens |> Enum.map(&(&1.centavos || 0)) |> Enum.sum()

    if total == 0 do
      nil
    else
      n = length(nomes)
      pago = Map.new(nomes, fn nome -> {nome, gasto_de(nome, itens)} end)

      # a sobra da divisão inteira vai, um centavo por vez, para os primeiros
      cotas =
        nomes
        |> Enum.with_index()
        |> Map.new(fn {nome, i} ->
          {nome, div(total, n) + if(i < rem(total, n), do: 1, else: 0)}
        end)

      saldos = Enum.map(nomes, fn nome -> {nome, pago[nome] - cotas[nome]} end)

      devedores =
        saldos |> Enum.filter(fn {_, s} -> s < 0 end) |> Enum.map(fn {p, s} -> {p, -s} end)

      credores = saldos |> Enum.filter(fn {_, s} -> s > 0 end)

      %{
        total: total,
        por_pessoa: Enum.map(nomes, &%{pessoa: &1, pagou: pago[&1], cota: cotas[&1]}),
        acertos: acertos(devedores, credores)
      }
    end
  end

  defp gasto_de(nome, itens) do
    itens |> Enum.filter(&(&1.pessoa == nome)) |> Enum.map(&(&1.centavos || 0)) |> Enum.sum()
  end

  @doc """
  Casa devedores com credores recursivamente, gerando as transferências
  `%{de, para, centavos}` que zeram os saldos.
  """
  def acertos([], _credores), do: []
  def acertos(_devedores, []), do: []

  def acertos([{devedor, deve} | ds], [{credor, recebe} | cs]) do
    valor = min(deve, recebe)
    ds2 = if deve > valor, do: [{devedor, deve - valor} | ds], else: ds
    cs2 = if recebe > valor, do: [{credor, recebe - valor} | cs], else: cs
    [%{de: devedor, para: credor, centavos: valor} | acertos(ds2, cs2)]
  end
end
