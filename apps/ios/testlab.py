#!/usr/bin/env python3
"""Runs Workfreak in the simulator with made-up users. How it works: docs/testing.md

    python3 apps/ios/testlab.py users                 list the made-up users
    python3 apps/ios/testlab.py open marko            open the app as Marko and keep it open
    python3 apps/ios/testlab.py open ana --hour 1     the same at 1 in the morning
    python3 apps/ios/testlab.py test                  run every flow
    python3 apps/ios/testlab.py test testMeal         run one flow
    python3 apps/ios/testlab.py tour                  screenshots of every screen for every user
    python3 apps/ios/testlab.py tour klaus --phone "iPhone 17e"
    python3 apps/ios/testlab.py clean                 delete its simulators, builds and screenshots

It creates its own simulators, named "Workfreak Test", and never touches the others.
Add --jobs 1 on a slower Mac: test and tour use two simulators at once.
"""
import argparse
import html
import json
import os
import re
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from queue import Queue

ROOT = Path(__file__).resolve().parent
DATA = ROOT / "DerivedData"
OUT = DATA / "testlab"
APP = "me.workfreak.app"
USERS = {path.stem: path for path in sorted((ROOT / "TestUsers").glob("*.json"))}


def run(*command, **options):
    return subprocess.run([str(part) for part in command], text=True, capture_output=True, **options)


def simctl(*command, **options):
    done = run("xcrun", "simctl", *command, **options)
    if done.returncode:
        sys.exit(f"simctl {command[0]} failed: {done.stderr.strip()}")
    return done.stdout.strip()


def simulator(phone: str, number: int) -> str:
    """The id of our simulator for this phone, created on first use on the newest iOS and booted."""
    name = f"Workfreak Test {phone} {number}"
    for devices in json.loads(simctl("list", "devices", "available", "-j"))["devices"].values():
        for device in devices:
            if device["name"] == name:
                break
        else:
            continue
        break
    else:
        runtimes = [r for r in json.loads(simctl("list", "runtimes", "available", "-j"))["runtimes"] if r["platform"] == "iOS"]
        runtimes = [r for r in runtimes if any(d["name"] == phone for d in r["supportedDeviceTypes"])]
        if not runtimes:
            sys.exit(f"No installed iOS version has a simulator called {phone}.")
        newest = max(runtimes, key=lambda r: [int(n) for n in r["version"].split(".")])
        kind = next(d["identifier"] for d in newest["supportedDeviceTypes"] if d["name"] == phone)
        device = {"udid": simctl("create", name, kind, newest["identifier"])}
    run("xcrun", "simctl", "bootstatus", device["udid"], "-b")
    return device["udid"]


def build() -> Path:
    # Pun disk ne javi grešku, nego sve uspori dok testovi ne počnu nasumično da padaju.
    free = shutil.disk_usage(ROOT).free / 1e9
    if free < 8:
        sys.exit(f"Only {free:.0f} GB free on this disk. A simulator takes about 2.5 GB; free some space, then run this again.")
    print("Building…", end=" ", flush=True)
    began = time.time()
    # Prazan ključ i server: probni korisnik nikad ne sme da dođe do pravog naloga iz Local.xcconfig.
    done = run("xcodebuild", "build-for-testing", "-quiet", "-project", ROOT / "Workfreak.xcodeproj", "-scheme", "Workfreak",
               "-destination", "generic/platform=iOS Simulator", "-derivedDataPath", DATA,
               "CODE_SIGN_IDENTITY=-", "DEVELOPMENT_TEAM=", "DEV_KEY_IN_BUILD=", "SERVER_HOST=", "ONLY_ACTIVE_ARCH=YES")
    if done.returncode:
        errors = [line for line in (done.stdout + done.stderr).splitlines() if "error:" in line]
        sys.exit("\n".join(errors[:20]) or (done.stdout + done.stderr)[-3000:])
    print(f"{time.time() - began:.0f} s", flush=True)
    return max((DATA / "Build/Products").glob("*.xctestrun"), key=lambda path: path.stat().st_mtime)


