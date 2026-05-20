Config = {}

-- Command to open the breeding menu
Config.Command = "breeding"

-- Time (in seconds) needed for a breeding to complete
Config.BreedingTime = 100 -- 1 hour

-- Time (in seconds) for a baby horse to grow into an adult
Config.BabyGrowTime = 300 -- 24 hours

-- Stables available when claiming the baby
Config.Stables = {
    { label = "Valentine",  value = "valentine" },
    { label = "Blackwater", value = "blackwater" },
}

-- Scale values applied to the horse ped
Config.BabyScale  = 0.55
Config.AdultScale = 1.0

-- Auto-apply growth scale to spawned horses (no manual trigger required)
Config.AutoApplyGrowth = true

-- How often (ms) the client scans nearby ped horses to apply / refresh scale
Config.AutoScanInterval = 5000

-- How often (ms) to re-pull growth from server for a tracked baby (live growing)
Config.GrowthRefreshInterval = 30000

-- Max distance (m) from player to consider a horse for auto-scaling
Config.AutoScanDistance = 30.0
