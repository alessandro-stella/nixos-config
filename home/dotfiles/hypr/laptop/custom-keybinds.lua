-- F1: Mute audio output (speakers)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))

-- F2 and F3: Volume down and up
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"))
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+"))

-- F4: Mute microphone input
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))

-- F5 and F6: Brightness down and up

hl.bind(
	"XF86MonBrightnessDown",
	hl.dsp.exec_cmd("brightnessctl s 5%- && hyprctl dispatch \"hl.dsp.global('quickshell:showBrightness')\"")
)

hl.bind(
	"XF86MonBrightnessUp",
	hl.dsp.exec_cmd("brightnessctl s 5%+ && hyprctl dispatch \"hl.dsp.global('quickshell:showBrightness')\"")
)

-- F8: Toggle Wi-Fi
hl.bind("XF86WLAN", hl.dsp.exec_cmd("rfkill toggle wlan"))

-- Open apps
hl.bind(
	mainMod .. " + O",
	hl.dsp.exec_cmd("brave-origin --password-store=basic --app=https://outlook.cloud.microsoft/mail/")
)
hl.bind(mainMod .. " + T", hl.dsp.exec_cmd("brave-origin --password-store=basic --app=https://teams.microsoft.com/v2/"))
