--[[
  Speaker Alerts — lists active programmable-speaker custom alerts.
  Factorio 2.0 Lua API only.
]]

local mod = {}

local GUI_ROOT = "speaker_alerts_root"
local GUI_FRAME = "speaker_alerts_frame"
local GUI_LIST = "speaker_alerts_list"
local GUI_COUNT = "speaker_alerts_count"
local GUI_PREFIX = "sa_"
local REFRESH_NTH_TICK = 30
local SHORTCUT_NAME = "speaker-alerts-toggle"
local INPUT_NAME = "speaker-alerts-toggle"

local function ensure_storage()
  storage.gui_open = storage.gui_open or {}
end

local function format_clock(tick)
  local total_seconds = math.floor(tick / 60)
  local seconds = total_seconds % 60
  local minutes = math.floor(total_seconds / 60) % 60
  local hours = math.floor(total_seconds / 3600)
  return string.format("%d:%02d:%02d", hours, minutes, seconds)
end

local function signal_sprite(signal)
  if not signal or not signal.name then
    return nil
  end
  local signal_type = signal.type or "item"
  if signal_type == "virtual" then
    return "virtual-signal/" .. signal.name
  end
  -- item, fluid, entity, recipe, etc. use "type/name"
  return signal_type .. "/" .. signal.name
end

local function surface_name(surface_index)
  local surface = game.surfaces[surface_index]
  if surface and surface.valid then
    return surface.name
  end
  return tostring(surface_index)
end

--- Collect speaker-only custom alerts for one player.
--- @param player LuaPlayer
--- @return table[] rows
function mod.collect_alerts(player)
  local rows = {}
  if not player or not player.valid then
    return rows
  end

  local by_surface = player.get_alerts({
    type = defines.alert_type.custom,
    prototype = "programmable-speaker",
  })

  for surface_index, by_type in pairs(by_surface) do
    for alert_type, alerts in pairs(by_type) do
      if alert_type == defines.alert_type.custom then
        for _, alert in pairs(alerts) do
          local target = alert.target
          local is_speaker = true
          if target and target.valid then
            is_speaker = (target.name == "programmable-speaker")
          elseif alert.prototype then
            is_speaker = (alert.prototype.name == "programmable-speaker")
          end

          if is_speaker then
            local position = alert.position
            if (not position) and target and target.valid then
              position = target.position
            end
            position = position or { x = 0, y = 0 }

            local message = alert.message
            if message == nil or message == "" then
              message = { "speaker-alerts.no-message" }
            end

            rows[#rows + 1] = {
              tick = alert.tick or 0,
              message = message,
              icon = alert.icon,
              position = position,
              surface_index = surface_index,
              surface_label = surface_name(surface_index),
              unit_number = (target and target.valid and target.unit_number) or nil,
            }
          end
        end
      end
    end
  end

  table.sort(rows, function(a, b)
    if a.tick ~= b.tick then
      return a.tick > b.tick
    end
    if a.surface_index ~= b.surface_index then
      return a.surface_index < b.surface_index
    end
    if a.position.x ~= b.position.x then
      return a.position.x < b.position.x
    end
    return a.position.y < b.position.y
  end)

  return rows
end

local function destroy_gui(player)
  local root = player.gui.screen[GUI_ROOT]
  if root and root.valid then
    if player.opened == root then
      player.opened = nil
    end
    root.destroy()
  end
  ensure_storage()
  storage.gui_open[player.index] = nil
  if player.is_shortcut_available(SHORTCUT_NAME) then
    player.set_shortcut_toggled(SHORTCUT_NAME, false)
  end
end

