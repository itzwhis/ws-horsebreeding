 <div align="center">

<img src="https://img.shields.io/badge/RedM-Resource-darkred?style=for-the-badge&logo=github" />
<img src="https://img.shields.io/badge/RSG--Core-Required-8B0000?style=for-the-badge" />
<img src="https://img.shields.io/badge/ox__lib-Required-orange?style=for-the-badge" />
<img src="https://img.shields.io/badge/oxmysql-Required-yellow?style=for-the-badge" />
<img src="https://img.shields.io/badge/Version-1.0.0-brightgreen?style=for-the-badge" />
<img src="https://img.shields.io/badge/Lua-5.4-blue?style=for-the-badge&logo=lua" />

<br/><br/>

# 🐴 WS — Horse Breeding

**A standalone, feature-complete horse breeding system for RedM servers running RSG Core.**  
Breed your horses, raise a foal, watch it grow to adulthood — all saved persistently with real-time size scaling.

<br/>

> 💡 Developed by **wsscripts**

</div>

---

## ✨ Features

- 🐎 `/breeding` command opens a clean `ox_lib` context menu
- 🔀 **Select a male (Gelding) and female (Mare)** from your owned horses — eligibility checked automatically
- 🧬 **Baby model and gender** are randomly inherited from either parent
- ⏳ **Timed breeding** — configurable countdown before the foal is ready to claim
- 🐣 **Claim the foal** — give it a name and assign it to a stable of your choice
- 📈 **Live size growth** — foal spawns at baby scale and gradually grows to adult scale over a configurable period
- 🔍 **Auto-scanner** — periodically detects nearby bred horses and applies the correct scale automatically
- 🔁 **Spawn hook** — hooks into rsg-horses spawn events to apply scale on first load
- 🛠️ `/babysize` command — manually force-apply scale to the horse you are currently mounted on
- 📦 **Bulk growth tracking** — server exports growth data for all your bred horses in one call
- 🔗 **Export API** — `GetHorseGrowth(horseid)` available for other resources to query growth data

---

## 📦 Dependencies

