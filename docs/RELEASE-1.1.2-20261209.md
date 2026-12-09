# 1.1.2 正式发布记录 · 2026-12-09

1.1.2 已正式发布到官网及 GitHub Releases。1.1.1 仅本机验证，从未公开；本次没有覆盖 1.1.0 或更早版本的下载文件。

## 代码与发布身份

- 实际构建源码：`ac23fe5b05bfd1a5a0851eb941b1a23b20b62b0e`。
- 后续运动帧、循环扩展字节测试提交：`d13f46f`，不改变业务源码。
- 发行 manifest 与 `v1.1.2` 指向：`5efc311f648b6b8f646ceb79250c6853de908628`。
- 官网：[https://youtmd.com/](https://youtmd.com/)，`youtmd.cn` 保留 URI 与查询参数跳转至该站。
- GitHub：[v1.1.2](https://github.com/ohnobug/youtmd_tool/releases/tag/v1.1.2)，已公开、非预发布、为 latest。
- Windows 发布流程：[48227811358](https://github.com/ohnobug/youtmd_tool/actions/runs/48227811358)，作业 `148043807420` 全部成功。流程先下载官网包验证，再上传草稿、重新下载校验，最后公开 Release。

## 已验证产物

| 文件 | 字节数 | SHA256 |
| --- | ---: | --- |
| `youtmd-tool-1.1.2-windows-x64.zip` | 6235747 | `eb7ae61db77798494f2f6fe1d1b49bb60c403a3ac2313771d89b937be1a8015d` |
| `youtmd-tool-1.1.2-windows-x64-ocr.zip` | 23863724 | `105f2323aca29eeb2c4b478bca42ab5f59bf685de39c56ca423a3d6152658788` |
| `ocr-int8-models-1.1.2.zip` | 3755499 | `43b51136236960f7a2da59f3cc93bab3d61916b48bb62daed418641ed5296857` |

官网三个包的完整可信 HTTPS 流 SHA 均匹配；用户电脑外网另验 `release.json` 版本和 sourceCommit、三个包 HEAD 200 / 精确长度 / Range 206。GitHub 公共 API 的三个资产大小及 SHA256 digest 也逐项匹配，另有 `SHA256SUMS.txt`，共四个公开附件。

构建、GIF、贴图缩放、多语言及 DPI 的证据见 [GIF 验证](DEV-VALIDATION-20261208-GIF.md)和[直播／原生文件验证](DEV-VALIDATION-20261208-REMOTE-FILES.md)。本机实际资源管理器与重定向桌面的交互测试范围限制仍按验证文档记录，没有用合成目标测试替代真实操作验收。

## 官网基线与恢复范围

发布前记录的正式版本为 1.1.0，旧目录 `/opt/youtmd/releases/20261208-1.1.0-8bdc63f/dist`；镜像保持 `caddy@sha256:003a97808e781aa9f7e75cc2f43d34d461099031faf5e20faefb9f61126836f0`。本次使用新不可变目录 `/opt/youtmd/releases/20261209-1.1.2-ca85f54/dist`，发布前快照 `/opt/youtmd/operations/20261209-before-1.1.2/`。

确认没有后续官网发布需要保留时，恢复已验证 1.1.0 官网可在服务器执行：

```sh
cd /opt/youtmd
cp operations/20261209-before-1.1.2/site.env .env
docker compose up -d --wait
```

只恢复官网版本指针与对应容器，继续使用已验证镜像。不删除新旧下载、TLS 卷、文章、图片、数据库、采集记录或用户文件，也不回滚其它容器。完整官网部署和恢复证据存于独立 [官网仓库部署记录](https://github.com/ohnobug/youtmd_com/blob/dev/deploy/DEPLOYMENT.md)。本机配置与媒体不属于本次线上部署范围。
