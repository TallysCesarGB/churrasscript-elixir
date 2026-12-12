defmodule Churras.Tipos do
  @moduledoc """
  Verificador de tipos da ChurrasScript: uma função pura sobre a AST.

  `check(ast, env)` percorre a árvore com `Enum.reduce/3` e recursão e
  devolve a lista de erros (lista vazia = programa bem tipado).

  Tipos (documento da fase 1):

      Texto     "Rangel", "carne"
      Numero    2, 3.5
      Peso      2 kg, 500 g
      Volume    3 l, 500 ml
      Contagem  2 pacote, 5 unidade
      Hora      18:30
      Data      20/12/2026        (novo na fase 2)

  O ambiente `env` traz um catálogo de itens conhecidos e o tipo de medida
  esperado para cada um (por exemplo, "carne" é medida em Peso).
  """

  @nomes %{
    texto: "Texto",
    numero: "Numero",
    peso: "Peso",
    volume: "Volume",
    contagem: "Contagem",
    hora: "Hora",
    data: "Data"
  }

  @doc "Ambiente padrão, com o catálogo de itens conhecidos."
  def env_padrao do
    %{
      catalogo: %{
        "carne" => :peso,
        "picanha" => :peso,
        "linguiça" => :peso,
        "linguica" => :peso,
        "frango" => :peso,
        "carvao" => :peso,
        "carvão" => :peso,
        "refrigerante" => :volume,
        "cerveja" => :volume,
        "suco" => :volume,
        "agua" => :volume,
        "água" => :volume,
        "gelo" => :contagem,
        "pao" => :contagem,
        "pão" => :contagem
      }
    }
  end

  @doc "Tipo de um nó de valor da AST."
  def tipo_de(%{no: :texto}), do: :texto
  def tipo_de(%{no: :numero}), do: :numero
  def tipo_de(%{no: :hora}), do: :hora
  def tipo_de(%{no: :data}), do: :data
  def tipo_de(%{no: :quantidade, unidade: u}) when u in ["kg", "g"], do: :peso
  def tipo_de(%{no: :quantidade, unidade: u}) when u in ["l", "ml"], do: :volume
  def tipo_de(%{no: :quantidade, unidade: u}) when u in ["pacote", "unidade"], do: :contagem

  @doc "Nome legível de um tipo."
  def nome(tipo), do: Map.fetch!(@nomes, tipo)

  @doc """
  Verifica a AST e devolve a lista de erros, ordenada por posição.
  Cada erro é `%{erro: mensagem, linha: l, coluna: c}`.
  """
  def check(ast, env \\ env_padrao())

  def check(%{no: :churrasco} = ast, env) do
    inicial = %{erros: [], vistos: MapSet.new(), pessoas: MapSet.new()}
    contexto = Enum.reduce(ast.declaracoes, inicial, &verificar(&1, &2, env))

    sem_pessoas =
      if MapSet.size(contexto.pessoas) == 0,
        do: [erro(ast.pos, "O churrasco precisa de pelo menos uma pessoa.")],
        else: []

    [esperar(ast.nome, [:texto], "o nome do churrasco") | contexto.erros]
    |> List.flatten()
    |> Kernel.++(sem_pessoas)
    |> Enum.sort_by(&{&1.linha, &1.coluna})
  end

  # ------------------------------------------------------------------
  # Uma cláusula por tipo de declaração (casamento de padrões)
  # ------------------------------------------------------------------

  defp verificar(%{no: :participante} = p, ctx, env) do
    nome_ok = esperar(p.nome, [:texto], "o nome do participante")
    itens = Enum.map(p.itens, &verificar_item(&1, env))

    {repetida, pessoas} =
      case p.nome do
        %{no: :texto, valor: nome} ->
          chave = String.downcase(nome)

          if MapSet.member?(ctx.pessoas, chave),
            do:
              {[erro(p.pos, "Participante \"#{nome}\" declarado mais de uma vez.")], ctx.pessoas},
            else: {[], MapSet.put(ctx.pessoas, chave)}

        _ ->
          {[], MapSet.put(ctx.pessoas, {:invalido, p.pos})}
      end

    %{ctx | erros: [nome_ok, itens, repetida | ctx.erros], pessoas: pessoas}
  end

  defp verificar(%{no: :local} = d, ctx, _env),
    do: unica(d, "local", ctx, esperar(d.valor, [:texto], "local"))

  defp verificar(%{no: :horario} = d, ctx, _env) do
    erros =
      case esperar(d.valor, [:hora], "horario") do
        [] -> hora_valida(d.valor)
        erro_tipo -> erro_tipo
      end

    unica(d, "horario", ctx, erros)
  end

  defp verificar(%{no: :data_evento} = d, ctx, _env) do
    erros =
      case esperar(d.valor, [:data], "data") do
        [] -> data_valida(d.valor)
        erro_tipo -> erro_tipo
      end

    unica(d, "data", ctx, erros)
  end

  defp verificar(%{no: :proibicao} = d, ctx, _env),
    do: %{ctx | erros: [esperar(d.valor, [:texto], "proibido") | ctx.erros]}

  # local, horario e data só podem aparecer uma vez
  defp unica(decl, palavra, ctx, erros) do
    if MapSet.member?(ctx.vistos, decl.no) do
      duplicada = erro(decl.pos, "A declaração '#{palavra}' aparece mais de uma vez.")
      %{ctx | erros: [erros, duplicada | ctx.erros]}
    else
      %{ctx | erros: [erros | ctx.erros], vistos: MapSet.put(ctx.vistos, decl.no)}
    end
  end

  defp verificar_item(item, env) do
    [
      esperar(item.nome, [:texto], "o nome do item"),
      verificar_quantidade(item, env),
      verificar_preco(item.preco)
    ]
  end

  defp verificar_quantidade(%{quantidade: q} = item, env) do
    case esperar(q, [:peso, :volume, :contagem], "a quantidade") do
      [] -> [quantidade_positiva(q), catalogo(item, env)]
      erro_tipo -> erro_tipo
    end
  end

  defp verificar_preco(nil), do: []

  defp verificar_preco(preco) do
    case {esperar(preco, [:numero], "o preço (por)"), preco} do
      {[], %{valor: v}} when v < 0 -> [erro(preco.pos, "O preço não pode ser negativo.")]
      {resultado, _} -> resultado
    end
  end

  # ------------------------------------------------------------------
  # Regras pequenas e reaproveitáveis
  # ------------------------------------------------------------------

  # Compara o tipo de um valor com os tipos aceitos naquela posição.
  defp esperar(valor, aceitos, contexto) do
    tipo = tipo_de(valor)

    if tipo in aceitos do
      []
    else
      esperado = aceitos |> Enum.map(&nome/1) |> Enum.join(" ou ")
      dica = if tipo == :numero and :peso in aceitos, do: " Faltou a unidade?", else: ""

      [
        erro(
          valor.pos,
          "Esperado tipo #{esperado} para #{contexto}, recebido tipo #{nome(tipo)}.#{dica}"
        )
      ]
    end
  end

  defp hora_valida(%{valor: {h, m}}) when h in 0..23 and m in 0..59, do: []
  defp hora_valida(v), do: [erro(v.pos, "Hora inválida: #{v.texto} (use 00:00 a 23:59).")]

  defp data_valida(%{valor: {d, m, a}} = v) do
    case Date.new(a, m, d) do
      {:ok, _} -> []
      _ -> [erro(v.pos, "Data inválida: #{v.texto}.")]
    end
  end

  defp quantidade_positiva(%{valor: n} = q) when n <= 0,
    do: [erro(q.pos, "A quantidade deve ser maior que zero.")]

  defp quantidade_positiva(_), do: []

  defp catalogo(%{nome: %{no: :texto, valor: nome}, quantidade: q}, env) do
    esperado = Map.get(env.catalogo, String.downcase(nome))
    recebido = tipo_de(q)

    if esperado && esperado != recebido,
      do: [
        erro(
          q.pos,
          "O item \"#{nome}\" deve ser medido em #{nome(esperado)}, recebido #{nome(recebido)}."
        )
      ],
      else: []
  end

  defp catalogo(_item, _env), do: []

  defp erro(pos, mensagem), do: %{erro: mensagem, linha: pos.linha, coluna: pos.coluna}
end
