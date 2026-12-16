-- 瓶装流体：光自己的冒险家专属品。
-- 做法是「从自己身上接一瓶」——制作时扣 5 点当前血量（不是扣上限，用的是官方
-- CHARACTER_INGREDIENT.HEALTH，builder 内部就是 health:DoDelta(-5)）。
-- 可以堆叠、可以吃；喝下去只做一件事：把失控值往上推（自控往下掉）——
-- 他就是靠这个在开打前把自己推到临界。
-- 对别的角色没用（他们没有 hikaruloss 组件），但谁都能喝。

local assets =
{
    Asset("ANIM", "anim/hikaru_fluid.zip"),
}

-- 一瓶把失控推高多少（内部是 loss 加多少）
local LOSS_GAIN = 20
-- 一口的堆叠上限
local MAX_STACK = 20

local function OnEaten(inst, eater)
    if eater ~= nil and eater.components ~= nil and eater.components.hikaruloss ~= nil then
        eater.components.hikaruloss:AddLoss(LOSS_GAIN)
    end
end

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)

    inst.AnimState:SetBank("hikaru_fluid")
    inst.AnimState:SetBuild("hikaru_fluid")
    inst.AnimState:PlayAnimation("idle")

    inst.pickupsound = "bottle"

    MakeInventoryFloatable(inst, "small", 0.1, 0.8)

    inst:AddTag("hikaru_fluid")
    inst:AddTag("irreplaceable")

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")

    inst:AddComponent("stackable")
    inst.components.stackable.maxsize = MAX_STACK

    inst:AddComponent("edible")
    inst.components.edible.foodtype = FOODTYPE.VEGGIE
    inst.components.edible.healthvalue = 0
    inst.components.edible.hungervalue = 0
    inst.components.edible.sanityvalue = 0
    inst.components.edible:SetOnEatenFn(OnEaten)

    MakeHauntableLaunch(inst)

    return inst
end

return Prefab("hikaru_fluid", fn, assets)
