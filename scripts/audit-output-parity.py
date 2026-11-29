"""Report exact output evidence without treating an inventory as a passed comparison."""

import argparse
from collections import Counter, defaultdict
import csv
import json
from pathlib import Path
import plistlib
import sys


ROOT = Path(__file__).resolve().parent.parent
DOCS = ROOT / "PhotoCraftSwift/docs"


def strict_match(matched, total):
    if type(matched) is not int or type(total) is not int or not 0 <= matched <= total or total == 0:
        raise ValueError(f"Invalid comparison count {matched!r}/{total!r}")
    return matched * 100 > total * 99


def load_csv(name):
    with (DOCS / name).open(newline="") as stream:
        return list(csv.DictReader(stream))


def load_case(case, build, command_ids):
    if case["command"] not in command_ids:
        raise ValueError(f"Unknown command for case {case['id']}")
    evidence = DOCS / case["receipt"]
    if not evidence.resolve().is_relative_to(DOCS) or not evidence.is_file():
        raise ValueError(f"Missing receipt for case {case['id']}")
    receipt = json.loads(evidence.read_text())
    if receipt["build"] != case["build"]:
        raise ValueError(f"Receipt build differs for case {case['id']}")
    if case["build"] != build:
        return dict(case, outcome="needs current-build comparison")
    reference = receipt
    for key in case["receiptResult"]:
        reference = reference[key]
    metrics = {"exact": reference["exactPixels"], "total": reference["pixels"]}
    if "affectedArea" not in case:
        metrics.update(affected=reference["affectedPixels"], affectedExact=reference["affectedExactPixels"])
    whole = strict_match(metrics["exact"], metrics["total"])
    if "affected" in metrics:
        if metrics["affected"] > metrics["total"] or metrics["affectedExact"] > metrics["exact"]:
            raise ValueError(f"Inconsistent affected counts for case {case['id']}")
        affected = strict_match(metrics["affectedExact"], metrics["affected"])
    elif case.get("affectedArea") in {"whole output", "identity", "no raster output"}:
        affected = whole
    else:
        raise ValueError(f"Missing affected area for case {case['id']}")
    return dict(case, counts=metrics, outcome="passed" if whole and affected else "below threshold")


def audit():
    app_info = ROOT / "PhotoCraftSwift/scripts/Info.plist"
    build = int(plistlib.loads(app_info.read_bytes())["CFBundleVersion"])
    entries = load_csv("COMMAND_PARITY.csv")
    command_ids = {row["id"] for row in entries}
    if len(entries) != len(command_ids):
        raise ValueError("Duplicate command identifiers in COMMAND_PARITY.csv")
    menus = load_csv("MENU_PARITY.csv")
    ledger = json.loads((DOCS / "OUTPUT_PARITY_CASES.json").read_text())
    ids = {item["id"] for item in ledger["cases"]}
    if len(ids) != len(ledger["cases"]):
        raise ValueError("Duplicate case identifiers")
    cases = [load_case(item, build, command_ids) for item in ledger["cases"]]
    by_command = defaultdict(list)
    for case in cases:
        by_command[case["command"]].append(case)
    commands = [{**entry, "cases": [case["id"] for case in by_command[entry["id"]]]} for entry in entries]
    scopes = ledger["inventoryChecks"]
    complete = (bool(scopes) and all(check["verifiedForBuild"] == build for check in scopes)
                and len(by_command) == len(commands)
                and all(c["outcome"] == "passed" for c in cases))
    return {
        "build": build,
        "threshold": "strictly greater than 99% exact agreement",
        "complete": complete,
        "counts": {
            "trackedCommands": len(commands),
            "commandImplementation": dict(Counter(item["swift_status"] for item in commands)),
            "menuEntries": len(menus),
            "menuKinds": dict(Counter(item["kind"] for item in menus)),
            "menuImplementation": dict(Counter(item["functionality_claim"] for item in menus)),
            "commandsWithCurrentOutputEvidence": len({c["command"] for c in cases if c["build"] == build}),
            "caseOutcomes": dict(Counter(c["outcome"] for c in cases)),
        },
        "remainingInventoryChecks": [check["name"] for check in scopes if check["verifiedForBuild"] != build],
        "cases": cases,
        "commands": commands,
        "menus": menus,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="Include command, menu and case details.")
    parser.add_argument("--require-complete", action="store_true",
                        help="Exit unsuccessfully while any coverage or exact output check remains open.")
    args = parser.parse_args()
    result = audit()
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f"Source build {result['build']} · {result['threshold']}")
        print(json.dumps(result["counts"], indent=2))
        for name in result["remainingInventoryChecks"]:
            print(f"Inventory open · {name}")
        for case in result["cases"]:
            print(f"{case['id']} · {case['outcome']}")
    if args.require_complete and not result["complete"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
