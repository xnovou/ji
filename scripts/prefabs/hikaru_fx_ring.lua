-- 失控环：贴地的范围伤害圈（敌我不分）。
-- 单帧图 + 本地缓动：0.55 秒从中心撑开 → 停 0.35 秒 → 0.45 秒淡出。
-- 缓动在服务器和客户端各跑一份（时间轴一样），不用同步每帧的缩放和透明度。
-- 目标大小仍走网络变量，客户端才知道这次是半径 3 还是 6。

local assets =
{
    Asset("ANIM", "anim/hikaru_fx_ring.zip"),
}

local STEP = 0.05
local GROW_TIME = 0.55
local HOLD_TIME = 0.35
local FADE_TIME = 0.45

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst:AddTag("DECOR")

    inst.AnimState:SetBank("hikaru_fx_ring")
    inst.AnimState:SetBuild("hikaru_fx_ring")
    inst.AnimState:PlayAnimation("idle")
    inst.AnimState:SetLayer(LAYER_WORLD_BACKGROUND)
    inst.AnimState:SetSortOrder(1)
    inst.AnimState:SetMultColour(1, 1, 1, 0)

    inst._fxscale = net_float(inst.GUID, "hikaru_fx_scale", "hikaru_fx_scaledirty")

    inst.SetFXScale = function(self, s)
        if TheNet:GetIsServer() then
            self._fxscale:set(s)
        end
        return self
    end
    inst.SetFXLife = function(self, t)
        if self._life_task ~= nil then
            self._life_task:Cancel()
            self._life_task = nil
        end
        if t ~= nil then
            self._life_task = self:DoTaskInTime(t, function() self:Remove() end)
        end
        return self
    end

    inst.entity:SetPristine()

    -- 撑开 + 淡出
    local elapsed = 0
    inst:DoPeriodicTask(STEP, function()
        elapsed = elapsed + STEP

        local target = inst._fxscale:value()
        if target <= 0 then
            target = 1
        end

        local g = math.min(elapsed / GROW_TIME, 1)
        g = 1 - (1 - g) * (1 - g)          -- ease-out
        local s = target * (0.25 + 0.75 * g)
        inst.Transform:SetScale(s, s, s)

        local a = math.min(elapsed / 0.12, 1)
        local fade_start = GROW_TIME + HOLD_TIME
        if elapsed > fade_start then
            a = math.clamp(1 - (elapsed - fade_start) / FADE_TIME, 0, 1)
        end
        inst.AnimState:SetMultColour(1, 1, 1, a)
    end)

    if not TheWorld.ismastersim then
        return inst
    end

    inst.persists = false
    inst:SetFXLife(GROW_TIME + HOLD_TIME + FADE_TIME)

    return inst
end

return Prefab("hikaru_fx_ring", fn, assets)
