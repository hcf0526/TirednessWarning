# 开发指南

## 目录结构

| 目录 | 职责 | 入口 |
| --- | --- | --- |
| `src/frontend` | 监测页面、状态展示、设备管理 | `npm run dev` |
| `src/backend` | Java 业务服务 | `face-service` |
| `src/vision` | 视频帧分析 | `server.py` |
| `src/eeg` | 脑电数据采集、信号处理 | `server.py` |
| `src/go2rtc` | 视频转发 | `go2rtc.yaml` |
| `src/firmware` | ESP32 固件 | `platformio.ini` |
| `src/wifi` | Windows 配网工具 | `build.ps1` |

## 本地环境

开发环境使用 JDK 17 或 21、Maven 3.9、Node.js 22 及 Python 3.10。以下命令在仓库根目录执行。Windows 启动脚本优先使用已激活的 Python 虚拟环境，也可自动查找根目录中的 `.venv`。

```powershell
py -3.10 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r src\vision\requirements.txt -r src\eeg\requirements.txt
npm.cmd --prefix src\frontend ci
.\scripts\start.ps1 -DryRun
.\scripts\start.ps1
```

Linux 环境使用 `bash scripts/start.sh` 和 `bash scripts/stop.sh`。请安装 Linux 版 go2rtc 并加入 PATH，或将可执行文件放在 `src/go2rtc/go2rtc`。

## 自动化测试

```powershell
npm.cmd --prefix src\frontend test
npm.cmd --prefix src\frontend run build
mvn.cmd -f src\backend\pom.xml -pl face-service -am test
.\.venv\Scripts\python.exe -m unittest discover -s src\eeg\tests
.\.venv\Scripts\python.exe -m unittest discover -s src\vision\tests
.\src\wifi\build.ps1
.\src\wifi\test.ps1
docker compose config --quiet
```

## 版本发布

```powershell
.\scripts\build\release.ps1 -PythonExe (Resolve-Path .\.venv\Scripts\python.exe).Path
.\scripts\update\build.ps1 -PythonExe (Resolve-Path .\.venv\Scripts\python.exe).Path
```

完整发布脚本将服务和运行环境复制到 `TirednessWarning-Release`。增量构建脚本生成按日期命名的目录和 ZIP 包。`scripts/deploy` 存放发布版启动模板及现场部署工具。`scripts/update/install.ps1` 在增量包内以 `update.ps1` 运行。

发布包保留 `apps/face-python/websocket_server.py` 和 `apps/eeg-python/EEG_0417.py` 两个入口，分别对应源码中的 `src/vision/server.py` 和 `src/eeg/server.py`。

## 历史资料

[早期系统设计](设计文档.md) 和 [原始 API 设计](../api/接口设计.md) 记录早期实现。当前运行方式见 [后端服务](backend.md) 和 [视觉服务](vision.md)。`src/backend/legacy` 保存从前端工程迁出的旧版 Java 代码，Maven 仅构建 `common` 和 `face-service`。
