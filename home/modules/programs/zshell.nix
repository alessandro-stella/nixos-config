{ pkgs, hostType, ... }:

let
  customGum = import ./gum.nix { inherit pkgs; };

  compileCommand = ''
    compile() {
      if [ -z "$1" ]; then
        echo "Error: you must specify a source file to compile."
        return 1
      fi

      local src="$1"
      shift
      local extra_flags=("$@")
      local ext="''${src##*.}"
      local base=$(basename "$src" ".$ext")
      
      case "$ext" in
        c) gcc "$src" -o "$base" "''${extra_flags[@]}" ;;
        cpp|cc|cxx|c++) g++ "$src" -o "$base" "''${extra_flags[@]}" ;;
        m) gcc "$src" -o "$base" -lobjc "''${extra_flags[@]}" ;;
        mm) g++ "$src" -o "$base" -lobjc "''${extra_flags[@]}" ;;
        *) echo "Error: unsupported file extension '$ext'"; return 2 ;;
      esac
    }
  '';

  nixosSwitchCommand = ''
    nixos-apply() {
      if [ ! -f "flake.nix" ]; then
        gum log --structured --level warn "No flake.nix found in the current directory," path "$(pwd)"
        return 1
      fi

      if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        git add -A . >/dev/null 2>&1
      fi

      local flake_name="$NIXOS_DEVICE_TYPE"

      if [ -z "$flake_name" ]; then
        local available_configs
        available_configs=$(nix eval --impure --raw .#nixosConfigurations --apply 'configs: builtins.concatStringsSep "\n" (builtins.attrNames configs)' 2>/dev/null)

        if [ -n "$available_configs" ]; then
          flake_name=$(echo "$available_configs" | gum choose --header "Select NixOS configuration:")
        else
          flake_name=$(gum choose "desktop" "laptop" --header "Select NixOS configuration:")
        fi
      fi

      if [ -z "$flake_name" ]; then
        gum log --structured --level error "Specify flake name" example "nixos-apply desktop"
        return 1
      fi

      gum log --level info "Preparing rebuild..."

      if ! sudo -n true 2>/dev/null; then
        if ! sudo -v; then
          return 1
        fi
      fi

      local outfile
      outfile=$(mktemp)

      if gum spin --spinner dot --title "Building NixOS ($flake_name)..." -- \
        bash -c "set -o pipefail; sudo nixos-rebuild switch --flake '.#$flake_name' --impure 2>&1 | tee '$outfile'"; then

        read -t 0.1 -n 10000 key 2>/dev/null || true

        local hm total_packages
        hm=$(nix-store -q --references "/etc/profiles/per-user/$USER" 2>/dev/null | grep home-manager-path)
        total_packages=$(nix-store -q --references /run/current-system/sw $hm 2>/dev/null | xargs nix-store -q --deriver 2>/dev/null | sort -u | wc -l)

        mkdir -p ~/.local/share
        echo "$total_packages" > ~/.local/share/nix-installed-packages
        gum log --level info "Found $total_packages unique installed packages"

        echo ""
        gum log --level info "✓ Build completed successfully!"
        rm -f "$outfile"
        return 0
      else
        local exit_code=$?
        read -t 0.1 -n 10000 key 2>/dev/null || true

        echo ""
        gum log --structured --level error "Build failed," cmd "sudo nixos-rebuild switch --flake .#$flake_name --impure"

        echo ""
        local err_excerpt
        err_excerpt=$(awk '
          /^[[:space:]]*error:/ { capture=1; buf="" }
          capture { buf = buf $0 "\n" }
          END { printf "%s", buf }
        ' "$outfile")

        if [ -n "$err_excerpt" ]; then
          echo "Error:"
          echo "$err_excerpt" | gum format
          local logfile="/tmp/nixos-apply-last-error.log"
          cp "$outfile" "$logfile"
          echo ""
          gum log --level debug "Full log saved to: $logfile"
        else
          cat "$outfile" | gum format
        fi

        rm -f "$outfile"
        return "$exit_code"
      fi
    }
  '';

  nixosCleanCommand = ''
    nixos-clean() {
      sudo nix-env --profile /nix/var/nix/profiles/system --delete-generations +5 && sudo nix-collect-garbage -d
    }
  '';

  nixosTestCommand = ''
    nix-test() {
      local run_mode=0

      case "$1" in
        -r|--run)
          run_mode=1
          shift
          ;;
        -h|--help)
          printf '%s\n' \
            "Usage: nix-test [-r|--run] <pkg|flake> [more_pkgs... | -- app_args...]" \
            "" \
            "Examples:" \
            "  nix-test cowsay lolcat" \
            "  nix-test -r github:neondeex/atlas-filemanager" \
            "  nix-test -r github:NixOS/nixpkgs/nixos-unstable#atlas-file-manager" \
            "  nix-test -r cowsay -- 'Ciao!'"
          return 0
          ;;
      esac

      if [ $# -eq 0 ]; then
        gum log --structured --level error "No package specified," example "nix-test -r github:neondeex/atlas-filemanager"
        return 1
      fi

      if ! command -v nix >/dev/null 2>&1; then
        gum log --level error "The nix command is not available on this system"
        return 2
      fi

      _nix_test_resolve() {
        local t="$1"
        if [[ "$t" == *#* ]]; then
          if nix eval --raw "$t.name" >/dev/null 2>&1 || nix eval --raw "$t.pname" >/dev/null 2>&1; then
            printf '%s\n' "$t"
            return 0
          fi
        elif [[ "$t" == *[:/]* || "$t" == git+* ]]; then
          if nix flake metadata "$t" >/dev/null 2>&1; then
            printf '%s\n' "$t"
            return 0
          fi
        else
          if nix eval --raw "nixpkgs#$t.name" >/dev/null 2>&1; then
            printf '%s\n' "nixpkgs#$t"
            return 0
          fi
        fi
        return 1
      }

      if [ "$run_mode" -eq 1 ]; then
        local target="$1"
        shift
        [ "$1" = "--" ] && shift

        if [[ "$target" == -* ]]; then
          gum log --structured --level error "Unsupported option," option "$target"
          return 1
        fi

        local resolved
        if ! resolved=$(_nix_test_resolve "$target"); then
          gum log --structured --level error "Package or flake not found," target "$target"
          return 3
        fi

        gum log --structured --level info "Running temporary package," target "$resolved"

        NIXPKGS_ALLOW_UNFREE=1 NIXPKGS_ALLOW_INSECURE=1 nix run --impure "$resolved" -- "$@"
        local exit_code=$?

        if [ $exit_code -ne 0 ]; then
          gum log --structured --level error "Application exited with an error," code "$exit_code"
          return $exit_code
        fi

        gum log --level info "Application closed"
        return 0
      fi

      local -a packages invalid
      local target resolved

      for target in "$@"; do
        if [[ "$target" == -* ]]; then
          gum log --structured --level error "Unsupported option," option "$target"
          return 1
        fi

        if resolved=$(_nix_test_resolve "$target"); then
          packages+=("$resolved")
        else
          invalid+=("$target")
        fi
      done

      if [ ''${#invalid[@]} -gt 0 ]; then
        gum log --structured --level error "Packages or flakes not found," targets "''${invalid[*]}"
        return 3
      fi

      gum log --structured --level info "Starting temporary shell," packages "$*"

      NIXPKGS_ALLOW_UNFREE=1 NIXPKGS_ALLOW_INSECURE=1 nix shell --impure "''${packages[@]}"
      local exit_code=$?

      if [ $exit_code -ne 0 ]; then
        gum log --structured --level error "Temporary shell exited with an error," code "$exit_code"
        return $exit_code
      fi

      gum log --level info "Temporary shell closed, the packages are no longer available"
      return 0
    }
  '';
  md2pdfCommand = ''
    md2pdf() {
      local margin="2cm" fontsize="11pt" font="" out="" header="" footer="" toc=0 open=0
      local opt OPTIND=1

      _md2pdf_usage() {
        printf '%s\n' \
          "Usage: md2pdf [options] file.md" \
          "" \
          "Options:" \
          "  -m MARGIN    Page margin (default: 2cm)" \
          "  -s SIZE      Font size (default: 11pt)" \
          "  -f FONT      Main font (e.g. \"DejaVu Serif\")" \
          "  -H TEXT      Header text (top-right)" \
          "  -F TEXT      Footer text (bottom-left, use \"today\" for current date)" \
          "  -o FILE      Output PDF (default: <input>.pdf)" \
          "  -t           Add table of contents" \
          "  -O           Open the PDF after conversion" \
          "  -h           Show this help"
      }

      while getopts "m:s:f:H:F:o:tOh" opt; do
        case $opt in
          m) margin="$OPTARG" ;;
          s) fontsize="$OPTARG" ;;
          f) font="$OPTARG" ;;
          H) header="$OPTARG" ;;
          F) footer="$OPTARG" ;;
          o) out="$OPTARG" ;;
          t) toc=1 ;;
          O) open=1 ;;
          h) _md2pdf_usage; return 0 ;;
          *)
            _md2pdf_usage
            return 1
            ;;
        esac
      done
      shift $((OPTIND - 1))

      local src="$1"

      if [ -z "$src" ]; then
        gum log --structured --level error "No markdown file specified," example "md2pdf notes.md"
        return 1
      fi

      if [ ! -f "$src" ]; then
        gum log --structured --level error "File not found," path "$src"
        return 1
      fi

      [ -z "$out" ] && out="''${src%.*}.pdf"

      local args=(-V "geometry:margin=$margin" -V "fontsize=$fontsize")
      [ -n "$font" ] && args+=(-V "mainfont=$font")
      [ "$toc" -eq 1 ] && args+=(--toc)

      args+=(
        -V 'header-includes=\usepackage[table]{xcolor}'
        -V 'header-includes=\usepackage{longtable}'
        -V 'header-includes=\renewcommand{\arraystretch}{1.3}'
        -V 'header-includes=\let\oldlongtable\longtable\let\endoldlongtable\endlongtable\renewenvironment{longtable}{\rowcolors{2}{gray!10}{white}\oldlongtable}{\endoldlongtable}'
      )

      if [ -n "$header" ] || [ -n "$footer" ]; then
        [ "$footer" = "today" ] && footer='\today'
        [ "$header" = "today" ] && header='\today'

        args+=(
          -V 'header-includes=\usepackage{fancyhdr}'
          -V 'header-includes=\pagestyle{fancy}'
          -V 'header-includes=\fancyhf{}'
          -V "header-includes=\rhead{$header}"
          -V "header-includes=\lfoot{$footer}"
          -V 'header-includes=\rfoot{\thepage}'
        )

        if [ -z "$header" ]; then
          args+=(-V 'header-includes=\renewcommand{\headrulewidth}{0pt}')
        fi

        if [ -n "$footer" ]; then
          args+=(-V 'header-includes=\renewcommand{\footrulewidth}{0.4pt}')
        fi
      fi

      gum log --structured --level info "Converting," from "$src" to "$out"

      if pandoc "$src" -o "$out" --pdf-engine=xelatex "''${args[@]}"; then
        gum log --structured --level info "PDF created," path "$out"

        if [ "$open" -eq 1 ]; then
          if command -v xdg-open >/dev/null 2>&1; then
            ( xdg-open "$out" >/dev/null 2>&1 & )
          elif command -v open >/dev/null 2>&1; then
            open "$out"
          else
            gum log --structured --level warn "No PDF opener found," path "$out"
          fi
        fi
      else
        gum log --structured --level error "Conversion failed," file "$src"
        return 1
      fi
    }
  '';
