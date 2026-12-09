-- Make a Bluetooth audio output the default output when it appears, for
-- example when a headset connects. When it goes away, WirePlumber falls back
-- to the previous default by itself.
--
-- The object managers are globals: as locals, nothing would reference them
-- once the script has run, and the garbage collector would remove them.

local log = Log.open_topic ("s-bluetooth-default")

metadata_om = ObjectManager {
  Interest {
    type = "metadata",
    Constraint { "metadata.name", "=", "default" },
  }
}

sinks_om = ObjectManager {
  Interest {
    type = "node",
    Constraint { "media.class", "=", "Audio/Sink" },
    Constraint { "node.name", "#", "bluez_output.*" },
  }
}

sinks_om:connect ("object-added", function (_, node)
  local metadata = metadata_om:lookup ()
  local name = node.properties ["node.name"]
  if not metadata or not name then
    return
  end
  log:info ("making " .. name .. " the default output")
  metadata:set (0, "default.configured.audio.sink", "Spa:String:JSON",
      Json.Object { name = name }:to_string ())
end)

metadata_om:activate ()
sinks_om:activate ()
