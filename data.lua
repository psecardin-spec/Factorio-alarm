data:extend({
  {
    type = "custom-input",
    name = "speaker-alerts-toggle",
    key_sequence = "CONTROL + SHIFT + A",
    consuming = "none",
    action = "lua",
  },
  {
    type = "shortcut",
    name = "speaker-alerts-toggle",
    order = "b[blueprints]-z[speaker-alerts]",
    action = "lua",
    localised_name = { "shortcut-name.speaker-alerts-toggle" },
    associated_control_input = "speaker-alerts-toggle",
    toggleable = true,
    icon = "__base__/graphics/icons/programmable-speaker.png",
    icon_size = 64,
    small_icon = "__base__/graphics/icons/programmable-speaker.png",
    small_icon_size = 64,
  },
})
