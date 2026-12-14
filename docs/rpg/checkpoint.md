# RPG 首版检查点

目标是隔离原肉鸽，保留战斗，以析构铭刻形成持久装备与技能取舍。

## 待办

- [x] `how` over the affected subsystem.
- [x] `architect` for parallel design exploration. 本次按明确单实现流要求，在本机比较两种结构，不启动模型。
- [x] Write the throughput checkpoint as four todo items.
  - 阻塞前置。原目录 clean，基线 0d69d1b，原文件、161 个 zip 和原存档校验已封存。
  - 独立工作流。不扇出。成长模型、界面、测试顺序完成。
  - 共享可变状态。工作树、应用目录、存档文件、包名全部分离。原战斗文件只读。
  - 最小安全拆分。一个实现者先测成长与存取，再接初始界面和真实战斗，再跑完整回归。
- [x] Delegate code-writing to a subagent. 当前即被委托且禁止再扇出的实现者，直接持有 diff。
- [x] Verify on the matching surface. 实际 Godot 渲染与按钮输入通过。
- [x] Rebase into small, ordered commits. 不 rebase 原 main，使用本地小提交。
- [x] If the design is contested, `interrogate` before shipping. 无分歧，不额外用量。
- [x] Run **Opening a PR**. skip: 禁止推远程和开 PR。

## 架构阶段

- [x] Ground
- [x] Sketch
- [x] Agree
- [x] Implement
- [x] Scrap。未发生架构失配，无需重做。

## 验证单元

1. 成长、原子存取、去重奖励与失败保留。
2. 初始界面进入整条循环，复用原 battle UI。
3. 原规则测、冒烟、重启、多尺寸、原包目录和存档隔离。内部包留给试玩官。

## 最终关卡

- 统一验收全绿。`/workspace/rpg-v1-evidence/final-suite.log`。
- 原文件 312、原包 161、原存档 13 的 SHA256 未变。`/workspace/rpg-v1-evidence/isolation-after.log`。
- 试玩官尚未验收，不交用户。本次只留本地提交和内部工程包。
- 按单实现流要求，没有模型扇出和跨模型评论审查。deslop 技能本会话不可用，完成本地 diff 与真实行为复核。
