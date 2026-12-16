-- 光 / Hikaru —— 角色 prefab

local MakePlayerCharacter = require("prefabs/player_common")

local assets =
{
    Asset("SCRIPT", "scripts/prefabs/player_common.lua"),
}

local prefabs = {}
local start_inv = {}

-- 基础数值
local BASE_MAX_HEALTH = 200
local DMG_NORMAL = 1.35
local DMG_CRIPPLED = 1.00

-- 自愈：他会自己长回来。
-- 完整时 1 点 / 4 秒 = 每分钟 15 点，从空血长满 200 约 13 分钟。
-- 骨头在外面时（残缺）不是停，而是「扣一半、回一半」：
-- 上限只剩一半，回复速度也减半 → 0.5 点 / 4 秒。
local REGEN_AMOUNT = 1
local REGEN_PERIOD = 4
local REGEN_CRIPPLED_SCALE = 0.5

-- 生命上限的扣除完全走官方 penalty（配方材料里的 CHARACTER_INGREDIENT.MAX_HEALTH，
-- 内部是 health:DeltaPenalty），这里不再自己改 maxhealth，只负责三件事：
--   1. 骨头在外面时攻击回落
--   2. 骨头被销毁后自动把攻击恢复（上限由「收回」动作减回去）
--   3. 自愈速度跟着状态走：完整 100%，残缺 50%
local function sync_body(inst, crippled)
    if inst.components.combat ~= nil then
        inst.components.combat.damagemultiplier = crippled and DMG_CRIPPLED or DMG_NORMAL
    end

    local hp = inst.components.health
    if hp ~= nil then
        local want_amount = crippled and REGEN_AMOUNT * REGEN_CRIPPLED_SCALE or REGEN_AMOUNT
        -- 只在速率真的变了才动再生任务：StartRegen 会重排计时器，
        -- 每 0.5 秒调一次就等于永远不回血。
        if want_amount ~= inst._hikaru_regen_amount then
            inst._hikaru_regen_amount = want_amount
            hp:StartRegen(want_amount, REGEN_PERIOD)
        end
    end
end

local function common_postinit(inst)
    inst:AddTag("hikaru")

    -- 失控值：服务器算，客户端只读（状态栏图标要用）。
    -- netvar 必须建在 SetPristine 之前，也就是这里。
    inst.hikaloss = net_float(inst.GUID, "hikaru_loss", "hikaru_lossdirty")

    -- bank 与 build 由 player_common 统一设置：
    -- bank 固定是 "wilson"（游戏自带的整套人物动作），build 取 prefab 名 "hikaru"。
    -- 外形包在 anim/hikaru.zip（只有 build.bin + atlas）。
end

local function master_postinit(inst)
    inst.starting_inventory = start_inv

    -- 三条基础属性
    inst.components.health:SetMaxHealth(BASE_MAX_HEALTH)
    inst.components.hunger:SetMax(150)
    inst.components.sanity:SetMax(200)

    inst.components.combat.damagemultiplier = DMG_NORMAL

    -- 出生即完整，满速自愈
    inst._hikaru_regen_amount = REGEN_AMOUNT
    inst.components.health:StartRegen(REGEN_AMOUNT, REGEN_PERIOD)

    -- 失控值（0~100）：理智低、战斗、快饿死时涨，平静时落
    inst:AddComponent("hikaruloss")

    -- 骨头是否存在是唯一依据：
    --   骨头不存在        → 完整，攻击 1.35
    --   骨头在任何地方    → 残缺，攻击 1.00（上限已经由制作时扣掉了）
    -- 登记表挂在 TheWorld 上：角色和骨头两个 prefab 沙盒不共享 require 缓存，
    -- 只有世界实体是两边共用同一张表。
    inst:DoPeriodicTask(0.5, function(inst)
        local world = TheWorld
        local bones = world ~= nil and world.hikaru_bones or nil
        local crippled = false
        if bones ~= nil then
            for bone in pairs(bones) do
                if bone:IsValid() then
                    crippled = true
                else
                    bones[bone] = nil   -- 顺手清掉已经没了的实例
                end
            end
        end
        sync_body(inst, crippled)
    end)
end

return MakePlayerCharacter("hikaru", prefabs, assets, common_postinit, master_postinit, start_inv)
