-- 5 hours = 5 * 60 * 60 = 18000 seconds
local restartTime = 18000

-- Warning 10 minutes before restart
SCHEDULER:New(nil, function()
    MESSAGE:New("Server restarting in 10 minutes!", 30, "SERVER"):ToAll()
end, {}, restartTime - 600)

-- Warning 1 minute before restart
SCHEDULER:New(nil, function()
    MESSAGE:New("Server restarting in 1 minute!", 20, "SERVER"):ToAll()
end, {}, restartTime - 60)

-- Save everything right before the restart, so play since the last timed save is kept.
-- Each save runs in its own pcall: a failed save must never block the restart.
local function saveBeforeRestart()
    local function try(label, fn)
        local ok, err = pcall(fn)
        if ok then
            env.info("AutoRestart: ran save for " .. label)
        else
            env.error("AutoRestart: save failed for " .. label .. ": " .. tostring(err))
        end
    end

    if persistence and persistence.doSaveMission then
        try("persistence", persistence.doSaveMission)
    else
        env.warning("AutoRestart: persistence not loaded, nothing saved for it")
    end

    if LODP_CTLD then
        for side, ctld in pairs(LODP_CTLD) do
            -- Save (not __Save) runs immediately instead of being scheduled.
            try("CTLD " .. side, function() ctld:Save(ctld.filepath, ctld.filename) end)
        end
    else
        env.warning("AutoRestart: LODP_CTLD not set, CTLD not saved")
    end
end

-- Execute the restart
SCHEDULER:New(nil, function()
    MESSAGE:New("Restarting Server...", 10, "SERVER"):ToAll()
    saveBeforeRestart()
    -- Restart via DCS GUI layer so it loads the current mission file dynamically,
    -- avoiding any hardcoded path in Mission Editor triggers.
    net.dostring_in("gui", "DCS.loadMission(DCS.getMissionFilepath())")
end, {}, restartTime)
