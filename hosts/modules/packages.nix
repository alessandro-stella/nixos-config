{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    neovim
    foot
    git
    wget
    curl
    gnumake
    gcc
    clang
    unzip
    glib
    libnotify
    bc
    psmisc
    fzf
    ntfs3g
    python3
    uv
    networkmanagerapplet
    gsettings-desktop-schemas
    cargo
    rustc
  ];

  programs.nix-ld = {
    enable = true;
    libraries = with pkgs; [
      stdenv.cc.cc.lib
      zlib
    ];
  };

  programs.java = {
    enable = true;
    package = pkgs.jdk25;
  };

  programs.localsend = {
    enable = true;
    openFirewall = true;
  };

  programs.gdk-pixbuf.modulePackages = with pkgs; [ librsvg ];
}
