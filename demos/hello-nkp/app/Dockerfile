# syntax=docker/dockerfile:1
ARG PYTHON_VERSION=3.12

# ---- build: resolve dependencies in a throwaway stage ----
FROM python:${PYTHON_VERSION}-slim AS build
WORKDIR /build
COPY requirements.txt .
RUN pip install --no-cache-dir --prefix=/install -r requirements.txt

# ---- runtime: minimal, non-root, read-only-rootfs friendly ----
FROM python:${PYTHON_VERSION}-slim
ARG APP_VERSION=dev
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    APP_VERSION=${APP_VERSION}

RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
COPY --from=build /install /usr/local
WORKDIR /srv
COPY src/ ./

USER 10001:10001
EXPOSE 8080
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8080", "--no-server-header"]
