-- Submit one complete descriptor; no frame, provider, source, constructor, or
-- runner is materialized by feature code during load.
local _, private = ...
private = private.modules.targets

private.registration = BlitzBetaCore:RegisterAddon(private.descriptor)
