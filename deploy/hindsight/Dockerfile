FROM docker.m.daocloud.io/library/python:3.12-slim-bookworm

# 官方成品镜像仅发布到 GHCR；这里用官方 PyPI 包，pg0 和多语言向量检索都在本机运行。
RUN apt-get update \
    && apt-get install -y --no-install-recommends libgomp1 libicu72 libgssapi-krb5-2 libossp-uuid16 procps \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --create-home --uid 1000 hindsight

RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --timeout 120 'hindsight-api-slim[embedded-db,local-onnx]==1.4.0'

USER hindsight
WORKDIR /home/hindsight
CMD ["hindsight-api"]
