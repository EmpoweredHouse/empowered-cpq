[
  import_deps: [:oban, :ecto, :ecto_sql, :phoenix, :eh_os_contract],
  subdirectories: ["priv/*/migrations"],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: ["*.{heex,ex,exs}", "{config,dev,lib,test}/**/*.{heex,ex,exs}", "priv/*/seeds.exs"]
]
