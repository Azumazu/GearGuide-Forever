#!/usr/bin/env python3
"""
Enchants and other permanent gear enhancements for GearGuide (build time only).

From the cmangos classic-db dump (GPL-3.0):
  * every spell that enchants an item for good (spell effect 53, ENCHANT_ITEM): its enchant ID (the
    2nd field of an item link), the items it fits (item class, subclass mask, inventory type mask)
    and its reagents;
  * how you get it: an Enchanting trainer (npc_trainer), a Formula (an item whose spell teaches it,
    through a "learn spell" spell, effect 36), or an item that applies it when used: armor kits,
    weapon chains, scopes, shield spikes, Arcanums, the Argent Dawn mantles... ("enhancement items",
    extras kind x = "e": the usual Questie merge gives them sources).

What an enchant gives ("+7 Agility") is in the game client's own data, not in the dump: the addon
reads it from an enchanted item's tooltip in game (GearGuideLearned.enchants) and releases ship what
was read, like set bonuses.

Data.lua: GearGuide_Data.enchants[enchant id] = {
  n = name, s = spell id, ic = item class (2 weapon, 4 armor), sm = item subclass mask,
  im = inventory type mask, sk = Enchanting skill needed, tr = 1 (a trainer teaches it),
  f = { formula item ids }, i = { item ids that apply it }, r = { reagent id, count, ... },
  p = { proc: s = proc spell, ppm = procs per minute, st = { stat buff }, dmg = average damage,
        vs = creature types it works on (Demonslaying) },
  t = the enchant's tooltip text ("+7 Agility") and d = its proc's buff duration (s), both read in game }
"""
from __future__ import annotations

import re
from pathlib import Path

ENCHANT_ITEM = 53     # SPELL_EFFECT_ENCHANT_ITEM (permanent)
LEARN_SPELL = 36      # SPELL_EFFECT_LEARN_SPELL (what Formulas and trainers cast to teach a recipe)
USE = 0               # item_template.spelltrigger: on use
ENCHANTING = 333      # skill line
# Weapon enchants that proc: the enchant's name -> its proc spell's name (spell_proc_item_enchant
# holds the proc spells and their rate, not which enchant casts them).
PROC_SPELLS = {"Crusader": "Holy Strength", "Fiery Weapon": "Fiery Weapon", "Lifestealing": "Life Steal",
               "Icy Chill": "Chilled", "Unholy Weapon": "Unholy Curse", "Demonslaying": "Smite Demon"}
SCHOOL_DAMAGE, HEALTH_LEECH, APPLY_AURA, MOD_STAT = 2, 9, 6, 29
STATS = ["STR", "AGI", "STA", "INT", "SPI"]  # MOD_STAT's misc value
EXCLUDE = re.compile(r"^zz|^Copy of|(?i:\btest\b)|QAEnchant|\bOLD\b|DEPRECATED|Deprecated|\[PH\]")


def _enchant_id(spell: dict) -> int | None:
    for k in (1, 2, 3):
        if spell.get(f"Effect{k}") == ENCHANT_ITEM:
            v = spell.get(f"EffectMiscValue{k}")
            return v if isinstance(v, int) and v > 0 else None
    return None


def _proc(spell: dict, ppm) -> dict:
    """What a proc spell does, in numbers: a stat buff, damage. Heals and debuffs aren't counted."""
    p = {"s": spell["Id"], "ppm": ppm}
    for k in (1, 2, 3):
        effect, base, sides = spell.get(f"Effect{k}"), spell.get(f"EffectBasePoints{k}") or 0, spell.get(f"EffectDieSides{k}") or 0
        avg = base + (1 + max(sides, 1)) / 2  # base + 1 .. base + sides
        avg = int(avg) if avg == int(avg) else round(avg, 1)
        if effect in (SCHOOL_DAMAGE, HEALTH_LEECH):
            p["dmg"] = p.get("dmg", 0) + avg
        elif effect == APPLY_AURA and spell.get(f"EffectApplyAuraName{k}") == MOD_STAT and avg > 0:
            stat = spell.get(f"EffectMiscValue{k}")
            for key in (STATS if stat == -1 else [STATS[stat]] if 0 <= stat < 5 else []):
                p.setdefault("st", {})[key] = avg
    if spell.get("TargetCreatureType"):
        p["vs"] = spell["TargetCreatureType"]
    return p


