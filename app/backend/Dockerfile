FROM python:3.13-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
WORKDIR /srv
COPY backend/requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY common.py backend/app.py ./
RUN useradd -r -m -u 10001 appuser
USER 10001
EXPOSE 8081
CMD ["gunicorn", "-b", "0.0.0.0:8081", "--preload", "-w", "1", "--threads", "8", "app:app"]
