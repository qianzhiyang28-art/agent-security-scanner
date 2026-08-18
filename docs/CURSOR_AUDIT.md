# Nightgate Defense TapTap 审计与修复

对照工作分支 `codex/add-original-demo-reference` 的 `reference/original-demo/`（Steam Demo）与当前 TapTap 工程 `scripts/`。原版 Demo 仅用于分析，未修改该目录，也未把 DLL / EXE / Unity assets 拷入运行资源。

本环境未检出 TapTap Maker 本地套件（`AGENTS.md`、`engine-docs/`、`examples/` 被 gitignore）。实现时改为阅读现有战斗模块：`scripts/nightgate/Battle.lua`、`Skills.lua`、`AppUI.lua`、`Renderer.lua`、`HeroSkillData.lua`、`OriginalData.lua`。

## P0 转生后敌人数值没有重置

### 根因

敌人生命 / 攻击 / 速度只读取**当前战役夜**的 `Config.LEVELS[night].hp/atk/moveSpeed`，再乘 `battle_tbmonster.json` 的基础值。不读取 `highestNight` / `lifetimeBestNight` / `rebirthCount`。

玩家在第 30 夜转生后感觉“第一夜仍是第 30 夜强度”，主要有三条叠加：

1. **入口被最终之夜劫持。** `AppUI:Refresh` 在 `prestigeCount > 0` 时把战役夜标签写成“最终之夜”；`main.lua` 的空格键在已转生时直接 `StartFinalNight`。最终之夜表 `id=10999` 的 `hp=5000`，幽灵约 408 生命，远高于第一夜的 8。
2. **`GetLevelConfig()` 曾返回共享表** `Config.LEVELS[n]`。关卡表被运行时改写后会污染后续周目。
3. **转生后的运行态清理不完整。** 暂停中的敌人、生成队列、Boss 标记、夜晚缓存可能残留到新周目。

`PerformPrestige()` 本身会 `ResetProgress(true)`，把 `nextNight` / `bestNight` 设回 1。永久保留的只有转生点、转生树、里程碑祝福（10/20/30 夜）。这些不加在怪物曲线上。

### 原版依据

- `OriginalData.Levels[1]`：`hp=0, atk=0, duration=12, difficulty=18`，波次 `普通-幽灵`
- `OriginalData.MonsterDefinitions["幽灵"]`：`hp=8, wallDamage=2, speed=0.8, reward=1`
- `OriginalData.Levels[30]`：`hp=12890, atk=1014`
- 最终之夜 `id=10999`：`hp=5000`，由转生解锁，不是新周目第一夜

### 修改

- `Battle.GetLevelConfig` 复制关卡表
- `Battle.ComputeEnemyCurve` 只使用当前战役夜；明确忽略 `bestNight` / `lifetimeBestNight` / `prestigeCount`
- `Battle.ClearRunState` 在转生、重置、开局时清敌人、弹道、刷怪预算、Boss、夜晚缓存
- 战役 HUD 永远显示 `nextNight`；最终之夜改为独立按钮
- 空格键只开始战役夜

### 数值差异

| 对象 | 第一夜 | 第30夜 | 最终之夜难度0 |
| --- | --- | --- | --- |
| 幽灵生命 | 8 | 1039 | 408 |
| 幽灵攻城 | 2 | 22 | 9 |
| 金币奖励 | 1（不受夜数缩放） | 1 | 1 |

转生树的金币获取、里程碑祝福仍作用于玩家，不作用于怪物生命。

## P0 英雄技能无法读取素材

### 根因

运行时曾加载 `image/nightgate/skills/*.png`。该目录未进 git。原版 Demo 的技能 VFX 在 `assets/gameres/entity/skill/res` 哈希图集中，未作为 TapTap 运行资源提交。加载失败原先只打一条泛化 warning。

### 原版依据

- `battle_tbhero.json` / `HeroSkillData.HeroBindings`：秘法师 10002 → 普通 1002 + 秘法斩击 2002；德鲁伊 10007 → 普通 1007 + 古树突刺 2007
- 技能树图标已提取到 `assets/image/nightgate/skill_tree/`（例如秘法斩击 `asset_176cfafc.png`）
- 普通攻击图标 `asset_aa904f05.png`

### 修改

