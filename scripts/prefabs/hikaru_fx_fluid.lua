-- 脱形流体：失控到底时从身体里涌出来的那团东西。
-- 单帧图 + 本地缓动：0.6 秒从小胀到满，贴合身体的「涌出来」。
-- 缩放目标走网络变量（服务器和客户端各跑一份缓动）。
-- 跟随走 Follower（跟帽子一样由服务器同步）。

local assets =
{
    Asset("ANIM", "anim/hikaru_fx_fluid.zip"),
}

local STEP = 0.05
local GROW_TIME = 0.6
-- 相对脚下的高度：0.7 大约在胸口，图从这儿往上长，正好盖到脸和头顶
local FX_Y_OFFSET = 0.7

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    inst:AddTag("FX")
    inst:AddTag("NOCLICK")
    inst:AddTag("DECOR")

    inst.AnimState:SetBank("hikaru_fx_fluid")
    inst.AnimState:SetBuild("hikaru_fx_fluid")
    inst.AnimState:PlayAnimation("idle", true)
    inst.AnimState:SetLayer(LAYER_WORLD)
    -- 画在他身后：sortorder 比人物低，人挡住它
    inst.AnimState:SetSortOrder(-1)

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
    -- 跟随某个实体（脱形时挂在光身上）。
    -- 不用 Follower：脱形那团的图是「底边在下、往上长」，挂到躯干符号上会飘。
    -- 改成每帧把位置摆到「他的胸口往上」这个高度，让它从脸/头顶后面涌出来。
    inst.SetFXTarget = function(self, target)
        if target == nil or not target:IsValid() then
            return self
        end
        self._target = target
        return self
    end

    inst.entity:SetPristine()

    -- 从小胀到满
    local elapsed = 0
    inst:DoPeriodicTask(STEP, function()
        elapsed = elapsed + STEP

        local target = inst._fxscale:value()
        if target <= 0 then
            target = 0.45
        end

        local g = math.min(elapsed / GROW_TIME, 1)
        g = 1 - (1 - g) * (1 - g)          -- ease-out
        local s = target * (0.25 + 0.75 * g)
        inst.Transform:SetScale(s, s, s)

        -- 跟着人走，并且抬高到脸/头顶那一截
        if inst._target ~= nil and inst._target:IsValid() then
            local x, y, z = inst._target.Transform:GetWorldPosition()
            inst.Transform:SetPosition(x, y + FX_Y_OFFSET, z)
        end

        -- 冒出来的同时由淡到实
        inst.AnimState:SetMultColour(1, 1, 1, math.clamp(g + 0.25, 0, 1))
    end)

    if not TheWorld.ismastersim then
        return inst
    end

    inst.persists = false
    inst:SetFXLife(15)

    return inst
end

return Prefab("hikaru_fx_fluid", fn, assets)
