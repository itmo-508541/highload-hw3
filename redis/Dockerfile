# Образ генератора нагрузки для Redis.
# Python 3.13: redis-py 8.2.0 требует Python >= 3.11.
FROM python:3.13.18-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY load.py .
CMD ["python", "-u", "load.py"]
