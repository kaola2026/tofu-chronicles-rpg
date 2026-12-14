# 析构铭刻的隔离结构

## 现有结构

`core/spawn.gd` 从模板生成战场字典。`core/rules.gd` 和其战斗模块接受该字典。`view/main.gd` 的 run_mode 加载外部战场并发送 battle_over，正好可以复用。`core/learn.gd` 合并角色与装备技能。`view/panel.gd` 提供触滑列表。旧 `core/unlock.gd` 负责肉鸽解锁存档，RPG 不调用它。

## 两种候选

1. 在 run 与 game 上增加 RPG 模式。能复用地图与奖励，却让临时成长、持久成长和旧解锁同时成为可写状态，隔离验证成本高。
2. 独立 RPG 控制器、成长字典和存储模块。只复用原战斗与面板，四场手制遭遇串成永久进程。选择此项。

## 数据与调用契约

`profile` 是仅含 JSON 值的版本化字典。库存每件有独立 uid，穿戴保存 uid，已学印记与装配印记保存技能 id。`cleared` 保留唯一首胜，`pending_reward` 保留未选奖励，`active` 保留未结算遭遇。有限的两个印记槽与一个武器位由成长模型统一约束。

调用者先复制 profile，再调用 `Growth.command(next, key)`。成功后 `Store.save_profile(next)` 原子替换独立文件，再更新内存。存储失败不提交成长，界面显示失败。`Growth.build_battle(profile, stage)` 仅派生战场，不反向把临时状态写进存档。

`Growth.finish(profile, stage, result)` 只接受存档 active 对应的一次结算。首胜生成待选奖励。失败与撤退无奖励，保留此前全部成长。战后营地免费复原战斗损伤。重启不恢复回合进度，只能重开已记录的同一遭遇。

## 核心选择

牺牲皮甲永久学会风推，失去躯甲覆盖。牺牲铁盔学会土墙，失去头部覆盖。牺牲铜匕首保留雷击而空出武器位，之后可携带焰刃仍施雷。奖励吸水斗篷可换水泼，与雷击组合出湿身破绽。全部使用既有技能与战斗规则，不改伤害或倍率。

选择透镜要求每次析构都看见失去什么。经济透镜要求首胜奖励只选一次，不给失败、撤退、重启或已通关重练发资源。首版只有四场，不堆另一个系统。

## 隔离

应用名 Tofu Chronicles RPG，独立 custom_user_dir TofuChroniclesRPG-v1，文件 rpg_profile_v1.json。不加载旧 unlock，也不调用 RunBattle.finish。原工程保持 main 不变。此分支不 push、不合 main、不开放 PR。内部包仅写 /workspace/tofu-rpg-v1.zip。
