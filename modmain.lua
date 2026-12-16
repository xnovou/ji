-- 光 / Hikaru —— 角色 mod 主文件

-- 注意：mod 环境的注入规则是反过来的，别混：
--   STRINGS → 必须走 GLOBAL.STRINGS（直接写 STRINGS 是 nil）
--   AddModCharacter → 必须直接调用（写成 GLOBAL.AddModCharacter 会报"未声明"）
local G = GLOBAL
local STRINGS = G.STRINGS

PrefabFiles = { "hikaru", "hikaru_bone", "hikaru_fluid", "hikaru_fx_ring", "hikaru_fx_fluid" }

-- 头像素材（角色选择界面的椭圆肖像、玩家头像、幽灵头像）
-- 缺这几张会让选人界面直接报 "Could not find an asset matching bigportraits/hikaru.xml"
Assets =
{
    -- 角色外形包（只有 build.bin + atlas-0.tex，动作借用游戏自带的 wilson bank）
    Asset("ANIM", "anim/hikaru.zip"),

    -- 失控特效：贴地范围环 + 脱形流体（都是 scml.exe 编的单帧包）
    Asset("ANIM", "anim/hikaru_fx_ring.zip"),
    Asset("ANIM", "anim/hikaru_fx_fluid.zip"),
    Asset("ANIM", "anim/hikaru_loss_meter.zip"),

    -- 失控值的状态栏图标（64×64，画在圆环最上层）
    Asset("ATLAS", "images/hikaru_loss_orb.xml"),

    Asset("ATLAS", "bigportraits/hikaru.xml"),
    Asset("ATLAS", "bigportraits/hikaru_none.xml"),
    Asset("ATLAS", "images/avatars/avatar_hikaru.xml"),
    Asset("ATLAS", "images/avatars/avatar_ghost_hikaru.xml"),

    -- 护心骨的物品图标（64×64 —— 原版物品栏图标的规格，做成 128 会撑破格子）
    Asset("ATLAS", "images/inventoryimages/hikaru_bone.xml"),

    -- 瓶装流体：世界模型 + 物品栏图标
    Asset("ANIM", "anim/hikaru_fluid.zip"),
    Asset("ATLAS", "images/inventoryimages/hikaru_fluid.xml"),

    -- 制作菜单「冒险家物品」页签上的头像。
    -- 原版规定：mod 角色放 images/crafting_menu_avatars/avatar_<名字>.xml，
    -- 图里必须有 avatar_<名字>.tex 这个 region。
    Asset("ATLAS", "images/crafting_menu_avatars/avatar_hikaru.xml"),
}

-- 状态栏「液面」的 21 档图（每档一张 64px，autocompiler 各出一套 xml/tex）
for i = 0, 20 do
    table.insert(Assets, Asset("ATLAS", string.format("images/hikaru_lm/hikaru_lm_%02d.xml", i)))
end

-- 角色选择界面上的文字
STRINGS.CHARACTER_NAMES.hikaru = "光"
STRINGS.CHARACTER_TITLES.hikaru = "从山里走回来的东西"
STRINGS.CHARACTER_DESCRIPTIONS.hikaru =
    "* 会自己长回来\n" ..
    "* 什么都吃得下，不挑\n" ..
    "* 怕的不是黑，是被人看见"
STRINGS.CHARACTER_QUOTES.hikaru = "记忆中吃过。但是，还是好好吃！"
STRINGS.CHARACTER_SURVIVABILITY.hikaru = "普通"

-- 注册成可选角色（第二个参数是性别）
-- 注意：AddModCharacter 是游戏直接注入到 mod 环境里的，
-- 不能写成 GLOBAL.AddModCharacter，那样反而找不到
AddModCharacter("hikaru", "MALE")

-- ===== 护心骨 =====

-- 取骨代价：0.505 的 penalty。
-- 官方的上限公式是 maxhealth - maxhealth * penalty，200 × (1 - 0.505) = 99，
-- 正好是设定里「扣掉一半再多 1 点」。
-- penalty 是原版机制（复活队友也是走它），HUD 会直接显示掉血、存档自带、
-- Booster Shot 能慢慢补回来，不需要我们自己维护任何状态。
local BONE_PENALTY = 0.505

STRINGS.NAMES.HIKARU_BONE = "护心骨"
-- craftingmenu_details 是拿 recipe.description（没有则 product）当 key 去查 STRINGS.RECIPE_DESC，
-- 所以 description 字段不能写中文句子，必须在这里写。
STRINGS.RECIPE_DESC.HIKARU_BONE = "从自己胸口取出那块骨头。代价是生命上限只剩一半再多 1 点。"
STRINGS.CHARACTERS.GENERIC.DESCRIBE.HIKARU_BONE = "还在跳。"

