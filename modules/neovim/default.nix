{ pkgs, ... }:

{
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;
    vimAlias = true;

    # The LazyVim config lives in its own repository at ~/.config/nvim-lazy and
    # is selected with NVIM_APPNAME=nvim-lazy, so the init.lua this module writes
    # to ~/.config/nvim never loads. That config uses no Python or Ruby plugins.
    withPython3 = false;
    withRuby = false;
  };

  home.packages = with pkgs; [
    # LSP servers and tools for Neovim
    lua-language-server
    nixd # Nix LSP (eval-based; enables nix-darwin/home-manager options completion)
    typescript-language-server
    vscode-langservers-extracted # HTML/CSS/JSON/ESLint

    # Treesitter dependencies
    tree-sitter

    # Formatters
    stylua
    nixfmt
    prettier

    # Linters
    selene # Lua linter (used by nvim-lazy harness: `just lint`)
  ];

  # Environment variable
  home.sessionVariables = {
    EDITOR = "nvim";
    VISUAL = "nvim";
  };
}