local function build_row(list, player, row, index)
  local row_flow = list.add({
    type = "flow",
    name = GUI_PREFIX .. "row_" .. index,
    direction = "horizontal",
  })
  row_flow.style.vertical_align = "center"
  row_flow.style.horizontal_spacing = 8

  local sprite = signal_sprite(row.icon)
  if sprite then
    local ok = pcall(function()
      row_flow.add({
        type = "sprite",
        name = GUI_PREFIX .. "icon_" .. index,
        sprite = sprite,
      }).style.size = 24
    end)
    if not ok then
      row_flow.add({
        type = "label",
        name = GUI_PREFIX .. "icon_fallback_" .. index,
        caption = " ",
      }).style.width = 24
    end
  else
    row_flow.add({
      type = "label",
      name = GUI_PREFIX .. "icon_spacer_" .. index,
      caption = " ",
    }).style.width = 24
  end

  local msg = row_flow.add({
    type = "label",
    name = GUI_PREFIX .. "msg_" .. index,
    caption = row.message,
  })
  msg.style.width = 280
  msg.style.single_line = false

  local surf = row_flow.add({
    type = "label",
    name = GUI_PREFIX .. "surf_" .. index,
    caption = row.surface_label,
  })
  surf.style.width = 100

  local pos_caption = string.format("[%d, %d]", math.floor(row.position.x), math.floor(row.position.y))
  local pos = row_flow.add({
    type = "label",
    name = GUI_PREFIX .. "pos_" .. index,
    caption = pos_caption,
  })
  pos.style.width = 90

  local time_label = row_flow.add({
    type = "label",
    name = GUI_PREFIX .. "time_" .. index,
    caption = format_clock(row.tick),
  })
  time_label.style.width = 70

  local age_seconds = math.max(0, math.floor((game.tick - row.tick) / 60))
  local age = row_flow.add({
    type = "label",
    name = GUI_PREFIX .. "age_" .. index,
    caption = { "speaker-alerts.age-format", tostring(age_seconds) },
  })
  age.style.width = 60

  local goto_btn = row_flow.add({
    type = "button",
    name = GUI_PREFIX .. "goto_" .. index,
    caption = { "speaker-alerts.goto-button" },
    style = "green_button",
    tags = {
      sa_action = "goto",
      surface_index = row.surface_index,
      x = row.position.x,
      y = row.position.y,
      unit_number = row.unit_number,
    },
  })
  goto_btn.style.minimal_width = 60
end

