FROM python:3.12-slim

WORKDIR /app
ENV PYTHONUNBUFFERED=1 \
    PIPER_VOICES_DIR=/voices

COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Русские голоса Piper запекаются в образ (≈120 МБ)
ARG PIPER_VOICES="dmitri irina"
COPY download_voices.py .
RUN PIPER_VOICES="$PIPER_VOICES" python download_voices.py

COPY app.py tts.py ./
COPY skills ./skills

EXPOSE 8000
CMD ["uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8000"]
