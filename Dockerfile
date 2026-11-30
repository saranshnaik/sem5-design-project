# ADLP banking chatbot (Flask + T5-small sanitizer + Gemini). CPU-only PyTorch.
# The 231 MB sanitizer model is NOT in the image: mount ./model at /srv/model (read-only).
# The sentence-similarity model downloads on first start into the cache volume.
FROM python:3.11-slim@sha256:7032841967d07aa3353905945dc186901c89b6b319c61425f4439f677a4a8a34 AS build
ENV PIP_NO_CACHE_DIR=1 PIP_DISABLE_PIP_VERSION_CHECK=1
RUN python -m venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH
COPY requirements-docker.txt .
RUN pip install torch --index-url https://download.pytorch.org/whl/cpu \
    && pip install -r requirements-docker.txt

FROM python:3.11-slim@sha256:7032841967d07aa3353905945dc186901c89b6b319c61425f4439f677a4a8a34 AS runtime
RUN useradd --uid 10001 --create-home --shell /usr/sbin/nologin app \
    && mkdir -p /srv/app /srv/model /home/app/.cache/huggingface \
    && chown -R app:app /srv /home/app/.cache
COPY --from=build /opt/venv /opt/venv
ENV PATH=/opt/venv/bin:$PATH \
    PYTHONUNBUFFERED=1 \
    HF_HOME=/home/app/.cache/huggingface
# utils.py loads the model from ../../model relative to the backend folder
WORKDIR /srv/app/backend
COPY --chown=app:app app/backend /srv/app/backend
COPY --chown=app:app app/frontend /srv/app/frontend
USER app
VOLUME /home/app/.cache/huggingface
EXPOSE 5000
# One worker: the app keeps the original query in a module-level variable.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "--timeout", "180", "app:app"]
