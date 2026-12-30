--!nonstrict
-- Painel de ferramentas rápidas de rede (botão direito no widget de rede).
-- Recursos: DNS (DHCP, Cloudflare, Google), VPN, QR Code do Wi-Fi e Speedtest.

local HELPER = "noctalia-network-tools"

local DNS_OPTIONS = {
  { id = "DHCP", label = "DHCP", tooltip = "Usar DNS automático do roteador (DHCP)" },
  { id = "Cloudflare", label = "Cloudflare", tooltip = "1.1.1.1 / 1.0.0.1" },
  { id = "Google", label = "Google", tooltip = "8.8.8.8 / 8.8.4.4" },
}

local status = {
  loading = true,
  connection = "",
  iface = "",
  connType = "none",
  ssid = "",
  dns = "DHCP",
  vpnAvailable = false,
  vpnName = "",
  vpnState = "none",
}

local dnsBusy = false
local vpnBusy = false

local qrVisible = false
local qrLoading = false
local qrPath = ""
local qrSsid = ""
local qrSecurity = ""
local qrPassword = ""
local qrError = ""

local speedState = "idle" -- "idle" | "down" | "up" | "done" | "error"
local speedRunId = 0
local speedDown = "--"
local speedUp = "--"
local speedProgress = 0.0
local speedError = ""

local function trim(s: string?): string
  if type(s) ~= "string" then
    return ""
  end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function parseKeyValues(stdout: string?): { [string]: string }
  local result: { [string]: string } = {}
  if type(stdout) ~= "string" then
    return result
  end
  for line in stdout:gmatch("[^\r\n]+") do
    local eq = line:find("=", 1, true)
    if eq then
      local key = line:sub(1, eq - 1)
      local value = line:sub(eq + 1)
      result[key] = value
    end
  end
  return result
end

local function splitTabs(line: string): { string }
  local parts: { string } = {}
  local start = 1
  while true do
    local idx = line:find("\t", start, true)
    if not idx then
      table.insert(parts, line:sub(start))
      break
    end
    table.insert(parts, line:sub(start, idx - 1))
    start = idx + 1
  end
  return parts
end

local render: () -> ()

local function clearQrState(removeFile: boolean)
  qrVisible = false
  qrLoading = false
  qrPath = ""
  qrSsid = ""
  qrSecurity = ""
  qrPassword = ""
  qrError = ""
  if removeFile then
    noctalia.runAsync({ HELPER, "qr-clear" }, function() end)
  end
end

local function stopSpeedtest(resetValues: boolean)
  local wasRunning = (speedState == "down" or speedState == "up")
  speedRunId += 1
  if wasRunning then
    noctalia.runAsync({ HELPER, "speedtest-stop" }, function() end)
  end
  if resetValues then
    speedState = "idle"
    speedDown = "--"
    speedUp = "--"
    speedProgress = 0.0
    speedError = ""
  elseif wasRunning then
    speedState = "idle"
    speedProgress = 0.0
  end
end

local function refreshStatus()
  status.loading = true
  render()
  noctalia.runAsync({ HELPER, "status" }, function(res)
    status.loading = false
    if res and res.exitCode == 0 then
      local kv = parseKeyValues(res.stdout)
      status.connection = kv.connection or ""
      status.iface = kv.iface or ""
      status.connType = kv.type or "none"
      status.ssid = kv.ssid or ""
      status.dns = if kv.dns and kv.dns ~= "" then kv.dns else "DHCP"
      status.vpnAvailable = (kv.vpn_available == "true")
      status.vpnName = kv.vpn_name or ""
      status.vpnState = kv.vpn_state or "none"
    end
    render()
  end)
end

local function setDns(provider: string)
  if dnsBusy or status.connection == "" or status.dns == provider then
    return
  end
  dnsBusy = true
  render()
  noctalia.runAsync({ HELPER, "dns-set", provider }, function(res)
    dnsBusy = false
    if res and res.exitCode == 0 then
      status.dns = provider
      noctalia.notify("DNS atualizado", "DNS alterado para " .. provider)
      refreshStatus()
    else
      local msg = trim(res and res.stderr or "")
      if msg == "" then
        msg = "Falha ao alterar o DNS para " .. provider
      end
      noctalia.notifyError("Erro no DNS", msg)
      render()
    end
  end)
end

