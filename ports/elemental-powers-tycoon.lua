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
-- (no loader sentinel), redirect to the main Loader, which identifies the game and runs
-- the port properly. Holds even in test phase.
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

-- Touch a part from the character regardless of distance (no movement). Used for cash
-- pickups and prompts whose server handler is Touched-based and not distance-gated.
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

-- Obsidian notification in the top corner, like the other PVH ports.
local function notify(ctx, pt, en)
    local env = (type(getgenv) == "function" and getgenv()) or _G
    local lib = env.Library
    if type(lib) ~= "table" or type(lib.Notify) ~= "function" then return end
    local text = (ctx.config.language == "en-US") and en or pt
    pcall(function() lib:Notify({ Title = "Elemental Powers Tycoon", Description = text, Time = 5 }) end)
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
local REBIRTH_SPELLS = {
    "Dark Flames","Draedron's Tech","Yoru","Plasma Orbs","Red Saucer","Undead Staff","Froststep",
    "Crystal Mirror","The Void","Missile Volly","Elysian Beam","Bubble Flail","Poison Serpent","Sonar",
}
local MODE_ALL = "Tudo ao redor / Everything"

-- Essential-mode buys everything a dropper chain needs: droppers, floors, walls, roof and
-- the conveyor/belt. Other pads (abilities, pets, heal, lasers) are left to "Everything".
local ESSENTIAL = { "dropper", "floor", "wall", "roof", "conveyor", "belt", "upgrade" }
local function isEssential(name)
    name = name:lower()
    for _, k in ipairs(ESSENTIAL) do if name:find(k, 1, true) then return true end end
    return false
end
local function buttonPart(model)
    local part = model:FindFirstChild("Button")
    if part and part:IsA("BasePart") then return part end
    if model:IsA("BasePart") then return model end
    return model:FindFirstChildWhichIsA("BasePart", true)
end

local bossToolIdx = 1

local features = {
    {
        id = "AutoUpgrade", pt = "Auto Upgrade", en = "Auto Upgrade",
        section = "Farm", side = "Left", interval = 0.4,
        -- Purchase is Touched-based and distance-gated server-side (streaming is off), so
        -- teleport to each pad, touch, then restore. Distance no longer matters.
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
                if (not essential) or isEssential(b.Name) then
                    local part = buttonPart(b)
                    if part then
                        pivot(CFrame.new(part.Position))
                        task.wait(0.07)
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
        id = "AutoCollectCash", pt = "Auto coletar dinheiro", en = "Auto collect cash",
        section = "Farm", side = "Right", interval = 0.4,
        -- No teleport: Dollar pickups are Touched-based, so fire the touch at distance.
        -- Also collects boss death drops (Dollar parts). Idle (no move) when nothing is down.
        run = function(ctx)
            for _, d in ipairs(workspace:GetChildren()) do
                if not ctx.alive() or not ctx.config.AutoCollectCash then break end
                if d.Name == "Dollar" and d:IsA("BasePart") then touch(d) end
            end
            local ig = workspace:FindFirstChild("Ignore")
            if ig then
                for _, p in ipairs(ig:GetChildren()) do
                    if not ctx.alive() or not ctx.config.AutoCollectCash then break end
                    if p:IsA("BasePart") and p:FindFirstChild("BillboardGui") then touch(p) end
                end
            end
        end,
    },
    {
        id = "AutoControlPoint", pt = "Auto Control Point (Rei)", en = "Auto Control Point (King)",
        section = "Farm", side = "Right", interval = 2,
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
        section = "Combat", side = "Left", interval = 0.35,
        -- Floats high above the boss (out of reach), expands the boss hitbox invisibly so
        -- attacks connect, and cycles every weapon/ability in the inventory (round-robin,
        -- so a tool on cooldown is skipped on the next tick). Combat damage is server-side,
        -- so this is best-effort.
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
            pcall(function()
                if root.Size.X < 60 then
                    root.Size = Vector3.new(60, 60, 60)
                    root.Transparency = 1
                    root.CanCollide = false
                end
            end)
            pivot(root.CFrame * CFrame.new(0, 16, 0))
            local hu = hum()
            if hu then
                if bossToolIdx > #tools then bossToolIdx = 1 end
                local tool = tools[bossToolIdx]
                bossToolIdx += 1
                pcall(function() hu:EquipTool(tool) end)
                pcall(function() tool:Activate() end)
            end
        end,
    },
    {
        id = "NoCooldown", pt = "Sem cooldown (experimental)", en = "No cooldown (experimental)",
        section = "Combat", side = "Right", interval = 0.3,
        -- Best-effort: zero any cooldown/debounce value or attribute on your tools each tick.
        run = function(ctx)
            for _, tool in ipairs(allTools()) do
                for _, name in ipairs({ "Cooldown", "CoolDown", "Debounce", "Cd" }) do
                    pcall(function() if tool:GetAttribute(name) ~= nil then tool:SetAttribute(name, 0) end end)
                    local v = tool:FindFirstChild(name)
                    if v and (v:IsA("NumberValue") or v:IsA("IntValue") or v:IsA("BoolValue")) then
                        pcall(function() v.Value = (v:IsA("BoolValue") and false) or 0 end)
                    end
                end
            end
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
        section = "Spells", side = "Left", interval = 8,
        run = function(ctx)
            for _, name in ipairs(POWERS) do
                if not ctx.alive() or not ctx.config.EquipAllSpells then break end
                dispatch("equip_mystery_spell", name)
                task.wait(0.08)
            end
        end,
    },
    {
        id = "EquipRebirthSpell", pt = "Equipar magia de rebirth", en = "Equip rebirth spell",
        section = "Spells", side = "Right", interval = 2,
        run = function(ctx)
            local name = ctx.config.RebirthSpellPick
            if type(name) == "string" and #name > 0 then dispatch("equip_rebirth_spell", name) end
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
    { id = "RebirthSpellPick", kind = "Dropdown", pt = "Magia de rebirth", en = "Rebirth spell",
        section = "Spells", side = "Right", values = REBIRTH_SPELLS, default = REBIRTH_SPELLS[1] },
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
        { "Upgrade teleporta ate cada pad pra comprar a qualquer distancia.", "Auto Upgrade teleports to each pad to buy at any distance." },
        { "Auto coletar dinheiro pega sem teleportar e so age quando ha dinheiro no chao.", "Auto collect cash grabs without teleporting and only acts when cash is down." },
        { "Rebirth age so na SUA base, auto-detectado.", "Rebirth acts only on YOUR base, auto-detected." },
        { "Auto atacar boss usa TODAS as armas do inventario; equipe uma antes.", "Auto attack boss cycles ALL inventory weapons; equip one first." },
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
                -- Show the upgrade-mode dropdown only while Auto Upgrade is on (best-effort;
                -- the control stays visible if the UI library exposes no visibility setter).
                local opt = env.Options and env.Options[spec.prefix .. "UpgradeMode"]
                if opt then
                    local want = cfg.AutoUpgrade == true
                    pcall(function() if type(opt.SetVisible) == "function" then opt:SetVisible(want) end end)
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
