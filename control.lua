--[[
  Speaker Alerts — dense permanent list of programmable speakers with
  show_alert, circuit stock readout, and compact Go button.
  Factorio 2.1 Lua API.
]]

local mod = {}

local GUI_ROOT = "speaker_alerts_root"
local GUI_FRAME = "speaker_alerts_frame"
local GUI_LIST = "speaker_alerts_list"
local GUI_COUNT = "speaker_alerts_count"
local GUI_PREFIX = "sa_"
local REFRESH_NTH_TICK = 45
local SHORTCUT_NAME = "speaker-alerts-toggle"
local INPUT_NAME = "speaker-alerts-toggle"
local ROW_HEIGHT = 28
local ICON_SIZE = 20
local MSG_WIDTH = 250
local GUI_LAYOUT_VERSION = 3

local function ensure_storage()
  storage.gui_open = storage.gui_open or {}
  --- Map unit_number -> LuaEntity. Must store the entity itself:
  --- programmable-speaker has no "get-by-unit-number" prototype flag, so
  --- game.get_entity_by_unit_number always returns nil for them.
  storage.speakers = storage.speakers or {}
  storage.gui_fingerprint = storage.gui_fingerprint or {}
  storage.gui_row_count = storage.gui_row_count or {}
  storage.gui_layout_version = storage.gui_layout_version or {}
  storage.scan_tick = storage.scan_tick or 0
end

local function format_clock(tick)
  local total_seconds = math.floor(tick / 60)
  local seconds = total_seconds % 60
  local minutes = math.floor(total_seconds / 60) % 60
  local hours = math.floor(total_seconds / 3600)
  return string.format("%d:%02d:%02d", hours, minutes, seconds)
end

local function format_number(n)
  if n == nil then
    return "?"
  end
  n = math.floor(n + 0.0)
  local sign = ""
  if n < 0 then
    sign = "-"
    n = -n
  end
  local s = tostring(n)
  -- Keep compact for huge Pyanodon stocks (no thousands separators).
  return sign .. s
end

local function signal_sprite(signal)
  if not signal or not signal.name then
    return nil
  end
  local signal_type = signal.type or "item"
  if signal_type == "virtual" then
    return "virtual-signal/" .. signal.name
  end
  return signal_type .. "/" .. signal.name
end

local function signal_localised_name(signal)
  if not signal or not signal.name then
    return { "speaker-alerts.unknown-signal" }
  end
  local signal_type = signal.type or "item"
  local name = signal.name
  local ok, proto = pcall(function()
    if signal_type == "item" or signal_type == nil then
      return prototypes.item[name]
    elseif signal_type == "fluid" then
      return prototypes.fluid[name]
    elseif signal_type == "virtual" then
      return prototypes.virtual_signal[name]
    elseif signal_type == "entity" then
      return prototypes.entity[name]
    elseif signal_type == "recipe" then
      return prototypes.recipe[name]
    elseif signal_type == "space-location" then
      return prototypes.space_location and prototypes.space_location[name]
    end
    return nil
  end)
  if ok and proto and proto.localised_name then
    return proto.localised_name
  end
  return name
end

local function surface_name(surface_index)
  local surface = game.surfaces[surface_index]
  if surface and surface.valid then
    return surface.name
  end
  return tostring(surface_index)
end

local function is_programmable_speaker(entity)
  return entity and entity.valid and entity.type == "programmable-speaker"
end

local function alert_params_of(entity)
  if not is_programmable_speaker(entity) then
    return nil
  end
  local ok, params = pcall(function()
    return entity.alert_parameters
  end)
  if not ok or params == nil then
    return nil
  end
  return params
end

--- Factorio GUI captions need a plain string or LocalisedString table.
--- Copy alert_message out of alert_parameters as a displayable value.
local function display_alert_message(params, active_entry)
  local raw = params and params.alert_message
  if type(raw) == "string" then
    -- Trim; keep content even if only whitespace was unlikely.
    if raw ~= "" then
      return raw
    end
  elseif type(raw) == "number" or type(raw) == "boolean" then
    return tostring(raw)
  elseif type(raw) == "table" then
    -- Already a LocalisedString-like table from some API paths.
    return raw
  end

  if active_entry and active_entry.message ~= nil and active_entry.message ~= "" then
    local m = active_entry.message
    if type(m) == "string" or type(m) == "table" or type(m) == "number" then
      return m
    end
  end

  return { "speaker-alerts.no-message" }
end