-- 配方：代价直接写成材料，走官方 CHARACTER_INGREDIENT.MAX_HEALTH
-- （内部就是 health:DeltaPenalty(amount)）；材料不够时按钮是红的、点不下去，
-- 但配方本身永远留在工具栏，不会忽隐忽现。
AddRecipe2("hikaru_bone",
    { G.Ingredient(G.CHARACTER_INGREDIENT.MAX_HEALTH, BONE_PENALTY) },
    GLOBAL.TECH.NONE,
    {
        atlas = "images/inventoryimages/hikaru_bone.xml",
        image = "hikaru_bone.tex",
        builder_tag = "hikaru",
        no_deconstruction = true,
    },
    { "CHARACTER" })

-- 物品栏图标：只在这张表里登记「图片名 → 图集」。
-- 关键点：prefab 那边不再设 inventoryitem.atlasname —— 那条值要走网络变量，
-- 之前物品栏拿到的 atlas 是空的，所以格子有位置但画不出图；
-- 这里登记之后，物品栏会走 GetInventoryItemAtlas 直接拿到本地路径，
-- 和制作栏显示的路径完全一致。
RegisterInventoryItemAtlas("images/inventoryimages/hikaru_bone.xml", "hikaru_bone.tex")

-- 临时诊断：确认两端都查得到图集（如果物品栏还是不显示，看这行输出）
print("[HIKARU] bone atlas lookup = "
    .. tostring(G.GetInventoryItemAtlas ~= nil and G.GetInventoryItemAtlas("hikaru_bone.tex") or "no func"))

-- ===== 瓶装流体 =====
-- 冒险家专属品，材料是「5 点当前血量」（官方 CHARACTER_INGREDIENT.HEALTH，
-- 内部 health:DoDelta(-5)，扣的是血不是上限，血不够就做不了）。
STRINGS.NAMES.HIKARU_FLUID = "瓶装流体"
STRINGS.RECIPE_DESC.HIKARU_FLUID = "从自己身上接出来的一小瓶。喝下去会把失控往前推一点。"
STRINGS.CHARACTERS.GENERIC.DESCRIBE.HIKARU_FLUID = "还在动。"

AddRecipe2("hikaru_fluid",
    { G.Ingredient(G.CHARACTER_INGREDIENT.HEALTH, 5) },
    GLOBAL.TECH.NONE,
    {
        atlas = "images/inventoryimages/hikaru_fluid.xml",
        image = "hikaru_fluid.tex",
        builder_tag = "hikaru",
        no_deconstruction = true,
    },
    { "CHARACTER" })

RegisterInventoryItemAtlas("images/inventoryimages/hikaru_fluid.xml", "hikaru_fluid.tex")

-- ===== 收回生命：鼠标移到背包里的护心骨上，右键菜单多一个「收回」 =====
-- 骨头销毁，把当初扣掉的那份 penalty 减回去，上限复原。
local function DoReclaim(act)
    local bone = act.invobject or act.target
    local doer = act.doer
    if bone == nil or not bone:IsValid() or doer == nil then
        return false
    end
    if doer.prefab ~= "hikaru" then
        return false
    end
    -- 必须真的在光自己身上（含他背着的箱子/背包里的一层）
    local invitem = bone.components ~= nil and bone.components.inventoryitem or nil
    local owner = invitem ~= nil and invitem.owner or nil
    if owner ~= doer then
        local owner_invitem = owner ~= nil and owner.components ~= nil
            and owner.components.inventoryitem or nil
        if owner_invitem == nil or owner_invitem.owner ~= doer then
            return false
        end
    end

    local health = doer.components ~= nil and doer.components.health or nil
    if health ~= nil then
        health:DeltaPenalty(-BONE_PENALTY)   -- 内部会把 penalty 夹在 0 以上
    end

    bone:Remove()
    return true
end

AddAction("HIKARU_RECLAIM", "收回", DoReclaim)

-- 加到物品的右键动作里（组件名是 hikarubone，两端都会注册这个动作 id）
AddComponentAction("INVENTORY", "hikarubone", function(inst, doer, actions, right)
    if right and doer ~= nil and doer.prefab == "hikaru" then
        table.insert(actions, G.ACTIONS.HIKARU_RECLAIM)
    end
end)

-- 动作要进状态机才会真正执行；doshortaction 是「抬手做个小动作」的通用状态
AddStategraphActionHandler("wilson", G.ActionHandler(G.ACTIONS.HIKARU_RECLAIM, "doshortaction"))
AddStategraphActionHandler("wilson_client", G.ActionHandler(G.ACTIONS.HIKARU_RECLAIM, "doshortaction"))

-- ===== 失控值：状态栏图标 =====
-- 用原版 Badge 的外圈当仪表，图标自己铺在最上层。
-- 之前把图标塞进原版 icon 槽失败：那个槽在百分比填充下面，失控值 0 时
-- 填充是满的（原版语义是「空了多少」），正好把图标整个盖住。
-- 位置用 column5，和理智 / 饥饿 / 血排成一行，不压原来的三个。
local LOSS_ICON_TINT = { 150 / 255, 48 / 255, 40 / 255, 1 }