def prepare(plan: Path, device: str):
    """Installs the app and, once per simulator, lets a test approve Apple Health."""
    simctl("install", device, DATA / "Build/Products/Debug-iphonesimulator/Workfreak.app")
    simctl("privacy", device, "grant", "calendar", APP)
    done = OUT / "ready" / device
    if not done.exists():
        print("Preparing a new simulator…", flush=True)
        passed, lines = xctest(plan, device, "Setup/testAllowHealth", OUT / "setup" / device, {})
        if not passed:
            sys.exit("Could not approve Apple Health: " + " ".join(lines))
        done.parent.mkdir(parents=True, exist_ok=True)
        done.touch()


def xctest(plan: Path, device: str, test: str, folder: Path, env: dict) -> tuple:
    """Runs one test and unpacks its screenshots. Returns (passed, lines worth showing)."""
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    done = run("xcodebuild", "test-without-building", "-xctestrun", plan, "-destination", f"id={device}",
               f"-only-testing:WorkfreakUITests/{test}", "-resultBundlePath", folder / "result.xcresult",
               env={**os.environ, **{"TEST_RUNNER_" + key: value for key, value in env.items()}})
    text = done.stdout + done.stderr
    (folder / "log.txt").write_text(text)
    run("xcrun", "xcresulttool", "export", "attachments", "--path", folder / "result.xcresult", "--output-path", folder)
    shutil.rmtree(folder / "result.xcresult", ignore_errors=True)
    manifest = folder / "manifest.json"
    if manifest.exists():
        for case in json.loads(manifest.read_text()):
            for item in case["attachments"]:
                name = re.sub(r"_\d+_[0-9A-F-]{36}", "", item["suggestedHumanReadableName"])
                file = folder / item["exportedFileName"]
                # Xcode uz grešku dodaje i svoje zapise svakog dodira; ostaju samo naše slike i beleške.
                if name.startswith(("Synthesized", "UI Snapshot", "Screenshot", "Screen Recording", "Debug", "App UI")):
                    file.unlink()
                else:
                    file.rename(folder / name)
        manifest.unlink()
    lines = [line.split("error: ")[-1] for line in text.splitlines() if ": error: " in line]
    # Upozorenja koja je aplikacija izazvala u toku rada, na primer neispravna veličina prikaza.
    lines += sorted({"Warning: " + line.split("] : ")[-1] for line in text.splitlines() if ": warning: -[Workfreak" in line})
    passed = done.returncode == 0 and "Executed 0 tests" not in text
    if not passed and not lines:
        lines = [f"See {folder / 'log.txt'}"]
    return passed, lines


def spread(plan: Path, work: list, phone: str, jobs: int, action):
    """Runs the work on several simulators at once; each one takes the next piece when it is free."""
    free = Queue()

    def ready(number):
        device = simulator(phone, number)
        prepare(plan, device)
        free.put(device)

    def one(piece):
        device = free.get()
        try:
            return action(piece, device)
        finally:
            free.put(device)

    jobs = max(1, min(jobs, len(work)))
    with ThreadPoolExecutor(jobs) as pool:
        list(pool.map(ready, range(1, jobs + 1)))
        return list(pool.map(one, work))


def users(_):
    for name, path in USERS.items():
        user = json.loads(path.read_text())
        print(f"{name:8} {user.get('language', ''):3} {user['about']}")


def pick(names: list) -> list:
    unknown = [name for name in names if name not in USERS]
    if unknown:
        sys.exit(f"No user called {', '.join(unknown)}. There are: {', '.join(USERS)}")
    return names or list(USERS)


def zone(hour: int) -> str:
    """The time zone where it is that hour right now. Etc/GMT names have the sign turned around."""
    from datetime import datetime, timezone
    shift = hour - datetime.now(timezone.utc).hour
    shift += -24 if shift > 14 else 24 if shift < -12 else 0
    return "UTC" if shift == 0 else f"Etc/GMT{'-' if shift > 0 else '+'}{abs(shift)}"


def open_user(args):
    name = pick([args.user])[0]
    plan = build()
    device = simulator(args.phone, 1)
    prepare(plan, device)
    env = {**os.environ, "SIMCTL_CHILD_WF_USER": USERS[name].read_text()}
    if args.hour is not None:
        env["SIMCTL_CHILD_TZ"] = zone(args.hour)
    simctl("launch", "--terminate-running-process", device, APP, env=env)
    run("open", "-a", "Simulator", "--args", "-CurrentDeviceUDID", device)
    print(f"{name} is open in the simulator.")


