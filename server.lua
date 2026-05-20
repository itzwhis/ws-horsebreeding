local RSGCore = exports['rsg-core']:GetCoreObject()

-- =====================================================================
-- Helpers
-- =====================================================================

local function log(msg)
    print(('[yassino-horsebreeding] %s'):format(msg))
end

local function GenerateHorseid()
    -- 8-char unique id (matches typical RSG horseid format)
    local charset = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
    local id
    repeat
        id = ""
        for _ = 1, 8 do
            local r = math.random(#charset)
            id = id .. charset:sub(r, r)
        end
        local exists = MySQL.scalar.await(
            'SELECT 1 FROM player_horses WHERE horseid = ? LIMIT 1', { id }
        )
        local existsBaby = MySQL.scalar.await(
            'SELECT 1 FROM horse_breedings WHERE baby_horseid = ? LIMIT 1', { id }
        )
        if not exists and not existsBaby then break end
    until false
    return id
end

local function GetPlayer(src)
    return RSGCore.Functions.GetPlayer(src)
end

local function notify(src, msg, type)
    TriggerClientEvent('ox_lib:notify', src, {
        title       = 'Breeding',
        description = msg,
        type        = type or 'inform',
    })
end

local function isValidStable(value)
    for _, s in ipairs(Config.Stables) do
        if s.value == value then return true end
    end
    return false
end

-- =====================================================================
-- Fetch eligible horses (Gelding / Mare) NOT currently in a breeding
-- =====================================================================

-- Accepts both 'male'/'Gelding' and 'female'/'Mare' regardless of DB setup
local MALE_GENDERS   = { 'male', 'Male', 'Gelding', 'gelding', 'GELDING' }
local FEMALE_GENDERS = { 'female', 'Female', 'Mare', 'mare', 'MARE' }

local function buildInPlaceholders(t)
    local p = {}
    for i = 1, #t do p[i] = '?' end
    return table.concat(p, ',')
end

local function fetchEligibleHorses(citizenid, genderList)
    local params = { citizenid }
    for _, g in ipairs(genderList) do params[#params + 1] = g end
    local placeholders = buildInPlaceholders(genderList)

    local rows = MySQL.query.await(([[
        SELECT ph.horseid, ph.name, ph.horse, ph.gender
        FROM player_horses ph
        WHERE ph.citizenid COLLATE utf8mb4_unicode_ci = ?
          AND ph.gender COLLATE utf8mb4_unicode_ci IN (%s)
          AND ph.active = 0
          AND NOT EXISTS (
                SELECT 1 FROM horse_breedings hb
                WHERE (hb.male_horseid COLLATE utf8mb4_unicode_ci = ph.horseid
                    OR hb.female_horseid COLLATE utf8mb4_unicode_ci = ph.horseid)
                  AND hb.status = 'breeding'
          )
    ]]):format(placeholders), params)
    return rows or {}
end

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:getMales', function(src, cb)
    local Player = GetPlayer(src); if not Player then return cb({}) end
    cb(fetchEligibleHorses(Player.PlayerData.citizenid, MALE_GENDERS))
end)

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:getFemales', function(src, cb)
    local Player = GetPlayer(src); if not Player then return cb({}) end
    cb(fetchEligibleHorses(Player.PlayerData.citizenid, FEMALE_GENDERS))
end)

-- =====================================================================
-- Fetch player's breedings
-- =====================================================================

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:getMyBreedings', function(src, cb)
    local Player = GetPlayer(src); if not Player then return cb({}) end
    local rows = MySQL.query.await([[
        SELECT id, male_horseid, female_horseid, male_model, female_model,
               baby_model, baby_gender, baby_name, baby_horseid,
               status, claimed, started_at, finish_at,
               baby_birth_time, baby_adult_time
        FROM horse_breedings
        WHERE citizenid = ?
        ORDER BY id DESC
    ]], { Player.PlayerData.citizenid })
    cb(rows or {})
end)

