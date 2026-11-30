-- Prime Void Hub | Elemental Powers Tycoon | v0.1.0
-- Adapted port: game logic only. UI, config, persistence, logging, Player ESP and
-- Anti-AFK are provided by the PVH kernel. PlaceId 10253248401, UniverseId 3754482795.
-- Ground truth: 10253248401.rbxlx + live read-only inspection (Giggle Inc).
local KERNEL_URL = "https://raw.githubusercontent.com/TheIndianVoid/prime-void-hub-storm-loader/main/PVH_PortKernel.lua"

local Players    = game:GetService("Players")
local RunService = game:GetService("RunService")
local VIM        = game:GetService("VirtualInputManager")
local RS         = game:GetService("ReplicatedStorage")
local LP         = Players.LocalPlayer

-- Mandatory PVH rule: ports run only through the universal Loader. If executed directly
-- (no loader sentinel), redirect to the main Loader.
do
    local env = (type(getgenv) == "function" and getgenv()) or _G
    if not env.PVH_LoaderActive then
        return loadstring(game:HttpGet("https://raw.githubusercontent.com/TheIndianVoid/prime-void-hub-storm-loader/main/Loader.lua"))()
    end
end

local fti = firetouchinterest
local fpp = fireproximityprompt

local function hrp() local c = LP.Character return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c = LP.Character return c and c:FindFirstChildOfClass("Humanoid") end
local function myTycoon()
    local t = workspace:FindFirstChild("Tycoons")
    return t and t:FindFirstChild(LP.Name)
end
local function dispatch(cmd, ...)
    local re = RS:FindFirstChild("RemoteEvent")
    if re and re:IsA("RemoteEvent") then
        local a = { ... }
        pcall(function() re:FireServer(cmd, table.unpack(a)) end)
    end
end
local function touch(part)
    local h = hrp()
    if h and part and fti then
        pcall(fti, h, part, 0)
        pcall(fti, h, part, 1)
    end
end
local function pivot(cf)
    local c = LP.Character
    if c then pcall(function() c:PivotTo(cf) end) end
end
local lastNotify = {}
local function notify(ctx, pt, en)
    local env = (type(getgenv) == "function" and getgenv()) or _G
    local lib = env.Library
    if type(lib) ~= "table" or type(lib.Notify) ~= "function" then return end
    local text = (ctx.config.language == "en-US") and en or pt
    local now = os.clock()
    if lastNotify[text] and now - lastNotify[text] < 5 then return end -- no spam of the same popup
    lastNotify[text] = now
    pcall(function() lib:Notify({ Title = "Elemental Powers Tycoon", Description = text, Time = 5 }) end)
end
local function moneyValue()
    local ls = LP:FindFirstChild("leaderstats")
    local m = ls and ls:FindFirstChild("Money")
    return m and m.Value or 0