local function register_speaker(entity)
  if not is_programmable_speaker(entity) then
    return
  end
  ensure_storage()
  storage.speakers[entity.unit_number] = entity
end

local function unregister_entity(entity)
  if not entity or not entity.unit_number then
    return
  end
  ensure_storage()
  storage.speakers[entity.unit_number] = nil
end

local function scan_surface_speakers(surface)
  if not surface or not surface.valid then
    return
  end
  local found = surface.find_entities_filtered({ type = "programmable-speaker" })
  if not found or #found == 0 then
    found = surface.find_entities_filtered({ name = "programmable-speaker" })
  end
  for _, entity in pairs(found) do
    register_speaker(entity)
  end
end

local function scan_all_speakers()
  ensure_storage()
  storage.speakers = {}
  for _, surface in pairs(game.surfaces) do
    scan_surface_speakers(surface)
  end
  storage.scan_tick = game.tick
end

local function resolve_speaker(unit_number, hint_entity)
  if hint_entity and hint_entity.valid and is_programmable_speaker(hint_entity) then
    return hint_entity
  end
  ensure_storage()
  local entity = storage.speakers[unit_number]
  if entity and entity.valid then
    return entity
  end
  return nil
end

--- Sum first_signal across red+green (what the speaker effectively sees).
local function read_wire_signal(behavior, signal)
  if not behavior or not behavior.valid or not signal or not signal.name then
    return nil
  end
  local total = 0
  local any = false
  local connectors = {
    defines.wire_connector_id.circuit_red,
    defines.wire_connector_id.circuit_green,
  }
  for _, connector in ipairs(connectors) do
    local ok, network = pcall(function()
      return behavior.get_circuit_network(connector)
    end)
    if ok and network and network.valid then
      local ok2, value = pcall(function()
        return network.get_signal(signal)
      end)
      if ok2 then
        total = total + (value or 0)
        any = true
      end
    end
  end
  if not any then
    return nil
  end
  return total
end

--- Build stock caption + numeric fingerprint from circuit condition.
--- @return LocalisedString|string, string, boolean|nil fulfilled
local function stock_info_from_entity(entity)
  local ok, behavior = pcall(function()
    return entity.get_control_behavior()
  end)
  if not ok or not behavior or not behavior.valid then
    return { "speaker-alerts.stock-na" }, "na", nil
  end

  local ok_c, condition = pcall(function()
    return behavior.circuit_condition
  end)
  if not ok_c or not condition then
    return { "speaker-alerts.stock-na" }, "na", nil
  end

  local fulfilled = condition.fulfilled
  local first = condition.first_signal
  if not first or not first.name then
    return { "speaker-alerts.stock-na" }, "na", fulfilled
  end

  local current = read_wire_signal(behavior, first)
  local first_name = signal_localised_name(first)

  if condition.second_signal and condition.second_signal.name then
    local second = condition.second_signal
    local second_val = read_wire_signal(behavior, second)
    local second_name = signal_localised_name(second)
    local caption = {
      "speaker-alerts.stock-compare",
      first_name,
      format_number(current),
      condition.comparator or "<",
      second_name,
      format_number(second_val),
    }
    local fp = string.format(
      "c:%s:%s:%s:%s:%s",
      first.name,
      tostring(current),
      condition.comparator or "<",
      second.name,
      tostring(second_val)
    )
    return caption, fp, fulfilled
  end

  local threshold = condition.constant
  if threshold == nil then
    threshold = 0
  end

  if current == nil then
    local caption = {
      "speaker-alerts.stock-threshold-only",
      format_number(threshold),
      first_name,
    }
    return caption, string.format("t:%s:%s:?", first.name, tostring(threshold)), fulfilled
  end

  if threshold ~= 0 then
    local pct = math.floor((current / threshold) * 100 + 0.5)
    local caption = {
      "speaker-alerts.stock-pct",
      format_number(threshold),
      first_name,
      tostring(pct),
    }
    local fp = string.format("p:%s:%s:%s", first.name, tostring(threshold), tostring(current))
    return caption, fp, fulfilled
  end

  local caption = {
    "speaker-alerts.stock-current",
    first_name,
    format_number(current),
  }
  return caption, string.format("v:%s:%s", first.name, tostring(current)), fulfilled
end