AddClassPostConstruct("widgets/statusdisplays", function(self)
    if self.owner == nil or self.owner.prefab ~= "hikaru" then
        return
    end

    local Badge = require("widgets/badge")
    local Image = require("widgets/image")
    local UIAnim = require("widgets/uianim")

    local badge = Badge(nil, self.owner, LOSS_ICON_TINT)
    badge:SetPosition(self.column5, 20, 0)

    -- 原版圆环自带一个默认 icon 符号（status_meter 里那个白色的），
    -- 不关掉会和我们的流体球叠在一起，边上露出一个角
    if badge.circleframe ~= nil then
        badge.circleframe:GetAnimState():Hide("icon")
    end

    -- 原版那圈白色 bonus 环（anim_bonus）默认是满环，会在边上露一点白，关掉
    if badge.anim_bonus ~= nil then
        badge.anim_bonus:Hide()
    end

    -- 红色进度弧整条关掉：进度改由液面高度表示
    if badge.anim ~= nil then
        badge.anim:Hide()
    end

    -- 进度不是靠颜色：21 张「液面」图轮着显示，数值变一档就换一张。
    -- 原版徽章底盘那层图（边上发白的那块）用 alpha 0 关掉，控件本身留着，
    -- 因为我们的图挂在它下面 —— 子控件画在它之上、进度环和数字之下。
    local parent = badge.backing or badge
    if badge.backing ~= nil then
        badge.backing:GetAnimState():SetMultColour(1, 1, 1, 0)
    end

    local levels = {}
    for i = 0, 20 do
        local img = Image(string.format("images/hikaru_lm/hikaru_lm_%02d.xml", i),
            string.format("hikaru_lm_%02d.tex", i))
        img:SetSize(48, 48)
        img:SetPosition(-1, 0, 0)
        img:Hide()
        parent:AddChild(img)
        levels[i + 1] = img
    end

    -- 涨落箭头：原版 sanity_arrow 那套，和理智 / 饥饿徽章同款
    local arrow = badge:AddChild(UIAnim())
    arrow:GetAnimState():SetBank("sanity_arrow")
    arrow:GetAnimState():SetBuild("sanity_arrow")
    arrow:GetAnimState():PlayAnimation("neutral")
    arrow:SetClickable(false)
    arrow:GetAnimState():AnimateWhilePaused(false)

    self:AddChild(badge)
    self.hikarulossbadge = badge
    self.hikarulosslevels = levels
    self.hikarulossarrow = arrow

    -- 趋势判定：数字在掉 → 朝下箭头；在回 → 朝上；1.5 秒没动 → 收起来
    local prev = 0
    local last_lvl = -1
    local clock = 0
    local last_move = -99
    local trend = "neutral"

    self.inst:DoPeriodicTask(0.15, function()
        if self.owner == nil or not self.owner:IsValid() then
            return
        end
        local v = (self.owner.hikaloss ~= nil) and self.owner.hikaloss:value() or 0
        local p = math.clamp(v / 100, 0, 1)

        -- 内部 loss 是 0→100（越涨越失控），界面上要的是「自控」：开局满、掉到 0 就失控。
        -- Badge 的红色 = 1 - val，所以传 loss 比例：开局全红，掉到底变空。
        badge:SetPercent(p)
        -- 数字单独写：显示剩余自控值（100 → 0）
        badge.num:SetString(tostring(math.ceil(100 - v)))
        badge.num:Show()

        -- 液面跟着数值走：21 档，换档时切图
        local ratio = 1 - p                       -- 自控：开局 1，掉到 0 就没
        local lvl = math.floor(ratio * 20 + 0.5)
        if lvl ~= last_lvl then
            if last_lvl >= 0 and levels[last_lvl + 1] ~= nil then
                levels[last_lvl + 1]:Hide()
            end
            last_lvl = lvl
            if levels[lvl + 1] ~= nil then
                levels[lvl + 1]:Show()
            end
        end

        clock = clock + 0.15
        local d = v - prev
        if math.abs(d) > 0.005 then
            prev = v
            last_move = clock
            -- 自控在掉 = loss 在涨 = 箭头朝下
            trend = (d > 0) and "arrow_loop_decrease" or "arrow_loop_increase"
        elseif clock - last_move > 1.5 and trend ~= "neutral" then
            prev = v
            trend = "neutral"
        end

        if not arrow.trend_anim or arrow.trend_anim ~= trend then
            arrow.trend_anim = trend
            arrow:GetAnimState():PlayAnimation(trend, true)
        end
    end)
end)

-- 台词表
modimport("scripts/speech_hikaru.lua")
