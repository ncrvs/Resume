"""Управление локальным стендом. Выполнять из каталога проекта."""
import argparse
import hashlib
import hmac
import json
import os
import re
from pathlib import Path
import secrets
import subprocess
import time
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parent
ENV = ROOT / ".env"
ARCHIVES = ROOT.parent / ".local" / "helpdesk"
settings = {}
environment = os.environ.copy()


def compose(*args, **kwargs):
    return subprocess.run(["docker", "compose", *args], cwd=ROOT, env=environment,
                          check=True, **kwargs)


def backup(directory=ARCHIVES):
    source = compose("exec", "-T", "api", "printenv", "PGHOST", "PGDATABASE",
                     capture_output=True, text=True)
    server, database = source.stdout.splitlines()
    if server not in ("primary", "recovery") or not re.fullmatch("desk|restored_[a-f0-9]{12}", database):
        raise ValueError("Неизвестная база")
    directory.mkdir(parents=True, exist_ok=True)
    file = directory / (time.strftime("%Y%m%d-%H%M%S-") + secrets.token_hex(4) + ".dump")
    with file.open("xb") as stream:
        compose("exec", "-T", server, "pg_dump", "-U", "postgres", "-Fc", database,
                stdout=stream)
    file.with_suffix(".mac").write_text(signature(file))
    print("Backup:", file, flush=True)
    return file


def signature(file):
    digest = hmac.new(settings["ADMIN_PASSWORD"].encode(), digestmod=hashlib.sha256)
    with file.open("rb") as stream:
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def restore(file):
    if not hmac.compare_digest(signature(file), file.with_suffix(".mac").read_text()):
        raise ValueError("Подпись копии не совпадает")
    compose("up", "-d", "--wait", "recovery")
    database = "restored_" + secrets.token_hex(6)
    command = ("exec", "-T", "recovery")
    compose(*command, "createdb", "-U", "postgres", database)
    compose(*command, "psql", "-U", "postgres", "-d", database, "-v", "ON_ERROR_STOP=1",
            "-c", f"REVOKE ALL ON DATABASE {database} FROM PUBLIC; "
                  f"GRANT CONNECT ON DATABASE {database} TO desk_app")
    with file.open("rb") as stream:
        compose(*command, "pg_restore", "-U", "postgres", "--single-transaction",
                "-d", database, stdin=stream)
    print("DESK_DATABASE=" + database, flush=True)
    return database


def check(condition, message):
    if not condition:
        raise RuntimeError(message)
    print("PASS", message, flush=True)


def request(path, body=None, method="GET", role="OPERATOR_KEY", expected=200):
    url = "http://127.0.0.1:18180" + path
    headers = {"Content-Type": "application/json", "X-API-Key": settings.get(role, "")}
    data = json.dumps(body).encode() if body is not None else None
    try:
        with urlopen(Request(url, data, headers, method=method), timeout=6) as response:
            code, result = response.status, json.load(response)
    except HTTPError as error:
        code, result = error.code, None
    if code != expected:
        raise RuntimeError(f"{method} {path}: {code}, expected {expected}")
    return result


def ready():
    for _ in range(40):
        try:
            request("/health")
            return
        except (OSError, RuntimeError):
            time.sleep(0.5)
    raise RuntimeError("API не готов")


def drill():
    environment.update(COMPOSE_PROJECT_NAME="deskdrill" + secrets.token_hex(6),
                       DESK_PORT="18180", DESK_TARGET="primary", DESK_DATABASE="desk")
    try:
        compose("up", "-d", "--build", "--wait")
        ready()
        sample = dict(requester="Иван", device="PC-01", issue="Не печатает принтер")
        request("/tickets", role="", expected=401)
        request("/tickets", sample, "POST", "READER_KEY", 403)
        request("/tickets", {}, "POST", expected=422)
        request("/tickets/999", expected=404)
        check(request("/tickets", role="READER_KEY") == [], "access and validation")
        for i in range(3):
            sample["device"] = f"PC-0{i+1}"
            request("/tickets", sample, "POST", expected=201)
        request("/tickets/1", {"status": None}, "PATCH", expected=422)
        request("/tickets/1", {"status": "in_progress", "assignee": "Анна"}, "PATCH")
        request("/tickets/2", {"status": "closed"}, "PATCH")
        check(len(request("/tickets?status=open")) == 1, "queue")
        paths = ["/tickets", "/stats"] + [f"/tickets/{i}/history" for i in range(1, 4)]
        snapshot = [request(path) for path in paths]
        check(sum(map(len, snapshot[2:])) == 5, "5 events")
        file = backup(ARCHIVES / "drill")
        request("/tickets", sample, "POST", expected=201)
        time.sleep(4)
        start = time.monotonic()
        compose("stop", "primary")
        request("/health", expected=503)
        time.sleep(4)
        database = restore(file)
        environment.update(DESK_TARGET="recovery", DESK_DATABASE=database)
        compose("up", "-d", "api")
        ready()
        check(snapshot == [request(path) for path in paths], "snapshot, history and stats")
        print("Seconds to verified recovery:", round(time.monotonic() - start, 2))
        check(request("/tickets", sample, "POST", expected=201)["id"] == 4, "sequence")
        check(len(request("/tickets/4/history")) == 1, "trigger")
        second = restore(backup(ARCHIVES / "drill"))
        count = compose("exec", "-T", "recovery", "psql", "-U", "postgres", "-d", second,
                        "-Atc", "SELECT count(*) FROM tickets", capture_output=True, text=True)
        check(count.stdout.strip() == "4", "backup after switch")
        time.sleep(4)
        logs = compose("logs", "--no-log-prefix", "monitor", capture_output=True, text=True)
        print(logs.stdout)
        check(logs.stdout.strip().splitlines()[-3:] == ["UP", "DOWN", "UP"], "monitor")
    finally:
        compose("--profile", "restore", "down", "-v")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("action", choices=["init", "backup", "restore", "drill"])
    parser.add_argument("archive", nargs="?", type=Path)
    args = parser.parse_args()
    if args.action == "init":
        with ENV.open("x") as stream:
            for name in ("ADMIN_PASSWORD", "APP_PASSWORD", "OPERATOR_KEY", "READER_KEY"):
                print(name + "=" + secrets.token_hex(32), file=stream)
    else:
        settings = dict(line.split("=", 1) for line in ENV.read_text().splitlines() if "=" in line)
        environment.update(settings)
        if args.action == "backup":
            backup()
        elif args.action == "drill":
            drill()
        elif args.archive:
            restore(args.archive)
        else:
            parser.error("Укажите файл .dump")
