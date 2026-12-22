#!/usr/bin/env python3
"""Persistencia local del pack Brain Mini (SQLite, sin red ni Gen10)."""
import datetime as dt
import hashlib
import json
import os
import re
import sqlite3
import time
import uuid
from pathlib import Path
from zoneinfo import ZoneInfo

APP_SUPPORT = Path(os.environ.get("BRAIN_MINI_HOME", str(Path.home() / "Library/Application Support/BrainMini"))).expanduser()
RUNTIME_DIR = Path(__file__).resolve().parent
STATE_DIR = APP_SUPPORT / "state"
DB_PATH = STATE_DIR / "state.sqlite3"
CONFIG_PATH = APP_SUPPORT / "config.json"
ID_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9._-]{0,95}$")
PROTECTED_ACTIONS = {"deploy", "publish", "send", "delete", "credentials", "permissions", "payments", "production_write", "external_transfer", "medical_claim"}
INFER_CATEGORIES = {"summary", "extraction", "classification", "creative", "strategy", "brain_reporting", "draft", "chat"}


def now():
    return time.time()


def now_iso():
    return dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds")


def iso(ts):
    if ts is None:
        return None
    return dt.datetime.fromtimestamp(float(ts), dt.timezone.utc).isoformat(timespec="seconds")


def canonical(value):
    return json.dumps(value, ensure_ascii=False, sort_keys=True, separators=(",", ":"))


def digest(value):
    return hashlib.sha256(canonical(value).encode()).hexdigest()


def fail(message):
    raise ValueError(message)


def safe_id(value):
    if not isinstance(value, str) or not ID_RE.fullmatch(value):
        fail("Invalid identifier")
    return value


def db():
    STATE_DIR.mkdir(parents=True, exist_ok=True, mode=0o700)
    conn = sqlite3.connect(DB_PATH, timeout=10, isolation_level=None)
    conn.row_factory = sqlite3.Row
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA busy_timeout=10000")
    conn.executescript("""
    CREATE TABLE IF NOT EXISTS jobs (
      id TEXT PRIMARY KEY, manifest TEXT NOT NULL, digest TEXT NOT NULL, route TEXT NOT NULL,
      status TEXT NOT NULL, priority INTEGER NOT NULL, attempts INTEGER NOT NULL DEFAULT 0,
      next_run REAL NOT NULL, created REAL NOT NULL, updated REAL NOT NULL,
      lease TEXT, expires REAL, output TEXT, evidence TEXT, elapsed REAL, tokens INTEGER,
      night_only INTEGER NOT NULL DEFAULT 0
    );
    CREATE TABLE IF NOT EXISTS events (
      seq INTEGER PRIMARY KEY AUTOINCREMENT, task_id TEXT NOT NULL, phase TEXT NOT NULL,
      detail TEXT NOT NULL, at TEXT NOT NULL
    );
    CREATE TABLE IF NOT EXISTS control (
      id TEXT PRIMARY KEY, paused INTEGER NOT NULL DEFAULT 0, reason TEXT, updated REAL
    );
    CREATE TABLE IF NOT EXISTS worker (
      id TEXT PRIMARY KEY, state TEXT, last_seen REAL, memory TEXT, ready_models TEXT
    );
    CREATE INDEX IF NOT EXISTS jobs_ready ON jobs(status,next_run,priority);
    INSERT OR IGNORE INTO control(id,paused,updated) VALUES('global',0,0);
    """)
    return conn


def default_config():
    return {
        "endpoint": "http://127.0.0.1:10100/inference/v1",
        "model_id": "",
        "profile": "auto",
        "installed_by": "Brain-Mini pack",
    }


def load_config():
    cfg = default_config()
    try:
        data = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            cfg.update(data)
    except (OSError, ValueError):
        pass
    return cfg


