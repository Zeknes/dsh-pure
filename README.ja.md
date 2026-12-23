[简体中文](README.zh.md) · [English](README.en.md) · [Español](README.es.md) · **日本語** · [한국어](README.ko.md) · [Русский](README.ru.md)

# DSH Pure

ネイティブチャットを使う個人向けフォークです。Android で DSH を実行するほか、SSH や DSH Remote で接続できます。外部エージェント、プラグイン、音声、ファイル、ターミナルに対応します。

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

インストールと更新には下記の GitHub Releases のみを使用してください。

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

ローカルの新規チャットは初期設定でフルアクセスです。保存した選択が優先され、定期タスクには別途承認が必要です。

バックアップ、オフライン HTML、Markdown、テキストをローカルに書き出せます。アプリの利用統計は送信しません。モデルへのリクエストは選択したプロバイダーに送信されます。

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## ソースからビルド

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.en.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## ライセンスと謝辞

- **コード：** 本体は [AGPL-3.0](LICENSE)、`sdk/` と `examples/` は **MIT**。サードパーティ表記は [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) にまとめています。
- **ブランドと素材：** DSH Go の名称・ロゴ・マスコット（Deepy・クジラ娘）は AGPL-3.0 の対象外です。改変版を配布する場合は独自の名称と素材へ差し替えてください（[ASSETS.md](ASSETS.md)）。
- **謝辞：** [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness)、[DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI)、[ds-harness-remote](https://github.com/liguobao/ds-harness-remote)。

<p align="center"><sub>DSH Go は非公式のコミュニティ製クライアントであり、DeepSeek と提携・承認関係にはありません。</sub></p>
