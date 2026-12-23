# DSH Pure

个人分支基于 DSH Go 2.3.2。Android 包名为 `io.github.zeknes.dsh_pure`，与上游独立。安装包和更新只从 [Zeknes/dsh-pure Releases](https://github.com/Zeknes/dsh-pure/releases) 获取，文件名为 `dsh-pure-<version>-<abi>.apk`。覆盖安装须使用同一证书和更高的构建号。

## Android 运行时

`runtime/build-runtime.sh` 使用 Ubuntu 26.04.1、Termux PRoot 5.1.107.102、Node.js 24.22.3 和 DSH 0.3.0-rc.2。普通更新先检查系统身份、架构、baseId 与 Python 兼容性，不重建用户 rootfs。更换基础系统前应完整备份。持久目标的默认自动轮次为 [无限](../runtime/GOAL-UNLIMITED.md)。

## 应用

- 使用原生首页、完整性能和前台最高刷新率。保留文件、终端、远程连接、外部 Agent、插件市场、主题包、语音与手机操控。子代理运行中优先，组内按最近事件倒序分页。
- 对话可导出文本、Markdown、备份文件和离线网页。没有公开托管分享、图卡、应用内回放、内嵌 DSH Web、论坛、桌宠、伙伴小屋、酒馆、工坊、首页建议、求 Star、关于页或应用内更新。
- 本地普通新对话默认 `danger-full-access`，已保存的选择优先。切换权限不二次询问，完全权限隐藏提示，其他档位显示名称。远程主机和安全模式不套用此默认，定时任务单独授权。

## 匿名统计删除

App 原匿名使用统计的设备信息、账本、发送、前后台调度及开关已移除；升级启动时清理旧 `usage_stats_` 偏好。本地 token、费用和诊断不属于该上报链。worker 源码移除 `/api/usage/v1` 及专用统计绑定、报表，安装包下载量由 GitHub Releases 提供，Worker 不再托管 APK、beta 或更新清单。引擎对 session telemetry、桌面产品遥测及客户端产品分析的采集和发送实现打补丁移除，未删除用户主动使用的本地功能。Google ML Kit 是独立 SDK，仍可能发送其自身统计，不受本次删除控制。DSH 官方模型请求的额外 `dsh_session_log` 诊断字段已移除；普通模型消息与工具上下文保留。源码不再注册默认 session/product 遥测行；防止旧配置恢复上报的兼容服务已移除其 reporter 和采集监听。

## 本机指令更新

App 管理的本机 AGENTS 指令从实际 rootfs 的 os-release 获取系统名称，未知时不猜版本，并要求运行时检查 Node 版本；区分 Android 宿主与 PRoot / 直接启动，不改远程主机指令。已授权的普通可逆任务直接执行、遇错先自行诊断，同时保留对外或不可逆操作、凭据与系统授权边界。新版以 BEGIN/END 标记管理段落；无标记的用户文件不覆盖，已知旧版模板可迁移，无法确认的旧版混合内容保留并追加新版段落。
