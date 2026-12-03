"""Discord -> Minecraft console bridge for the Micro server.

Every message posted in one Discord channel, by one of the allowed users,
is sent to the server console over RCON. The bot replies with the output.
  list                 -> "There are 1 of a max of 20 players online: Alex"
  /time set day        -> leading slash is optional
  stop                 -> server shuts down; Docker starts it again

Settings come from server/.env (see .env.example):
  DISCORD_BOT_TOKEN, CONSOLE_CHANNEL_ID, CONSOLE_USER_IDS, RCON_PASSWORD
RCON_HOST / RCON_PORT are set in docker-compose.yml.
"""
import asyncio
import os
import re
import struct

import discord

TOKEN = os.environ["DISCORD_BOT_TOKEN"]
CHANNEL_ID = int(os.environ["CONSOLE_CHANNEL_ID"])
ALLOWED = {int(x) for x in re.split(r"[,\s]+", os.environ["CONSOLE_USER_IDS"]) if x}
RCON_HOST = os.environ.get("RCON_HOST", "mc")
RCON_PORT = int(os.environ.get("RCON_PORT", "25575"))
RCON_PASSWORD = os.environ["RCON_PASSWORD"]

AUTH, COMMAND, BOGUS = 3, 2, 100
FORMAT_CODES = re.compile(r"§.")


class RconError(Exception):
    pass


async def rcon(command: str, timeout: float = 10) -> str:
    """Run one command over Minecraft RCON and return its full output."""
    reader, writer = await asyncio.wait_for(
        asyncio.open_connection(RCON_HOST, RCON_PORT), timeout)

    def send(req_id: int, kind: int, body: str) -> None:
        data = body.encode("utf-8")
        writer.write(struct.pack("<iii", len(data) + 10, req_id, kind) + data + b"\x00\x00")

    async def receive() -> tuple[int, str]:
        size = struct.unpack("<i", await reader.readexactly(4))[0]
        packet = await reader.readexactly(size)
        req_id, _kind = struct.unpack("<ii", packet[:8])
        return req_id, packet[8:-2].decode("utf-8", "replace")

    try:
        send(1, AUTH, RCON_PASSWORD)
        await writer.drain()
        req_id, _ = await asyncio.wait_for(receive(), timeout)
        if req_id == -1:
            raise RconError("RCON password rejected")
        send(2, COMMAND, command)
        # Long output arrives in several packets. A second, bogus request
        # marks the end: everything before its reply belongs to the command.
        send(3, BOGUS, "")
        await writer.drain()
        parts = []
        while True:
            req_id, body = await asyncio.wait_for(receive(), timeout)
            if req_id == 3:
                break
            if req_id == 2:
                parts.append(body)
        return "".join(parts)
    finally:
        writer.close()


def chunks(text: str, size: int = 1900) -> list[str]:
    out = []
    while text:
        cut = text.rfind("\n", 0, size) if len(text) > size else len(text)
        cut = cut if cut > 0 else size
        out.append(text[:cut])
        text = text[cut:].lstrip("\n")
    return out


intents = discord.Intents.default()
intents.message_content = True
client = discord.Client(intents=intents)


@client.event
async def on_ready() -> None:
    print(f"Logged in as {client.user}; console channel {CHANNEL_ID}, {len(ALLOWED)} allowed user(s)")


@client.event
async def on_message(message: discord.Message) -> None:
    if message.author.bot or message.channel.id != CHANNEL_ID:
        return
    if message.author.id not in ALLOWED:
        await message.add_reaction("⛔")
        return
    command = message.content.strip().lstrip("/").strip()
    if not command:
        return
    async with message.channel.typing():
        try:
            output = FORMAT_CODES.sub("", await rcon(command)).strip()
        except RconError as e:
            await message.reply(f"⚠️ {e}", mention_author=False)
            return
        except (OSError, asyncio.TimeoutError, asyncio.IncompleteReadError):
            await message.reply("⚠️ Can't reach the server console. Is the server offline or still starting?",
                                mention_author=False)
            return
    if not output:
        await message.add_reaction("✅")
        return
    parts = chunks(output)
    for i, part in enumerate(parts[:3]):
        if i == 0:
            await message.reply(f"```\n{part}\n```", mention_author=False)
        else:
            await message.channel.send(f"```\n{part}\n```")
    if len(parts) > 3:
        await message.channel.send(f"(output cut off: {len(output)} characters total)")


client.run(TOKEN)
