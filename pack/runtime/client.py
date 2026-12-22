#!/usr/bin/env python3
"""CLI local de Brain Mini: mismo contrato que usa la app, sin SSH ni Gen10."""
import argparse
import json
import sys
import time
from pathlib import Path

BASE = Path(__file__).resolve().parent
sys.path.insert(0, str(BASE))
import store


def quick_snapshot_report():
    report = store.quick_report()
    if report is None:
        return None
    return report


def status_snapshot():
    worker = store.worker_info()
    report = worker.get("memory")
    fresh = False
    if report is not None:
        sampled = report.get("sampled_at")
        try:
            import datetime as dt
            stamp = dt.datetime.fromisoformat(sampled)
            if stamp.tzinfo is None:
                stamp = stamp.replace(tzinfo=dt.timezone.utc)
            fresh = abs((dt.datetime.now(dt.timezone.utc) - stamp).total_seconds()) < 90
        except Exception:
            fresh = False
    if not fresh:
        report = quick_snapshot_report()
        fresh = report is not None
    jobs = store.list_jobs()
    running = sum(1 for j in jobs if j.get("status") == "running")
    worker_out = {
        "id": "mac",
        "state": worker.get("state") or "offline",
        "online": bool(worker.get("online")),
        "last_seen": worker.get("last_seen"),
        "ready_models": worker.get("ready_models") or [],
    }
    return {
        "jobs": jobs,
        "memory": {
            "id": "mac",
            "fresh": bool(fresh),
            "report": report,
            "received_at": store.now_iso(),
        },
        "paused": store.paused(),
        "worker": worker_out,
        "running": running,
        "capacity": 1,
    }


def read_input(path):
    if path == "-":
        return json.loads(sys.stdin.read())
    return json.loads(Path(path).read_text(encoding="utf-8"))


def main():
    parser = argparse.ArgumentParser(prog="brain-mini-client")
    sub = parser.add_subparsers(dest="cmd", required=True)
    sub.add_parser("status")
    p_propose = sub.add_parser("propose")
    p_propose.add_argument("file", help="JSON file or - for stdin")
    for name in ("show", "events", "chat_history"):
        p = sub.add_parser(name)
        p.add_argument("id")
    p_chat = sub.add_parser("chat")
    p_chat.add_argument("id")
    p_chat.add_argument("message")
    p_chat.add_argument("--evidence", required=True)
    p_decide = sub.add_parser("decide")
    p_decide.add_argument("id")
    p_decide.add_argument("decision", choices=["now", "queue", "night", "schedule", "chat", "decline"])
    p_decide.add_argument("--at")
    p_decide.add_argument("--evidence", required=True)
    p_priority = sub.add_parser("priority")
    p_priority.add_argument("id")
    p_priority.add_argument("priority", type=int)
    for name in ("pause", "resume"):
        p = sub.add_parser(name)
        p.add_argument("id")
        if name == "pause":
            p.add_argument("--reason")
    p_review = sub.add_parser("review")
    p_review.add_argument("id")
    p_review.add_argument("decision", choices=["accept", "reject", "retry", "cancel"])
    p_review.add_argument("--evidence", required=True)
    p_review.add_argument("--confirmed-stopped", action="store_true")
    p_review.add_argument("--publish-summary")
    p_memory = sub.add_parser("memory")
    p_memory.add_argument("--profile", choices=["auto", "normal", "hybrid", "night"], default="auto")
    p_memory.add_argument("--report", action="store_true")
    p_memory.add_argument("--watch", action="store_true")
    p_memory.add_argument("--interval", type=int, default=30)
    p_probe = sub.add_parser("probe")
    p_probe.add_argument("--enable-inference", action="store_true")
    p_probe.add_argument("--profile", choices=["auto", "normal", "hybrid", "night"], default="auto")
    args = parser.parse_args()

    try:
        if args.cmd == "status":
            out = status_snapshot()
        elif args.cmd == "propose":
            out = store.propose(read_input(args.file))
        elif args.cmd == "show":
            out = store.show(args.id)
        elif args.cmd == "events":
            out = store.events(args.id)
        elif args.cmd == "chat":
            out = store.chat(args.id, args.message, args.evidence)
        elif args.cmd == "chat_history":
            out = store.chat_history(args.id)
        elif args.cmd == "decide":
            out = store.decide(args.id, args.decision, args.evidence, at=args.at, night=(args.decision == "night"))
        elif args.cmd == "priority":
            out = store.priority(args.id, args.priority)
        elif args.cmd == "pause":
            out = store.set_pause(args.id, True, args.reason)
        elif args.cmd == "resume":
            out = store.set_pause(args.id, False)
        elif args.cmd == "review":
            out = store.review(args.id, args.decision, args.evidence, args.confirmed_stopped)
        elif args.cmd == "memory":
            import memory_manager
            if args.watch:
                while True:
                    report = memory_manager.quick_sample(args.profile)
                    print(json.dumps(report, ensure_ascii=False), flush=True)
                    time.sleep(max(15, min(300, args.interval)))
            out = memory_manager.quick_sample(args.profile)
            if args.report:
                store.heartbeat(store.worker_info().get("state") if store.worker_info().get("online") else "offline",
                                out, store.worker_info().get("ready_models") or [])
        elif args.cmd == "probe":
            import memory_manager
            worker = store.worker_info()
            out = {"host": "Darwin", "memory": memory_manager.quick_sample(args.profile),
                   "worker": worker, "inference_opt_in": bool(args.enable_inference)}
        else:
            raise ValueError("Unknown command")
        print(json.dumps(out, ensure_ascii=False, indent=2))
        return 0
    except (ValueError, RuntimeError, OSError) as exc:
        print(str(exc), file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
