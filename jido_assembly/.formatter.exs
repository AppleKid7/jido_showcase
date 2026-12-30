[
  import_deps: [:phoenix, :hologram],
  # Lynx macros used in laws/. Lynx only exists under MIX_TARGET=laws, so its
  # formatter settings cannot be imported with import_deps.
  locals_without_parens: [law: 2, laws: 2, server_law: 2, cutoff_impls: 2],
  plugins: [Phoenix.LiveView.HTMLFormatter],
  inputs: ["*.{heex,ex,exs,holo}", "{app,config,lib,laws,test}/**/*.{heex,ex,exs,holo}"]
]
