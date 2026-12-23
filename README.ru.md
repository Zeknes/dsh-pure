[简体中文](README.zh.md) · [English](README.en.md) · [Español](README.es.md) · [日本語](README.ja.md) · [한국어](README.ko.md) · **Русский**

# DSH Pure

Персональная версия с нативным чатом. Запускайте DSH на Android или подключайтесь по SSH и DSH Remote. Доступны внешние агенты, плагины, голос, файлы и терминал.

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

Установочные пакеты и обновления доступны только на странице GitHub Releases ниже.

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

Для новых локальных чатов по умолчанию включён полный доступ. Сохранённый выбор имеет приоритет. Задания по расписанию требуют отдельного подтверждения.

Доступен экспорт в резервную копию, автономный HTML, Markdown и текст. Приложение не отправляет статистику использования. Запросы моделей передаются выбранному провайдеру.

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## Сборка из исходного кода

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.en.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## Лицензия и благодарности

- **Код:** основа под [AGPL-3.0](LICENSE); `sdk/` и `examples/` под **MIT**. Сторонние компоненты перечислены в [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Бренд и графика:** название DSH Go, логотип и маскоты (Дипи и Девочка-кит) не входят в AGPL-3.0; публикуйте изменённые сборки под своим именем и со своей графикой ([ASSETS.md](ASSETS.md)).
- **Благодарности:** [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness), [DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI) и [ds-harness-remote](https://github.com/liguobao/ds-harness-remote).

<p align="center"><sub>DSH Go — неофициальный клиент сообщества, не связанный с DeepSeek и не одобренный им.</sub></p>