function mod.refresh_gui(player)
  if not player or not player.valid then
    return
  end
  local root = player.gui.screen[GUI_ROOT]
  if not root or not root.valid then
    return
  end
  local frame = root[GUI_FRAME]
  if not frame or not frame.valid then
    return
  end

  local list = frame[GUI_LIST]
  if not list or not list.valid then
    return
  end

  list.clear()

  local header = list.add({
    type = "flow",
    name = GUI_PREFIX .. "header",
    direction = "horizontal",
  })
  header.style.horizontal_spacing = 8

  local function header_label(name, caption, width)
    local label = header.add({
      type = "label",
      name = name,
      caption = caption,
      style = "bold_label",
    })
    label.style.width = width
  end

  header_label(GUI_PREFIX .. "h_icon", " ", 24)
  header_label(GUI_PREFIX .. "h_msg", { "speaker-alerts.column-message" }, 280)
  header_label(GUI_PREFIX .. "h_surf", { "speaker-alerts.column-surface" }, 100)
  header_label(GUI_PREFIX .. "h_pos", { "speaker-alerts.column-position" }, 90)
  header_label(GUI_PREFIX .. "h_time", { "speaker-alerts.column-time" }, 70)
  header_label(GUI_PREFIX .. "h_age", { "speaker-alerts.column-age" }, 60)
  header_label(GUI_PREFIX .. "h_goto", { "speaker-alerts.column-goto" }, 60)

  local rows = mod.collect_alerts(player)
  local count_label = frame[GUI_COUNT]
  if count_label and count_label.valid then
    count_label.caption = { "speaker-alerts.count", tostring(#rows) }
  end

  if #rows == 0 then
    list.add({
      type = "label",
      name = GUI_PREFIX .. "empty",
      caption = { "speaker-alerts.empty" },
    })
  else
    for i, row in ipairs(rows) do
      build_row(list, player, row, i)
    end
  end
end

function mod.open_gui(player)
  if not player or not player.valid then
    return
  end
  destroy_gui(player)

  local root = player.gui.screen.add({
    type = "frame",
    name = GUI_ROOT,
    direction = "vertical",
  })
  root.auto_center = true

  local title_flow = root.add({
    type = "flow",
    name = GUI_PREFIX .. "titlebar",
    direction = "horizontal",
  })
  title_flow.drag_target = root

  local title = title_flow.add({
    type = "label",
    name = GUI_PREFIX .. "title",
    caption = { "speaker-alerts.window-title" },
    style = "frame_title",
    ignored_by_interaction = true,
  })

  local drag = title_flow.add({
    type = "empty-widget",
    name = GUI_PREFIX .. "drag",
    style = "draggable_space_header",
    ignored_by_interaction = true,
  })
  drag.style.height = 24
  drag.style.horizontally_stretchable = true
  drag.style.right_margin = 4

  title_flow.add({
    type = "sprite-button",
    name = GUI_PREFIX .. "refresh",
    style = "frame_action_button",
    sprite = "utility/refresh",
    tooltip = { "speaker-alerts.refresh" },
    mouse_button_filter = { "left" },
    tags = { sa_action = "refresh" },
  })

  title_flow.add({
    type = "sprite-button",
    name = GUI_PREFIX .. "close",
    style = "frame_action_button",
    sprite = "utility/close",
    tooltip = { "speaker-alerts.close" },
    mouse_button_filter = { "left" },
    tags = { sa_action = "close" },
  })

  root.force_auto_center()

  local frame = root.add({
    type = "frame",
    name = GUI_FRAME,
    direction = "vertical",
    style = "inside_shallow_frame_with_padding",
  })

  frame.add({
    type = "label",
    name = GUI_COUNT,
    caption = { "speaker-alerts.count", "0" },
    style = "heading_2_label",
  })

  local list = frame.add({
    type = "scroll-pane",
    name = GUI_LIST,
    direction = "vertical",
  })
  list.style.maximal_height = 420
  list.style.minimal_width = 760

  frame.add({
    type = "label",
    name = GUI_PREFIX .. "hint",
    caption = { "speaker-alerts.hint" },
  })

  player.opened = root
  ensure_storage()
  storage.gui_open[player.index] = true
  if player.is_shortcut_available(SHORTCUT_NAME) then
    player.set_shortcut_toggled(SHORTCUT_NAME, true)
  end

  mod.refresh_gui(player)
end

function mod.toggle_gui(player)
  if not player or not player.valid then
    return
  end
  local root = player.gui.screen[GUI_ROOT]
  if root and root.valid then
    destroy_gui(player)
  else
    mod.open_gui(player)
  end
end

local function goto_alert(player, tags)
  if not tags then
    return
  end
  local surface = game.surfaces[tags.surface_index]
  if not surface or not surface.valid then
    return
  end

  local position = { x = tags.x, y = tags.y }

  -- Prefer centering on a still-valid speaker entity when possible.
  if tags.unit_number then
    for _, entity in pairs(surface.find_entities_filtered({
      name = "programmable-speaker",
      position = position,
      radius = 1,
    })) do
      if entity.valid and entity.unit_number == tags.unit_number then
        position = entity.position
        break
      end
    end
  end

  player.set_controller({
    type = defines.controllers.remote,
    position = position,
    surface = surface,
  })
end

local function on_gui_click(event)
  local element = event.element
  if not element or not element.valid then
    return
  end
  local tags = element.tags
  if not tags or not tags.sa_action then
    return
  end

  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  if tags.sa_action == "close" then
    destroy_gui(player)
  elseif tags.sa_action == "refresh" then
    mod.refresh_gui(player)
  elseif tags.sa_action == "goto" then
    goto_alert(player, tags)
  end
end

local function on_gui_closed(event)
  if event.gui_type ~= defines.gui_type.custom then
    return
  end
  local element = event.element
  if not element or not element.valid then
    return
  end
  if element.name ~= GUI_ROOT then
    return
  end
  local player = game.get_player(event.player_index)
  if player then
    destroy_gui(player)
  end
end

local function on_toggle(event)
  local player = game.get_player(event.player_index)
  if player then
    mod.toggle_gui(player)
  end
end

local function on_lua_shortcut(event)
  if event.prototype_name ~= SHORTCUT_NAME then
    return
  end
  on_toggle(event)
end

local function on_nth_tick(_event)
  ensure_storage()
  if not storage.gui_open then
    return
  end
  for player_index, open in pairs(storage.gui_open) do
    if open then
      local player = game.get_player(player_index)
      if player and player.valid then
        local root = player.gui.screen[GUI_ROOT]
        if root and root.valid then
          mod.refresh_gui(player)
        else
          storage.gui_open[player_index] = nil
        end
      end
    end
  end
end

local function on_player_removed(event)
  ensure_storage()
  storage.gui_open[event.player_index] = nil
end

script.on_init(function()
  ensure_storage()
end)

script.on_configuration_changed(function()
  ensure_storage()
end)

script.on_event(INPUT_NAME, on_toggle)
script.on_event(defines.events.on_lua_shortcut, on_lua_shortcut)
script.on_event(defines.events.on_gui_click, on_gui_click)
script.on_event(defines.events.on_gui_closed, on_gui_closed)
script.on_event(defines.events.on_player_removed, on_player_removed)
script.on_nth_tick(REFRESH_NTH_TICK, on_nth_tick)
