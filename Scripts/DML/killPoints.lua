-- killPoints.lua
-- How much a kill is worth, by weapon and target. Load it before killLog.
--
-- Points for a kill = the target's points (cfxScoreTable and playerScoreConfig,
-- as today) x the number below. 1 changes nothing, 2 doubles, 0.5 halves.
-- They change the score only when killLogConfig has applyFactors = true, as the
-- campaign mission does. Without it they are only written to the database.

killPointsData = {

    -- Row = kind of weapon, column = kind of target. "other" covers the rest.
    -- Targets: plane, helicopter, air_defence, armor, vehicle, infantry, ship, static
    factors = {
        gun                = { plane = 2,    helicopter = 1.5,  air_defence = 2,    armor = 1.5, other = 1.25 },
        rocket             = { plane = 2.5,  helicopter = 2,    air_defence = 1.75, armor = 1.5, other = 1.25 },
        bomb_unguided      = { plane = 3,    helicopter = 3,    air_defence = 1.5,  armor = 1.5, other = 1.25 },
        bomb_guided        = { plane = 2,    helicopter = 2,    other = 1 },
        missile_ground     = { plane = 1.5,  helicopter = 1.25, other = 1 },
        missile_antiradar  = { other = 1 },
        missile_standoff   = { ship = 1,     other = 0.75 },  -- cruise and anti-ship missiles
        missile_air_ir     = { plane = 1.25, helicopter = 1.25, other = 1 },
        missile_air_radar  = { other = 1 },
        sam                = { other = 1 },
        collision          = { other = 1 },
        other              = { other = 1 },  -- the weapon is named, but its kind is not known
        unknown            = { other = 1 },  -- DCS did not name the weapon and it could not be worked out
    },

    -- One weapon with its own value. It wins over the table above.
    -- Use the weapon name as the database shows it. Either one number:
    --     ["AIM_9B"] = 2,
    -- or by target:
    --     ["AGM_114K"] = { armor = 1, other = 0.8 },
    weapons = {
    },
}
