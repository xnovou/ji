-- 护心骨：光专属物品。
-- 取出来那一刻光的上限就掉（200→99）、攻击回落；骨头交到别人手上时那个人受伤减免 20%。
-- 把骨头销毁（右键「收回」）之后上限才复原。

local assets =
{
    -- 自己编的单帧动画包（scml.exe 生成：build.bin + anim.bin + atlas-0.tex）
    -- 以前借原版 anim/bone_shards.zip，所以地上躺着一小堆碎骨
    Asset("ANIM", "anim/hikaru_bone.zip"),
}

-- 登记表挂在世界实体上：角色 prefab 与骨头 prefab 不在同一个沙盒，
-- 只有 TheWorld 是两边共用同一个对象的。

local function fn()
    local inst = CreateEntity()

    inst.entity:AddTransform()
    inst.entity:AddAnimState()
    inst.entity:AddNetwork()

    MakeInventoryPhysics(inst)

    inst.AnimState:SetBank("hikaru_bone")
    inst.AnimState:SetBuild("hikaru_bone")
    inst.AnimState:PlayAnimation("idle")

    inst.pickupsound = "rock"

    MakeInventoryFloatable(inst, "small", 0.15, 0.8)

    inst:AddTag("hikaru_bone")
    inst:AddTag("irreplaceable")   -- 猴子不感兴趣
    inst:AddTag("nocook")          -- 不会被当成食材
    -- 不加 fuel 组件 = 不可燃，扔进火里烧不掉

    -- 必须在 SetPristine 之前加：右键「收回」按钮要靠组件名注册，
    -- 两个端都得认得 hikarubone 这个名字
    inst:AddComponent("hikarubone")

    inst.entity:SetPristine()

    if not TheWorld.ismastersim then
        return inst
    end

    inst:AddComponent("inspectable")
    inst:AddComponent("inventoryitem")
    -- 图标不在这里设 atlasname / imagename：
    -- 默认的 GetImage() 会回落到 prefab 名 + ".tex"（即 hikaru_bone.tex），
    -- 图集则靠 modmain 里的 RegisterInventoryItemAtlas 查出来。
    -- 之前设了 atlasname，那条值要走网络变量，客户端拿到的 atlas 是空的，
    -- 结果就是格子占着但画不出图。

    MakeHauntableLaunch(inst)

    -- 登记到世界表
    local world = TheWorld
    if world ~= nil then
        if world.hikaru_bones == nil then
            world.hikaru_bones = {}
        end
        world.hikaru_bones[inst] = true

        inst:ListenForEvent("onremove", function()
            local w = TheWorld
            if w ~= nil and w.hikaru_bones ~= nil then
                w.hikaru_bones[inst] = nil
            end
        end)
    end

    return inst
end

return Prefab("hikaru_bone", fn, assets)
