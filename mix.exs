defmodule EhealthLogger.MixProject do
  use Mix.Project

  def project do
    [
      app: :ehealth_logger,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps()
    ]
  end

  defp aliases do
    [
      compile: "compile --warnings-as-errors",
      test: "test --warnings-as-errors"
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      {:jason, "~> 1.0"},
      {:absinthe, ">= 0.0.0", optional: true},
      {:ecto, ">= 0.0.0", optional: true},
      {:plug, ">= 0.0.0", optional: true}
    ]
  end
end
