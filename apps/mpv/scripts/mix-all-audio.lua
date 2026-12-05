mp.register_event("file-loaded", function()
    local tracks = mp.get_property_native("track-list")
    local ids = {}
    for _, t in ipairs(tracks) do
        if t.type == "audio" then
            ids[#ids + 1] = t.id
        end
    end
    if #ids < 2 then
        mp.set_property("lavfi-complex", "")
        return
    end
    local inputs = ""
    for _, id in ipairs(ids) do
        inputs = inputs .. "[aid" .. id .. "]"
    end
    mp.set_property("lavfi-complex",
        inputs .. "amix=inputs=" .. #ids .. ":normalize=0[ao]")
end)