-- 护心骨的持有逻辑：只有「别人」拿着才减伤 20%，光自己拿着不减。
-- 减伤走 health.externalabsorbmodifiers：它是 SourceModifierList 对象（不是普通表），
-- 必须用 SetModifier / RemoveModifier，直接写 table[key] 是无效的。
-- 公式在 health:DoDelta 里：伤害 × max(1 - absorb, 0)，所以传 0.2 = 减伤 20%。

local ABSORB_KEY = "hikaru_bone"
local ABSORB_VALUE = 0.2   -- 0.2 = 受伤乘 0.8

local HikaruBone = Class(function(self, inst)
    self.inst = inst

    -- 这个组件在 SetPristine 之前加，客户端也会有一份空的：
    -- 动作按钮要靠组件名注册，客户端不需要跑逻辑
    if not TheWorld.ismastersim then
        return
    end

    inst:ListenForEvent("onputininventory", function() self:Refresh() end)
    inst:ListenForEvent("ondropped", function() self:Refresh() end)
    inst:ListenForEvent("onremove", function() self:Clear() end)

    -- 箱子进出的情况没有稳定事件，靠轮询兜底（每秒一次，开销可以忽略）
    inst:DoPeriodicTask(1, function() self:Refresh() end)
end)

function HikaruBone:GetHolder()
    local inv = self.inst.components.inventoryitem
    return inv ~= nil and inv.owner or nil
end

function HikaruBone:Clear()
    local holder = self.holder
    self.holder = nil
    if holder == nil or holder.components == nil or holder.components.health == nil then
        return
    end
    local list = holder.components.health.externalabsorbmodifiers
    if list ~= nil and list.RemoveModifier ~= nil then
        list:RemoveModifier(self.inst, ABSORB_KEY)
    end
end

function HikaruBone:Refresh()
    local holder = self:GetHolder()

    if holder ~= self.holder then
        self:Clear()
        self.holder = holder
    end

    if holder == nil or holder.prefab == "hikaru" then
        return
    end

    local health = holder.components ~= nil and holder.components.health or nil
    local list = health ~= nil and health.externalabsorbmodifiers or nil
    if list ~= nil and list.SetModifier ~= nil then
        -- source 传骨头自己：骨头被删掉时 SourceModifierList 会自动清理
        list:SetModifier(self.inst, ABSORB_VALUE, ABSORB_KEY)
    end
end

return HikaruBone
