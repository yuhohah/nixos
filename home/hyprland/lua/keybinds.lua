-- ============================================================================
-- Atalhos de Teclado e Mouse
-- ============================================================================

local host = {}
local ok, loaded = pcall(require, "host")
if ok and type(loaded) == "table" then
  host = loaded
end

local is_noctalia = host.desktop_shell == "noctalia"

local mod = "SUPER"
local terminal = "alacritty"
local fileManagerCmd = is_noctalia and "luciole" or "nautilus --new-window"
local browser = "chromium"
local editor = "code"
local menu = is_noctalia and "noctalia msg panel-toggle launcher" or "vicinae open"
local lockCmd = is_noctalia and "noctalia msg session lock" or "loginctl lock-session"
local wallpaperCmd = is_noctalia and "noctalia msg panel-toggle wallpaper" or "wallpaper"
local barToggleCmd = is_noctalia and "noctalia msg bar-toggle" or "quickshell-toggle"

-- Binds Básicas
hl.bind(mod .. " + RETURN", hl.dsp.exec_cmd(terminal))
hl.bind(mod .. " + Q", hl.dsp.window.close())
hl.bind(mod .. " + SPACE", hl.dsp.exec_cmd(menu))
hl.bind(mod .. " + T", hl.dsp.window.float({ action = "toggle" }))
hl.bind("PRINT", hl.dsp.exec_cmd("screenshot smart"))
hl.bind(mod .. " + HOME", hl.dsp.exec_cmd(wallpaperCmd))
hl.bind(mod .. " + R", hl.dsp.exec_cmd("hyprctl reload"))
hl.bind(mod .. " + L", hl.dsp.exec_cmd(lockCmd))
hl.bind(mod .. " + ALT + Q", hl.dsp.exec_cmd(barToggleCmd))

if is_noctalia then
  hl.bind(mod .. " + N", hl.dsp.exec_cmd("noctalia msg panel-toggle control-center"))
  hl.bind(mod .. " + comma", hl.dsp.exec_cmd("noctalia msg settings-toggle"))
end

-- Controles de Notebook (Áudio / Brilho)
if is_noctalia then
  hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("noctalia msg volume-up"), { locked = true, repeating = true })
  hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("noctalia msg volume-down"), { locked = true, repeating = true })
  hl.bind("XF86AudioMute", hl.dsp.exec_cmd("noctalia msg volume-mute"), { locked = true, repeating = true })
  hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("noctalia msg mic-mute"), { locked = true, repeating = true })
  hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("noctalia msg brightness-up"), { locked = true, repeating = true })
  hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("noctalia msg brightness-down"), { locked = true, repeating = true })
else
  hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true })
  hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true })
  hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true, repeating = true })
  hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, repeating = true })
  hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd("brightnessctl s +10%"), { locked = true, repeating = true })
  hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl s 10%-"), { locked = true, repeating = true })
end
hl.bind("XF86KbdBrightnessUp", hl.dsp.exec_cmd("brightnessctl -d *::kbd_backlight set +10%"), { locked = true, repeating = true })
hl.bind("XF86KbdBrightnessDown", hl.dsp.exec_cmd("brightnessctl -d *::kbd_backlight set 10%-"), { locked = true, repeating = true })
hl.bind("XF86ScreenSaver", hl.dsp.exec_cmd(lockCmd), { locked = true })

-- Eventos de Mouse
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true } )
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Binds de Janela e Foco
hl.bind(mod .. " + P", hl.dsp.window.pseudo())
hl.bind(mod .. " + F", hl.dsp.window.fullscreen({ state = "fullscreen" }))
hl.bind(mod .. " + ALT + F", hl.dsp.window.fullscreen({ state = "maximized" }))

hl.bind(mod .. " + LEFT", hl.dsp.focus({ direction = "l" }))
hl.bind(mod .. " + RIGHT", hl.dsp.focus({ direction = "r" }))
hl.bind(mod .. " + UP", hl.dsp.focus({ direction = "u" }))
hl.bind(mod .. " + DOWN", hl.dsp.focus({ direction = "d" }))

-- Switch Workspaces (1 a 10)
for i = 1, 10 do
  local key = (i == 10) and 0 or i
  hl.bind(mod .. " + " .. key, hl.dsp.focus({ workspace = tostring(i) }))
  hl.bind(mod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = tostring(i) }))
end

-- Navegação de Workspaces e Troca de Foco
hl.bind(mod .. " + TAB", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + SHIFT + LEFT", hl.dsp.window.swap({ direction = "l" }))
hl.bind(mod .. " + SHIFT + RIGHT", hl.dsp.window.swap({ direction = "r" }))
hl.bind(mod .. " + SHIFT + UP", hl.dsp.window.swap({ direction = "u" }))
hl.bind(mod .. " + SHIFT + DOWN", hl.dsp.window.swap({ direction = "d" }))

if is_noctalia then
  hl.bind("ALT + TAB", hl.dsp.exec_cmd("noctalia msg window-switcher hold"))
  hl.bind("ALT + SHIFT + TAB", hl.dsp.exec_cmd("noctalia msg window-switcher hold reverse"))
else
  hl.bind("ALT + TAB", hl.dsp.exec_cmd("hyprctl dispatch cyclenext"))
end
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Lançadores de Aplicativos
hl.bind(mod .. " + E", hl.dsp.exec_cmd(fileManagerCmd))
hl.bind(mod .. " + B", hl.dsp.exec_cmd(browser))
hl.bind(mod .. " + SHIFT + B", hl.dsp.exec_cmd(browser .. " --incognito"))
hl.bind(mod .. " + A", hl.dsp.exec_cmd("antigravity-ide"))
hl.bind(mod .. " + C", hl.dsp.exec_cmd(editor))
hl.bind(mod .. " + code:34", hl.dsp.exec_cmd(terminal .. " -e btop"))
hl.bind(mod .. " + SHIFT + O", hl.dsp.exec_cmd("obsidian --disable-gpu"))
hl.bind(mod .. " + SHIFT + M", hl.dsp.exec_cmd("spotify"))
hl.bind(mod .. " + V", hl.dsp.exec_cmd("vesktop"))
hl.bind(mod .. " + S", hl.dsp.exec_cmd("steam"))

-- Evento de fechar tampa do notebook
hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd(lockCmd), { locked = true })
