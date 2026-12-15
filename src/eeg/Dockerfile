FROM python:3.10-slim-bookworm

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

COPY src/eeg/requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

COPY src/eeg/server.py ./

EXPOSE 5000
CMD ["python", "server.py"]
