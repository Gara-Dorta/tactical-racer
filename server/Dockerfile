FROM python:3.13-alpine
COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt \
    && adduser -D -H -u 10001 server
COPY server.py /app/server.py
USER server
ENV PYTHONUNBUFFERED=1 SERVER_HOST=0.0.0.0 SERVER_PORT=8765
EXPOSE 8765
CMD ["python3", "/app/server.py"]