-- =====================================================================
-- Start breeding
-- =====================================================================

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:startBreeding', function(src, cb, maleHorseid, femaleHorseid)
    local Player = GetPlayer(src)
    if not Player then return cb(false, 'Invalid player') end
    local citizenid = Player.PlayerData.citizenid

    if not maleHorseid or not femaleHorseid then
        return cb(false, 'Select both male and female horses')
    end
    if maleHorseid == femaleHorseid then
        return cb(false, 'Cannot breed the same horse')
    end

    -- Verify ownership + gender
    local malePlaceholders   = buildInPlaceholders(MALE_GENDERS)
    local femalePlaceholders = buildInPlaceholders(FEMALE_GENDERS)

    local maleParams = { maleHorseid, citizenid }
    for _, g in ipairs(MALE_GENDERS) do maleParams[#maleParams + 1] = g end

    local femaleParams = { femaleHorseid, citizenid }
    for _, g in ipairs(FEMALE_GENDERS) do femaleParams[#femaleParams + 1] = g end

    local male = MySQL.single.await(([[
        SELECT horseid, horse, gender FROM player_horses
        WHERE horseid COLLATE utf8mb4_unicode_ci = ?
          AND citizenid COLLATE utf8mb4_unicode_ci = ?
          AND gender COLLATE utf8mb4_unicode_ci IN (%s) LIMIT 1
    ]]):format(malePlaceholders), maleParams)

    local female = MySQL.single.await(([[
        SELECT horseid, horse, gender FROM player_horses
        WHERE horseid COLLATE utf8mb4_unicode_ci = ?
          AND citizenid COLLATE utf8mb4_unicode_ci = ?
          AND gender COLLATE utf8mb4_unicode_ci IN (%s) LIMIT 1
    ]]):format(femalePlaceholders), femaleParams)

    if not male or not female then
        return cb(false, 'You do not own these horses')
    end

    -- Prevent double-breeding
    local busy = MySQL.scalar.await([[
        SELECT 1 FROM horse_breedings
        WHERE status = 'breeding'
          AND (male_horseid COLLATE utf8mb4_unicode_ci IN (?, ?)
            OR female_horseid COLLATE utf8mb4_unicode_ci IN (?, ?))
        LIMIT 1
    ]], { maleHorseid, femaleHorseid, maleHorseid, femaleHorseid })

    if busy then
        return cb(false, 'One of these horses is already in a breeding')
    end

    local now        = os.time()
    local finishAt   = now + Config.BreedingTime
    local babyModel  = (math.random(2) == 1) and male.horse  or female.horse
    local babyGender = (math.random(2) == 1) and male.gender or female.gender

    MySQL.insert.await([[
        INSERT INTO horse_breedings
            (citizenid, male_horseid, female_horseid, male_model, female_model,
             baby_model, baby_gender, status, started_at, finish_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, 'breeding', ?, ?)
    ]], {
        citizenid, maleHorseid, femaleHorseid,
        male.horse, female.horse,
        babyModel, babyGender,
        now, finishAt
    })

    log(('Breeding started by %s (%s + %s)'):format(citizenid, maleHorseid, femaleHorseid))
    cb(true, 'Breeding started')
end)

-- =====================================================================
-- Claim baby
-- =====================================================================

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:claimBaby', function(src, cb, breedingId, babyName, stable)
    local Player = GetPlayer(src)
    if not Player then return cb(false, 'Invalid player') end
    local citizenid = Player.PlayerData.citizenid

    if not breedingId or not babyName or babyName == '' or not stable then
        return cb(false, 'Missing data')
    end
    if not isValidStable(stable) then
        return cb(false, 'Invalid stable')
    end
    if #babyName > 50 then babyName = babyName:sub(1, 50) end

    local row = MySQL.single.await([[
        SELECT * FROM horse_breedings WHERE id = ? LIMIT 1
    ]], { breedingId })

    if not row then return cb(false, 'Breeding not found') end
    if row.citizenid ~= citizenid then return cb(false, 'Not your breeding') end
    if row.claimed == 1 or row.status == 'claimed' then
        return cb(false, 'Already claimed')
    end
    if row.status ~= 'breeding' then return cb(false, 'Invalid state') end

    local now = os.time()
    if now < row.finish_at then
        return cb(false, 'Breeding not finished yet')
    end

    local newHorseid = GenerateHorseid()
    local adultTime  = now + Config.BabyGrowTime

    -- Insert baby in player_horses
    MySQL.insert.await([[
        INSERT INTO player_horses
            (stable, citizenid, horseid, name, horse, gender, active, born)
        VALUES (?, ?, ?, ?, ?, ?, 0, ?)
    ]], {
        stable, citizenid, newHorseid, babyName,
        row.baby_model, row.baby_gender, now
    })

    -- Update breeding row
    MySQL.update.await([[
        UPDATE horse_breedings
        SET claimed = 1,
            status = 'claimed',
            baby_name = ?,
            baby_horseid = ?,
            baby_birth_time = ?,
            baby_adult_time = ?
        WHERE id = ?
    ]], { babyName, newHorseid, now, adultTime, breedingId })

    log(('Baby claimed by %s -> %s (%s)'):format(citizenid, newHorseid, row.baby_model))
    cb(true, 'Baby claimed')
end)