- 新增 `scripts/nightgate/Assets.lua`：路径解析、大小写、扩展名、别名；失败时记录英雄 / 技能 / 路径 / 原因
- 素材存在性优先查询引擎 `resourceCache` / `fileSystem`，`io.open` 只作为本地自检回退，避免打包后 VFS 可读但磁盘探测误报
- 技能图标与特效映射到已提取的 `skill_tree` + `effects`
- `HeroSkillData.Attach` 写入原表 `interval`，并解析图标
- `CharacterDetails` 用同一解析器；未解锁技能锁定并降低不透明度

### 未确认项

- 原版图集帧动画未进包，现用静态技能图标、仓库已有 `xplosion_6/7` 与 NanoVG 矢量特效代替完整 sprite sheet
- 近乎空白的 `slash.png` / `blood_slash.png` 已从运行时映射与加载表移除；文件未删除或替换，避免引入新的原版资源
- 真机 VFS 探测只能在 TapTap Maker / 打包运行时最终确认；本环境已用 mock 覆盖引擎优先分支

## P1 全屏和界面过小

### 根因

缩放在 `AppUI.New` 计算一次：`min(GetWidth()/DPR/1920, GetHeight()/DPR/1080)`。若 `GetWidth` 已是逻辑像素，再除 DPR 会得到邮票大小；若初始化宽高为 0，控件按 0 尺寸建完不再重建。竖屏对 1920×1080 做 contain 会变成细条。

### 修改

- `scripts/nightgate/Layout.lua`：DPR 启发式、安全区、竖屏 90°、坐标可逆转换
- `Renderer` 与 UI 共用同一套 snapshot
- `AppUI:EnsureLayout` 在尺寸/旋转变化时重建控件
- 重建前清空技能、转生、角色与背包控件集合，避免旋转后 78 个节点变成 156 个
- `SkillCanvas` 的点击 / 拖拽和装备拖放统一先逆旋转到设计坐标；物理安全区按有效 DPR 归一化
- 速度按钮放在夜晚标题旁，避免与暂停按钮重叠
- 多模态审看线上试玩视频时，在 `00:34.750` 的失败结算弹窗确认了巨大白色圆角块。根因是把 32×32 的白色占位图 `ui/finish/table_bg.png` 拉伸至 490×349；现改为与弹窗一致的深色面板和描边，不再加载该占位背景

### 多模态检查范围

审看了已发布的 73 秒试玩视频以及关键帧（战斗、技能树、装备、转生、角色详情、失败结算）。视频直接确认：旧线上版横屏内容能铺满、鼠标落点没有明显偏移、战斗贴图与弹道无明显缺失；同时确认旧版 HUD / 面板文字偏小、结算白块，以及视频中没有 1×/2×/3×、转生后第一夜或最终之夜独立入口。该视频早于本修复分支，因此不能代替当前分支的 TapTap Maker / 真机验收。

## P1 后期加速

### 修改

- HUD 提供 1× / 2× / 3×，默认 1×
- 实际仿真 `dt * GAME_TIME_SCALE * gameSpeed`（`GAME_TIME_SCALE=0.58` 是原桌面演示节奏，不是玩家倍率）
- 使用 1/120 秒固定步长累积器（且不超过 `MAX_SIM_STEP=0.02`），计时器保留超时余量；相同模拟时长下 1× / 2× / 3× 和 30/60/144 FPS 的攻击次数一致
- 单帧停顿最多追赶 0.25 秒、64 个固定步，防止恢复后瞬移；非战斗提示使用真实时间
- 加速覆盖：移动、攻击、弹道、刷怪、技能冷却、金币飞行、夜晚计时
- 不加速：UI `Update` 的确认倒计时、输入坐标、存档写入间隔、暂停后 `IsBlocking` 不再推进战斗
- 选择写入存档 `gameSpeed`

## P1 部分天赋没有效果

### 根因

`Skills.addAttribute` 忽略 `effectTarget`。弓箭暴击（属性 4、目标 1）被加到 `globalCrit`，只影响指针。投射物大小、穿透、范围、宝箱怪概率未进入战斗。队长/英雄装备属性被当成全局。

### 修改

