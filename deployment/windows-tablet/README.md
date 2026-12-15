# Windows 平板启动

网站根目录为 `%USERPROFILE%\Github\TirednessWarning`，部署目录为 `%LOCALAPPDATA%\TirednessWarning`。每台平板由 Windows 用户自己的交互式登录任务启动网站及前摄服务。

## 摄像头

将 `ffmpeg.exe` 放入 `%LOCALAPPDATA%\Programs\TirednessWarning\ffmpeg`，使用带 DirectShow 和 libx264 的版本。项目中已包含 Windows 版 go2rtc。前摄程序根据 Windows 设备名及 DirectShow 设备能力选择前置摄像头，优先采用 1280 × 720。模型在线且连续约 30 秒没有新帧时，程序会改用下一组支持的格式。前摄暂时消失时会重新枚举，后摄保持关闭。

单独运行 `camera.ps1 -List` 可查看候选格式。Windows 取流服务只监听本机 18554 和 11984 端口。网站将摄像头 `win_cam` 映射到 `rtsp://host.docker.internal:18554/win_cam`。Java 和网页预览共用这一路视频。

## 登录任务

运行 `install.ps1` 可将脚本复制到部署目录并为当前用户登记登录任务。支持 Windows PowerShell 5.1。登录后静默启动 Docker，等待网站、脑电、摄像头管理服务就绪后打开设备管理页。桌面启动命令打开综合监测页。桌面停止命令关闭网站与摄像头服务。

## 版本更新

平板的`restart.yaml`通过`APP_CAMERA_TABLET_RELAY`启用前摄映射。选择「本机摄像头」时保留原通道名称，后台使用`win_cam`。外部RTSP摄像头仍使用各自的地址。保存前点击「测试连接」可临时预览，关闭窗口时释放临时视频流。预览会在90秒内自动结束。

三台平板通过`camera-update.yaml`挂载`camera-support.jar`。补丁包含`VideoStreamAutoRunner`、`CameraConfigService`、`FaceDetectController`及其内部类。重新构建完整Java镜像后，移走部署目录里的补丁文件并重建人脸服务。请保留原有数据卷。日志位于部署目录中的`website.log`和`camera.log`。
