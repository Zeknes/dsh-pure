[简体中文](README.zh.md) · **English** · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · [Русский](README.ru.md)

# DSH Pure

A personal fork with native chat. Run DSH on Android or connect to a computer over SSH or DSH Remote. External agents, plugins, voice, files, workspaces and the terminal are supported.

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

Get all packages and updates from the GitHub Releases page below. Choose a listed build for your architecture. Pure installs alongside upstream; in-place upgrades require a matching signature and a higher build number.

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

New local chats default to full access unless you saved a different choice. Changes take effect immediately. Schedules still need separate authorization. Persistent goals default to unlimited rounds and accept a positive cap. Running subagents come first, with each group paged by latest activity.

Export backups, offline HTML, Markdown or plain text. Pure omits public sharing, in-app replay, roleplay, community and workshop features, companions and pets, embedded DSH Web, usage reporting and self-updates. Model requests go to the selected provider. Commands and phone actions can change real files and accounts; review the scope and back up important data.

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## Build from source

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.en.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## License and credits

- **Code:** Core is licensed under [AGPL-3.0](LICENSE); `sdk/` and `examples/` are **MIT**. Third-party notices live in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Brand and assets:** The DSH Go name, logo, and mascots (Deepy and Whale girl) are not covered by AGPL-3.0; please use your own name and assets when shipping modified builds ([ASSETS.md](ASSETS.md)).
- **Credits:** [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness), [DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI), and [ds-harness-remote](https://github.com/liguobao/ds-harness-remote).

<p align="center"><sub>DSH Go is an unofficial community client and is not affiliated with or endorsed by DeepSeek.</sub></p>

See [FORK_AUDIT.md](FORK_AUDIT.md) for the fork's removed limits.
