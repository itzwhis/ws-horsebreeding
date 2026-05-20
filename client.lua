local RSGCore = exports['rsg-core']:GetCoreObject()

-- =====================================================================
-- Helpers
-- =====================================================================

local function notify(msg, type)
    lib.notify({
        title       = 'Breeding',
        description = msg,
        type        = type or 'inform',
    })
end

local function formatTime(seconds)
    if seconds <= 0 then return '0s' end
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then return ('%dh %dm'):format(h, m) end
    if m > 0 then return ('%dm %ds'):format(m, s) end
    return ('%ds'):format(s)
end

-- =====================================================================
-- Selection state
-- =====================================================================

local selected = { male = nil, female = nil }

-- =====================================================================
-- Menus
-- =====================================================================

local openMainMenu -- forward declare

local MALE_GENDERS = { male=true, Male=true, Gelding=true, gelding=true }

local function isMale(g) return MALE_GENDERS[g] == true end

local function selectHorseMenu(gender)
    local cbName = isMale(gender)
        and 'yassino-horsebreeding:server:getMales'
        or  'yassino-horsebreeding:server:getFemales'

    RSGCore.Functions.TriggerCallback(cbName, function(horses)
        if not horses or #horses == 0 then
            notify('No eligible horses found', 'error')
            openMainMenu()
            return
        end

        local options = {}
        for _, h in ipairs(horses) do
            options[#options + 1] = {
                title       = h.name or h.horseid,
                description = ('ID: %s | Model: %s'):format(h.horseid, h.horse),
                onSelect    = function()
                    if isMale(gender) then
                        selected.male = { horseid = h.horseid, name = h.name, model = h.horse }
                        notify(('Male selected: %s'):format(h.name or h.horseid), 'success')
                    else
                        selected.female = { horseid = h.horseid, name = h.name, model = h.horse }
                        notify(('Female selected: %s'):format(h.name or h.horseid), 'success')
                    end
                    openMainMenu()
                end,
            }
        end

        lib.registerContext({
            id      = 'yassino_breeding_select_' .. gender,
            title   = isMale(gender) and 'Select Male Horse' or 'Select Female Horse',
            menu    = 'yassino_breeding_main',
            options = options,
        })
        lib.showContext('yassino_breeding_select_' .. gender)
    end)
end

local function startBreeding()
    if not selected.male or not selected.female then
        notify('Select both male and female horses', 'error')
        openMainMenu()
        return
    end

    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:startBreeding',
        function(success, msg)
            notify(msg or (success and 'Breeding started' or 'Failed'),
                   success and 'success' or 'error')
            if success then
                selected.male, selected.female = nil, nil
            end
        end,
        selected.male.horseid, selected.female.horseid
    )
end

local function claimBabyFlow(breeding)
    local input = lib.inputDialog('Claim Baby Horse', {
        { type = 'input',  label = 'Horse Name', required = true, max = 50 },
        { type = 'select', label = 'Stable',     required = true,
          options = (function()
              local out = {}
              for _, s in ipairs(Config.Stables) do
                  out[#out + 1] = { value = s.value, label = s.label }
              end
              return out
          end)() },
    })
    if not input then return end

    local babyName, stable = input[1], input[2]

    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:claimBaby',
        function(success, msg)
            notify(msg or (success and 'Baby claimed' or 'Failed'),
                   success and 'success' or 'error')
        end,
        breeding.id, babyName, stable
    )
end

local function myBreedingsMenu()
    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:getMyBreedings', function(rows)
        if not rows or #rows == 0 then
            notify('You have no breedings', 'inform')
            openMainMenu()
            return
        end

        local now     = GetCloudTimeAsInt()
        local options = {}

        for _, b in ipairs(rows) do
            local title, desc, onSelect

            if b.status == 'breeding' then
                local left = (b.finish_at or now) - now
                if left > 0 then
                    title = ('Breeding #%d'):format(b.id)
                    desc  = ('Time left: %s | %s + %s'):format(
                        formatTime(left), b.male_model, b.female_model)
                else
                    title = ('Breeding #%d - Baby ready to claim'):format(b.id)
                    desc  = ('Model: %s | Gender: %s | Click to claim'):format(
                        b.baby_model or '?', b.baby_gender or '?')
                    onSelect = function() claimBabyFlow(b) end
                end
            elseif b.status == 'claimed' then
                local growLeft = (b.baby_adult_time or now) - now
                if growLeft > 0 then
                    title = ('%s (Baby)'):format(b.baby_name or b.baby_horseid or '?')
                    desc  = ('Growing... %s left'):format(formatTime(growLeft))
                else
                    title = ('%s (Adult)'):format(b.baby_name or b.baby_horseid or '?')
                    desc  = ('Model: %s | Gender: %s'):format(b.baby_model, b.baby_gender)
                end
            else
                title = ('Breeding #%d'):format(b.id)
                desc  = b.status
            end

            options[#options + 1] = {
                title       = title,
                description = desc,
                onSelect    = onSelect,
            }
        end

        lib.registerContext({
            id      = 'yassino_breeding_mine',
            title   = 'My Breedings',
            menu    = 'yassino_breeding_main',
            options = options,
        })
        lib.showContext('yassino_breeding_mine')
    end)