local function collect_active_alerts(player)
  local by_unit = {}
  local orphans = {}

  if not player or not player.valid then
    return by_unit, orphans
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
            is_speaker = (target.type == "programmable-speaker")
          elseif alert.prototype then
            is_speaker = (alert.prototype.name == "programmable-speaker"
              or (alert.prototype.type == "programmable-speaker"))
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

            local entry = {
              tick = alert.tick or 0,
              message = message,
              icon = alert.icon,
              position = position,
              surface_index = surface_index,
              surface_label = surface_name(surface_index),
              unit_number = (target and target.valid and target.unit_number) or nil,
              entity = (target and target.valid) and target or nil,
              active = true,
            }

            if entry.unit_number then
              by_unit[entry.unit_number] = entry
            else
              orphans[#orphans + 1] = entry
            end
          end
        end
      end
    end
  end

  return by_unit, orphans
end

local function row_tooltip(row)
  local stock = row.stock_caption or { "speaker-alerts.stock-na" }
  local surface = row.surface_label or "?"
  local pos = string.format("%d, %d", math.floor(row.position.x), math.floor(row.position.y))
  if row.active and row.tick and row.tick > 0 then
    local age_seconds = math.max(0, math.floor((game.tick - row.tick) / 60))
    return {
      "speaker-alerts.row-tooltip-active",
      stock,
      surface,
      pos,
      format_clock(row.tick),
      tostring(age_seconds),
    }
  end
  return {
    "speaker-alerts.row-tooltip",
    stock,
    surface,
    pos,
  }
end

local function build_row_data(entity, unit_number, active_entry)
  local params = alert_params_of(entity)
  local show_alert = params ~= nil and params.show_alert == true
  -- Always keep currently firing alerts visible even if params read is flaky.
  if not show_alert and not active_entry then
    return nil
  end

  local message = display_alert_message(params, active_entry)
  local message_key = (type(message) == "string") and message or ("#" .. tostring(unit_number))

  local icon = params and params.icon_signal_id or nil
  if (not icon or not icon.name) and active_entry then
    icon = active_entry.icon
  end

  local stock_caption, stock_fp, fulfilled = stock_info_from_entity(entity)
  local active = (active_entry ~= nil) or (fulfilled == true)

  return {
    tick = active_entry and active_entry.tick or 0,
    message = message,
    message_key = message_key,
    icon = icon,
    position = entity.position,
    surface_index = entity.surface.index,
    surface_label = surface_name(entity.surface.index),
    unit_number = unit_number,
    active = active,
    stock_caption = stock_caption,
    stock_fp = stock_fp,
  }
end

function mod.collect_alerts(player)
  local rows = {}
  if not player or not player.valid then
    return rows
  end

  ensure_storage()
  -- Always rebuild registry from surfaces while the GUI is used.
  -- Avoids stale refs and never mutates storage.speakers during pairs().
  scan_all_speakers()

  local active_by_unit, active_orphans = collect_active_alerts(player)
  local seen = {}

  -- Snapshot keys first — never nil entries while iterating pairs().
  local unit_numbers = {}
  for unit_number, _ in pairs(storage.speakers) do
    unit_numbers[#unit_numbers + 1] = unit_number
  end

  for i = 1, #unit_numbers do
    local unit_number = unit_numbers[i]
    local entity = storage.speakers[unit_number]
    if not entity or not entity.valid then
      storage.speakers[unit_number] = nil
    else
      local ok, row = pcall(build_row_data, entity, unit_number, active_by_unit[unit_number])
      if ok and row then
        seen[unit_number] = true
        rows[#rows + 1] = row
      elseif not ok then
        local params = alert_params_of(entity)
        if (params and params.show_alert == true) or active_by_unit[unit_number] then
          seen[unit_number] = true
          rows[#rows + 1] = {
            tick = 0,
            message = display_alert_message(params, active_by_unit[unit_number]),
            message_key = "#" .. tostring(unit_number),
            icon = params and params.icon_signal_id or nil,
            position = entity.position,
            surface_index = entity.surface.index,
            surface_label = surface_name(entity.surface.index),
            unit_number = unit_number,
            active = active_by_unit[unit_number] ~= nil,
            stock_caption = { "speaker-alerts.stock-na" },
            stock_fp = "err",
          }
        end
      end
    end
  end

  for unit_number, entry in pairs(active_by_unit) do
    if not seen[unit_number] then
      local entity = resolve_speaker(unit_number, entry.entity)
      if entity and entity.valid then
        register_speaker(entity)
        local ok, row = pcall(build_row_data, entity, unit_number, entry)
        if ok and row then
          seen[unit_number] = true
          rows[#rows + 1] = row
        else
          entry.message = display_alert_message(nil, entry)
          entry.message_key = (type(entry.message) == "string") and entry.message or ("#" .. tostring(unit_number))
          entry.stock_caption = { "speaker-alerts.stock-na" }
          entry.stock_fp = "na"
          rows[#rows + 1] = entry
        end
      else
        entry.message = display_alert_message(nil, entry)
        entry.message_key = (type(entry.message) == "string") and entry.message or ("#" .. tostring(unit_number))
        entry.stock_caption = { "speaker-alerts.stock-na" }
        entry.stock_fp = "na"
        rows[#rows + 1] = entry
      end
    end
  end

  for _, entry in ipairs(active_orphans) do
    entry.message = display_alert_message(nil, entry)
    entry.message_key = (type(entry.message) == "string") and entry.message or "?"
    entry.stock_caption = { "speaker-alerts.stock-na" }
    entry.stock_fp = "na"
    rows[#rows + 1] = entry
  end

  table.sort(rows, function(a, b)
    if a.active ~= b.active then
      return a.active
    end
    if a.active and b.active and a.tick ~= b.tick then
      return a.tick > b.tick
    end
    local am = a.message_key or ""
    local bm = b.message_key or ""
    if am ~= bm then
      return am < bm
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
    -- Never use player.opened for this window (pin-able). Only clear if we
    -- somehow became the opened GUI.
    pcall(function()
      if player.opened == root then
        player.opened = nil
      end
    end)
    root.destroy()
  end
  ensure_storage()
  storage.gui_open[player.index] = nil
  storage.gui_fingerprint[player.index] = nil
  storage.gui_row_count[player.index] = nil
  storage.gui_layout_version[player.index] = nil
  if player.is_shortcut_available(SHORTCUT_NAME) then
    player.set_shortcut_toggled(SHORTCUT_NAME, false)
  end
end

local function set_icon_sprite(icon_el, signal)
  local sprite = signal_sprite(signal) or "entity/programmable-speaker"
  local ok = pcall(function()
    icon_el.sprite = sprite
  end)
  if not ok then
    pcall(function()
      icon_el.sprite = "entity/programmable-speaker"
    end)
  end
end

local function create_row(list, index)
  local row_flow = list.add({
    type = "flow",
    name = GUI_PREFIX .. "row_" .. index,
    direction = "horizontal",
  })
  row_flow.style.vertical_align = "center"
  row_flow.style.horizontal_spacing = 6
  row_flow.style.minimal_height = ROW_HEIGHT

  local dot = row_flow.add({
    type = "label",
    name = "dot",
    caption = "●",
  })
  dot.style.width = 14
  dot.style.font = "default-bold"

  local icon = row_flow.add({
    type = "sprite",
    name = "icon",
    sprite = "entity/programmable-speaker",
  })
  icon.style.size = ICON_SIZE

  -- Plain string caption; fixed width so the label is not squashed to 0px.
  local msg = row_flow.add({
    type = "label",
    name = "msg",
    caption = " ",
  })
  msg.style.width = MSG_WIDTH
  msg.style.single_line = false
  msg.style.horizontally_squashable = false
  msg.style.horizontally_stretchable = false

  local goto_btn = row_flow.add({
    type = "button",
    name = "goto",
    caption = { "speaker-alerts.goto-button" },
    style = "tool_button",
    mouse_button_filter = { "left" },
  })
  goto_btn.style.minimal_width = 36
  goto_btn.style.maximal_width = 44
  goto_btn.style.maximal_height = 24
  goto_btn.style.padding = 0

  return row_flow
end

local function update_row(row_flow, row)
  local tip = row_tooltip(row)
  row_flow.tooltip = tip

  local dot = row_flow.dot
  if row.active then
    -- Red = triggered
    dot.caption = "[color=1,0.25,0.2]●[/color]"
    dot.tooltip = { "speaker-alerts.status-active" }
  else
    -- Green = idle
    dot.caption = "[color=0.25,0.85,0.3]●[/color]"
    dot.tooltip = { "speaker-alerts.status-inactive" }
  end

  set_icon_sprite(row_flow.icon, row.icon)
  row_flow.icon.tooltip = tip

  local msg = row_flow.msg
  local caption = row.message
  if caption == nil or caption == "" then
    caption = { "speaker-alerts.no-message" }
  end
  -- Assign as plain string when possible (most reliable for Factorio labels).
  if type(caption) == "string" then
    msg.caption = caption
  elseif type(caption) == "number" or type(caption) == "boolean" then
    msg.caption = tostring(caption)
  else
    msg.caption = caption
  end
  msg.tooltip = tip
  msg.style.width = MSG_WIDTH
  msg.style.single_line = false
  msg.style.horizontally_squashable = false
  msg.style.horizontally_stretchable = false

  local goto_btn = row_flow["goto"]
  goto_btn.tags = {
    sa_action = "goto",
    surface_index = row.surface_index,
    x = row.position.x,
    y = row.position.y,
    unit_number = row.unit_number,
  }
  goto_btn.tooltip = tip
end

local function rows_fingerprint(rows)
  local parts = {}
  for i = 1, #rows do
    local r = rows[i]
    parts[i] = string.format(
      "%s:%s:%s:%s",
      tostring(r.unit_number or 0),
      r.active and "1" or "0",
      r.stock_fp or "",
      r.message_key or ""
    )
  end
  return table.concat(parts, "|")
end

function mod.refresh_gui(player, force)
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

  ensure_storage()
  -- Drop legacy row widgets (stock column / squashed label) once.
  if storage.gui_layout_version[player.index] ~= GUI_LAYOUT_VERSION then
    list.clear()
    storage.gui_row_count[player.index] = 0
    storage.gui_fingerprint[player.index] = nil
    storage.gui_layout_version[player.index] = GUI_LAYOUT_VERSION
    force = true
  end

  local rows = mod.collect_alerts(player)
  local fingerprint = rows_fingerprint(rows)
  if not force and storage.gui_fingerprint[player.index] == fingerprint then
    return
  end
  storage.gui_fingerprint[player.index] = fingerprint

  local active_count = 0
  for _, row in ipairs(rows) do
    if row.active then
      active_count = active_count + 1
    end
  end

  local count_label = frame[GUI_COUNT]
  if count_label and count_label.valid then
    count_label.caption = {
      "speaker-alerts.count",
      tostring(#rows),
      tostring(active_count),
    }
  end

  local empty = list[GUI_PREFIX .. "empty"]
  if #rows == 0 then
    if not empty or not empty.valid then
      list.add({
        type = "label",
        name = GUI_PREFIX .. "empty",
        caption = { "speaker-alerts.empty" },
      })
    else
      empty.visible = true
    end
  elseif empty and empty.valid then
    empty.visible = false
  end

  local prev_count = storage.gui_row_count[player.index] or 0
  local n = #rows

  for i = 1, n do
    local row_name = GUI_PREFIX .. "row_" .. i
    local row_flow = list[row_name]
    if not row_flow or not row_flow.valid then
      row_flow = create_row(list, i)
    end
    row_flow.visible = true
    local ok_update = pcall(update_row, row_flow, rows[i])
    if not ok_update then
      -- Keep the row slot visible even if one field fails to bind.
      row_flow.visible = true
    end
  end

  for i = n + 1, prev_count do
    local row_flow = list[GUI_PREFIX .. "row_" .. i]
    if row_flow and row_flow.valid then
      row_flow.visible = false
    end
  end

  storage.gui_row_count[player.index] = math.max(prev_count, n)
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
  title_flow.style.horizontal_spacing = 4

  title_flow.add({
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
  drag.style.height = 20
  drag.style.horizontally_stretchable = true
  drag.style.right_margin = 2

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
  frame.style.padding = 4

  local count = frame.add({
    type = "label",
    name = GUI_COUNT,
    caption = { "speaker-alerts.count", "0", "0" },
    style = "caption_label",
  })
  count.style.bottom_margin = 2

  local list = frame.add({
    type = "scroll-pane",
    name = GUI_LIST,
    direction = "vertical",
    horizontal_scroll_policy = "never",
    vertical_scroll_policy = "auto-and-reserve-space",
  })
  list.style.maximal_height = 560
  list.style.minimal_width = 320
  list.style.maximal_width = 360
  list.style.padding = 2

  -- Pin-able: do NOT set player.opened. That would destroy this frame when
  -- the player opens vanilla alerts, map remote view, or entity GUIs.
  ensure_storage()
  storage.gui_open[player.index] = true
  storage.gui_fingerprint[player.index] = nil
  storage.gui_row_count[player.index] = nil
  scan_all_speakers()
  if player.is_shortcut_available(SHORTCUT_NAME) then
    player.set_shortcut_toggled(SHORTCUT_NAME, true)
  end

  mod.refresh_gui(player, true)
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

  if tags.unit_number then
    local entity = resolve_speaker(tags.unit_number, nil)
    if entity and entity.valid then
      position = entity.position
      surface = entity.surface
    else
      for _, found in pairs(surface.find_entities_filtered({
        type = "programmable-speaker",
        position = position,
        radius = 2,
      })) do
        if found.valid and found.unit_number == tags.unit_number then
          position = found.position
          register_speaker(found)
          break
        end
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
    mod.refresh_gui(player, true)
  elseif tags.sa_action == "goto" then
    goto_alert(player, tags)
  end
end

local function on_gui_closed(event)
  -- Refresh when a speaker entity GUI closes (settings may have changed).
  if event.gui_type == defines.gui_type.entity then
    local entity = event.entity
    if is_programmable_speaker(entity) then
      register_speaker(entity)
      local player = game.get_player(event.player_index)
      if player and player.valid then
        local root = player.gui.screen[GUI_ROOT]
        if root and root.valid then
          mod.refresh_gui(player, true)
        end
      end
    end
    return
  end

  -- Pin-able window: ignore unrelated GUI close events. Only the close
  -- button / toggle call destroy_gui. If our frame was already destroyed
  -- externally, just sync storage flags.
  if event.gui_type ~= defines.gui_type.custom then
    return
  end
  local element = event.element
  if not element or not element.valid or element.name ~= GUI_ROOT then
    return
  end
  local player = game.get_player(event.player_index)
  if not player then
    return
  end
  local root = player.gui.screen[GUI_ROOT]
  if root and root.valid then
    -- Frame still present: keep it open (do not destroy).
    return
  end
  ensure_storage()
  storage.gui_open[player.index] = nil
  storage.gui_fingerprint[player.index] = nil
  storage.gui_row_count[player.index] = nil
  if player.is_shortcut_available(SHORTCUT_NAME) then
    player.set_shortcut_toggled(SHORTCUT_NAME, false)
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
          mod.refresh_gui(player, false)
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
  storage.gui_fingerprint[event.player_index] = nil
  storage.gui_row_count[event.player_index] = nil
end

local function entity_from_created(event)
  return event.entity or event.destination
end

local function on_speaker_created(event)
  register_speaker(entity_from_created(event))
end

local function on_speaker_removed(event)
  unregister_entity(event.entity)
end

local function on_settings_pasted(event)
  local entity = event.destination
  if is_programmable_speaker(entity) then
    register_speaker(entity)
  end
end

local function on_surface_deleted(event)
  ensure_storage()
  local surface_index = event.surface_index
  for unit_number, entity in pairs(storage.speakers) do
    local gone = false
    if not entity or (entity.valid == false) then
      gone = true
    elseif entity.valid and entity.surface and entity.surface.index == surface_index then
      gone = true
    elseif type(entity) == "table" and entity.surface_index == surface_index then
      gone = true
    end
    if gone then
      storage.speakers[unit_number] = nil
    end
  end
end

script.on_init(function()
  ensure_storage()
  scan_all_speakers()
end)

script.on_configuration_changed(function()
  ensure_storage()
  scan_all_speakers()
end)

script.on_event(INPUT_NAME, on_toggle)
script.on_event(defines.events.on_lua_shortcut, on_lua_shortcut)
script.on_event(defines.events.on_gui_click, on_gui_click)
script.on_event(defines.events.on_gui_closed, on_gui_closed)
script.on_event(defines.events.on_player_removed, on_player_removed)
script.on_nth_tick(REFRESH_NTH_TICK, on_nth_tick)

local created_events = {
  defines.events.on_built_entity,
  defines.events.on_robot_built_entity,
  defines.events.script_raised_built,
  defines.events.script_raised_revive,
  defines.events.on_entity_cloned,
}
if defines.events.on_space_platform_built_entity then
  created_events[#created_events + 1] = defines.events.on_space_platform_built_entity
end
for _, ev in ipairs(created_events) do
  script.on_event(ev, on_speaker_created)
end

local removed_events = {
  defines.events.on_player_mined_entity,
  defines.events.on_robot_mined_entity,
  defines.events.on_entity_died,
  defines.events.script_raised_destroy,
}
if defines.events.on_space_platform_mined_entity then
  removed_events[#removed_events + 1] = defines.events.on_space_platform_mined_entity
end
for _, ev in ipairs(removed_events) do
  script.on_event(ev, on_speaker_removed)
end

script.on_event(defines.events.on_entity_settings_pasted, on_settings_pasted)
script.on_event(defines.events.on_surface_deleted, on_surface_deleted)