local function setVpn(enable: boolean)
  if vpnBusy or not status.vpnAvailable then
    return
  end
  vpnBusy = true
  render()
  local action = if enable then "up" else "down"
  noctalia.runAsync({ HELPER, "vpn-toggle", action }, function(res)
    vpnBusy = false
    if res and res.exitCode == 0 then
      local nextState = trim(res.stdout)
      status.vpnState = if nextState == "connected" then "connected" else "disconnected"
      local label = if status.vpnName ~= "" then status.vpnName else "VPN"
      if status.vpnState == "connected" then
        noctalia.notify("VPN conectada", label .. " ativada")
      else
        noctalia.notify("VPN desconectada", label .. " desativada")
      end
    else
      local msg = trim(res and res.stderr or "")
      if msg == "" then
        msg = "Não foi possível alterar o estado da VPN"
      end
      noctalia.notifyError("Erro na VPN", msg)
    end
    render()
  end)
end

local function toggleQr()
  if qrVisible then
    clearQrState(true)
    render()
    return
  end
  if qrLoading then
    return
  end
  qrVisible = true
  qrLoading = true
  qrError = ""
  qrPath = ""
  render()

  noctalia.runAsync({ HELPER, "wifi-qr" }, function(res)
    qrLoading = false
    if not qrVisible then
      noctalia.runAsync({ HELPER, "qr-clear" }, function() end)
      return
    end
    if res and res.exitCode == 0 then
      local kv = parseKeyValues(res.stdout)
      qrPath = kv.path or ""
      qrSsid = kv.ssid or status.ssid
      qrSecurity = kv.security or ""
      qrPassword = kv.password or ""
      if qrPath == "" then
        qrError = "Não foi possível gerar a imagem do QR Code"
      end
    else
      local msg = trim(res and res.stderr or "")
      qrError = if msg ~= "" then msg else "Não foi possível gerar o QR Code da rede Wi-Fi"
    end
    render()
  end)
end

local function startSpeedtest()
  if speedState == "down" or speedState == "up" then
    stopSpeedtest(false)
    render()
    return
  end

  speedRunId += 1
  local myRun = speedRunId
  speedState = "down"
  speedDown = "0.0"
  speedUp = "--"
  speedProgress = 0.02
  speedError = ""
  render()

  local started = noctalia.runStream(HELPER .. " speedtest-run", function(line)
    if myRun ~= speedRunId then
      return
    end
    local parts = splitTabs(trim(line))
    local kind = parts[1]
    if kind == "phase" then
      if parts[2] == "down" then
        speedState = "down"
      elseif parts[2] == "up" then
        speedState = "up"
        if speedUp == "--" then
          speedUp = "0.0"
        end
      end
      render()
    elseif kind == "down" then
      speedState = "down"
      speedDown = parts[2] or speedDown
      speedProgress = tonumber(parts[3]) or speedProgress
      render()
    elseif kind == "up" then
      speedState = "up"
      speedUp = parts[2] or speedUp
      speedProgress = tonumber(parts[3]) or speedProgress
      render()
    elseif kind == "done" then
      speedState = "done"
      speedDown = parts[2] or speedDown
      speedUp = parts[3] or speedUp
      speedProgress = 1.0
      render()
    elseif kind == "error" then
      speedState = "error"
      speedError = parts[2] or "Erro ao executar o teste de velocidade"
      speedProgress = 0.0
      render()
    end
  end)

  if not started then
    speedState = "error"
    speedError = "Não foi possível iniciar o teste de velocidade"
    speedProgress = 0.0
    render()
  end
end

local function openNetworkSettings()
  panel.close()
  noctalia.runAsync({ "noctalia", "msg", "panel-open", "control-center", "network" }, function() end)
end

local function buildHeader()
  local headerGlyph = "wifi-off"
  local subtitle = "Sem conexão ativa"
  if status.loading and status.connection == "" then
    headerGlyph = "wifi"
    subtitle = "Carregando estado da rede..."
  elseif status.connType == "wifi" then
    headerGlyph = "wifi"
    local name = if status.ssid ~= "" then status.ssid else status.connection
    subtitle = if status.iface ~= "" then (name .. " (" .. status.iface .. ")") else name
  elseif status.connType == "ethernet" then
    headerGlyph = "network"
    subtitle = if status.iface ~= "" then (status.connection .. " (" .. status.iface .. ")") else status.connection
  end

  return ui.row({ gap = 10, align = "center", justify = "space_between" }, {
    ui.row({ gap = 10, align = "center", flexGrow = 1 }, {
      ui.box({
        fill = "surface_container_high",
        radius = 10,
        padding = 8,
        align = "center",
        justify = "center",
      }, {
        ui.glyph({ name = headerGlyph, size = 18, color = "primary" }),
      }),
      ui.column({ gap = 2, flexGrow = 1 }, {
        ui.label({ text = "Rede", fontSize = 15, fontWeight = "bold" }),
        ui.label({ text = subtitle, fontSize = 12, color = "on_surface_variant" }),
      }),
    }),
    ui.row({ gap = 4, align = "center" }, {
      ui.button({
        key = "btn_refresh",
        glyph = "refresh",
        variant = "ghost",
        controlSize = "sm",
        tooltip = "Atualizar status",
        enabled = not status.loading,
        onClick = function()
          refreshStatus()
        end,
      }),
      ui.button({
        key = "btn_cc_network",
        glyph = "settings",
        variant = "ghost",
        controlSize = "sm",
        tooltip = "Abrir configurações de rede",
        onClick = function()
          openNetworkSettings()
        end,
      }),
    }),
  })
