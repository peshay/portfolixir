#!/usr/bin/env python3
"""Builds the three custom trees of the Sprint 37 UAT walk over the JSON API.

    UAT_TOKEN=<local token> python3 setup-trees.py <base url>

Both trees are made of the review seed's synthetic securities
(priv/demo/finding_surfaces_seed.exs). The plans themselves are typed
into the editor by the capture script, as the operator would.
Prints the ids the walk needs as JSON.
"""
import json, os, sys, urllib.request

base = sys.argv[1].rstrip("/") + "/api/v1"
token = os.environ["UAT_TOKEN"]


def call(method, path, body=None):
    req = urllib.request.Request(base + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Authorization": "Bearer " + token,
                                          "Content-Type": "application/json"})
    with urllib.request.urlopen(req) as resp:
        return json.load(resp)


def tree(name, shape):
    """shape: [(category, parent or None, [security ids])]"""
    made = call("POST", "/classifications", {"classification": {"name": name}})["data"]
    ids = {}
    for position, (cat, parent, securities) in enumerate(shape):
        body = {"category": {"name": cat, "position": position}}
        if parent:
            body["category"]["parent_id"] = ids[parent]
        ids[cat] = call("POST", f"/classifications/{made['id']}/categories", body)["data"]["id"]
        if securities:
            call("PUT", f"/classifications/{made['id']}/assignments/bulk",
                 {"category_id": ids[cat], "security_ids": securities})
    return {"id": made["id"], "categories": ids}


out = {
    # R-003's shape: a root left blank over two targeted children.
    "planprobe": tree("Planprobe", [
        ("Kern", None, [1, 3, 4]),
        ("Satellit", None, []),
        ("Wachstum", "Satellit", [7, 2, 14]),
        ("Dividende", "Satellit", [5, 13]),
        ("Anleihen", None, [41]),
    ]),
    # A3's shape: an explicit 0 % beside a blank.
    "strategy": tree("Strategy", [
        ("Core", None, [1, 3, 4]),
        ("Satellite", None, [14, 5, 7, 2]),
        ("Legacy", None, [41]),
        ("Loose", None, [8, 13]),
    ]),
    # The amendment's first two examples need a portfolio held on its plan:
    # every security the view holds is assigned, so the plan can be typed
    # as the weights held.
    "aufplan": tree("Auf Plan", [
        ("Kern", None, [1, 3, 4]),
        ("Satellit", None, []),
        ("Wachstum", "Satellit", [7, 2, 14]),
        ("Dividende", "Satellit", [5, 13, 41, 43, 8, 12, 44, 45, 50, 46, 23, 17, 18,
                                   21, 24, 26, 11, 22, 19, 25, 27, 20, 42, 28]),
    ]),
}
print(json.dumps(out))