def test(args):
    source = (ROOT / "WorkfreakUITests/Flows.swift").read_text()
    names = re.findall(r"func (test\w+)\(", source)
    unknown = [name for name in args.names if name not in names]
    if unknown:
        sys.exit(f"No flow called {', '.join(unknown)}. There are: {', '.join(names)}")
    plan = build()

    def one(name, device):
        passed, lines = xctest(plan, device, f"Flows/{name}", OUT / "test" / name, {})
        print(("PASS  " if passed else "FAIL  ") + name + "".join(f"\n        {line}" for line in lines), flush=True)
        return passed

    results = spread(plan, args.names or names, args.phone, args.jobs, one)
    print(f"{sum(results)} of {len(results)} flows passed")
    sys.exit(0 if all(results) else 1)


def tour(args):
    names = pick(args.users)
    plan = build()

    def one(name, device):
        env = {"WF_TOUR": name}
        if args.hour is not None:
            env["WF_HOUR"] = str(args.hour)
        if json.loads(USERS[name].read_text()).get("assistant"):
            env["WF_CHAT"] = "1"
        folder = OUT / "tour" / name
        passed, lines = xctest(plan, device, "Tour/testTour", folder, env)
        found = folder / "findings.txt"
        lines += [line for line in (found.read_text().splitlines() if found.exists() else []) if line]
        print(("DONE  " if passed else "STOP  ") + name + "".join(f"\n        {line}" for line in lines), flush=True)
        return name, passed, lines

    results = spread(plan, names, args.phone, args.jobs, one)
    page = OUT / "tour" / "index.html"
    page.write_text(report(results))
    print(f"Screens: {page}")
    if args.show:
        run("open", page)
    sys.exit(0 if all(passed for _, passed, _ in results) else 1)


def report(results: list) -> str:
    parts = ["<!doctype html><meta charset=utf-8><title>Workfreak tour</title><style>"
             "body{font:15px -apple-system,sans-serif;margin:24px;background:#f2eee7;color:#071952}"
             ".row{display:flex;gap:14px;overflow-x:auto;padding-bottom:12px}figure{margin:0;flex:none}"
             "img{width:260px;border-radius:18px;display:block}figcaption{font-size:12px;margin-top:6px}"
             "li{margin:4px 0}</style><h1>Workfreak tour</h1>"]
    for name, passed, lines in results:
        user = json.loads(USERS[name].read_text())
        parts.append(f"<h2>{html.escape(user['name'])}{'' if passed else ' (stopped early)'}</h2><p>{html.escape(user['about'])}</p>")
        if lines:
            parts.append("<ul>" + "".join(f"<li>{html.escape(line)}</li>" for line in lines) + "</ul>")
        parts.append("<div class=row>")
        for picture in sorted((OUT / "tour" / name).glob("*.png")):
            parts.append(f'<figure><img loading=lazy src="{name}/{html.escape(picture.name)}"><figcaption>{html.escape(picture.stem)}</figcaption></figure>')
        parts.append("</div>")
    return "".join(parts)


def clean(_):
    for devices in json.loads(simctl("list", "devices", "-j"))["devices"].values():
        for device in devices:
            if device["name"].startswith("Workfreak Test "):
                run("xcrun", "simctl", "shutdown", device["udid"])
                simctl("delete", device["udid"])
                print(f"Deleted the simulator {device['name']}")
    shutil.rmtree(DATA, ignore_errors=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("users").set_defaults(action=users)
    commands.add_parser("clean").set_defaults(action=clean)
    one = commands.add_parser("open")
    one.add_argument("user")
    one.set_defaults(action=open_user)
    flows = commands.add_parser("test")
    flows.add_argument("names", nargs="*")
    flows.set_defaults(action=test)
    screens = commands.add_parser("tour")
    screens.add_argument("users", nargs="*")
    screens.add_argument("--show", action="store_true", help="open the page when done")
    screens.set_defaults(action=tour)
    for command in (one, screens):
        command.add_argument("--hour", type=int, choices=range(24), metavar="0-23", help="time of day")
    for command in (one, flows, screens):
        command.add_argument("--phone", default="iPhone 17")
    for command in (flows, screens):
        command.add_argument("--jobs", type=int, default=2, help="simulators at once")
    args = parser.parse_args()
    args.action(args)


if __name__ == "__main__":
    main()
