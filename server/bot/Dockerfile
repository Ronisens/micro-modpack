FROM python:3.13-slim
RUN pip install --no-cache-dir "discord.py>=2.4,<3"
COPY console_bot.py /app/console_bot.py
CMD ["python", "-u", "/app/console_bot.py"]
