-- 失控值：0 ~ 100 的压力表，不显示数字，只靠状态和台词。
--
-- 涨幅：理智越低涨得越快；战斗中、快饿死时再加一点。
-- 回落：理智 >= 70% 且不在战斗时慢慢平息。
--
-- 分段：
--   0  ~ 30  平静
--   30 ~ 60  不安
--   60 ~ 90  边缘   —— 每 20 秒一次小范围失控爆发（半径 3 米 / 15 伤害）
--   90 ~ 100 临界
--   100      脱形   —— 15 秒：立刻扣当前血量 20%，期间每 1.5 秒一次 6 米 / 30 伤害
--                     结束之后失控值掉回 55，不会立刻二次触发
--
-- 伤害「敌我不分」：队友、随从、宠物全都吃。
-- 原版 DoAreaAttack 在非 PvP 服打不到玩家（combat_replica:IsValidTarget 里卡着
-- TheNet:GetPVPEnabled()），所以这里绕开它自己遍历：玩家直接走 health:DoDelta。

local MAX_LOSS = 100
local TICK = 0.5

-- 每秒涨幅 / 回落
local RATE = {
    BASE       = 0.18,   -- 什么都不干也会慢慢涨（不然平时永远停在 0，看不出来）
    SANITY_LOW = 0.20,   -- 理智 < 30%
    SANITY_MID = 0.08,   -- 理智 30% ~ 70%
    COMBAT     = 0.10,   -- 有攻击目标
    STARVING   = 0.10,   -- 饥饿 < 25%
}

local BAND_UNEASY = 30
local BAND_EDGE   = 60
local BAND_CRIT   = 90

-- 60 ~ 90 档的周期性爆发
local EDGE_INTERVAL = 20
local EDGE_RADIUS   = 3
local EDGE_DAMAGE   = 15

-- 100 档脱形
local UNRAVEL_TIME        = 15
local UNRAVEL_INTERVAL    = 1.5
local UNRAVEL_RADIUS      = 6
local UNRAVEL_DAMAGE      = 30
local UNRAVEL_HEALTH_COST = 0.2
-- 失控期间的移速倍率（1.2 = 快 20%）
local UNRAVEL_SPEED       = 1.2
-- 脱形结束后自控回到满（他会自己长回来）；不留残留，否则会一路连环崩
local LOSS_AFTER_UNRAVEL  = 0

-- 环图 953px 在 1 倍缩放下直径约 5.4 米，用来把「半径」换算成缩放
local RING_BASE_DIAMETER = 5.4

local function GetBand(v)
    if v >= MAX_LOSS then return 4 end
    if v >= BAND_CRIT then return 3 end
    if v >= BAND_EDGE then return 2 end
    if v >= BAND_UNEASY then return 1 end
    return 0
end

local function SpawnRing(inst, radius)
    local fx = SpawnPrefab("hikaru_fx_ring")
    if fx == nil then
        return
    end
    local x, y, z = inst.Transform:GetWorldPosition()
    fx.Transform:SetPosition(x, y, z)
    fx:SetFXScale((radius * 2) / RING_BASE_DIAMETER)
    fx:SetFXLife(1.4)
end

local function DoLossAttack(inst, radius, damage)
    local x, y, z = inst.Transform:GetWorldPosition()
    local ents = TheSim:FindEntities(x, y, z, radius, { "_combat" },
        { "INLIMBO", "FX", "NOCLICK", "DECOR", "playerghost", "structure", "wall" })

    for _, v in ipairs(ents) do
        if v ~= inst
            and v.components ~= nil
            and v.components.health ~= nil
            and not v.components.health:IsDead() then
            if v:HasTag("player") then
                -- 队友照样掉血：绕开 PVP 判定
                v.components.health:DoDelta(-damage, false, "hikaru_loss")
            elseif v.components.combat ~= nil then
                v.components.combat:GetAttacked(inst, damage)
            else
                v.components.health:DoDelta(-damage, false, "hikaru_loss")
            end
        end
    end
end

local HikaruLoss = Class(function(self, inst)
    self.inst = inst
    self.loss = 0
    self.band = 0
    self.unraveling = false
    self.edge_timer = 0

    inst:DoPeriodicTask(TICK, function() self:Tick(TICK) end)
    inst:ListenForEvent("death", function() self:OnDeath() end)
end)

function HikaruLoss:GetLoss()
    return self.loss
end

function HikaruLoss:SyncLoss()
    self.inst.hikaloss:set(self.loss)

    local band = GetBand(self.loss)
    if band ~= self.band then
        local old = self.band
        self.band = band
        self.inst:PushEvent("hikaru_loss_band", { band = band, old = old, loss = self.loss })
    end
end

