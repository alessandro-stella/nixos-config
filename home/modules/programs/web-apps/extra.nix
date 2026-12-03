{ pkgs, makeWebApp, ... }:

let
  icons = {
    whatsapp = pkgs.fetchurl {
      url = "https://upload.wikimedia.org/wikipedia/commons/1/19/WhatsApp_logo-color-vertical.svg";
      sha256 = "0z07m0gbxm68m3y7y3z71fry1ypcki8ipgks8lwf61pb6lb0m0jz";
    };
  };
in
{
  xdg.desktopEntries = {
    WhatsApp = makeWebApp "WhatsApp Web" "https://web.whatsapp.com/" icons.whatsapp;
  };
}
