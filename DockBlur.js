var backdropNamespace = "dogedock-backdrop"
var systemBackdropNamespace = "dogedock-system-backdrop"
var blurStateEvent = "harryxu.dogedock blur "

function layerSetupCommand() {
  return `
    local enabled = "decoration.blur.enabled"
    local function blurEnabled()
      return hl.get_config(enabled) == true
    end
    local function publishBlur(value)
      hl.dispatch(hl.dsp.event("${blurStateEvent}" .. tostring(value)))
    end

    if not _G.harryxu_dogedock_blur_hooks then
      local backdrop = "${backdropNamespace}"
      -- Hyprland draws higher orders first. QML animates the plate.
      hl.layer_rule({ match = { namespace = "^(${backdropNamespace}|${systemBackdropNamespace})$" },
        order = 1, no_anim = true })

      -- Track explicit Dock and Switcher backdrops for the temporary override.
      local dockLayers, switcherLayers = {}, {}
      local blurLayers = {
        [backdrop] = dockLayers,
        ["harryxu-super-switcher-backdrop"] = switcherLayers,
      }
      local previousBlur
      -- Omarchy's Glassy rendering parameters, scoped to the backdrops' lifetimes.
      local glass = {
        [enabled] = true,
        ["decoration.blur.size"] = 4,
        ["decoration.blur.passes"] = 2,
        ["decoration.blur.new_optimizations"] = true,
        ["decoration.blur.xray"] = false,
        ["decoration.blur.contrast"] = 1.0,
        ["decoration.blur.brightness"] = 0.75,
        ["decoration.blur.noise"] = 0.01,
        ["decoration.blur.vibrancy"] = 0.35,
        ["decoration.blur.vibrancy_darkness"] = 0.35,
      }

      local function enableDockBlur()
        if not next(dockLayers) or previousBlur or hl.get_config(enabled) ~= false then return end

        previousBlur = {}
        for option in pairs(glass) do previousBlur[option] = hl.get_config(option) end
        hl.config(glass)
      end

      local function opened(layer)
        local mapped = blurLayers[layer.namespace]
        if not mapped then return end
        mapped[layer.address] = true
        if mapped == dockLayers then enableDockBlur() end
      end

      local function closed(layer)
        local mapped = blurLayers[layer.namespace]
        if not mapped then return end
        mapped[layer.address] = nil

        -- Super Switcher can be using the settings that the Dock enabled.
        if next(switcherLayers) then return end
        if previousBlur and not next(dockLayers) then
          hl.config(previousBlur)
          previousBlur = nil
        elseif not previousBlur and mapped == switcherLayers and next(dockLayers) then
          -- Let Super Switcher restore its own settings before checking the gate.
          hl.timer(enableDockBlur, { timeout = 1, type = "oneshot" })
        end
      end

      -- A config reload resets Lua but leaves the Wayland surfaces mapped.
      for namespace in pairs(blurLayers) do
        for _, layer in ipairs(hl.get_layers({ namespace = namespace })) do
          if layer.mapped then opened(layer) end
        end
      end

      local lastBlur = blurEnabled()
      local function blurChanged()
        local value = blurEnabled()
        if value == lastBlur then return end
        lastBlur = value
        publishBlur(value)
      end

      -- The compositor closes these layers even if the Shell exits unexpectedly.
      _G.harryxu_dogedock_blur_hooks = {
        hl.on("layer.opened", opened), hl.on("layer.closed", closed),
        hl.on("config.props_refreshed", blurChanged),
      }
    end

    -- A new Shell instance needs the value even when the hooks already exist.
    publishBlur(blurEnabled())
  `
}
