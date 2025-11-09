FROM python:3.12-slim

ENV DEBIAN_FRONTEND=noninteractive

RUN python3 -m pip install openai

WORKDIR /app
COPY ./image-annotation/*.py /app/

VOLUME /input
VOLUME /output

ENTRYPOINT ["python3", "/app/main.py"]

