"""KinderSicherung backend (FastAPI + SQLite).

Transparent parental-control backend: a child device only appears after the
child pairs it with a short-lived code, and it can unpair itself at any time.
"""
import hashlib
import json
import os
import secrets
import sqlite3
import time
from contextlib import closing
from typing import List, Optional

from fastapi import Depends, FastAPI, Header, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field

DB_PATH = "kindersicherung.db"
PAIR_CODE_TTL = 15 * 60  # seconds
app = FastAPI(title="KinderSicherung API", version="1.0.0")

# CORS is only needed when the Flutter app runs in a browser (flutter run -d chrome).
# Native Android requests are not affected. Restrict origins in production:
#   export CORS_ORIGINS="https://parents.example.com"
_origins = [o.strip() for o in os.getenv("CORS_ORIGINS", "*").split(",") if o.strip()]
app.add_middleware(
    CORSMiddleware,
    allow_origins=_origins,
    allow_credentials=False,
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)


def db() -> sqlite3.Connection:
    con = sqlite3.connect(DB_PATH)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys = ON")
    return con


def init_db() -> None:
    with closing(db()) as con:
        con.executescript(
            """
            CREATE TABLE IF NOT EXISTS families(
              id INTEGER PRIMARY KEY AUTOINCREMENT, parent_hash TEXT UNIQUE NOT NULL);
            CREATE TABLE IF NOT EXISTS pair_codes(
              code TEXT PRIMARY KEY, family_id INTEGER NOT NULL, expires REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS devices(
              id INTEGER PRIMARY KEY AUTOINCREMENT, family_id INTEGER NOT NULL,
              name TEXT NOT NULL, token_hash TEXT UNIQUE NOT NULL, created REAL NOT NULL,
              FOREIGN KEY(family_id) REFERENCES families(id) ON DELETE CASCADE);
            CREATE TABLE IF NOT EXISTS reports(
              id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER NOT NULL, ts REAL NOT NULL,
              apps_json TEXT NOT NULL, usage_json TEXT NOT NULL,
              FOREIGN KEY(device_id) REFERENCES devices(id) ON DELETE CASCADE);
            CREATE TABLE IF NOT EXISTS events(
              id INTEGER PRIMARY KEY AUTOINCREMENT, device_id INTEGER NOT NULL, ts REAL NOT NULL,
              kind TEXT NOT NULL, package TEXT NOT NULL, name TEXT NOT NULL,
              FOREIGN KEY(device_id) REFERENCES devices(id) ON DELETE CASCADE);
            """
        )


init_db()


def h(token: str) -> str:
    return hashlib.sha256(token.encode()).hexdigest()


def bearer(authorization: Optional[str]) -> str:
    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(401, "Missing bearer token")
    return authorization[7:]


def parent_family(authorization: Optional[str] = Header(None)) -> int:
    token = h(bearer(authorization))
    with closing(db()) as con:
        row = con.execute("SELECT id FROM families WHERE parent_hash=?", (token,)).fetchone()
    if not row:
        raise HTTPException(401, "Invalid parent token")
    return row["id"]


def current_device(authorization: Optional[str] = Header(None)) -> sqlite3.Row:
    token = h(bearer(authorization))
    with closing(db()) as con:
        row = con.execute("SELECT * FROM devices WHERE token_hash=?", (token,)).fetchone()
    if not row:
        raise HTTPException(401, "Invalid device token")
    return row


def new_code() -> str:
    alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
    return "".join(secrets.choice(alphabet) for _ in range(8))


def issue_pair_code(con: sqlite3.Connection, family_id: int) -> dict:
    con.execute("DELETE FROM pair_codes WHERE expires < ?", (time.time(),))
    code = new_code()
    con.execute("INSERT INTO pair_codes VALUES(?,?,?)", (code, family_id, time.time() + PAIR_CODE_TTL))
    return {"pair_code": code, "expires_in": PAIR_CODE_TTL}


# ---------- models ----------
class AppItem(BaseModel):
    name: str = Field(max_length=200)
    package: str = Field(max_length=200)


class UsageItem(BaseModel):
    package: str = Field(max_length=200)
    minutes: int = Field(ge=0, le=24 * 60)


class Report(BaseModel):
    apps: List[AppItem] = Field(max_length=2000)
    usage: List[UsageItem] = Field(default_factory=list, max_length=2000)


class PairRequest(BaseModel):
    pair_code: str = Field(min_length=8, max_length=8)
    device_name: str = Field(min_length=1, max_length=60)


# ---------- parent ----------
@app.post("/families")
def create_family():
    token = secrets.token_urlsafe(32)
    with closing(db()) as con:
        cur = con.execute("INSERT INTO families(parent_hash) VALUES(?)", (h(token),))
        out = issue_pair_code(con, cur.lastrowid)
        con.commit()
    return {"parent_token": token, **out}


