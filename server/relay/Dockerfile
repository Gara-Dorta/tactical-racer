FROM python:3.13-alpine
COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt \
    && adduser -D -H -u 10001 relay
COPY relay.py /app/relay.py
USER relay
ENV PYTHONUNBUFFERED=1 RELAY_HOST=0.0.0.0 RELAY_PORT=8765
EXPOSE 8765
CMD ["python3", "/app/relay.py"]
