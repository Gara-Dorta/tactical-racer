FROM python:3.15-alpine
LABEL org.opencontainers.image.source=https://github.com/Gara-Dorta/tactical-racer
COPY requirements.txt /app/requirements.txt
# openssl makes the server's certificate on its first start.
RUN apk add --no-cache openssl \
    && pip install --no-cache-dir -r /app/requirements.txt \
    && adduser -D -H -u 10001 server \
    && mkdir /data && chown server /data
COPY server.py /app/server.py
USER server
ENV PYTHONUNBUFFERED=1 SERVER_HOST=0.0.0.0 SERVER_PORT=8765 SERVER_DATA=/data
EXPOSE 8765
VOLUME /data
CMD ["python3", "/app/server.py"]