end

openMainMenu = function()
    local maleLabel   = selected.male   and (selected.male.name   or selected.male.horseid)   or 'None'
    local femaleLabel = selected.female and (selected.female.name or selected.female.horseid) or 'None'

    lib.registerContext({
        id      = 'yassino_breeding_main',
        title   = 'Horse Breeding',
        options = {
            {
                title       = 'Select Male Horse',
                description = ('Currently: %s'):format(maleLabel),
                onSelect    = function() selectHorseMenu('Gelding') end,
            },
            {
                title       = 'Select Female Horse',
                description = ('Currently: %s'):format(femaleLabel),
                onSelect    = function() selectHorseMenu('Mare') end,
            },
            {
                title       = 'Start Breeding',
                description = 'Begin the breeding process',
                onSelect    = startBreeding,
            },
            {
                title       = 'My Breedings',
                description = 'View your active and finished breedings',
                onSelect    = myBreedingsMenu,
            },
        },
    })
    lib.showContext('yassino_breeding_main')
end

-- =====================================================================
-- Command
-- =====================================================================

RegisterCommand(Config.Command, function()
    openMainMenu()
end, false)

-- =====================================================================
-- Growth / Scale system  (rewritten for RedM reliability)
-- =====================================================================

local trackedHorses = {}  -- [entity] = { horseid, lastScale, isAdult }
local growthCache   = {}  -- [horseid] = growthData

-- Safe SetPedScale wrapper — uses native hash directly for RedM compatibility
local function safeSetScale(entity, scale)
    if not DoesEntityExist(entity) then return end
    local ok = pcall(SetPedScale, entity, scale + 0.0)
    if not ok then
        -- 0xB2CE98EB3EB8A9B3 = SET_PED_SCALE native hash fallback
        pcall(Citizen.InvokeNative, 0xB2CE98EB3EB8A9B3, entity, scale + 0.0)
    end
end

local function applyScaleToEntity(entity, growth, horseid)
    if not entity or entity == 0 or not DoesEntityExist(entity) then return end
    if not growth then return end
    local scale = growth.scale or Config.AdultScale
    safeSetScale(entity, scale)
    trackedHorses[entity] = { horseid = horseid, lastScale = scale, isAdult = growth.isAdult }
    if growth.tracked and not growth.isAdult then
        print(('[yassino-horsebreeding] %s => %d%% grown (scale %.2f, %s left)')
            :format(tostring(horseid), growth.growPercent, scale, formatTime(growth.timeLeft)))
    end
end

-- Try to read horseid from entity via state bags and decorators
local DECOR_KEYS    = { 'horseid', 'horse_id', 'horseId', 'horse_horseid', 'rsg_horseid' }
local STATEBAG_KEYS = { 'horseid', 'horse_id', 'horseId' }

local function getHorseidFromEntity(entity)
    if not DoesEntityExist(entity) then return nil end
    local ok, sb = pcall(function() return Entity(entity).state end)
    if ok and sb then
        for _, k in ipairs(STATEBAG_KEYS) do
            local v = sb[k]
            if v and type(v) == 'string' then return v end
        end
    end
    for _, k in ipairs(DECOR_KEYS) do
        local val
        pcall(function()
            if DecorExistOn(entity, k) then
                val = DecorGetString(entity, k)
            end
        end)
        if val and val ~= '' then return val end
    end
    return nil
end

-- Manual trigger
RegisterNetEvent('yassino-horsebreeding:client:applyHorseGrowth', function(entity, horseid)
    if not entity or not DoesEntityExist(entity) then return end
    if not horseid then return end
    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:getHorseGrowth', function(growth)
        applyScaleToEntity(entity, growth, horseid)
    end, horseid)
