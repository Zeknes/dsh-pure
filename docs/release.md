# DSH Pure Android 发布

安装与更新入口为 [Zeknes/dsh-pure Releases](https://github.com/Zeknes/dsh-pure/releases)。包名 `io.github.zeknes.dsh_pure`。覆盖安装必须使用相同证书和更高的 versionCode。先按 [构建说明](../CONTRIBUTING.md) 准备环境和本地签名，密钥与密码不入库。

## 构建和检查

```bash
bash runtime/build-runtime.sh arm64-v8a
tooling/build-apk.sh -f arm64
python3 tooling/release_assets.py --delta-from 0
```

`build-apk.sh` 从 `app/pubspec.yaml` 取版本名，以构建分钟生成 versionCode。`release_assets.py` 读取实际 APK，检查包名、版本、ABI 和原生库；`dist/` 下产生 `dsh-pure-<version>-arm64.apk`、`SHA256SUMS` 和 `update.json`。如需生成差分，使用 `--delta-from N` 读取同一仓库之前的 N 个 Release。发布标签为 `v<version>+<versionCode>`。

## 验收和回退

发布前检查 Release 源提交、签名、基础系统和引擎版本，用真机验证全新安装、同源升级、用户文件保留及重启。升级会检查现有系统、ABI、baseId 和 Python。不要用不同基础系统覆盖现有 rootfs。特别注意[无限 Goal 的存档兼容性](../runtime/GOAL-UNLIMITED.md)。

准备发布时，先把产物放到对应标签的草稿并复核，再发布。出现问题时将该 Release 转回草稿；需要覆盖修复时基于上个已验证提交生成构建号更高的同签名包。运行环境回退使用升级前完整备份。
