defmodule Churras.MixProject do
  use Mix.Project

  def project do
    [
      app: :churras,
      version: "0.1.0",
      elixir: "~> 1.14",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    # sem dependências: nada de gerador de parser, só combinadores
    []
  end
end