end)

-- /babysize command — force-apply scale to mounted horse (debug/manual use)
RegisterCommand('babysize', function()
    local ped   = PlayerPedId()
    local mount = GetMount(ped)
    if not mount or mount == 0 or not DoesEntityExist(mount) then
        notify('You are not mounted on a horse', 'error')
        return
    end
    local hid = getHorseidFromEntity(mount)
    if not hid then
        notify('Cannot detect horseid on this horse', 'error')
        return
    end
    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:getHorseGrowth', function(growth)
        if not growth or not growth.tracked then
            notify('This horse has no growth data', 'inform')
            return
        end
        applyScaleToEntity(mount, growth, hid)
        notify(('Scale applied: %d%% grown (scale %.2f)'):format(growth.growPercent, growth.scale), 'success')
    end, hid)
end, false)

if Config.AutoApplyGrowth then

    -- Hook all known rsg-horses spawn event names
    local spawnEvents = {
        'rsg-horses:client:HorseSpawned',
        'rsg-horses:client:onHorseSpawn',
        'rsg-horses:client:spawnHorse',
        'rsg-horses:client:horseSpawned',
        'rsg-horses:client:setAsOwnedHorse',
        'RSGCore:Client:OnHorseSpawn',
    }
    for _, evName in ipairs(spawnEvents) do
        RegisterNetEvent(evName, function(arg1, arg2, arg3)
            local entity, horseid
            for _, v in ipairs({arg1, arg2, arg3}) do
                if type(v) == 'number' and v ~= 0 and DoesEntityExist(v) then
                    entity = v
                elseif type(v) == 'string' and #v > 0 then
                    horseid = v
                end
            end
            if entity and horseid and growthCache[horseid] then
                applyScaleToEntity(entity, growthCache[horseid], horseid)
            elseif entity and horseid then
                TriggerEvent('yassino-horsebreeding:client:applyHorseGrowth', entity, horseid)
            end
        end)
    end

    -- Main periodic scanner
    CreateThread(function()
        while true do
            Wait(Config.AutoScanInterval or 5000)

            local done = false
            RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:getMyTrackedGrowth', function(data)
                growthCache = data or {}
                done = true
            end)
            local w = 0
            while not done and w < 5000 do Wait(50); w = w + 50 end

            local hasTracked = false
            for _ in pairs(growthCache) do hasTracked = true; break end
            if not hasTracked then goto continue end

            local ped     = PlayerPedId()
            local pcoords = GetEntityCoords(ped)

            -- Refresh already-tracked entities
            for entity, info in pairs(trackedHorses) do
                if not DoesEntityExist(entity) then
                    trackedHorses[entity] = nil
                else
                    local g = growthCache[info.horseid]
                    if g then applyScaleToEntity(entity, g, info.horseid) end
                end
            end

            -- Scan nearby peds via GetGamePool (reliable in RedM)
            local allPeds = GetGamePool('CPed')
            if allPeds then
                for _, h in ipairs(allPeds) do
                    if h ~= ped and h ~= 0 and DoesEntityExist(h) and not trackedHorses[h] then
                        local pc = GetEntityCoords(h)
                        if #(pc - pcoords) <= (Config.AutoScanDistance or 30.0) then
                            local hid = getHorseidFromEntity(h)
                            if hid and growthCache[hid] then
                                applyScaleToEntity(h, growthCache[hid], hid)
                            end
                        end
                    end
                end
            end

            -- Always check current mount
            local mount = GetMount(ped)
            if mount and mount ~= 0 and DoesEntityExist(mount) and not trackedHorses[mount] then
                local hid = getHorseidFromEntity(mount)
                if hid and growthCache[hid] then
                    applyScaleToEntity(mount, growthCache[hid], hid)
                end
            end

            ::continue::
        end
    end)

    -- Slow full refresh
    CreateThread(function()
        while true do
            Wait(Config.GrowthRefreshInterval or 30000)
            for entity, info in pairs(trackedHorses) do
                if DoesEntityExist(entity) and not info.isAdult then
                    RSGCore.Functions.TriggerCallback('yassino-horsebreeding:server:getHorseGrowth', function(g)
                        applyScaleToEntity(entity, g, info.horseid)
                    end, info.horseid)
                end
            end
        end
    end)
end
