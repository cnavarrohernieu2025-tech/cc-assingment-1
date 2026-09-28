# ---- build stage ----
FROM python:3.12 AS build
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- final stage ----
FROM python:3.12-slim
RUN useradd --create-home --uid 10001 appuser \
 && mkdir /data && chown appuser:appuser /data
COPY --from=build /install /usr/local
WORKDIR /app
COPY . .
ENV GREETING="Hello from the container" DATA_DIR=/data PORT=8000
EXPOSE 8000
USER appuser
CMD ["python", "app.py"]
