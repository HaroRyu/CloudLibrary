FROM python:3.12-slim AS build

WORKDIR /build

COPY worker/requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

FROM python:3.12-slim

COPY --from=build /install /usr/local

WORKDIR /app

COPY backend/common.py worker/tasks.py ./

RUN useradd -u 10001 -m app

USER 10001

CMD ["celery","-A","tasks.queue","worker","--loglevel=INFO","--concurrency=1"]