def enchant_data(dump: Path) -> tuple[dict[int, dict], dict[int, dict]]:
    """({enchant id: record}, {enhancement item id: extras record}). Enchants nobody can get (test
    spells, old copies) are left out."""
    from import_cmangos import read_tables
    t = read_tables(dump, {"spell_template", "item_template", "npc_trainer", "spell_proc_item_enchant"})
    spells = {r["Id"]: r for r in t["spell_template"] if isinstance(r.get("Id"), int)}
    procs = {spells[r["entry"]]["SpellName"]: _proc(spells[r["entry"]], r["ppmRate"])
             for r in t["spell_proc_item_enchant"] if r.get("entry") in spells and r.get("ppmRate")}
    enchant_spells = {sid: r for sid, r in spells.items() if _enchant_id(r)}

    def taught(sid):  # the enchant spell a "learn" spell teaches, or the spell itself
        if sid in enchant_spells:
            return sid
        r = spells.get(sid)
        for k in (1, 2, 3):
            if r and r.get(f"Effect{k}") == LEARN_SPELL and r.get(f"EffectTriggerSpell{k}") in enchant_spells:
                return r[f"EffectTriggerSpell{k}"]
        return None

    trainer: dict[int, int] = {}             # spell -> lowest skill a trainer asks for
    for r in t["npc_trainer"]:
        sid = taught(r.get("spell"))
        if sid:
            skill = r.get("reqskillvalue") if isinstance(r.get("reqskillvalue"), int) else 0
            trainer[sid] = min(trainer.get(sid, skill), skill)
    formulas: dict[int, list[int]] = {}      # spell -> formula item ids
    formula_skill: dict[int, int] = {}
    applied: dict[int, list[dict]] = {}      # spell -> item_template rows that apply it
    for r in t["item_template"]:
        if not r.get("name") or EXCLUDE.search(r["name"]):
            continue
        for k in range(1, 6):
            sid = r.get(f"spellid_{k}")
            if not isinstance(sid, int) or sid <= 0:
                continue
            if sid in enchant_spells and r.get(f"spelltrigger_{k}") == USE:
                applied.setdefault(sid, []).append(r)
                continue
            learned = taught(sid) if sid not in enchant_spells else None
            if learned:
                formulas.setdefault(learned, []).append(r["entry"])
                if isinstance(r.get("RequiredSkillRank"), int):
                    formula_skill[learned] = r["RequiredSkillRank"]

    enchants: dict[int, dict] = {}
    items: dict[int, dict] = {}
    for sid in sorted(enchant_spells):
        sp = enchant_spells[sid]
        name = " ".join((sp.get("SpellName") or "").split())
        if EXCLUDE.search(name):
            continue
        how_trainer, how_formula, how_items = sid in trainer, formulas.get(sid), applied.get(sid)
        if not (how_trainer or how_formula or how_items):
            # Nobody teaches it, yet it's a real Enchanting recipe: the one every enchanter starts
            # with (Enchant Bracer - Minor Health) is given with the profession.
            if not (name.startswith("Enchant ") and sp.get("Reagent1")):
                continue
            how_trainer = True
        eid = _enchant_id(sp)
        rec = enchants.setdefault(eid, {"n": name, "s": sid})
        if isinstance(sp.get("EquippedItemClass"), int) and sp["EquippedItemClass"] >= 0:
            rec["ic"] = sp["EquippedItemClass"]
        for col, key in (("EquippedItemSubClassMask", "sm"), ("EquippedItemInventoryTypeMask", "im")):
            v = sp.get(col)
            if isinstance(v, int) and v > 0:
                rec[key] = v
        if how_trainer:
            rec["tr"] = 1
            skill = trainer.get(sid, 1)
            rec["sk"] = min(rec.get("sk", skill), skill) if skill else rec.get("sk", 1)
        if how_formula:
            rec["f"] = sorted(set(rec.get("f", []) + how_formula))
            if formula_skill.get(sid):
                rec["sk"] = min(rec.get("sk", formula_skill[sid]), formula_skill[sid])
        if how_items:
            rec["i"] = sorted(set(rec.get("i", []) + [r["entry"] for r in how_items]))
            if len(how_items) == 1 and not (how_trainer or how_formula):
                rec["n"] = how_items[0]["name"]  # "Heavy Armor Kit" reads better than its spell's name
            for r in how_items:
                e = {"n": r["name"], "x": "e", "e": eid}
                if isinstance(r.get("Quality"), int):
                    e["q"] = r["Quality"]
                if isinstance(r.get("RequiredLevel"), int) and r["RequiredLevel"] > 0:
                    e["rl"] = r["RequiredLevel"]
                items[r["entry"]] = e
        proc = procs.get(PROC_SPELLS.get(name.split(" - ")[-1], ""))
        if proc:
            rec["p"] = proc
        if how_trainer or how_formula:
            reagents = []
            for k in range(1, 9):
                rid, cnt = sp.get(f"Reagent{k}"), sp.get(f"ReagentCount{k}")
                if isinstance(rid, int) and rid > 0 and isinstance(cnt, int) and cnt > 0:
                    reagents += [rid, cnt]
            if reagents:
                rec["r"] = reagents
    return enchants, items


