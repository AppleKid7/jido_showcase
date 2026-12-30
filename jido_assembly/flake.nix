{
  description = "Jido Assembly development shell";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      beam = pkgs.beam.packages.erlang_29;
    in
    {
      devShells.${system}.default = pkgs.mkShell {
        packages = [
          beam.erlang
          beam.elixir_1_20
          beam.rebar3
          pkgs.nodejs
          pkgs.git
          pkgs.gcc
          pkgs.gnumake
          pkgs.sqlite
          pkgs.inotify-tools
          # Lean toolchain manager for Lynx proofs; reads ./lean-toolchain.
          pkgs.elan
        ];

        shellHook = ''
          # Keep Mix and Hex state inside the project instead of $HOME.
          export MIX_HOME="$PWD/.nix-mix"
          export HEX_HOME="$PWD/.nix-hex"
          export PATH="$MIX_HOME/bin:$MIX_HOME/escripts:$HEX_HOME/bin:$PATH"
          export ERL_AFLAGS="-kernel shell_history enabled"
          export LANG=C.UTF-8
        '';
      };
    };
}
