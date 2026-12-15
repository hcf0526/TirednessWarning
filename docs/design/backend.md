# 后端服务

## 模块

`src/backend` 下的 `common` 提供公共组件，`face-service` 管理摄像头、人员、预警和样本。默认服务端口为 8081。

## 构建

在项目根目录执行以下命令。

```powershell
mvn.cmd -f src\backend\pom.xml -pl face-service -am package
```

## 配置

Spring Boot 的默认配置位于 `src/backend/face-service/src/main/resources`。本地启动脚本以 `src/backend` 为工作目录，摄像头设置写入 `config/camera-config.json`。视频转发配置位于 `src/go2rtc/go2rtc.yaml`。容器和 Windows 发布版分别指定各自的配置路径。
