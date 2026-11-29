local namespace = "dogedock-backdrop"
local systemNamespace = "dogedock-system-backdrop"
local switcherNamespace = "harryxu-super-switcher-backdrop"
local enabled = "decoration.blur.enabled"
local original = {
  [enabled] = false,
  ["decoration.blur.size"] = 8,
  ["decoration.blur.passes"] = 1,
  ["decoration.blur.new_optimizations"] = false,
  ["decoration.blur.xray"] = true,
  ["decoration.blur.contrast"] = 0.8,
  ["decoration.blur.brightness"] = 1.0,
  ["decoration.blur.noise"] = 0.02,
  ["decoration.blur.vibrancy"] = 0.1,
  ["decoration.blur.vibrancy_darkness"] = 0.0,
}

local config, events, changes, rules, deferred, notices

local function reset(systemBlur, layers)
  config, events, changes, rules, deferred, notices = {}, {}, 0, 0, nil, {}
  for key, value in pairs(original) do config[key] = value end
  config[enabled] = systemBlur
  local env = setmetatable({
    hl = {
      layer_rule = function(rule)
        assert(rule.match.namespace == "^(" .. namespace .. "|" .. systemNamespace .. ")$" and rule.order > 0 and rule.no_anim)
        rules = rules + 1
      end,
      on = function(event, handler)
        assert(not events[event], "duplicate handler for " .. event)
        events[event] = handler
      end,
      get_layers = function(filter)
        assert(filter.namespace == namespace or filter.namespace == switcherNamespace)
        local matches = {}
        for _, layer in ipairs(layers) do
          if layer.namespace == filter.namespace then table.insert(matches, layer) end
        end
        return matches
      end,
      timer = function(handler, options)
        assert(not deferred and options.type == "oneshot" and options.timeout > 0)
        deferred = handler
      end,
      dsp = { event = function(message) return message end },
      dispatch = function(message) table.insert(notices, message) end,
      get_config = function(key) return config[key] end,
      config = function(values)
        changes = changes + 1
        for key, value in pairs(values) do
          assert(original[key] ~= nil, "untracked option " .. key)
          config[key] = value
        end
      end,
    },
  }, { __index = _G })
  env._G = env
  local setup = assert(loadfile(arg[1], "t", env))
  setup()
  setup()
  assert(rules == 1)
  assert(#notices == 2 and notices[2] == "harryxu.dogedock blur " .. tostring(config[enabled]),
    "each Shell startup should receive the compositor's blur state")
end

local function assertRestored()
  assert(changes == 2)
  for key, value in pairs(original) do
    assert(config[key] == value, "did not restore " .. key)
  end
end

local first = { namespace = namespace, address = "0x1", mapped = true }
local second = { namespace = namespace, address = "0x2", mapped = true }
local unmapped = { namespace = namespace, address = "0x3", mapped = false }
local other = { namespace = namespace .. "-other", address = "0x4", mapped = true }
local front = { namespace = "omarchy-dock", address = "0x5", mapped = true }
local switcher = { namespace = switcherNamespace, address = "0x6", mapped = true }
local switcherFront = { namespace = "harryxu-super-switcher", address = "0x7", mapped = true }
local system = { namespace = systemNamespace, address = "0x8", mapped = true }

reset(false, { system })
events["layer.opened"](system)
events["config.props_refreshed"]()
assert(not config[enabled] and changes == 0 and #notices == 2)
config[enabled] = true
events["config.props_refreshed"]()
assert(notices[3] == "harryxu.dogedock blur true")
events["layer.closed"](system)
assert(config[enabled] and changes == 0)
config[enabled] = false
events["config.props_refreshed"]()
assert(notices[4] == "harryxu.dogedock blur false")

-- Switching from explicit blur to Follow system releases the original settings.
reset(false, {})
events["layer.opened"](first)
events["layer.opened"](system)
events["layer.closed"](first)
assertRestored()

reset(false, {})
events["layer.opened"](other)
events["layer.opened"](front)
events["layer.opened"](switcherFront)
assert(not config[enabled] and changes == 0)
events["layer.opened"](first)
events["layer.opened"](first)
events["layer.opened"](second)
assert(changes == 1 and config[enabled])
assert(config["decoration.blur.size"] == 4 and config["decoration.blur.passes"] == 2)
assert(config["decoration.blur.brightness"] == 0.75 and config["decoration.blur.vibrancy"] == 0.35)
events["layer.closed"](first)
assert(changes == 1 and config[enabled])
events["layer.closed"](second)
assertRestored()

-- The switcher sees blur already enabled when it opens over the revealed Dock.
reset(false, {})
events["layer.opened"](first)
events["layer.opened"](switcher)
events["layer.closed"](first)
assert(config[enabled] and changes == 1, "hiding the Dock disabled the visible switcher's blur")
events["layer.closed"](switcher)
assertRestored()

-- If Super Switcher enabled blur first, it may restore settings after our handler.
reset(false, {})
events["layer.opened"](switcher)
assert(not config[enabled] and changes == 0)
config[enabled] = true
events["layer.opened"](first)
events["layer.closed"](switcher)
assert(changes == 0 and deferred)
config[enabled] = false
deferred()
assert(config[enabled] and changes == 1, "closing the switcher disabled the visible Dock's blur")
events["layer.closed"](first)
assertRestored()

reset(false, { first, switcher })
events["layer.closed"](first)
assert(config[enabled] and changes == 1, "setup missed a mapped switcher backdrop")
events["layer.closed"](switcher)
assertRestored()

-- Reload into the Glassy bar preset with both Dock surfaces still mapped.
reset(true, { first, second })
events["layer.closed"](first)
events["layer.closed"](second)
assert(config[enabled] and changes == 0)

-- Reload back into the opaque or clear bar preset. Discover existing layers
-- so they can own the override without having to be remapped by the Dock.
reset(false, { first, second, unmapped })
assert(config[enabled] and changes == 1)
events["layer.closed"](first)
assert(config[enabled] and changes == 1)
events["layer.closed"](second)
assertRestored()

print("PASS: compositor blur setup, reload, multi-screen restoration, and Super Switcher handoff")
