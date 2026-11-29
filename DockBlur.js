var systemBackdropNamespace = "dogedock-system-backdrop"
var blurStateEvent = "harryxu.dogedock blur "

function systemLayerSetupCommand() {
  return `
    local function blurEnabled()
      return hl.get_config("decoration.blur.enabled") == true
    end
    local function publishBlur(value)
      hl.dispatch(hl.dsp.event("${blurStateEvent}" .. tostring(value)))
    end

    if not _G.harryxu_dogedock_system_blur_hooks then
      -- Hyprland draws higher orders first. QML animates the plate.
      hl.layer_rule({ match = { namespace = "^${systemBackdropNamespace}$" }, order = 1, no_anim = true })

      local lastBlur = blurEnabled()
      _G.harryxu_dogedock_system_blur_hooks = {
        hl.on("config.props_refreshed", function()
          local value = blurEnabled()
          if value == lastBlur then return end
          lastBlur = value
          publishBlur(value)
        end),
      }
    end

    -- A new Shell instance needs the value even when the hook already exists.
    publishBlur(blurEnabled())
  `
}
