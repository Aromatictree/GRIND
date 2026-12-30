extends RefCounted
## Each crew (Comms > Crew) as ONE battle room of its own, with its agents as the fighters. Before 2026-12-25 every agent
## was a Claude chat in the project's folder, so it looked like a second copy of that tab. main.gd _load_tabs skips those
## now, and this adds the crew. Same dictionary as a tab's feed, like codexfeed.gd.

const CrewView := preload("res://crewview.gd")
const BattleLog := preload("res://battlelog.gd")
const REST_MS := 7200000.0            # a finished crew keeps its room for two hours
const HOLD_MS := 7.0 * 86400000.0     # one that waits for your yes keeps it for a week
const ALLY := {"Explore": "Finder", "general-purpose": "Worker", "Plan": "Planner", "fork": "Twin", "ChatGPT": "Wildcard"}


static func tabs(now: float) -> Array:
	var out: Array = []
	for j in CrewView.jobs():
		var t := tab(j, now)
		if not t.is_empty():
			out.append(t)
	return out


static func tab(j: Dictionary, now: float) -> Dictionary:
	var s: Dictionary = j["state"]
	var ph: String = j["phase"]
	var busy: bool = ph in CrewView.ACTIVE
	var beat := BattleLog.num(s.get("beat"), j["at"])
	if ph in ["queued", "discarded"] or not busy and now - beat > (HOLD_MS if ph in ["plan", "ready"] else REST_MS):
		return {}
	var agents: Array = s.get("agents", [])
	var evs: Array = [{"kind": "prompt", "text": str(j["job"].get("goal", "")).left(200), "at": j["at"]}]
	var calls := 0
	var hits := 0
	var out: Array = []
	for a in agents:
		var ally := str(ALLY.get(str(a.get("ally", "")), "Wildcard"))
		var line := "%s: %s, %s" % [ally, a.get("role", "Agent"), a.get("name", "")]
		calls += int(BattleLog.num(a.get("calls")))
		evs.append({"kind": "summon", "by": "summoner", "text": line, "at": BattleLog.num(a.get("start"))})
		if a.get("state") == "working":
			out.append({"ally": ally, "task": "%s, %s" % [a.get("role", ""), a.get("name", "")], "startedAt": BattleLog.num(a.get("start"))})
		else:
			evs.append({"kind": "return" if a.get("state") == "done" else "hit", "by": "summoner", "text": line, "at": BattleLog.num(a.get("end"))})
			hits += 0 if a.get("state") == "done" else 1
	for e in s.get("events", []) if s.get("events") is Array else []:
		if e is Dictionary:
			evs.append({"kind": str(e.get("kind", "tool")), "by": str(e.get("by", "")), "text": str(e.get("text", "")), "at": BattleLog.num(e.get("at"))})
	if not busy:
		evs.append({"kind": "turn", "ok": ph in ["ready", "done", "merged", "plan"], "text": str(CrewView.PHASES.get(ph, ph)), "at": beat})
	evs.sort_custom(func(a, b): return a["at"] < b["at"])
	var t := {"ai": "crew", "crew": j["id"], "sessionId": "crew-" + str(j["id"]), "name": "Crew: " + CrewView.title(j), "cwd": str(j["job"].get("project", "")),
		"needsAt": 0.0, "state": "working" if busy else "waiting", "openedAt": j["at"], "updatedAt": beat, "events": evs.slice(-40), "summonsOut": out if busy else [],
		"turn": {"startedAt": BattleLog.num(s.get("at"), j["at"]), "calls": calls, "hits": hits, "tests": 1 if s.get("test") is Dictionary else 0, "summons": agents.size(), "by": s["by"] if s.get("by") is Dictionary else {}},
		"tokens": {"in": BattleLog.num(s.get("tokens")), "re": BattleLog.num(s.get("reread")), "out": 0.0}, "vitals": {"costUsd": BattleLog.num(s.get("cost"))},
		"quest": str(j["job"].get("quest", "")), "exchange": {"ok": true, "you": str(j["job"].get("goal", "")), "aura": str(CrewView.PHASES.get(ph, ph)), "you_at": "", "aura_at": ""}}
	if not busy:
		t["lastTurnEndAt"] = beat
		t["waitMs"] = maxf(0.0, now - beat)
	return t
