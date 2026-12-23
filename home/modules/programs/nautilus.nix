{ pkgs, ... }:

let
  nautilusPatched = pkgs.nautilus.overrideAttrs (old: {
    postPatch = (old.postPatch or "") + ''
      substituteInPlace src/nautilus-grid-cell.c --replace-fail \
        "if (nautilus_file_is_hidden_file (file))" \
        "gtk_widget_remove_css_class (self->icon, \"folder-icon\");
        if (nautilus_file_is_directory (file))
            gtk_widget_add_css_class (self->icon, \"folder-icon\");
        if (nautilus_file_is_hidden_file (file))"
    '';
  });
in
{
  home.packages = [ nautilusPatched ];

  dconf.settings = {
    "org/freedesktop/tracker/miner/files" = {
      ignored-directories = [
        "node_modules"
        ".venv"
        "target"
        "build"
        "dist"
        ".git"
      ];
    };
  };
}