def save_config(cfg):
    APP_SUPPORT.mkdir(parents=True, exist_ok=True, mode=0o700)
    tmp = CONFIG_PATH.with_suffix(f".tmp-{os.getpid()}")
    tmp.write_text(json.dumps(cfg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    os.replace(tmp, CONFIG_PATH)


def endpoint():
    cfg = load_config()
    base = str(cfg.get("endpoint") or "http://127.0.0.1:10100/inference/v1").rstrip("/")
    return base if base.endswith("/v1") else base + "/v1"


def next_night(now_dt=None):
    tz = ZoneInfo("Europe/Madrid")
    current = (now_dt or dt.datetime.now(tz)).astimezone(tz)
    due = dt.datetime.combine(current.date(), dt.time(2), tz)
    if due <= current:
        due = dt.datetime.combine(current.date() + dt.timedelta(days=1), dt.time(2), tz)
    return due.timestamp()


def event(conn, task_id, phase, detail=None):
    conn.execute("INSERT INTO events(task_id,phase,detail,at) VALUES(?,?,?,?)",
                 (task_id, phase, canonical(detail or {}), now_iso()))


def validate_manifest(task):
    if not isinstance(task, dict):
        fail("Task manifest must be an object")
    safe_id(task.get("id"))
    for key in ("project", "objective"):
        if not isinstance(task.get(key), str) or not task[key].strip() or len(task[key]) > 4000:
            fail("Invalid " + key)
    if "title" in task and (not isinstance(task["title"], str) or not task["title"].strip() or len(task["title"]) > 200):
        fail("Invalid title")
    if task.get("risk", "low") not in ("low", "medium", "high"):
        fail("Risk must be explicit")
    if task.get("complexity", "low") not in ("low", "medium", "high"):
        fail("Complexity must be explicit")
    priority = task.get("priority", 50)
    if type(priority) is not int or not 0 <= priority <= 100:
        fail("Priority invalid")
    actions = task.get("actions", ["draft"])
    if not isinstance(actions, list) or any(not isinstance(a, str) for a in actions):
        fail("Invalid actions")
    if any(a in PROTECTED_ACTIONS for a in actions):
        task["risk"] = "high"
    acceptance = task.get("acceptance")
    if not isinstance(acceptance, list) or not acceptance or any(not isinstance(a, str) or not a.strip() for a in acceptance):
        fail("Acceptance criteria required")
    budget = task.get("budget", {})
    if not isinstance(budget, dict) or budget.get("paid_api_allowed", False) is not False:
        fail("Cloud spending disabled")
    for key, max_n in (("max_output_tokens", 15000), ("max_runtime_minutes", 240)):
        if key in budget and (type(budget[key]) is not int or not 1 <= budget[key] <= max_n):
            fail("Invalid budget " + key)
    if "plan" in task:
        plan = task["plan"]
        if not isinstance(plan, dict) or set(plan) != {"filename", "content", "version", "sha256"}:
            fail("Invalid plan artifact")
        content = plan.get("content")
        if not isinstance(content, str) or not content.strip() or len(content.encode("utf-8")) > 32000:
            fail("Invalid plan content")
        if not isinstance(plan.get("filename"), str) or not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._-]{0,119}", plan["filename"]) or not plan["filename"].lower().endswith((".md", ".markdown", ".txt")):
            fail("Invalid plan filename")
        if type(plan.get("version")) is not int or not 1 <= plan["version"] <= 100:
            fail("Invalid plan version")
        expected = hashlib.sha256(content.encode("utf-8")).hexdigest()
        if not isinstance(plan.get("sha256"), str) or plan["sha256"] != expected or task.get("plan_sha256") != expected:
            fail("Plan digest mismatch")
    if "steps" in task:
        steps = task["steps"]
        if not isinstance(steps, list) or len(steps) > 100 or any(not isinstance(s, str) or not s.strip() or len(s) > 300 for s in steps):
            fail("Invalid steps")
    if len(canonical(task).encode("utf-8")) > 65536:
        fail("Task manifest too large")
    return task


def route_for(task):
    category = task.get("category", "summary")
    actions = task.get("actions", [])
    if task.get("risk") == "high" or any(a in PROTECTED_ACTIONS for a in actions):
        return {"mode": "review", "agent": "human", "model": "none", "reason": "protected_action_or_high_risk"}
    if category == "deterministic":
        return {"mode": "deterministic", "agent": "local", "model": "none", "reason": "deterministic_category"}
    if category in INFER_CATEGORIES:
        return {"mode": "infer", "agent": "local", "model": "small", "reason": "standalone_local_ai"}
    return {"mode": "review", "agent": "human", "model": "none", "reason": "category_requires_review"}


def propose(task):
    task = validate_manifest(dict(task))
    ident = task["id"]
    route = route_for(task)
    conn = db()
    try:
        row = conn.execute("SELECT status FROM jobs WHERE id=?", (ident,)).fetchone()
        if row:
            return {"id": ident, "status": row["status"], "route": route, "duplicate": True}
        stamp = now()
        conn.execute("INSERT INTO jobs(id,manifest,digest,route,status,priority,attempts,next_run,created,updated,night_only) VALUES(?,?,?,?,?,?,0,?,?,?,0)",
                     (ident, canonical(task), digest(task), canonical(route), "proposed", int(task.get("priority", 50)), stamp, stamp, stamp))
        event(conn, ident, "proposed", {"route": route})
        return {"id": ident, "status": "proposed", "route": route, "duplicate": False}
    finally:
        conn.close()


def job_payload(row):
    task = json.loads(row["manifest"])
    route = json.loads(row["route"])
    return {
        "id": row["id"],
        "project": task.get("project", "—"),
        "objective": task.get("objective", task.get("title", "—")),
        "title": task.get("title", ""),
        "status": row["status"],
        "priority": row["priority"],
        "route": route,
        "attempts": row["attempts"],
        "next_run": iso(row["next_run"]),
        "created_at": iso(row["created"]),
        "updated_at": iso(row["updated"]),
        "night_only": bool(row["night_only"]),
    }


def list_jobs(limit=200):
    conn = db()
    try:
        rows = conn.execute("SELECT * FROM jobs ORDER BY priority DESC, created DESC LIMIT ?", (limit,)).fetchall()
        return [job_payload(row) for row in rows]
    finally:
        conn.close()


def paused():
    conn = db()
    try:
        row = conn.execute("SELECT paused FROM control WHERE id='global'").fetchone()
        return bool(row["paused"]) if row else False
    finally:
        conn.close()


def decide(ident, decision, evidence, at=None, night=False):
    safe_id(ident)
    decision = {"schedule": "schedule"}.get(decision, decision)
    if decision == "night":
        decision = "schedule"
        night = True
        at = next_night()
    if decision not in ("now", "queue", "schedule", "chat", "decline"):
        fail("Invalid decision")
    if not isinstance(evidence, str) or not evidence.strip() or len(evidence) > 2000:
        fail("Explicit decision and evidence required")
    conn = db()
    try:
        row = conn.execute("SELECT * FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        if row["status"] != "proposed":
            fail("Task is not pending approval")
        status = {"now": "queued", "queue": "queued", "schedule": "scheduled", "chat": "chat", "decline": "rejected"}[decision]
        if decision == "schedule":
            if at is None:
                fail("Schedule must include --at")
            try:
                due = float(at)
            except (TypeError, ValueError):
                parsed = dt.datetime.fromisoformat(str(at))
                if parsed.utcoffset() is None:
                    fail("Timezone required")
                due = parsed.timestamp()
            if due <= now():
                fail("Schedule must be in the future")
        else:
            due = now()
        priority = 100 if decision == "now" else row["priority"]
        conn.execute("UPDATE jobs SET status=?,next_run=?,priority=?,evidence=?,updated=?,night_only=?,lease=NULL,expires=NULL WHERE id=?",
                     (status, due, priority, evidence, now(), 1 if night else row["night_only"], ident))
        event(conn, ident, "decision", {"decision": decision, "status": status, "due": iso(due), "evidence": evidence, "night": bool(night)})
        return {"id": ident, "status": status}
    finally:
        conn.close()


def show(ident):
    safe_id(ident)
    conn = db()
    try:
        row = conn.execute("SELECT * FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        data = dict(row)
        data["manifest"] = json.loads(data.pop("manifest"))
        data["route"] = json.loads(data.pop("route"))
        data["output"] = json.loads(row["output"]) if row["output"] else None
        data["next_run"] = iso(row["next_run"])
        data["created_at"] = iso(row["created"])
        data["updated_at"] = iso(row["updated"])
        data["night_only"] = bool(row["night_only"])
        return data
    finally:
        conn.close()


def events(ident):
    safe_id(ident)
    conn = db()
    try:
        rows = conn.execute("SELECT seq,phase,detail,at FROM events WHERE task_id=? ORDER BY seq", (ident,)).fetchall()
        return [{"seq": r["seq"], "phase": r["phase"], "detail": json.loads(r["detail"]), "at": r["at"]} for r in rows]
    finally:
        conn.close()


def chat(ident, message, evidence):
    safe_id(ident)
    if not isinstance(message, str) or not message.strip() or len(message) > 4000:
        fail("Message required (max 4000)")
    if not isinstance(evidence, str) or not evidence.strip() or len(evidence) > 2000:
        fail("Evidence required")
    conn = db()
    try:
        row = conn.execute("SELECT status FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        if row["status"] not in ("proposed", "queued", "scheduled", "awaiting_agent", "chat", "awaiting_review", "done"):
            fail("Task is not chatable")
        event(conn, ident, "chat", {"from": "human", "to": "agent", "message": message, "evidence": evidence})
        return {"task_id": ident, "chat": True}
    finally:
        conn.close()


def chat_history(ident):
    safe_id(ident)
    conn = db()
    try:
        rows = conn.execute("SELECT detail,at FROM events WHERE task_id=? AND phase='chat' ORDER BY seq", (ident,)).fetchall()
        messages = []
        for row in rows:
            detail = json.loads(row["detail"])
            messages.append({"from": detail.get("from", "human"), "to": detail.get("to", "agent"),
                             "message": detail.get("message", ""), "at": row["at"]})
        return {"task_id": ident, "messages": messages}
    finally:
        conn.close()


def set_pause(ident, pause, reason=None):
    safe_id(ident)
    conn = db()
    try:
        row = conn.execute("SELECT status FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        conn.execute("UPDATE control SET paused=?,reason=?,updated=? WHERE id='global'", (1 if pause else 0, reason, now()))
        event(conn, ident, "pause_requested" if pause else "resume_requested", {"reason": reason})
        return {"ok": True, "paused": bool(pause), "task_id": ident}
    finally:
        conn.close()


def priority(ident, value):
    safe_id(ident)
    if type(value) is not int or not 0 <= value <= 100:
        fail("Invalid priority")
    conn = db()
    try:
        row = conn.execute("SELECT status FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        if row["status"] not in ("proposed", "queued", "scheduled"):
            fail("Cannot reprioritize this status")
        conn.execute("UPDATE jobs SET priority=?,updated=? WHERE id=?", (value, now(), ident))
        event(conn, ident, "priority", {"priority": value})
        return {"id": ident, "priority": value}
    finally:
        conn.close()


def review(ident, decision, evidence, confirmed_stopped=False):
    safe_id(ident)
    if decision not in ("accept", "reject", "retry", "cancel"):
        fail("Invalid review decision")
    if not isinstance(evidence, str) or not evidence.strip():
        fail("Evidence required")
    conn = db()
    try:
        row = conn.execute("SELECT * FROM jobs WHERE id=?", (ident,)).fetchone()
        if not row:
            fail("Unknown task")
        status = row["status"]
        if status == "interrupted" and not confirmed_stopped:
            fail("Confirm previous worker stopped before resuming")
        target = None
        if decision == "accept" and status in ("awaiting_review", "awaiting_agent", "chat"):
            target = "done"
        elif decision == "reject" and status in ("awaiting_review", "awaiting_agent", "blocked", "interrupted", "proposed", "queued", "scheduled", "chat"):
            target = "rejected"
        elif decision == "retry" and status in ("blocked", "interrupted", "awaiting_review", "awaiting_agent") and row["attempts"] < 2:
            target = "queued"
        elif decision == "cancel" and status in ("proposed", "queued", "scheduled"):
            target = "cancelled"
        if not target:
            fail("Review not allowed for this status")
        conn.execute("UPDATE jobs SET status=?,evidence=?,next_run=?,updated=?,lease=NULL,expires=NULL WHERE id=?",
                     (target, evidence, now(), now(), ident))
        event(conn, ident, "review", {"decision": decision, "status": target, "evidence": evidence})
        return {"id": ident, "status": target}
    finally:
        conn.close()


def claim():
    conn = db()
    try:
        conn.execute("BEGIN IMMEDIATE")
        control = conn.execute("SELECT paused FROM control WHERE id='global'").fetchone()
        if control and control["paused"]:
            conn.execute("COMMIT")
            return {"status": "paused"}
        if conn.execute("SELECT 1 FROM jobs WHERE status='running' LIMIT 1").fetchone():
            conn.execute("COMMIT")
            return {"status": "idle"}
        stamp = now()
        row = conn.execute("SELECT * FROM jobs WHERE status IN ('queued','scheduled') AND next_run<=? ORDER BY priority DESC,created,id LIMIT 1", (stamp,)).fetchone()
        if not row:
            conn.execute("COMMIT")
            return {"status": "idle"}
        task = json.loads(row["manifest"])
        budget = task.get("budget", {})
        minutes = int(budget.get("max_runtime_minutes", 30) or 30)
        lease = uuid.uuid4().hex
        conn.execute("UPDATE jobs SET status='running',attempts=attempts+1,lease=?,expires=?,updated=? WHERE id=?",
                     (lease, stamp + minutes * 60 + 120, stamp, row["id"]))
        event(conn, row["id"], "claim", {"attempt": row["attempts"] + 1, "lease": lease})
        conn.execute("COMMIT")
        return {"id": row["id"], "status": "running", "lease": lease, "attempts": row["attempts"] + 1,
                "manifest": task, "route": json.loads(row["route"])}
    except Exception:
        try:
            conn.execute("ROLLBACK")
        except Exception:
            pass
        raise
    finally:
        conn.close()


def release(ident, lease, delay=30, reason="deferred"):
    conn = db()
    try:
        row = conn.execute("SELECT * FROM jobs WHERE id=? AND lease=? AND status='running'", (ident, lease)).fetchone()
        if not row:
            return False
        conn.execute("UPDATE jobs SET status='queued',attempts=MAX(0,attempts-1),lease=NULL,expires=NULL,next_run=?,updated=? WHERE id=?",
                     (now() + delay, now(), ident))
        event(conn, ident, "deferred", {"reason": reason, "delay": delay})
        return True
    finally:
        conn.close()


def finish(ident, lease, status, result=None, evidence=None, elapsed=None, tokens=None, reason=None):
    conn = db()
    try:
        row = conn.execute("SELECT * FROM jobs WHERE id=? AND lease=? AND status='running'", (ident, lease)).fetchone()
        if not row:
            fail("Stale or invalid lease")
        if status not in ("done", "awaiting_review", "awaiting_agent", "blocked", "interrupted", "queued"):
            fail("Invalid result status")
        next_run = now() if status != "queued" else now() + 60
        conn.execute("UPDATE jobs SET status=?,output=?,evidence=?,elapsed=?,tokens=?,lease=NULL,expires=NULL,updated=?,next_run=? WHERE id=?",
                     (status, canonical(result) if result is not None else None, evidence, elapsed, tokens, now(), next_run, ident))
        event(conn, ident, "result", {"status": status, "attempt": row["attempts"], "reason": reason,
                                      "elapsed_seconds": elapsed, "tokens": tokens})
        return {"id": ident, "status": status}
    finally:
        conn.close()


def heartbeat(state, report, ready_models):
    conn = db()
    try:
        conn.execute("INSERT INTO worker(id,state,last_seen,memory,ready_models) VALUES('mac',?,?,?,?) "
                     "ON CONFLICT(id) DO UPDATE SET state=excluded.state,last_seen=excluded.last_seen,memory=excluded.memory,ready_models=excluded.ready_models",
                     (state, now(), canonical(report) if report is not None else None, canonical(list(ready_models or []))))
    finally:
        conn.close()


def worker_info():
    conn = db()
    try:
        row = conn.execute("SELECT * FROM worker WHERE id='mac'").fetchone()
        if not row:
            return {"online": False, "state": "offline", "last_seen": None, "memory": None, "ready_models": []}
        online = (now() - float(row["last_seen"] or 0)) < 45
        return {
            "online": online,
            "state": row["state"] or "idle",
            "last_seen": iso(row["last_seen"]),
            "memory": json.loads(row["memory"]) if row["memory"] else None,
            "ready_models": json.loads(row["ready_models"]) if row["ready_models"] else [],
        }
    finally:
        conn.close()


def quick_report(profile=None):
    try:
        import memory_manager
        return memory_manager.quick_sample(profile or load_config().get("profile", "auto"))
    except Exception:
        return None