end

local function buildDnsSection()
  local hasConn = (status.connection ~= "")
  local dnsButtons = {}

  for _, opt in DNS_OPTIONS do
    local isActive = (status.dns == opt.id)
    table.insert(dnsButtons, ui.button({
      key = "dns_" .. opt.id,
      text = opt.label,
      tooltip = opt.tooltip,
      variant = if isActive then "primary" else "outline",
      controlSize = "sm",
      flexGrow = 1,
      selected = isActive,
      enabled = hasConn and not dnsBusy,
      onClick = function()
        setDns(opt.id)
      end,
    }))
  end

  local dnsStatusText = if dnsBusy
    then "Aplicando..."
    elseif not hasConn then "Indisponível"
    else status.dns

  return ui.column({ gap = 8, align = "stretch" }, {
    ui.row({ align = "center", justify = "space_between" }, {
      ui.row({ gap = 6, align = "center" }, {
        ui.glyph({ name = "world", size = 16, color = "primary" }),
        ui.label({ text = "DNS", fontSize = 13, fontWeight = "medium" }),
      }),
      ui.label({ text = dnsStatusText, fontSize = 12, color = "on_surface_variant" }),
    }),
    ui.row({ gap = 6, align = "stretch" }, dnsButtons),
  })
end

local function buildVpnSection()
  local connected = (status.vpnState == "connected")
  local subtitle = "Nenhuma VPN configurada"
  if vpnBusy then
    subtitle = if connected then "Desconectando..." else "Conectando..."
  elseif status.vpnAvailable then
    local name = if status.vpnName ~= "" then status.vpnName else "VPN"
    subtitle = name .. " · " .. (if connected then "Conectada" else "Desconectada")
  end

  return ui.row({ gap = 10, align = "center", justify = "space_between" }, {
    ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
      ui.glyph({
        name = "shield-lock",
        size = 17,
        color = if connected then "primary" else "on_surface_variant",
      }),
      ui.column({ gap = 2, flexGrow = 1 }, {
        ui.label({ text = "VPN", fontSize = 13, fontWeight = "medium" }),
        ui.label({ text = subtitle, fontSize = 12, color = "on_surface_variant" }),
      }),
    }),
    ui.toggle({
      key = "vpn_toggle",
      checked = connected,
      enabled = status.vpnAvailable and not vpnBusy,
      onChange = function(val)
        setVpn(val == "true")
      end,
    }),
  })
end

local function buildQrSection()
  local isWifi = (status.connType == "wifi")
  local subtitle = if isWifi
    then (if status.ssid ~= "" then status.ssid else status.connection)
    else "Disponível apenas no Wi-Fi"

  local children: { any } = {
    ui.row({ gap = 10, align = "center", justify = "space_between" }, {
      ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
        ui.glyph({ name = "qrcode", size = 17, color = "primary" }),
        ui.column({ gap = 2, flexGrow = 1 }, {
          ui.label({ text = "QR Code Wi-Fi", fontSize = 13, fontWeight = "medium" }),
          ui.label({ text = subtitle, fontSize = 12, color = "on_surface_variant" }),
        }),
      }),
      ui.button({
        key = "btn_qr_toggle",
        text = if qrVisible then "Ocultar" else "Mostrar",
        variant = if qrVisible then "secondary" else "outline",
        controlSize = "sm",
        enabled = isWifi and not qrLoading,
        onClick = function()
          toggleQr()
        end,
      }),
    }),
  }

  if qrVisible then
    local cardChildren: { any } = {}
    if qrLoading then
      table.insert(cardChildren, ui.label({
        text = "Gerando QR Code...",
        fontSize = 12,
        color = "on_surface_variant",
      }))
    elseif qrError ~= "" then
      table.insert(cardChildren, ui.label({
        text = qrError,
        fontSize = 12,
        color = "error",
      }))
    elseif qrPath ~= "" then
      table.insert(cardChildren, ui.image({
        key = "qr_img_" .. qrPath,
        path = qrPath,
        width = 188,
        height = 188,
        radius = 8,
        fit = "contain",
      }))
      local metaText = qrSsid
      if qrSecurity ~= "" and qrSecurity ~= "nopass" then
        metaText = metaText .. " (" .. qrSecurity .. ")"
      elseif qrSecurity == "nopass" then
        metaText = metaText .. " (Aberta)"
      end
      table.insert(cardChildren, ui.label({
        text = metaText,
        fontSize = 12,
        fontWeight = "medium",
      }))
      if qrPassword ~= "" then
        table.insert(cardChildren, ui.button({
          key = "btn_copy_wifi_pw",
          text = "Copiar senha",
          glyph = "copy",
          variant = "secondary",
          controlSize = "sm",
          onClick = function()
            noctalia.copyToClipboard(qrPassword)
            noctalia.notify("Wi-Fi", "Senha de " .. qrSsid .. " copiada")
          end,
        }))
      end
    end

    table.insert(children, ui.column({
      fill = "surface_container_high",
      radius = 12,
      padding = 12,
      gap = 8,
      align = "center",
    }, cardChildren))
  end

  return ui.column({ gap = 8, align = "stretch" }, children)
