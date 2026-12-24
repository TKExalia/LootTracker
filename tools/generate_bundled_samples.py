#!/usr/bin/env python3
"""Validate reviewed source_samples.json and generate the WoW Lua data file."""
import argparse
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data/source_samples.json"
OUTPUT = ROOT / "BundledSamples.lua"
CLASSES = {"normal", "elite", "rare", "rareelite", "worldboss", "trivial", "minus"}
MIN_SAMPLES = 100


def require(condition, message):
    if not condition:
        raise ValueError(message)


def integer(value, low=0):
    return type(value) is int and low <= value < 2**53


def mapping(value, fields, optional=()):
    require(type(value) is dict, "expected object")
    require(set(fields) <= value.keys() <= set(fields) | set(optional), "unexpected/missing fields")
    return value


def items(listing, n):
    require(type(listing) is list, "items must be an array")
    result = {}
    for item in listing:
        mapping(item, ("key", "hits", "quantity", "minimum", "maximum"))
        key, hits, qty, low, high = (item[k] for k in ("key", "hits", "quantity", "minimum", "maximum"))
        require(type(key) is str and re.fullmatch(r"[1-9]\d*:-?\d+", key), "invalid item key")
        require(key not in result, "duplicate item key")
        require(integer(hits, 1) and hits <= n and integer(qty, 1) and integer(low, 1) and integer(high, low), "invalid item distribution")
        require(low * hits <= qty <= high * hits, "quantity outside observed range")
        result[key] = item
    return result


def validated(data):
    mapping(data, ("schema", "minimumSamples", "monsters", "disenchant"))
    require(type(data["schema"]) is int and data["schema"] == 1, "unsupported schema")
    require(type(data["minimumSamples"]) is int and data["minimumSamples"] == MIN_SAMPLES, "unexpected minimum")
    require(type(data["monsters"]) is list and type(data["disenchant"]) is list, "expected source arrays")
    mobs = {}
    for row in data["monsters"]:
        mapping(row, ("id", "samples", "coin", "items"), ("name", "classification"))
        id_, n = row["id"], row["samples"]
        require(integer(id_, 1) and id_ not in mobs and integer(n, MIN_SAMPLES), "invalid or duplicate monster")
        coin = mapping(row["coin"], ("total", "hits"), ("minimum", "maximum"))
        total, hits = coin["total"], coin["hits"]
        require(integer(total) and integer(hits) and hits <= n, "invalid coin totals")
        if hits:
            lo, hi = coin.get("minimum"), coin.get("maximum")
            require(integer(lo, 1) and integer(hi, lo) and lo * hits <= total <= hi * hits, "invalid coin range")
        else:
            require(total == 0 and "minimum" not in coin and "maximum" not in coin, "invalid zero-coin observation")
        if "name" in row:
            require(type(row["name"]) is str and len(row["name"]) > 0, "invalid name")
        if "classification" in row:
            require(type(row["classification"]) is str and row["classification"] in CLASSES, "invalid classification")
        by_key = items(row["items"], n)
        record = {"kills": n, "coin": total, "coinSamples": n, "coinHits": hits,
                  "coinObserved": total, "dropSamples": n, "quantitySamples": n,
                  "items": {k: {"count": v["quantity"]} for k, v in by_key.items()},
                  "dropHits": {k: v["hits"] for k, v in by_key.items()},
                  "quantityHits": {k: v["hits"] for k, v in by_key.items()},
                  "dropQuantity": {k: v["quantity"] for k, v in by_key.items()},
                  "quantityMin": {k: v["minimum"] for k, v in by_key.items()},
                  "quantityMax": {k: v["maximum"] for k, v in by_key.items()}}
        if hits:
            record.update(coinMin=coin["minimum"], coinMax=coin["maximum"])
        for field in ("name", "classification"):
            if field in row:
                record[field] = row[field]
        mobs[id_] = record
    # Retain DE observations for later review, but do not use them to change
    # the current Buddy/Salvager valuation policy.
    de = set()
    for row in data["disenchant"]:
        mapping(row, ("itemID", "status", "samples", "items"))
        id_, status, n = row["itemID"], row["status"], row["samples"]
        require(integer(id_, 1) and type(status) is str and status in {"normal", "boosted"} and integer(n, MIN_SAMPLES), "invalid disenchant source")
        require((id_, status) not in de and items(row["items"], n), "duplicate or empty disenchant source")
        de.add((id_, status))
    return {"minimumSamples": MIN_SAMPLES, "mobs": mobs}


def lua_string(value):
    # Quote all non-printable bytes and punctuation that can end a Lua string.
    return '"' + "".join(chr(b) if 32 <= b < 127 and b not in (34, 92) else f"\\{b:03d}" for b in value.encode("utf-8")) + '"'


def literal(value, depth=0):
    if type(value) is int:
        return str(value)
    if type(value) is str:
        return lua_string(value)
    if type(value) is dict:
        if not value:
            return "{}"
        # Keep numeric item-key maps compact; line breaks at record level.
        inner = []
        for key in sorted(value):
            k = str(key) if type(key) is int else lua_string(key)
            inner.append(f"[{k}]={literal(value[key], depth + 1)}")
        if depth >= 3:
            return "{" + ",".join(inner) + "}"
        pad = "    " * (depth + 1)
        return "{\n" + "".join(pad + line + ",\n" for line in inner) + "    " * depth + "}"
    raise TypeError(type(value))


def unique_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, "duplicate JSON field")
        result[key] = value
    return result


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    data = json.loads(DATA.read_text(encoding="utf-8"), object_pairs_hook=unique_object)
    body = validated(data)
    text = "-- Generated from data/source_samples.json. Do not edit by hand.\nlocal _, LL = ...\nLL.BundledSamples = " + literal(body) + "\n"
    if args.check:
        require(OUTPUT.is_file() and OUTPUT.read_text() == text, "BundledSamples.lua must be regenerated")
    else:
        OUTPUT.write_text(text)


if __name__ == "__main__":
    main()
