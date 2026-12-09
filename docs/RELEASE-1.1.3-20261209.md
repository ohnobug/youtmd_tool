# 1.1.3 发布核验记录 · 2026-12-09

1.1.3 已正式发布到官网与 GitHub Releases，是当前 latest，非草稿、非预发布。未覆盖 1.1.2 或更早版本的下载文件。

## 身份与产物

- 实际应用构建源码：`efc0cb467ccd2a45cb653f93c970e91c7acb262c`。
- 固定下载 manifest 提交：`f2b379727ad4b561d63350cb292f8e183ff4253d`。
- 官网内容提交：`d5380697906d9852a56eece84571c5814fc4f324`。
- 运行中旧版本未强制结束；本机原位更新需先正常停止录屏／直播并从托盘退出，配置及用户文件保留。

| 文件 | 字节数 | SHA256 |
| --- | ---: | --- |
| `youtmd-tool-1.1.3-windows-x64.zip` | 10672948 | `299e1880dad998e0a1a7c0a152f7b2aa0ac964bc1ec7ece3fb77bc4248139dd6` |
| `youtmd-tool-1.1.3-windows-x64-ocr.zip` | 23883380 | `fbf3752f083fb37981ddd436dbfdbdda449ce3fdc102abf15b2b2d4485f50237` |
| `ocr-int8-models-1.1.3.zip` | 3755499 | `43b51136236960f7a2da59f3cc93bab3d61916b48bb62daed418641ed5296857` |

轻量版已内置 SRS 与许可证，OCR 可选；完整包包含原生 C++ OCR 与 INT8 权重。两包均通过 ZIP 契约及 UPX 完整性校验，没有 Python／FFmpeg、个人配置或媒体。

## 公开核验结果

- 官网：[https://youtmd.com/](https://youtmd.com/)，`release.json` 的版本为 1.1.3，应用源码为上述 `efc0cb4`。`youtmd.cn` 保留路径及查询参数跳转。
- GitHub：[v1.1.3](https://github.com/ohnobug/youtmd_tool/releases/tag/v1.1.3)，标签精确指向 manifest 提交 `f2b3797`，没有推送本机其它未公开标签。
- 发布流程：[48239591248](https://github.com/ohnobug/youtmd_tool/actions/runs/48239591248)，Windows 作业 `148083082608` 成功；流程校验官网下载流、上传草稿、回读资产校验后才公开。
- 官网三包完整可信 HTTPS 下载流 SHA256 全匹配。本机外网独立核验三个 HEAD 200／精确长度／Range 206（16 字节）；官网部署探针另验 1024 字节分段、双域 TLS、重定向及旧资产保留。
- GitHub 公共 API 的三资产大小与 SHA256 digest 逐项匹配 manifest，另有 `SHA256SUMS.txt`，共四个公开附件。
- 新官网目录 `/opt/youtmd/releases/20261209-1.1.3-d538069/dist`，容器 `59e571b1130b60876ac7a6344e16105006bdd1c9fd948ef0be2fdbfbcf9e2ebd` 健康、0 重启，镜像未变。旧 12 个 ZIP 与旧校验文件保持，当前共 15 个 ZIP。

功能与测试证据分别见 [F1 与 SRS](DEV-VALIDATION-20261209-CAPTURE.md)、[空直播密钥](DEV-VALIDATION-20261209-EMPTY-LIVE-KEY.md)、[复制提示与焦点](DEV-VALIDATION-20261209-COPY-FEEDBACK.md)。后者明确记录两份旧测试在基线也存在的全局焦点断言失败，不把它们计为通过。

## 发布前基线与恢复范围

正式版本原为 1.1.2，官网目录 `/opt/youtmd/releases/20261209-1.1.2-ca85f54/dist`。镜像继续使用 `caddy@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。最终切换前快照保存到 `/opt/youtmd/operations/20261209-before-1.1.3-final/`，已验证旧 12 个下载资产未变化，其它三个容器不在本次部署范围内。

应用代码的两项窄修分别可以撤销：

```sh
git revert --no-edit efc0cb467ccd2a45cb653f93c970e91c7acb262c
git revert --no-edit 67855a0a2719b4827e66e18123443e258dd2d301
```

第一条仅撤销复制反馈与相关检查，第二条仅撤销录屏焦点修复；实际恢复线上服务优先复用已验证的 1.1.2 目录和环境快照，执行前确认没有其它任务的后续发布需要保留。保留所有下载、TLS 卷、文章、图片、数据库、采集记录、个人配置、截图、录像及共享文件。

官网恢复 1.1.2 的精确命令（不恢复到 1.1.0）：

```sh
cd /opt/youtmd
cp operations/20261209-before-1.1.3-final/site.env .env
cp operations/20261209-before-1.1.3-final/compose.yaml compose.yaml
cp operations/20261209-before-1.1.3-final/Caddyfile Caddyfile
docker compose up -d --wait
```

官网最终审计提交 `bdb3c3fce9f496c0f798add42c6349d5ade891c2`，详见[独立官网部署记录](https://github.com/ohnobug/youtmd_com/blob/dev/deploy/DEPLOYMENT.md)。
