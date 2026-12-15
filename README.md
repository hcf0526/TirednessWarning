# TirednessWarning

疲劳预警系统用于查看摄像头画面、脑电信号和人员状态。用户可在设备管理页登记摄像头和脑电设备，在综合监测页查看实时预警，也可导入演示样本回放监测过程。

## 快速启动

安装 Docker Desktop 并启动 Docker 引擎。在项目根目录打开终端，运行以下命令。

```powershell
docker compose up -d --build
docker compose ps
```

服务启动后打开 [监测平台](http://127.0.0.1:5173)。首次构建会下载依赖。演示素材存放在 [样本目录](docs/samples)。

## 设备设置

1. 在设备管理页登记摄像头，测试视频预览。
2. 添加脑电设备，选择 WiFi 或串口并填写设备信息。使用本机串口时推荐采用 Windows 本地部署方式。
3. 在人员管理页绑定设备，进入综合监测页查看数据。

## 停止服务

使用以下命令停止容器并保留数据卷。

```powershell
docker compose down
```

## Windows 本地运行

按照 [环境安装指南](docs/deployment/WIFI_WINDOWS_DEPLOYMENT.md) 安装依赖后，在项目根目录运行启动脚本。

```powershell
.\scripts\start.ps1
```

退出时运行停止脚本。

```powershell
.\scripts\stop.ps1
```

## 使用资料

- [Windows 便携版](docs/deployment/README-release.md)
- [增量更新](docs/deployment/README-incremental-update.md)
- [平板部署](docs/deployment/windows-tablet.md)
- [配网工具](src/wifi/README.md)
- [开发指南](docs/design/development.md)