end

local function buildSpeedtestSection()
  local isRunning = (speedState == "down" or speedState == "up")
  local subtitle = "Cloudflare · Pronto"
  if speedState == "down" then
    subtitle = "Medindo download..."
  elseif speedState == "up" then
    subtitle = "Medindo upload..."
  elseif speedState == "done" then
    subtitle = "Teste concluído"
  elseif speedState == "error" then
    subtitle = if speedError ~= "" then speedError else "Erro no teste"
  end

  local children: { any } = {
    ui.row({ gap = 10, align = "center", justify = "space_between" }, {
      ui.row({ gap = 8, align = "center", flexGrow = 1 }, {
        ui.glyph({ name = "gauge", size = 17, color = "primary" }),
        ui.column({ gap = 2, flexGrow = 1 }, {
          ui.label({ text = "Teste de velocidade", fontSize = 13, fontWeight = "medium" }),
          ui.label({
            text = subtitle,
            fontSize = 12,
            color = if speedState == "error" then "error" else "on_surface_variant",
          }),
        }),
      }),
      ui.button({
        key = "btn_speedtest",
        text = if isRunning then "Parar" else "Iniciar",
        glyph = if isRunning then "player-stop" else "player-play",
        variant = if isRunning then "destructive" else "primary",
        controlSize = "sm",
        enabled = (status.connection ~= "") or isRunning,
        onClick = function()
          startSpeedtest()
        end,
      }),
    }),
    ui.row({ gap = 8, align = "stretch" }, {
      ui.column({
        fill = "surface_container_high",
        radius = 10,
        padding = 10,
        gap = 4,
        flexGrow = 1,
      }, {
        ui.row({ gap = 4, align = "center" }, {
          ui.glyph({
            name = "arrow-down",
            size = 14,
            color = if speedState == "down" then "primary" else "on_surface_variant",
          }),
          ui.label({ text = "Download", fontSize = 11, color = "on_surface_variant" }),
        }),
        ui.label({
          text = speedDown .. " Mbps",
          fontSize = 16,
          fontWeight = "bold",
        }),
      }),
      ui.column({
        fill = "surface_container_high",
        radius = 10,
        padding = 10,
        gap = 4,
        flexGrow = 1,
      }, {
        ui.row({ gap = 4, align = "center" }, {
          ui.glyph({
            name = "arrow-up",
            size = 14,
            color = if speedState == "up" then "primary" else "on_surface_variant",
          }),
          ui.label({ text = "Upload", fontSize = 11, color = "on_surface_variant" }),
        }),
        ui.label({
          text = speedUp .. " Mbps",
          fontSize = 16,
          fontWeight = "bold",
        }),
      }),
    }),
  }

  if isRunning or speedState == "done" then
    table.insert(children, ui.progress({
      progress = speedProgress,
      height = 6,
      radius = 3,
    }))
  end

  return ui.column({ gap = 8, align = "stretch" }, children)
end

render = function()
  panel.render(ui.column({
    gap = 12,
    padding = 14,
    align = "stretch",
  }, {
    buildHeader(),
    ui.separator({}),
    buildDnsSection(),
    ui.separator({}),
    buildVpnSection(),
    ui.separator({}),
    buildQrSection(),
    ui.separator({}),
    buildSpeedtestSection(),
  }))
end

function onOpen(_context)
  qrVisible = false
  qrLoading = false
  qrError = ""
  qrPath = ""
  qrPassword = ""
  if speedState ~= "done" then
    speedState = "idle"
    speedProgress = 0.0
    speedError = ""
  end
  render()
  refreshStatus()
end

function onClose()
  stopSpeedtest(false)
  clearQrState(true)
end