in
{
  home.packages = [
    customGum
  ];

  programs.zsh = {
    enable = true;

    shellAliases = {
      ls = "ls --color=auto";
      grep = "grep --color=auto";
      n = "nvim";
    };

    initContent = ''
      PROMPT_EOL_MARK=

      export NIXOS_DEVICE_TYPE="${hostType}"
      export PATH="$HOME/.local/bin:$HOME/.npm-global/bin:$PATH"
      export EDITOR="nvim"

      # Python compatibility
      export NIX_LD_LIBRARY_PATH="''${NIX_LD_LIBRARY_PATH:-/run/current-system/sw/share/nix-ld/lib}"
      export LD_LIBRARY_PATH="''${LD_LIBRARY_PATH:+''${LD_LIBRARY_PATH}:}/run/current-system/sw/share/nix-ld/lib"
      typeset -U NIX_LD_LIBRARY_PATH LD_LIBRARY_PATH

      # Binding for Ctrl + Arrow keys
      bindkey '^[[1;5D' backward-word
      bindkey '^[[1;5C' forward-word

      ${compileCommand}
      ${nixosSwitchCommand}
      ${nixosCleanCommand}
      ${nixosTestCommand}
      ${md2pdfCommand}

      # Oh My Posh
      eval "$(oh-my-posh --init --shell zsh --config ~/.config/oh-my-posh/theme.omp.json)"

      # Fastfetch
      if command -v fastfetch >/dev/null; then
        fastfetch -c ~/.config/fastfetch/config.jsonc
      fi
    '';
  };
}
