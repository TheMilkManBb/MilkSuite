-- Loads the app's WoW imitation and the arcade's own files, like the app's page does.
-- dofile(this)(repoRoot) returns the arcade table.
return function(root)
    dofile(root .. "/app/ui/games/wow.lua")
    local A = {}
    for _, f in ipairs({ "Core", "Snake", "Rocks", "PinballData", "Pinball", "Bricks", "Murloc" }) do
        local chunk = assert(loadfile(root .. "/addons/MilkSuite_Arcade/" .. f .. ".lua"))
        chunk("MilkSuite_Arcade", A)
    end
    WOW.Resize(1024, 768, 1)
    WOW.Event("ADDON_LOADED", "MilkSuite_Arcade")
    return A
end
