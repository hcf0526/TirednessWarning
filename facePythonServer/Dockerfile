FROM python:3.10-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

RUN apt-get update \
    && apt-get install -y --no-install-recommends libegl1 libgl1 libgles2 libglib2.0-0 libgomp1 libportaudio2 \
    && rm -rf /var/lib/apt/lists/*

COPY requirements.txt ./
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --no-deps --index-url https://download.pytorch.org/whl/cpu torch==2.4.0 torchvision==0.19.0 \
    && pip install -r requirements.txt \
    && pip check

COPY websocket_server.py face_emotion_model.py config.yaml ./
COPY models/ ./models/

EXPOSE 8765 8766
CMD ["python", "websocket_server.py"]
