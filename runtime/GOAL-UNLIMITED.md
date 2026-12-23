# 持久 Goal 自动轮次

本运行时的 Web overlay 把新建 Goal 的 `defaultMaxGoalRounds` 设为 `unlimited`。已有有限上限的 Goal 不会自动改变；取消、模型单次输出上限、工具安全超时和并发限制不受影响。进程恢复后仍须用户授权恢复 Goal。

`goal-unlimited.diff` 按 `pins.json` 锁定 DSH 0.3.0-rc.2；新的无限 Goal 持久记录不能由未打补丁的旧引擎读取。回退前保留原始数据和升级前备份，并隔离升级后创建或编辑为无限的会话；不要用旧引擎打开这些会话。有限数字记录仍可由新引擎读取。
