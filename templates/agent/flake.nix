{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      python = pkgs.python313;
    in {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [ python pkgs.uv pkgs.nodejs pkgs.pnpm ];
        env = {
          UV_PYTHON = "${python}/bin/python3";
          UV_PYTHON_DOWNLOADS = "never";
          LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
          OPENAI_BASE_URL = "https://evren-llmapi.ssyz.org.tr/v1";
        };
        shellHook = ''
          [ -r ~/.config/evren/api-key ] && export OPENAI_API_KEY=$(cat ~/.config/evren/api-key) EVREN_API_KEY=$(cat ~/.config/evren/api-key)
          [ -f pyproject.toml ] && uv sync --quiet
          [ -d .venv ] && . .venv/bin/activate
        '';
      };
    };
}