def learned_enchants(saved: Path) -> dict[int, dict]:
    """Enchant texts read in game (GearGuideLearned.enchants): {enchant id: {t = text, d = its proc's
    buff duration, eq = slot it was seen on, for enchants the data doesn't know}}."""
    from build_db import LuaTableParser, as_dict
    data = LuaTableParser(saved.read_text(encoding="utf-8", errors="replace")).assignments()
    out = {}
    for eid, rec in as_dict((data.get("GearGuideLearned") or {}).get("enchants")).items():
        if not (isinstance(rec, dict) and str(eid).isdigit()):
            continue
        e = {}
        if isinstance(rec.get("t"), str) and rec["t"].strip():
            e["t"] = rec["t"].strip()
            if isinstance(rec.get("eq"), str):
                e["eq"] = rec["eq"]
        if isinstance(rec.get("d"), (int, float)) and not isinstance(rec["d"], bool) and rec["d"] > 0:
            e["d"] = rec["d"]
        if e:
            out[int(eid)] = e
    return out


def read_shipped(path: Path) -> dict[int, dict]:
    """The enchants (E[id]={...}) of a Data.lua written by write_lua."""
    if not path.exists():
        return {}
    from build_db import LuaTableParser
    out = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        m = re.match(r"^E\[(\d+)\]=(.*)$", line)
        if m:
            rec = LuaTableParser(m.group(2)).value()
            for k in ("f", "i", "r"):
                if isinstance(rec.get(k), dict):
                    rec[k] = [rec[k][j] for j in sorted(rec[k])]
            if isinstance(rec.get("p"), dict) and isinstance(rec["p"].get("st"), dict):
                rec["p"]["st"] = dict(rec["p"]["st"])
            out[int(m.group(1))] = rec
    return out


def merge(cmangos: dict[int, dict] | None, shipped: dict[int, dict], learned: dict[int, dict]) -> dict[int, dict]:
    """The enchants to ship: cmangos' records (else the shipped ones), with texts read in game (the
    newest wins). Enchants only seen in game (WoW: Forever's own) ship with their text and slot."""
    base = {eid: dict(rec) for eid, rec in (cmangos if cmangos is not None else shipped).items()}
    read = ("t", "d")  # what the game shows: text, proc duration
    for eid, rec in shipped.items():  # read before this release
        if eid in base:
            for k in read:
                if rec.get(k) and not base[eid].get(k):
                    base[eid][k] = rec[k]
        elif rec.get("t"):
            base[eid] = dict(rec)
    for eid, rec in learned.items():
        if eid in base:
            for k in read:
                if rec.get(k):
                    base[eid][k] = rec[k]
        elif rec.get("t"):  # seen on gear only: its text and slot
            base[eid] = dict(rec)
    return base