| Resource | Purpose |
|---|---|
| [`rsg-core`](https://github.com/Rexshack-RedM/rsg-core) | Framework core — player data, callbacks, horse records |
| [`ox_lib`](https://github.com/overextended/ox_lib) | UI — context menus, input dialogs, notifications |
| [`oxmysql`](https://github.com/overextended/oxmysql) | Async MySQL wrapper for persistent storage |

> ✅ Works **alongside** `rsg-horses` without replacing or modifying it.

---

## 🚀 Installation

**1.** Drop the `ws-horsebreeding` folder into your `resources/` directory.

**2.** Import the database table:
```sql
SOURCE sql.sql;
```

**3.** Add to your `server.cfg` **after** all dependencies:
```
ensure rsg-core
ensure ox_lib
ensure oxmysql
ensure ws-horsebreeding
```

**4.** Configure `config.lua` to match your server's timing and stable setup.

**5.** Restart the server or the resource.

---

## ⚙️ Configuration (`config.lua`)

```lua
Config = {}

-- Command to open the breeding menu
Config.Command = "breeding"

-- Time (in seconds) for a breeding to complete
Config.BreedingTime = 100        -- e.g. 3600 = 1 hour

-- Time (in seconds) for a baby horse to grow into an adult
Config.BabyGrowTime = 300        -- e.g. 86400 = 24 hours

-- Stables the player can choose from when claiming the foal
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
```

| Key | Default | Description |
|---|---|---|
| `Config.Command` | `"breeding"` | Chat command to open the breeding menu |
| `Config.BreedingTime` | `100` | Seconds until breeding is complete and foal can be claimed |
| `Config.BabyGrowTime` | `300` | Seconds from birth until the foal becomes a full adult |
| `Config.Stables` | `valentine, blackwater` | Stable options shown in the claim dialog |
| `Config.BabyScale` | `0.55` | Ped scale applied to the foal at birth |
| `Config.AdultScale` | `1.0` | Ped scale applied when the horse reaches adulthood |
| `Config.AutoApplyGrowth` | `true` | Enables automatic scale application on spawn and nearby scan |
| `Config.AutoScanInterval` | `5000` | How often (ms) nearby horses are scanned for growth updates |
| `Config.GrowthRefreshInterval` | `30000` | How often (ms) tracked growing horses get a fresh server pull |
| `Config.AutoScanDistance` | `30.0` | Max radius (metres) for the nearby horse scanner |

---

## 💬 Commands

| Command | Who | Description |
|---|---|---|
| `/breeding` | Any player | Open the Horse Breeding menu |
| `/babysize` | Any player | Manually apply the correct scale to the horse you are currently mounted on |

---

## 🐴 Breeding Flow

```
1. Open /breeding
       │
       ▼
2. Select Male Horse (Gelding)
       │
       ▼
3. Select Female Horse (Mare)
       │
       ▼
4. Start Breeding  ──► Server validates ownership, gender & availability
       │                Baby model + gender randomly inherited from parents
       │                Timer begins (Config.BreedingTime)
       ▼
5. Wait for timer to complete
       │
       ▼
6. My Breedings ──► "Baby ready to claim"
       │
       ▼
7. Claim Foal ──► Enter a name + choose a stable
       │           Foal inserted into player_horses
       │           Growth timer begins (Config.BabyGrowTime)
       ▼
8. Foal spawns at BabyScale (0.55)
   and gradually grows toward AdultScale (1.0)
```

---

## 📈 Growth & Scale System

When a foal is claimed, the system records its `baby_birth_time` and `baby_adult_time` in the database.

The client runs two background threads:

**Auto-scanner** (every `Config.AutoScanInterval` ms):
- Fetches growth data for all your tracked horses in one server call
- Scans all nearby peds within `Config.AutoScanDistance` metres
- Detects horseid via state bags and decorators
- Applies the correct interpolated scale to each matching ped

**Growth refresher** (every `Config.GrowthRefreshInterval` ms):
- Re-queries the server for any tracked horse that hasn't reached adulthood yet
- Keeps scale perfectly in sync with real elapsed time

Scale is calculated as a linear interpolation between `BabyScale` and `AdultScale` based on how much of `BabyGrowTime` has elapsed:

```
scale = BabyScale + (AdultScale - BabyScale) × (ageSeconds / growTime)
```

---

## 🔗 Export API

Other resources can query horse growth data directly:

```lua
-- Returns a growth table for the given horseid
local growth = exports['ws-horsebreeding']:GetHorseGrowth(horseid)

-- growth table structure:
-- {
--   tracked     = true/false,   -- false if not bred via this system
--   isAdult     = true/false,
--   scale       = 0.55–1.0,
--   ageSeconds  = number,
--   growPercent = 0–100,
--   timeLeft    = seconds until adulthood,
-- }
```

---

## 🗄️ Database Schema

```sql
CREATE TABLE IF NOT EXISTS `horse_breedings` (
    `id`               INT AUTO_INCREMENT PRIMARY KEY,
    `citizenid`        VARCHAR(50)  NOT NULL,
    `male_horseid`     VARCHAR(20)  NOT NULL,
    `female_horseid`   VARCHAR(20)  NOT NULL,
    `male_model`       VARCHAR(50)  NOT NULL,
    `female_model`     VARCHAR(50)  NOT NULL,
    `baby_model`       VARCHAR(50)  DEFAULT NULL,   -- inherited from one parent
    `baby_gender`      VARCHAR(20)  DEFAULT NULL,   -- inherited from one parent
    `baby_name`        VARCHAR(255) DEFAULT NULL,   -- set at claim
    `baby_horseid`     VARCHAR(20)  DEFAULT NULL,   -- generated at claim
    `status`           VARCHAR(20)  DEFAULT 'breeding',  -- breeding | claimed
    `claimed`          TINYINT      DEFAULT 0,
    `started_at`       INT          DEFAULT NULL,   -- unix timestamp
    `finish_at`        INT          DEFAULT NULL,   -- unix timestamp (ready to claim)
    `baby_birth_time`  INT          DEFAULT NULL,   -- unix timestamp (claimed at)
    `baby_adult_time`  INT          DEFAULT NULL,   -- unix timestamp (fully grown)
    INDEX `idx_citizenid`  (`citizenid`),
    INDEX `idx_status`     (`status`),
    INDEX `idx_baby_id`    (`baby_horseid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
```

---

## 📡 Callbacks & Events Reference

### Server Callbacks

| Callback | Description |
|---|---|
| `yassino-horsebreeding:server:getMales` | Returns eligible male (Gelding) horses owned by the player |
| `yassino-horsebreeding:server:getFemales` | Returns eligible female (Mare) horses owned by the player |
| `yassino-horsebreeding:server:getMyBreedings` | Returns all breeding records for the player (active + past) |
| `yassino-horsebreeding:server:startBreeding` | Validates and starts a breeding between two selected horses |
| `yassino-horsebreeding:server:claimBaby` | Claims a finished foal, names it, assigns it to a stable |
| `yassino-horsebreeding:server:getHorseGrowth` | Returns growth data for a single horseid |
| `yassino-horsebreeding:server:getMyTrackedGrowth` | Returns bulk growth map for all the player's bred horses |

### Client Events

| Event | Description |
|---|---|
| `yassino-horsebreeding:client:applyHorseGrowth` | Triggers a growth fetch and scale application for a specific entity |

---

## 📁 File Structure

```
ws-horsebreeding/
├── client.lua          # ox_lib menus, growth scanner threads, scale logic
├── server.lua          # Callbacks, DB operations, growth calculations, export
├── config.lua          # Timing, stables, scale values, scan settings
├── sql.sql             # Database table definition
└── fxmanifest.lua      # Resource manifest
```

---

## 📝 Notes

- **Horse eligibility** — only horses with `active = 0` (stabled) that are not already in an active breeding are shown.
- **Horseid format** — 8-character uppercase alphanumeric IDs are generated at claim, collision-checked against both `player_horses` and `horse_breedings`.
- **Gender handling** — supports `male`, `Male`, `Gelding`, `gelding` for males and `female`, `Female`, `Mare`, `mare` for females — no DB schema changes needed.
- **Scale native** — uses `SetPedScale` with a `pcall` fallback to native hash `0xB2CE98EB3EB8A9B3` for maximum RedM compatibility.
- **Horseid detection** — reads state bags and a list of decorator keys (`horseid`, `horse_id`, `horseId`, `horse_horseid`, `rsg_horseid`) to find the horseid on any nearby ped.
- **Spawn hooks** — listens to 6 known rsg-horses spawn event names to apply scale immediately on horse load.

---

<div align="center">

Made with ❤️ by **wsscripts**

</div>