-- =====================================================================
-- Horse growth
-- =====================================================================

local function GetHorseGrowth(horseid)
    if not horseid then return nil end
    local row = MySQL.single.await([[
        SELECT baby_birth_time, baby_adult_time
        FROM horse_breedings
        WHERE baby_horseid = ?
        LIMIT 1
    ]], { horseid })

    -- Not bred via this system => full adult, no growth tracked
    if not row or not row.baby_birth_time or not row.baby_adult_time then
        return {
            tracked     = false,
            isAdult     = true,
            scale       = Config.AdultScale,
            ageSeconds  = 0,
            growPercent = 100,
            timeLeft    = 0,
        }
    end

    local now        = os.time()
    local birth      = row.baby_birth_time
    local adult      = row.baby_adult_time
    local growTime   = adult - birth
    local ageSeconds = now - birth

    if now >= adult then
        return {
            tracked     = true,
            isAdult     = true,
            scale       = Config.AdultScale,
            ageSeconds  = ageSeconds,
            growPercent = 100,
            timeLeft    = 0,
        }
    end

    local percent = ageSeconds / growTime
    if percent < 0 then percent = 0 end
    local scale = Config.BabyScale + ((Config.AdultScale - Config.BabyScale) * percent)

    return {
        tracked     = true,
        isAdult     = false,
        scale       = scale,
        ageSeconds  = ageSeconds,
        growPercent = math.floor(percent * 100),
        timeLeft    = adult - now,
    }
end

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:getHorseGrowth', function(src, cb, horseid)
    cb(GetHorseGrowth(horseid))
end)

exports('GetHorseGrowth', GetHorseGrowth)

-- =====================================================================
-- Bulk growth lookup for the calling player's owned horses.
-- Returns a map: { [horseid] = growth, ... } only for horses bred
-- via this system (i.e. tracked = true). Used by the client auto-scaler.
-- =====================================================================

RSGCore.Functions.CreateCallback('yassino-horsebreeding:server:getMyTrackedGrowth', function(src, cb)
    local Player = GetPlayer(src); if not Player then return cb({}) end
    local citizenid = Player.PlayerData.citizenid

    local rows = MySQL.query.await([[
        SELECT baby_horseid, baby_birth_time, baby_adult_time
        FROM horse_breedings
        WHERE citizenid = ?
          AND status = 'claimed'
          AND claimed = 1
          AND baby_horseid IS NOT NULL
    ]], { citizenid })

    local out = {}
    local now = os.time()
    for _, r in ipairs(rows or {}) do
        local birth, adult = r.baby_birth_time, r.baby_adult_time
        if birth and adult then
            if now >= adult then
                out[r.baby_horseid] = {
                    tracked = true, isAdult = true,
                    scale = Config.AdultScale,
                    ageSeconds = now - birth, growPercent = 100, timeLeft = 0,
                }
            else
                local growTime = adult - birth
                local age      = now - birth
                local percent  = age / growTime
                if percent < 0 then percent = 0 end
                out[r.baby_horseid] = {
                    tracked = true, isAdult = false,
                    scale = Config.BabyScale + ((Config.AdultScale - Config.BabyScale) * percent),
                    ageSeconds  = age,
                    growPercent = math.floor(percent * 100),
                    timeLeft    = adult - now,
                }
            end
        end
    end
    cb(out)
end)
