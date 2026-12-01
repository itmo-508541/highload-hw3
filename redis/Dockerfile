# Образ генератора нагрузки для Redis.
# TODO: зафиксировать версию базового образа
FROM python:TODO-slim
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY load.py .
CMD ["python", "-u", "load.py"]
