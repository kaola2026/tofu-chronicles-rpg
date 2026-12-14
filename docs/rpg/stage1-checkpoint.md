# 技能成长与配装批次

只实现技能批次，不做下一批大地图。不动原版、不合 main、不覆盖 v1 包。

## Feature 清单

- [x] `how` over the affected subsystem.
- [x] `architect` for parallel design exploration. 按本机单实现流要求比较两种结构，不启动模型。
- [x] Write the throughput checkpoint as four todo items.
  - Blocking first steps. clean 的 rpg/core-growth-v1，基线49ef0a6，已封存原件及v1包hash。
  - Independent workstreams. 一个实现流，先模型迁移，再RPG战斗适配，再UI回归。
  - Shared mutable state. 仍用原RPG独立文件，版本2字段在存取边界迁移。测试用独立XDG目录。
  - Smallest safe decomposition. 成长状态机、RPG子类适配、可触滑UI三个可验单元。无模型扇出。
- [x] Delegate code-writing to a subagent. skip: 当前即被委托的本机实现者；用户要求单实现流，不再扇出。
- [x] Verify on the matching surface. Godot 4.7.2，真实渲染与输入，完整日志在外部证据目录。
- [x] Rebase into small, ordered commits. skip rebase: 本地模型、战斗、UI依序提交，无需改写历史。
- [x] If the design is contested, `interrogate` before shipping. skip: 无设计分歧，且用户禁止模型扇出。
- [x] Run **Opening a PR**. skip: 本批不推送不开PR。

## Architect

- [x] Ground
- [x] Sketch
- [x] Agree
- [x] Implement
- [x] Scrap. skip: 选定结构已通过行为验证。

## 验收单元

1. schema1无损迁移。主动/被动/光环目录、Lv1到10、研习点、cost预算、晋升融合交易、战中锁定含重启。
2. 复用原战斗子类实现真实瞄准时间、额外动作、临时分身、邻近专注光环。不改原规则模块与瞄准命中判定。
3. 三堂可重复演练首胜各12点、复习3点。可经真实战斗走完剑术10到剑圣10加魔法10再融合魔剑士1。失败与重启不重复结算。
4. 窄屏鼠标拖滑、仿真触滑与实际UI渲染。真机明确未验。修复任意cwd隔离脚本。
5. 原规则与冒烟、旧档行为、新回归、原件hash、内部包验收。完成即停，由父代理查额度后安排下一批。

## 验证记录

- 第一轮完整17项suite通过。`/workspace/rpg-v2-evidence/final-suite.log`与`final-suite/run-IrigI2/`保留原规则、旧冒烟、新模型、两进程、两种拖滑及渲染日志。
- 新增回归另验成长后败北保留、第二次存取、满级但缺点数不吞来源、并列下一轮恢复预算、Lv10分身与光环来源倒下。对应`skills-transaction-final.log`与`runtime-final.log`。
- 检查360×640战斗截图发现原固定坐标导致营地按钮出屏，仅在RPG子类重排顶栏、结束按钮，并缩放原480×800覆层。保留原局部输入与判定。复验日志与截图存外部证据目录。
- 隔离检查从`/tmp`调用通过，312个原工程文件、162个旧包、13个原存档及main的HEAD与status不变。core、view、data逐字节相同。`isolation-final.log`可查。
- `deslop`技能当前不可用，改为单流人工审阅与`git diff --check`。不冒称独立审查。
- 实包的最终提交、SHA256、解压导入与回归日志见`/workspace/rpg-v2-evidence/HANDOFF.md`。真实手机、独立试玩官未验。未启动第二批。