end
local function allTools()
    local t = {}
    local bp = LP:FindFirstChild("Backpack")
    if bp then for _, x in ipairs(bp:GetChildren()) do if x:IsA("Tool") then t[#t + 1] = x end end end
    local c = LP.Character
    if c then for _, x in ipairs(c:GetChildren()) do if x:IsA("Tool") then t[#t + 1] = x end end end
    return t
end

local POWERS = {
    "Lava Katana","Lava Ball","Magma Fists","Lava Dash","Volcano Sentry","Magma Spikes","Nibiru",
    "Bone Scythe","Blaster","Bones Barrage","Flying Bone","Bone Surge","Twin Blasters","Judgement Blast",
    "Shadow Sword","Unseen Hands","Unseen Barrage","Dark Duo","Abyss","Dark Hold","Dark Arc",
    "Light Saber","Light Ball","Light Orbs","Blinding Light","Shooting Star","Light Speed","Light Beam",
    "Frost Staff","Frost Fire Ball","Frost Fire Bomb","Ice Disk","Snow Ball","Ultracold Aura","Ice Spikes",
    "Thunder Staff","Bolt","Barrage","Discharge","Flying Nimbus","Lightning Strike","Storm",
    "Tectonic Hammer","Stone Throw","Rocks Barrage","Large Boulder","Burrow","Stone Henge","Earth Spikes",
    "Fire Sword","Fire Ball","Fire Fly","Fire Bomb","Comet","Combust","Fire Shower",
    "Hyper Sword","Photon Blast","Twin-Photon Blast","Tesla Turret","Orbital","Tesseract","Hyper Slash",
    "Gravity Katana","Heavy Infliction","Tectonic Barrage","Gravity Orb","Tectonic Burst","Zero Gravity","Gravity Globe",
    "Time Scepter","Temporal Gate","Warp Barrage","Tempo Beam","Time Trap","Warp Bomb","Grand Clock",
    "Crystal Cleaver","Crystal Mine","Energy Crash","Energy Crown","Crystal Eruption","Energy Crystal","Crystal Surge",
    "Venom Blade","Poison Bullet","Acid Rain","Venom Stream","Hardened Venom","Poison Demon","Bubbling Venom",
    "Devil Sword","Evil Bullet","Fangs Barrage","Evil Flash","Demon Orb","Demon Lock","Dark Tsunami",
    "Space Gun","Blackhole Orb","Moon Splitter","Asteroid Belt","Meteor Jam","Cosmic Remote","Space Saucer",
    "Sonic Blaster","Sonic Barrage","Sonic Twister","Rebound Blast","Rebound Teleport","Sonic Boom",
    "Atlan's Trident","Jellyfish","Bubbles","Bubble Dash","Aqua Trident","Water Beam","Big Tsunami",
    "Cruel Sun","Rocket Launcher","Omega Slap",
}
local MODE_ALL = "Tudo ao redor / Everything"
-- Essential mode buys every cash pad EXCEPT the clearly optional ones (abilities, pets,
-- heal, lasers), so droppers, floors, walls, roof and the conveyor are all covered without
-- depending on each pad's exact name.
local NON_ESSENTIAL = { "ability", "pet", "heal", "laser", "power", "gamepass", "premium", "robux" }
local function isEssential(name)
    name = name:lower()
    for _, k in ipairs(NON_ESSENTIAL) do if name:find(k, 1, true) then return false end end
    return true
end
local function buttonPart(model)
    local part = model:FindFirstChild("Button")
    if part and part:IsA("BasePart") then return part end
    if model:IsA("BasePart") then return model end
    return model:FindFirstChildWhichIsA("BasePart", true)
end

local SLOT_KEYS = {
    Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five,
    Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine, Enum.KeyCode.Zero,
}
local bossSlot = 1

local features = {
    {
        id = "AutoUpgrade", pt = "Auto Upgrade", en = "Auto Upgrade",
        section = "Farm", side = "Left", interval = 0.4,
        -- Purchase is Touched-based and distance-gated server-side, so teleport to each pad.
        -- Only cash pads are bought: they carry a numeric Price attribute; Robux pads do not.
        run = function(ctx)
            local ty = myTycoon()
            local buttons = ty and ty:FindFirstChild("Buttons")
            if not buttons then return end
            local h = hrp()
            if not h then return end
            local essential = ctx.config.UpgradeMode ~= MODE_ALL
            local origin = h.CFrame
            local moved = false
            for _, b in ipairs(buttons:GetChildren()) do
                if not ctx.alive() or not ctx.config.AutoUpgrade then break end
                local price = b:GetAttribute("Price")
                local isCash = type(price) == "number" and price > 0
                if isCash and moneyValue() >= price and ((not essential) or isEssential(b.Name)) then
                    local part = buttonPart(b)
                    if part then
                        pivot(CFrame.new(part.Position + Vector3.new(0, 3, 0)))
                        task.wait(0.08)
                        touch(part)
                        moved = true
                        task.wait(0.05)
                    end
                end
            end
            if moved and hrp() then pivot(origin) end
        end,
    },
    {
        id = "CollectBalloons", pt = "Coletar baloes de dinheiro", en = "Collect money balloons",
        section = "Farm", side = "Left", interval = 1,
        run = function(ctx)
            local h = hrp() if not h then return end
            local origin = h.CFrame
            local function sweep(container)
                if not container then return end
                for _, item in ipairs(container:GetChildren()) do
                    if not ctx.alive() or not ctx.config.CollectBalloons then break end
                    local prompt = item:FindFirstChildWhichIsA("ProximityPrompt", true)
                    local part = (item:IsA("BasePart") and item)
                        or item:FindFirstChild("Crate") or item:FindFirstChild("Balloon")
                        or item:FindFirstChildWhichIsA("BasePart", true)
                    if part then
                        pivot(CFrame.new(part.Position))
                        task.wait(0.12)
                        if prompt then pcall(function() prompt.HoldDuration = 0 end); if fpp then pcall(fpp, prompt) end end
                        touch(part)
                        if VIM then pcall(function()
                            VIM:SendKeyEvent(true, Enum.KeyCode.E, false, game)
                            VIM:SendKeyEvent(false, Enum.KeyCode.E, false, game)
                        end) end
                        task.wait(0.06)
                    end
                end
            end
            sweep(workspace:FindFirstChild("BalloonCrate"))
            local tr = workspace:FindFirstChild("Treasure")
            sweep(tr and tr:FindFirstChild("Chests"))
            if hrp() then pivot(origin) end
        end,
    },
    {
        id = "AutoCollectCash", pt = "Auto coletar notas no chao", en = "Auto collect ground cash",
        section = "Farm", side = "Right", interval = 0.5,
        -- Dollar pickups are distance-gated too, so teleport to each note. Stays idle (no
        -- teleport) when nothing is on the ground. Also grabs boss death drops.
        run = function(ctx)
            -- Only map drops (Dollar parts, e.g. boss death drops). The dropper/conveyor
            -- packages in workspace.Ignore are not player-collectable, so they are skipped.
            local notes = {}
            for _, d in ipairs(workspace:GetChildren()) do
                if d.Name == "Dollar" and d:IsA("BasePart") then notes[#notes + 1] = d end
            end
            if #notes == 0 then return end
            local h = hrp() if not h then return end
            local origin = h.CFrame
            for _, n in ipairs(notes) do
                if not ctx.alive() or not ctx.config.AutoCollectCash then break end
                if n.Parent then
                    pivot(CFrame.new(n.Position))
                    task.wait(0.05)
                    touch(n)
                end
            end
            if hrp() then pivot(origin) end
        end,
    },
    {
        id = "AutoCollectBase", pt = "Auto coletar renda da base", en = "Auto collect base income",
        section = "Farm", side = "Right", interval = 2,
        -- Stored dropper income is claimed by standing on Collector.Collect; it needs a real
        -- dwell to register (verified: ~0.5s). The Screen shows the pending amount, so only
        -- act when it is > 0 to avoid teleporting for nothing.
        run = function(ctx)
            local ty = myTycoon()
            local aux = ty and ty:FindFirstChild("Auxiliary")
            local col = aux and aux:FindFirstChild("Collector")
            local collect = col and col:FindFirstChild("Collect")
            local h = hrp()
            if not (collect and collect:IsA("BasePart") and h) then return end
            local screen = col:FindFirstChild("Screen")
            local lbl = screen and screen:FindFirstChildWhichIsA("TextLabel", true)
            local pending = lbl and tonumber((lbl.Text:gsub("%D", ""))) or 0
            if pending <= 0 then return end
            -- The collector only pays out on a real Touched, which needs movement onto the
            -- pad (verified: standing still does nothing; stepping on it claims the income).
            local base = collect.Position
            local origin = h.CFrame
            pivot(CFrame.new(base + Vector3.new(6, 3, 0)))
            task.wait(0.2)
            pivot(CFrame.new(base + Vector3.new(0, 3, 0)))
            task.wait(0.2)
            pivot(CFrame.new(base + Vector3.new(1.5, 3, 0)))
            task.wait(0.15)
            pivot(CFrame.new(base + Vector3.new(0, 3, 0)))
            task.wait(0.35)
            touch(collect)
            task.wait(0.2)
            if hrp() then pivot(origin) end
        end,
    },
    {
        id = "AutoControlPoint", pt = "Auto Control Point (Rei)", en = "Auto Control Point (King)",
        section = "Farm", side = "Left", interval = 2,
        run = function(ctx)
            local cp = workspace:FindFirstChild("Control_Point")
            local point = cp and cp:FindFirstChild("Point")
            local h = hrp()
            if not (cp and point and h) then return end
            if cp:GetAttribute("Owner") ~= LP.Name then
                local origin = h.CFrame
                local guard = 0
                while ctx.alive() and ctx.config.AutoControlPoint
                    and cp:GetAttribute("Owner") ~= LP.Name and guard < 300 do
                    pivot(point.CFrame + Vector3.new(0, 4, 0))
                    guard += 1
                    RunService.Heartbeat:Wait()
                end
                if hrp() then pivot(origin) end
            end
        end,
    },
    {
        id = "AutoAttackBoss", pt = "Auto atacar boss", en = "Auto attack boss",
        section = "Combat", side = "Left", interval = 0.3,
        -- Floats above the boss, expands its hitbox invisibly, then equips each weapon by its
        -- hotbar number (1-0) and clicks, cycling through the whole inventory. Combat damage is
        -- server-side, so this is best-effort.
        run = function(ctx)
            local tools = allTools()
            if #tools == 0 then
                notify(ctx, "Equipe uma arma primeiro.", "Equip a weapon first.")
                return
            end
            local boss
            for _, m in ipairs(workspace:GetDescendants()) do
                if m:IsA("Model") and m:GetAttribute("Title") and m:FindFirstChildOfClass("Humanoid") then boss = m break end
            end
            if not boss then boss = workspace:FindFirstChild("Boss") end
            local root = boss and (boss.PrimaryPart or boss:FindFirstChild("HumanoidRootPart"))
            local h = hrp()
            if not (root and h) then return end
            -- Float high and expand the boss hitbox (invisible) so attacks connect from above
            -- while the boss cannot reach the character. Server-side ranged attacks may still hit.
            pcall(function()
                if root.Size.X < 45 then root.Size = Vector3.new(45, 45, 45); root.Transparency = 1; root.CanCollide = false end
            end)
            pivot(root.CFrame * CFrame.new(0, 24, 0))
            if not VIM then return end
            local slots = math.min(#tools, 10)
            if bossSlot > slots then bossSlot = 1 end
            local key = SLOT_KEYS[bossSlot]
            bossSlot += 1
            pcall(function()
                VIM:SendKeyEvent(true, key, false, game); task.wait(0.03); VIM:SendKeyEvent(false, key, false, game)
            end)
            task.wait(0.05)
            local cam = workspace.CurrentCamera
            local vx, vy = 400, 300
            if cam then vx = cam.ViewportSize.X / 2; vy = cam.ViewportSize.Y / 2 end
            pcall(function()
                VIM:SendMouseButtonEvent(vx, vy, 0, true, game, 1); task.wait(0.03); VIM:SendMouseButtonEvent(vx, vy, 0, false, game, 1)
            end)
        end,
    },
    {
        id = "EquipPickedSpell", pt = "Equipar magia escolhida", en = "Equip picked spell",
        section = "Spells", side = "Left", interval = 2,
        run = function(ctx)
            local name = ctx.config.SpellPick
            if type(name) == "string" and #name > 0 then dispatch("equip_mystery_spell", name) end
        end,
    },
    {
        id = "EquipAllSpells", pt = "Equipar todas as magias", en = "Equip all spells",
        section = "Spells", side = "Left", interval = 6,
        -- Fire the whole list in one burst (no per-spell delay).
        run = function(ctx)
            for _, name in ipairs(POWERS) do
                if not ctx.alive() or not ctx.config.EquipAllSpells then break end
                dispatch("equip_mystery_spell", name)
            end
        end,
    },
    {
        id = "AutoRebirth", pt = "Auto Rebirth (base propria)", en = "Auto Rebirth (own base)",
        section = "Rebirth", side = "Left", interval = 4,
        run = function(ctx)
            local ty = myTycoon()
            if not ty then return end
            local aux = ty:FindFirstChild("Auxiliary") or ty
            for _, d in ipairs(aux:GetDescendants()) do
                if d:IsA("ProximityPrompt") and tostring(d.Name .. d.ActionText):lower():find("rebirth") then
                    pcall(function() d.HoldDuration = 0 end)
                    if fpp then pcall(fpp, d) end
                    ctx.log("REBIRTH", "fired rebirth prompt on own base")
                elseif d:IsA("BasePart") and d.Name:lower():find("rebirth") then
                    touch(d)
                    ctx.log("REBIRTH", "touched rebirth part on own base")
                end
            end
        end,
    },
}

local options = {
    {
        id = "UpgradeMode", kind = "Dropdown", pt = "Modo de upgrade", en = "Upgrade mode",
        section = "Farm", side = "Left", dependsOn = "AutoUpgrade",
        values = { "Essencial: droppers/paredes/esteira", MODE_ALL },
        default = "Essencial: droppers/paredes/esteira",
    },
    { id = "SpellPick", kind = "Dropdown", pt = "Magia", en = "Spell",
        section = "Spells", side = "Left", values = POWERS, default = POWERS[1] },
    { id = "WalkSpeed", kind = "Slider", pt = "Velocidade", en = "Walk speed",
        section = "Movement", side = "Left", min = 16, max = 300, rounding = 0, default = 16 },
}

local movementFeatures = {
    { id = "InfiniteJump", pt = "Pulo infinito", en = "Infinite jump", section = "Movement", side = "Left" },
    { id = "Noclip", pt = "Noclip", en = "Noclip", section = "Movement", side = "Left" },
    { id = "InstantInteract", pt = "Interacao instantanea", en = "Instant interact", section = "Movement", side = "Right" },
}
for _, mf in ipairs(movementFeatures) do
    mf.interval = 5
    mf.run = function() end
    features[#features + 1] = mf
end

local spec = {
    name = "Elemental Powers Tycoon",
    placeId = 10253248401,
    universeId = 3754482795,
    slug = "Elemental_Powers_Tycoon",
    prefix = "PVHEPT_",
    version = "v0.1.0",
    gameTabPT = "Funcoes",
    gameTabEN = "Features",
    features = features,
    options = options,
    tips = {
        { "Upgrade teleporta ate cada pad e ignora pads de Robux (so compra com $ do jogo).", "Auto Upgrade teleports to each pad and ignores Robux pads (buys with in-game $ only)." },
        { "Auto coletar notas e renda da base precisam de teleporte: o jogo checa distancia.", "Ground cash and base income need teleport: the game distance-checks pickups." },
        { "Auto atacar boss equipa cada arma pelo numero (1-0) e clica; equipe uma antes.", "Auto attack boss equips each weapon by number (1-0) and clicks; equip one first." },
    },
    setup = function(ctx)
        local cfg = ctx.config
        local env = (type(getgenv) == "function" and getgenv()) or _G
        local stepped
        stepped = RunService.Stepped:Connect(function()
            if not ctx.alive() then stepped:Disconnect() return end
            if cfg.Noclip then
                local c = LP.Character
                if c then for _, p in ipairs(c:GetDescendants()) do
                    if p:IsA("BasePart") and p.CanCollide then p.CanCollide = false end
                end end
            end
            if cfg.WalkSpeed and cfg.WalkSpeed ~= 16 then
                local hu = hum()
                if hu and hu.WalkSpeed ~= cfg.WalkSpeed then hu.WalkSpeed = cfg.WalkSpeed end
            end
        end)
        local jump
        jump = game:GetService("UserInputService").JumpRequest:Connect(function()
            if not ctx.alive() then jump:Disconnect() return end
            if cfg.InfiniteJump then
                local hu = hum()
                if hu then hu:ChangeState(Enum.HumanoidStateType.Jumping) end
            end
        end)
        task.spawn(function()
            while ctx.alive() do
                task.wait(0.4)
                if cfg.InstantInteract then
                    for _, pr in ipairs(workspace:GetDescendants()) do
                        if pr:IsA("ProximityPrompt") and pr.HoldDuration ~= 0 then
                            pcall(function() pr.HoldDuration = 0 end)
                        end
                    end
                end
                local opt = env.Options and env.Options[spec.prefix .. "UpgradeMode"]
                if opt then
                    pcall(function() if type(opt.SetVisible) == "function" then opt:SetVisible(cfg.AutoUpgrade == true) end end)
                end
            end
        end)
        ctx.log("BOOT", "EPT port setup complete; features=" .. tostring(#features))
    end,
    check = function()
        local n = 0
        if RS:FindFirstChild("RemoteEvent") then n += 1 end
        if workspace:FindFirstChild("Tycoons") then n += 1 end
        if myTycoon() then n += 1 end
        local ty = myTycoon()
        if ty and ty:FindFirstChild("Buttons") then n += 1 end
        if workspace:FindFirstChild("BalloonCrate") then n += 1 end
        if workspace:FindFirstChild("Control_Point") then n += 1 end
        return n
    end,
}

local ok, kernel = pcall(function()
    return loadstring(game:HttpGet(KERNEL_URL .. "?t=" .. tostring(os.time())))()
end)
if not ok or type(kernel) ~= "function" then
    error("[PVH EPT] kernel unavailable: " .. tostring(kernel), 0)
end
return kernel(spec)