@app.post("/pair-code")
def pair_code(family_id: int = Depends(parent_family)):
    with closing(db()) as con:
        out = issue_pair_code(con, family_id)
        con.commit()
    return out


@app.get("/devices")
def list_devices(family_id: int = Depends(parent_family)):
    with closing(db()) as con:
        rows = con.execute("SELECT * FROM devices WHERE family_id=?", (family_id,)).fetchall()
        result = []
        for d in rows:
            last = con.execute(
                "SELECT ts, apps_json FROM reports WHERE device_id=? ORDER BY ts DESC LIMIT 1", (d["id"],)
            ).fetchone()
            result.append({
                "id": d["id"], "name": d["name"],
                "last_sync": last["ts"] if last else None,
                "app_count": len(json.loads(last["apps_json"])) if last else 0,
            })
    return result


@app.get("/devices/{device_id}")
def device_detail(device_id: int, family_id: int = Depends(parent_family)):
    with closing(db()) as con:
        d = con.execute("SELECT * FROM devices WHERE id=? AND family_id=?", (device_id, family_id)).fetchone()
        if not d:
            raise HTTPException(404, "Device not found")
        last = con.execute(
            "SELECT * FROM reports WHERE device_id=? ORDER BY ts DESC LIMIT 1", (device_id,)
        ).fetchone()
        events = con.execute(
            "SELECT ts, kind, package, name FROM events WHERE device_id=? ORDER BY ts DESC LIMIT 50", (device_id,)
        ).fetchall()
    return {
        "id": d["id"], "name": d["name"],
        "last_sync": last["ts"] if last else None,
        "apps": json.loads(last["apps_json"]) if last else [],
        "usage": json.loads(last["usage_json"]) if last else [],
        "events": [dict(e) for e in events],
    }


@app.delete("/devices/{device_id}")
def remove_device(device_id: int, family_id: int = Depends(parent_family)):
    with closing(db()) as con:
        cur = con.execute("DELETE FROM devices WHERE id=? AND family_id=?", (device_id, family_id))
        con.commit()
    if cur.rowcount == 0:
        raise HTTPException(404, "Device not found")
    return {"ok": True}


# ---------- child ----------
@app.post("/pair")
def pair(req: PairRequest):
    with closing(db()) as con:
        row = con.execute(
            "SELECT * FROM pair_codes WHERE code=? AND expires>=?", (req.pair_code.upper(), time.time())
        ).fetchone()
        if not row:
            raise HTTPException(400, "Invalid or expired pair code")
        token = secrets.token_urlsafe(32)
        cur = con.execute(
            "INSERT INTO devices(family_id,name,token_hash,created) VALUES(?,?,?,?)",
            (row["family_id"], req.device_name, h(token), time.time()),
        )
        con.execute("DELETE FROM pair_codes WHERE code=?", (row["code"],))
        con.commit()
    return {"device_id": cur.lastrowid, "device_token": token}


@app.post("/device/report")
def device_report(report: Report, device: sqlite3.Row = Depends(current_device)):
    now = time.time()
    with closing(db()) as con:
        prev = con.execute(
            "SELECT apps_json FROM reports WHERE device_id=? ORDER BY ts DESC LIMIT 1", (device["id"],)
        ).fetchone()
        if prev:
            old = {a["package"]: a["name"] for a in json.loads(prev["apps_json"])}
            new = {a.package: a.name for a in report.apps}
            for pkg in new.keys() - old.keys():
                con.execute("INSERT INTO events(device_id,ts,kind,package,name) VALUES(?,?,?,?,?)",
                            (device["id"], now, "installed", pkg, new[pkg]))
            for pkg in old.keys() - new.keys():
                con.execute("INSERT INTO events(device_id,ts,kind,package,name) VALUES(?,?,?,?,?)",
                            (device["id"], now, "removed", pkg, old[pkg]))
        con.execute(
            "INSERT INTO reports(device_id,ts,apps_json,usage_json) VALUES(?,?,?,?)",
            (device["id"], now,
             json.dumps([a.model_dump() for a in report.apps]),
             json.dumps([u.model_dump() for u in report.usage])),
        )
        con.execute(
            "DELETE FROM reports WHERE device_id=? AND id NOT IN "
            "(SELECT id FROM reports WHERE device_id=? ORDER BY ts DESC LIMIT 30)",
            (device["id"], device["id"]),
        )
        con.commit()
    return {"ok": True}


@app.delete("/device/me")
def unpair_self(device: sqlite3.Row = Depends(current_device)):
    """The child can always end the supervision from its own phone."""
    with closing(db()) as con:
        con.execute("DELETE FROM devices WHERE id=?", (device["id"],))
        con.commit()
    return {"ok": True}


@app.get("/health")
def health():
    return {"status": "ok"}