- 按 `effectTarget` 分流到 `archer*` / `hero*` / 全局
- 装备：按墙和角色隔离；队长装备只作用于该墙弓箭手，英雄装备只作用于该墙英雄，不再跨墙或加到指针
- 弓箭与英雄分别使用原表 200% / 150% 基础暴击倍率，弹道保留暴击标记；属性 17 按原表 Range 扩大实际选敌距离
- `cursorChestChance` 在指针击杀时生成宝箱怪
- `TalentCombat` 建立“天赋配置 → 属性 → 战斗取值”映射；自检对每个节点比较加点前后的实际数值

### 原版特殊值

- `4_4_2`「弓箭攻击冷却」原表 `values = {0,0}`。测试要求前后战斗值不变，未擅自改数。

## P1 弓箭手目标选择和伤害溢出

### 原版优先级

现有移植与 Demo 行为一致：**优先离墙最近**（`distance` 到 `tx,ty`），不是最低生命、也不是离英雄最近。

### 根因

四面墙的弓箭手都打同一只离墙最近的怪。没有飞行中预留伤害，导致超杀。

### 修改

- 目标剩余生命减去已预留伤害 ≤ 0 时改选其他有效目标
- 没有其他目标时仍开火，避免停顿
- 目标死亡 / 箭矢失效时释放预留并改锁
- 多名弓箭手在多只可击杀目标之间分配
- 穿透弹道记录已命中过的对象，不能在少量怪物之间来回重复结算

## 第二轮边界修复

- 新存档把 `lifetimeBestNight` 重置为 1；转生保留历史最高夜，但该字段不参与敌人曲线
- 第 30 夜结算改为“可进行转生”，不再在尚未转生时显示“最终之夜已解锁”
- 敌人上限按存活怪数量判断；同帧击杀腾出位置后，指针天赋触发的宝箱怪不会被吞掉
- 英雄特殊技能就绪时使用特殊技能自身射程（例如奥术师普通 7、奥数飞弹 10），不再先被普通攻击射程阻断

## 自动验证

- `SelfTest.Run()`：`PASS 484 checks`
- `luac5.4 -p scripts/main.lua scripts/nightgate/*.lua`：通过
- 覆盖：转生前后第一夜曲线、9 英雄两技能素材、DPR / safe-area / portrait 坐标、倍速帧率等价、每个技能树与转生节点前后战斗值、按墙装备隔离、暴击倍率、真实射程、预留伤害、穿透历史、上限宝箱

## 修改文件

- `scripts/nightgate/Battle.lua`
- `scripts/nightgate/Skills.lua`
- `scripts/nightgate/HeroSkillData.lua`
- `scripts/nightgate/Config.lua`
- `scripts/nightgate/Save.lua`
- `scripts/nightgate/Renderer.lua`
- `scripts/nightgate/AppUI.lua`
- `scripts/nightgate/SkillCanvas.lua`
- `scripts/nightgate/CharacterDetails.lua`
- `scripts/main.lua`
- `scripts/nightgate/Layout.lua`（新）
- `scripts/nightgate/Assets.lua`（新）
- `scripts/nightgate/TalentCombat.lua`（新）
- `scripts/nightgate/SelfTest.lua`
- `docs/CURSOR_AUDIT.md`（本文件）

未修改：`reference/original-demo/`、`urhox-libs/`、`engine-docs/`、`examples/`、`templates/`。

## 人工测试步骤

自动自检无法覆盖真机 UI 与触控，请按下列步骤验收：

1. 新存档打到第 30 夜并转生。升级页右侧应显示“第 1 晚”，点「开始夜晚」第一波幽灵应约 8 血。点「最终之夜」才进入 10999 关。
2. 打开装备页角色详情：未解锁英雄技能应锁定；解锁秘法师 / 德鲁伊后第一、第二技能显示图标，战斗中有斩击 / 突刺特效。若缺失，日志应出现 `Nightgate asset failed | hero=... | skill=... | path=... | reason=...`。
3. 桌面窗口与手机竖屏：战场铺满可用区域，HUD 文字可读，拖装备与点技能树的位置与画面一致。
4. 战斗 HUD 切换 1× / 2× / 3×，标签与存档一致；暂停、点按钮、写存档不应被加速。3× 下怪物应走到墙边而非瞬移穿墙，穿透箭不得来回重复命中。
5. 点亮弓箭暴击、攻速、范围、金币与转生树节点，角色详情 / 战斗数字应与描述一致；一墙装备不得改变另一墙或指针数值。
6. 一面墙两名弓箭手对两只残血怪：应各打一只，而不是两箭打同一目标。
