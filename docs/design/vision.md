# 视觉服务

## 服务入口

在仓库根目录使用 Python 3.10 执行以下命令。

```powershell
python -m pip install -r src\vision\requirements.txt
python src\vision\server.py
```

服务从脚本所在目录读取 `config.yaml`。WebSocket 默认端口为 8765。[健康状态](http://127.0.0.1:8766/health) 返回队列长度、已处理帧数、丢弃帧数和平均推理耗时。

## 模型文件

模型存放在 `src/vision/models`。YuNet 定位人脸，EmotiEff 分析表情，MediaPipe FaceLandmarker 判断眼部状态，HippoYD 判断张嘴状态。识别器初始化时也会加载 `open-closed-eye.onnx`。

## 历史版本

`websocket_no_server.py` 保留早期 PyTorch 实验代码，相关依赖列在 `requirements-legacy.txt`。默认服务独立运行。
