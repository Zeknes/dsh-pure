**简体中文** · [English](README.en.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Русский](README.ru.md)

# DSH Pure

个人分支，使用原生聊天界面。可在 Android 本机运行 DSH，也可以通过 SSH 或 DSH Remote 连接电脑，使用外部 Agent、插件、语音、文件、工作区和终端。

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

安装和更新仅通过下方 GitHub Releases，按发布页列出的包和架构选择。与上游可并存，覆盖安装需要相同签名和更高的构建号。

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

本机新对话默认完全权限，已保存的选择优先；切换权限直接生效。定时任务仍需单独授权。持久目标默认不限自动轮次，也可设置正整数上限。子代理按运行状态分组，组内按最近事件倒序分页。

可以导出对话备份、离线 HTML、Markdown 或文字。个人版移除了公开托管分享、应用内回放、角色扮演、社区与工坊、伙伴和桌宠、内嵌 DSH Web、使用统计上报和应用内更新。模型请求会发给所选服务商。命令和手机操控会更改实际文件或账号，重要操作前请确认范围并备份。

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## 从源码构建

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## 授权与致谢

- **代码许可**：主体采用 [AGPL-3.0](LICENSE)，`sdk/` 和 `examples/` 采用 **MIT**，第三方声明见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
- **品牌与素材**：DSH Go 名称、标识及 Deepy / 鲸娘形象不在 AGPL 授权范围内，发修改版请换用自己的名称和素材（[ASSETS.md](ASSETS.md)）。
- **致谢**：[DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)、[DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI)、[ds-harness-remote](https://github.com/liguobao/ds-harness-remote)。

<p align="center"><sub>DSH Go 是社区开发的非官方客户端，与 DeepSeek 没有关联，也不代表 DeepSeek。</sub></p>

See [FORK_AUDIT.md](FORK_AUDIT.md) for the fork's removed limits.
