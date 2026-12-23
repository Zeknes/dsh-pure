[简体中文](README.zh.md) · [English](README.en.md) · **Español** · [日本語](README.ja.md) · [한국어](README.ko.md) · [Русский](README.ru.md)

# DSH Pure

Versión personal con chat nativo, agentes externos, complementos, voz, archivos y terminal. Ejecuta DSH en Android o conéctate por SSH o DSH Remote.

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

Los paquetes y las actualizaciones solo se distribuyen en GitHub Releases.

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

Los chats locales nuevos usan acceso completo de forma predeterminada y respetan tu selección guardada. Las tareas programadas requieren una autorización independiente.

Exporta copias locales, HTML sin conexión, Markdown o texto. La aplicación no envía estadísticas de uso. Las solicitudes de modelos van al proveedor elegido.

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## Compilar desde el código fuente

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.en.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## Licencia y créditos

- **Código:** núcleo bajo [AGPL-3.0](LICENSE); `sdk/` y `examples/` bajo **MIT**. Avisos de terceros en [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
- **Marca y recursos:** el nombre DSH Go, el logotipo y las mascotas (Deepy y la chica ballena) no están cubiertos por AGPL-3.0; usa tu propio nombre y recursos al publicar versiones modificadas ([ASSETS.md](ASSETS.md)).
- **Créditos:** [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness), [DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI) y [ds-harness-remote](https://github.com/liguobao/ds-harness-remote).

<p align="center"><sub>DSH Go es un cliente comunitario no oficial y no está afiliado ni respaldado por DeepSeek.</sub></p>
