[简体中文](README.zh.md) · [English](README.en.md) · [Español](README.es.md) · [日本語](README.ja.md) · **한국어** · [Русский](README.ru.md)

# DSH Pure

기본 채팅 화면을 사용하는 개인용 포크입니다. Android에서 DSH를 실행하거나 SSH 및 DSH Remote로 연결하세요. 외부 에이전트, 플러그인, 음성, 파일, 터미널을 지원합니다.

[DSH Go 2.3.2](https://github.com/ccch1mneyyy/dsh-Go) · [ccch1mneyyy](https://github.com/ccch1mneyyy) · Android `io.github.zeknes.dsh_pure`

설치 파일과 업데이트는 아래 GitHub Releases에서만 받으세요.

**[Zeknes/dsh-pure · GitHub Releases](https://github.com/Zeknes/dsh-pure/releases)**

## Android 8.0+

Ubuntu 26.04.1 · Termux PRoot 5.1.107.102 · Node.js 24.22.3 · DSH 0.3.0-rc.2

새 로컬 대화에는 기본적으로 전체 권한을 적용하며 저장된 선택을 우선합니다. 예약 작업에는 별도 승인이 필요합니다.

백업, 오프라인 HTML, Markdown 또는 텍스트를 내보낼 수 있습니다. 앱 사용 통계는 전송하지 않으며 모델 요청은 선택한 제공업체로 전송됩니다.

[使用指南 / User guide](docs/guide/README.md) · [DSH Pure](personal/CHANGES.md) · [Issues](https://github.com/Zeknes/dsh-pure/issues)

## 소스에서 빌드

```bash
git clone https://github.com/Zeknes/dsh-pure.git
cd dsh-pure
bash tooling/setup-toolchain.sh && source tooling/env.sh
bash runtime/build-runtime.sh arm64-v8a
bash tooling/build-apk.sh -f arm64
```

[Android](CONTRIBUTING.en.md) · [iOS](app/ios/README.md) · [HarmonyOS](app/ohos/README.md) · [Desktop](docs/design/desktop.md) · [Plugin SDK](sdk/plugin-kit/README.md)

## 라이선스 및 감사

- **코드:** 핵심 코드는 [AGPL-3.0](LICENSE), `sdk/`와 `examples/`는 **MIT**입니다. 서드파티 고지는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 있습니다.
- **브랜드 및 에셋:** DSH Go 이름, 로고, 마스코트(디피·고래소녀)는 AGPL-3.0 범위에 포함되지 않으며, 수정 배포 시 자체 이름과 에셋을 써야 합니다([ASSETS.md](ASSETS.md)).
- **감사:** [DeepSeek Harness](https://github.com/deepseek-ai/deepseek-harness), [DSH-TUI](https://github.com/ccch1mneyyy/dsh-TUI), [ds-harness-remote](https://github.com/liguobao/ds-harness-remote).

<p align="center"><sub>DSH Go는 비공식 커뮤니티 클라이언트이며 DeepSeek과 제휴하거나 승인받은 프로젝트가 아닙니다.</sub></p>
