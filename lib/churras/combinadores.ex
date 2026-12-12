defmodule Churras.Combinadores do
  @moduledoc """
  Biblioteca de parser combinators da ChurrasScript.

  Um parser é uma função pura que recebe o estado da entrada e devolve:

    * `{:ok, valor, novo_estado, falha}` em caso de sucesso;
    * `{:erro, falha}` em caso de falha.

  O estado é um mapa imutável `%{resto, offset, linha, coluna}`.
  A `falha` guarda a posição mais distante em que algum parser falhou e o que
  era esperado ali. Ela viaja junto com os sucessos para que, no fim, a
  mensagem de erro aponte para o ponto real do problema (e não para o início
  da regra que desistiu).

  Correspondência com a EBNF:

      "texto"   -> p_string("texto") / p_keyword("texto")
      a b       -> p_seq([a, b])
      a | b     -> p_or([a, b])
      a*        -> p_many(a)
      a+        -> p_many1(a)
      a?        -> p_optional(a)
      %ignore WS -> p_spaces() aplicado depois de cada token (token/1)
  """

  # ------------------------------------------------------------------
  # Estado e falhas
  # ------------------------------------------------------------------

  @doc "Estado inicial para um texto de entrada."
  def estado_inicial(texto), do: %{resto: texto, offset: 0, linha: 1, coluna: 1}

  @doc "Executa um parser sobre um texto."
  def rodar(parser, texto), do: parser.(estado_inicial(texto))

  @doc "Cria uma falha na posição do estado, com o que era esperado."
  def falha(estado, esperado) do
    %{
      offset: estado.offset,
      linha: estado.linha,
      coluna: estado.coluna,
      esperado: List.wrap(esperado)
    }
  end

  @doc """
  Junta duas falhas: vence a mais distante; empatadas, os esperados se somam.
  """
  def juntar(nil, f), do: f
  def juntar(f, nil), do: f
  def juntar(%{offset: a} = f1, %{offset: b}) when a > b, do: f1
  def juntar(%{offset: a}, %{offset: b} = f2) when a < b, do: f2
  def juntar(f1, f2), do: %{f1 | esperado: Enum.uniq(f1.esperado ++ f2.esperado)}

  @doc "Devolve um novo estado após consumir `consumido` do início da entrada."
  def avancar(estado, consumido) do
    tamanho = byte_size(consumido)
    resto = binary_part(estado.resto, tamanho, byte_size(estado.resto) - tamanho)

    {linha, coluna} =
      case String.split(consumido, "\n") do
        [unica] -> {estado.linha, estado.coluna + String.length(unica)}
        partes -> {estado.linha + length(partes) - 1, String.length(List.last(partes)) + 1}
      end

    %{estado | resto: resto, offset: estado.offset + tamanho, linha: linha, coluna: coluna}
  end

  # ------------------------------------------------------------------
  # Parsers primitivos
  # ------------------------------------------------------------------

  @doc "Sucesso sem consumir nada, devolvendo `valor`."
  def p_return(valor), do: fn estado -> {:ok, valor, estado, nil} end

  @doc "Reconhece exatamente o caractere `c`."
  def p_char(c) do
    fn estado ->
      case String.next_codepoint(estado.resto) do
        {^c, _} -> {:ok, c, avancar(estado, c), nil}
        _ -> {:erro, falha(estado, "'#{c}'")}
      end
    end
  end

  @doc "Reconhece exatamente a string `s`."
  def p_string(s) do
    fn estado ->
      if String.starts_with?(estado.resto, s) do
        {:ok, s, avancar(estado, s), nil}
      else
        {:erro, falha(estado, "'#{s}'")}
      end
    end
  end

  @doc """
  Reconhece um padrão de expressão regular ancorado no início da entrada.
  `nome` descreve o token nas mensagens de erro.
  """
  def p_regex(padrao, nome) do
    regex = Regex.compile!("\\A(?:" <> padrao <> ")", "u")

    fn estado ->
      case Regex.run(regex, estado.resto, capture: :first) do
        [casou] when casou != "" -> {:ok, casou, avancar(estado, casou), nil}
        _ -> {:erro, falha(estado, nome)}
      end
    end
  end

  @doc "Espaços em branco e comentários (`# ...` até o fim da linha). Nunca falha."
  def p_spaces do
    regex = ~r/\A(?:\s|#[^\n]*)*/u

    fn estado ->
      [casou] = Regex.run(regex, estado.resto, capture: :first)
      {:ok, casou, avancar(estado, casou), nil}
    end
  end

  @doc "Só tem sucesso no fim da entrada."
  def p_fim do
    fn
      %{resto: ""} = estado -> {:ok, :fim, estado, nil}
      estado -> {:erro, falha(estado, "fim do arquivo")}
    end
  end

  # ------------------------------------------------------------------
  # Combinadores
  # ------------------------------------------------------------------

  @doc "Sequência (`a b c`): aplica os parsers em ordem e devolve a lista de valores."
  def p_seq(parsers) when is_list(parsers) do
    fn estado ->
      parsers
      |> Enum.reduce_while({:ok, [], estado, nil}, fn p, {:ok, valores, est, f} ->
        case p.(est) do
          {:ok, v, novo, f2} -> {:cont, {:ok, [v | valores], novo, juntar(f, f2)}}
          {:erro, f2} -> {:halt, {:erro, juntar(f, f2)}}
        end
      end)
      |> case do
        {:ok, valores, est, f} -> {:ok, Enum.reverse(valores), est, f}
        erro -> erro
      end
    end
  end

  @doc """
  Escolha ordenada (`a | b`): a primeira alternativa que casar vence.
  Diferente do Earley do Lark, a ordem das alternativas importa.
  """
  def p_or(parsers) when is_list(parsers) do
    fn estado ->
      Enum.reduce_while(parsers, {:erro, nil}, fn p, {:erro, f} ->
        case p.(estado) do
          {:ok, v, novo, f2} -> {:halt, {:ok, v, novo, juntar(f, f2)}}
          {:erro, f2} -> {:cont, {:erro, juntar(f, f2)}}
        end
      end)
    end
  end

  @doc "Repetição zero ou mais vezes (`a*`). Recursiva, sem laço imperativo."
  def p_many(p), do: fn estado -> repetir(p, estado, [], nil) end

  defp repetir(p, %{offset: antes} = estado, valores, f) do
    case p.(estado) do
      {:ok, v, %{offset: depois} = novo, f2} when depois > antes ->
        repetir(p, novo, [v | valores], juntar(f, f2))

      # sucesso sem consumir nada: parar evita recursão infinita
      {:ok, _v, _novo, f2} ->
        {:ok, Enum.reverse(valores), estado, juntar(f, f2)}

      {:erro, f2} ->
        {:ok, Enum.reverse(valores), estado, juntar(f, f2)}
    end
  end

  @doc "Repetição uma ou mais vezes (`a+`)."
  def p_many1(p) do
    p_seq([p, p_many(p)]) |> p_map(fn [primeiro, demais] -> [primeiro | demais] end)
  end

  @doc "Opcional (`a?`): devolve `nil` quando `p` não casa."
  def p_optional(p), do: p_or([p, p_return(nil)])

  @doc "Transforma o valor produzido por `p` com a função `f`."
  def p_map(p, f) do
    fn estado ->
      case p.(estado) do
        {:ok, v, novo, falha} -> {:ok, f.(v), novo, falha}
        erro -> erro
      end
    end
  end

  @doc """
  Como `p_map/2`, mas a função também recebe a posição (linha e coluna) onde
  `p` começou. Usado para anotar os nós da AST.
  """
  def p_no(p, f) do
    fn estado ->
      pos = %{linha: estado.linha, coluna: estado.coluna}

      case p.(estado) do
        {:ok, v, novo, falha} -> {:ok, f.(v, pos), novo, falha}
        erro -> erro
      end
    end
  end

  @doc """
  Troca a descrição do que era esperado quando `p` falha logo no início,
  deixando a mensagem de erro mais legível.
  """
  def p_label(p, nome) do
    fn %{offset: inicio} = estado ->
      case p.(estado) do
        {:erro, %{offset: ^inicio}} -> {:erro, falha(estado, nome)}
        outro -> outro
      end
    end
  end

  @doc "`p (sep p)*` — um ou mais `p` separados por `sep`, devolvendo só os `p`."
  def p_sep_by1(p, sep) do
    p_seq([p, p_many(p_seq([sep, p]) |> p_map(fn [_sep, v] -> v end))])
    |> p_map(fn [primeiro, demais] -> [primeiro | demais] end)
  end

  # ------------------------------------------------------------------
  # Tokens (equivalem ao %ignore WS do Lark)
  # ------------------------------------------------------------------

  @doc "Transforma `p` em token: consome os espaços que vierem depois dele."
  def token(p), do: p_seq([p, p_spaces()]) |> p_map(fn [v, _] -> v end)

  @doc "Palavra reservada, que não pode ser prefixo de outra palavra."
  def p_keyword(palavra), do: token(p_regex(palavra <> "\\b", "'#{palavra}'"))

  @doc "Símbolo de pontuação (`{`, `}`, `,`)."
  def p_simbolo(s), do: token(p_string(s))
end