function HikaruLoss:Tick(dt)
    local inst = self.inst
    if self.unraveling then
        return
    end

    local hp = inst.components.health
    if hp == nil or hp:IsDead() then
        return
    end

    local rate = RATE.BASE

    -- 理智
    local sanity = inst.components.sanity
    local sanity_percent = 1
    if sanity ~= nil and sanity.max > 0 then
        sanity_percent = sanity.current / sanity.max
    end
    if sanity_percent < 0.3 then
        rate = rate + RATE.SANITY_LOW
    elseif sanity_percent < 0.7 then
        rate = rate + RATE.SANITY_MID
    end

    -- 快饿死
    local hunger = inst.components.hunger
    if hunger ~= nil and hunger.max > 0 and hunger.current / hunger.max < 0.25 then
        rate = rate + RATE.STARVING
    end

    -- 正在打人 / 被打
    local combat = inst.components.combat
    if combat ~= nil and combat.target ~= nil and combat.target:IsValid() then
        rate = rate + RATE.COMBAT
    end

    -- 队友安抚那套删掉了：这套只往下掉，不会自己回
    self.loss = math.clamp(self.loss + rate * dt, 0, MAX_LOSS)

    -- 60 ~ 90 档：定时爆发
    if self.loss >= BAND_EDGE and self.loss < MAX_LOSS then
        self.edge_timer = self.edge_timer + dt
        if self.edge_timer >= EDGE_INTERVAL then
            self.edge_timer = 0
            self:EdgeBurst()
        end
    else
        self.edge_timer = 0
    end

    self:SyncLoss()

    if self.loss >= MAX_LOSS then
        self:StartUnravel()
    end
end

-- 60~90 档那次爆发（也留着手动调：components.hikaruloss:EdgeBurst()）
function HikaruLoss:EdgeBurst()
    DoLossAttack(self.inst, EDGE_RADIUS, EDGE_DAMAGE)
    SpawnRing(self.inst, EDGE_RADIUS)
end

-- 手动改失控值（调试用）：components.hikaruloss:SetLoss(100)
function HikaruLoss:SetLoss(v)
    self.loss = math.clamp(v, 0, MAX_LOSS)
    self.edge_timer = 0
    self:SyncLoss()
    if self.loss >= MAX_LOSS then
        self:StartUnravel()
    end
end

-- 把失控往上推（喝瓶装流体）：amount 是「loss 加多少」=「自控掉多少」
function HikaruLoss:AddLoss(amount)
    if self.unraveling then
        return
    end
    self.loss = math.clamp(self.loss + amount, 0, MAX_LOSS)
    self.edge_timer = 0
    self:SyncLoss()
    if self.loss >= MAX_LOSS then
        self:StartUnravel()
    end
end

-- 反方向（调试 / 以后可能有的安抚类道具）：amount 是「掉多少 loss」=「回多少自控」
function HikaruLoss:ReduceLoss(amount)
    if self.unraveling then
        return
    end
    self.loss = math.clamp(self.loss - amount, 0, MAX_LOSS)
    self.edge_timer = 0
    self:SyncLoss()
end

function HikaruLoss:StartUnravel()
    if self.unraveling then
        return
    end
    self.unraveling = true

    local inst = self.inst

    -- 失控期间跑得更快（用来扑人）
    if inst.components.locomotor ~= nil then
        inst.components.locomotor:SetExternalSpeedMultiplier(inst, "hikaru_unravel", UNRAVEL_SPEED)
    end

    local hp = inst.components.health
    if hp ~= nil and not hp:IsDead() then
        -- 立刻扣当前血量的 20%
        hp:DoDelta(-hp.currenthealth * UNRAVEL_HEALTH_COST, false, "hikaru_loss")
    end

    -- 身上的流体
    local fx = SpawnPrefab("hikaru_fx_fluid")
    if fx ~= nil then
        local x, y, z = inst.Transform:GetWorldPosition()
        fx.Transform:SetPosition(x, y, z)
        fx:SetFXScale(0.45)
        fx:SetFXLife(UNRAVEL_TIME)
        fx:SetFXTarget(inst)
        self.fluid_fx = fx
    end

    -- 每 1.5 秒一次大范围，initialdelay 给 0 = 立刻先来一下
    self.unravel_task = inst:DoPeriodicTask(UNRAVEL_INTERVAL, function()
        if inst:IsValid() and inst.components.health ~= nil and not inst.components.health:IsDead() then
            DoLossAttack(inst, UNRAVEL_RADIUS, UNRAVEL_DAMAGE)
            SpawnRing(inst, UNRAVEL_RADIUS)
        end
    end, 0)

    inst:DoTaskInTime(UNRAVEL_TIME, function()
        self:StopUnravel()
    end)
end

function HikaruLoss:StopUnravel()
    if not self.unraveling then
        return
    end
    self.unraveling = false

    if self.inst.components.locomotor ~= nil then
        self.inst.components.locomotor:RemoveExternalSpeedMultiplier(self.inst, "hikaru_unravel")
    end

    if self.unravel_task ~= nil then
        self.unravel_task:Cancel()
        self.unravel_task = nil
    end

    if self.fluid_fx ~= nil and self.fluid_fx:IsValid() then
        self.fluid_fx:Remove()
    end
    self.fluid_fx = nil

    self.loss = LOSS_AFTER_UNRAVEL
    self.edge_timer = 0
    self:SyncLoss()
end

function HikaruLoss:OnDeath()
    if self.inst.components.locomotor ~= nil then
        self.inst.components.locomotor:RemoveExternalSpeedMultiplier(self.inst, "hikaru_unravel")
    end
    if self.unraveling then
        if self.unravel_task ~= nil then
            self.unravel_task:Cancel()
            self.unravel_task = nil
        end
        if self.fluid_fx ~= nil and self.fluid_fx:IsValid() then
            self.fluid_fx:Remove()
        end
        self.fluid_fx = nil
        self.unraveling = false
    end
    self.loss = 0
    self.edge_timer = 0
    self:SyncLoss()
end

return HikaruLoss
