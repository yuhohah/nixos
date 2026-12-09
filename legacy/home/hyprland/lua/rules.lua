-- ============================================================================
-- Regras de Janela e Camada (Rules)
-- ============================================================================

hl.config({
  xwayland = {
    force_zero_scaling = true,
  },
})

-- Correção de foco e dimensionamento para o Steam
hl.window_rule({
  name = "steam-fix",
  match = { class = "^(steam)$", title = "^()$" },
  stay_focused = true,
  min_size = "1 1",
})

-- Screensaver em tela cheia em todos os monitores (sem inibir idle)
hl.window_rule({
  name = "screensaver-fullscreen",
  match = { class = "^(screensaver)$" },
  fullscreen = true,
  no_anim = true,
  idle_inhibit = "none",
})

local host = {}
local ok, loaded = pcall(require, "host")
if ok and type(loaded) == "table" then
  host = loaded
end

local is_noctalia = host.desktop_shell == "noctalia"

if is_noctalia then
  -- Noctalia anima suas próprias camadas; desativa animações duplicadas do Hyprland
  hl.layer_rule({
    name = "noctalia-no-anim",
    match = {
      namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$",
    },
    no_anim = true,
  })

  -- Blur nas superfícies do Noctalia
  hl.layer_rule({
    name = "noctalia-blur",
    match = {
      namespace = "^noctalia-(bar-.+|notification|dock|panel|attached-panel|osd|window-switcher)$",
    },
    ignore_alpha = 0.5,
    blur = true,
    blur_popups = true,
  })

  -- Janela de configurações do Noctalia flutuante
  hl.window_rule({
    name = "noctalia-settings",
    match = { class = "^(dev\\.noctalia\\.Noctalia)$" },
    float = true,
    size = "monitor_w*0.5625 monitor_h*0.85",
  })
else
  -- Efeito blur e opacidade para o Quickshell Desktop Shell
  hl.layer_rule({
    name = "quickshell-blur",
    match = { namespace = "quickshell.*" },
    blur = true,
    ignore_alpha = 0,
  })
end