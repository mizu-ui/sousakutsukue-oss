"""Drive system SAF on a dedicated synthetic emulator and emit JSON evidence."""
import argparse
import hashlib
import json
import re
import subprocess
import tempfile
import time
import xml.etree.ElementTree as ET
from pathlib import Path

PACKAGE = "jp.novelwork.mvp"
MARKER = "STAGE8 "
DOWNLOAD = "/sdcard/Download/Stage8/"
STATE_KEYS = ("active", "oldSource", "files", "legacyHex", "legacyRows", "zip", "received",
              "receivedContent", "fixture")


class Device:
    def __init__(self, adb, serial):
        self.command = [adb, "-s", serial]
        self.api = int(self.shell("getprop", "ro.build.version.sdk"))

    def adb(self, *args):
        result = subprocess.run(self.command + list(args), capture_output=True, timeout=30)
        if result.returncode:
            raise RuntimeError(result.stderr.decode("utf-8", errors="replace"))
        return result.stdout

    def shell(self, *args):
        return self.adb("shell", *args).decode("utf-8").strip()

    def records(self):
        output = self.adb("logcat", "-d", "-s", "flutter").decode("utf-8", errors="replace")
        return [json.loads(line.split(MARKER, 1)[1])
                for line in output.splitlines() if MARKER in line]

    def event(self, name, since, attempts=40):
        for _ in range(attempts):
            matches = [row for row in self.records()[since:] if row["event"] == name]
            if matches:
                print(json.dumps(matches[0], ensure_ascii=True), flush=True)
                return matches[0]
            time.sleep(0.25)
        raise RuntimeError(f"no event {name}: {self.records()[-2:]}")

    def screen(self):
        # Keep the UI evidence outside DocumentsUI's observed storage.
        dump = "/data/local/tmp/sousaku-saf-window.xml"
        self.shell("uiautomator", "dump", dump)
        data = self.adb("exec-out", "cat", dump)
        return list(ET.fromstring(data).iter("node"))

    def tap(self, labels, optional=False, clickable=False, wait_only=False, prefix=False, last=False):
        nodes = []
        for _ in range(2 if optional else 7):
            try:
                nodes = self.screen()
            except (RuntimeError, ET.ParseError):
                continue
            for node in reversed(nodes) if last else nodes:
                names = [node.get("text"), node.get("content-desc")]
                if clickable and node.get("clickable") != "true":
                    continue
                matches = any(value in labels for value in names)
                if prefix:
                    matches = matches or any((value or "").upper().startswith(label)
                                             for value in names for label in labels)
                if matches:
                    positions = [int(n) for n in re.findall(r"\d+", node.get("bounds", ""))]
                    x, y, x2, y2 = positions
                    if x == x2 or y == y2:
                        continue
                    if not wait_only:
                        self.shell("input", "tap", str((x + x2) // 2), str((y + y2) // 2))
                    return True
        if not optional:
            raise RuntimeError(f"could not tap {labels}: "
                               f"{[(n.get('text'), n.get('content-desc')) for n in nodes]}")
        return False

    def root(self, names, optional=False):
        if isinstance(names, str):
            names = {names}
        if not any(n.get("text") == "Open from" for n in self.screen()):
            self.tap({"Show roots", "Open navigation drawer"})
        return self.tap(names, optional=optional, last=True)

    def picker(self):
        for _ in range(7):
            if any(n.get("package", "").endswith(".documentsui") for n in self.screen()):
                return
        raise RuntimeError("system document picker did not open")

    def location(self):
        nodes = self.screen()
        crumbs = [n.get("text") for n in nodes
                  if n.get("resource-id", "").endswith(":id/breadcrumb_text")]
        if crumbs:
            return crumbs[-1]
        return next((n.get("text") for n in nodes if n.get("text") and
                     n.get("resource-id", "") in {"", "android:id/action_bar_title"}), None)

    def document_item(self, name):
        if self.api not in (24, 30):
            self.tap({name})
            return
        # These AOSP pickers accepted keyboard activation of focused rows.
        self.tap({"List view"}, optional=True)
        if not any(node.get("text") == name for node in self.screen()):
            self.tap({"Search"})
            # AOSP's display names here are all synthetic ASCII fixture names.
            query = name.split(".", 1)[0]
            assert re.fullmatch(r"[a-zA-Z0-9_-]+", query)
            self.shell("input", "text", query)
            self.shell("input", "keyevent", "66")

        def focus():
            for node in self.screen():
                if node.get("focused") != "true":
                    continue
                titles = tuple(child.get("text") for child in node.iter("node")
                               if child.get("resource-id") == "android:id/title")
                if len(titles) == 1:
                    return titles[0]
            return None

        for direction in ("20", "19"):  # DPAD_DOWN, DPAD_UP
            current = focus()
            for _ in range(6):
                if current is not None:
                    break
                self.shell("input", "keyevent", "61")  # TAB
                current = focus()
            for _ in range(32):
                if current == name:
                    self.shell("input", "keyevent", "23")  # DPAD_CENTER
                    print(json.dumps({"event": "keyboard_selection", "api": self.api,
                                      "name": name}), flush=True)
                    return
                self.shell("input", "keyevent", direction)
                moved = focus()
                if moved is None or moved == current:
                    break
                current = moved
        raise RuntimeError(f"could not focus document {name!r} (focus {current!r})")

    def primary_root(self):
        model = self.shell("getprop", "ro.product.model")
        if self.location() == model:
            return
        volumes = {model, "Internal storage", "Internal shared storage"}
        if not self.root(volumes, optional=True):
            root = self.screen()[0]
            _, _, width, height = [int(n) for n in re.findall(r"\d+", root.get("bounds", ""))]
            self.shell("input", "tap", str(width - 10), str(height // 2))
            self.tap({"More options"})
            self.tap({"Show internal storage", "Show internal storage..."})
            self.root(volumes)

    def export_directory(self):
        if self.location() == "Stage8":
            return
        self.primary_root()
        if self.api in (24, 30):
            self.document_item("Download")
        else:
            self.tap({"Download", "Downloads"})
        if self.api == 30:
            screen = self.screen()
            if any((n.get("text") or "").upper() == "USE THIS FOLDER" for n in screen):
                reached = any(n.get("text") in {"Download", "Downloads"}
                              and not n.get("resource-id", "").endswith(":id/title")
                              for n in screen)
                blocked = any((n.get("text") or "").upper() == "USE THIS FOLDER"
                              and n.get("enabled") == "false" for n in screen)
                assert reached and blocked, "API 30 Downloads tree root should be blocked"
                print(json.dumps({"event": "api30_download_root", "blocked": blocked}),
                      flush=True)
        self.document_item("Stage8")

    def open_document(self, name, storage="Downloads"):
        self.picker()
        if self.api in (24, 30):
            if not any(n.get("text") == name for n in self.screen()):
                if storage == "Downloads":
                    self.export_directory()
                elif storage == "primary":
                    self.primary_root()
                else:
                    self.root(storage)
            self.document_item(name)
            return
        if self.tap({name}, optional=True):
            return
        if storage == "Downloads":
            self.export_directory()
        else:
            self.root(storage)
        self.tap({"List view"}, optional=True)
        for _ in range(4):
            if self.tap({name}, optional=True):
                return
            root = self.screen()[0]
            x1, y1, x2, y2 = [int(n) for n in re.findall(r"\d+", root.get("bounds", ""))]
            x = str((x1 + x2) // 2)
            self.shell("input", "swipe", x, str(y2 * 4 // 5), x, str(y2 // 4), "350")
        raise RuntimeError(f"document unavailable: {name}")

    def choose_folder(self, storage):
        self.picker()
        if storage == "Downloads":
            self.export_directory()
        elif storage == "primary":
            self.primary_root()
        else:
            self.root(storage)
        self.tap({"USE THIS FOLDER", "SELECT", "ALLOW ACCESS TO"}, prefix=True)
        self.tap({"ALLOW", "Allow"}, optional=True)

    def app(self, label):
        since = len(self.records())
        self.tap({label}, clickable=True)
        return since

    def restart(self):
        since = len(self.records())
        self.launch()
        try:
            return self.event("ready", since, attempts=100)
        except RuntimeError:
            if any(row["event"] == "setup_error" for row in self.records()[since:]):
                raise
            print(json.dumps({"event": "emulator_launch_retry"}), flush=True)
            since = len(self.records())
            self.launch()
            return self.event("ready", since, attempts=100)

    def launch(self):
        self.shell("am", "force-stop", PACKAGE)
        self.shell("input", "keyevent", "3")
        self.shell("am", "start", "-f", "0x10008000",
                   "-n", PACKAGE + "/.MainActivity")

    def listing(self):
        return self.shell("ls", "-1", DOWNLOAD).splitlines()

    def sha(self, name):
        file = self.adb("exec-out", "cat", DOWNLOAD + name)
        if not file.startswith((b"SQLite format 3\x00", b"PK\x03\x04")):
            raise AssertionError(f"empty external file: {name}")
        return hashlib.sha256(file).hexdigest()

    def grant_dump(self, api):
        if api >= 30:
            return self.shell("dumpsys", "uri_grants")
        return self.shell("dumpsys", "activity", "permissions")


def unchanged(record, result):
    assert record["result"] == result and record["unchanged"], record


def restore(device, label, name, storage="Downloads"):
    index = device.app(label)
    device.open_document(name, storage=storage)
    return device.event(label, index)


def send(device, label, storage="Downloads"):
    index = device.app(label)
    device.choose_folder(storage)
    return device.event(label, index)


def cancel_picker(device, since):
    device.picker()
    for _ in range(8):
        if any(row["event"] == "RESTORE DB" for row in device.records()[since:]):
            break
        if not any(n.get("package", "").endswith(".documentsui") for n in device.screen()):
            break
        device.shell("input", "keyevent", "4")
        time.sleep(0.5)
    return device.event("RESTORE DB", since)

def corrupt(device, name, directory=DOWNLOAD):
    with tempfile.TemporaryDirectory(prefix="stage8-fixtures-") as temp:
        fixture = Path(temp) / "malformed"
        fixture.write_bytes(b"Stage 8 synthetic malformed input")
        device.adb("push", str(fixture), directory + name)
        assert device.adb("exec-out", "cat", directory + name) == fixture.read_bytes()

def api24_restore(device):
    assert device.api == 24
    before = device.restart()
    unchanged(cancel_picker(device, device.app("RESTORE DB")), "cancelled")

    def names():
        return set(device.shell("ls", "-1", "/sdcard/").splitlines())

    previous = names()
    unchanged(send(device, "WRITE DB", "primary"), "sent")
    [name] = names() - previous
    previous = names()
    unchanged(send(device, "WRITE DB", "primary"), "sent")
    [bad] = names() - previous
    corrupt(device, bad, directory="/sdcard/")
    unchanged(restore(device, "RESTORE DB", bad, "primary"), "rejected")
    denied = restore(device, "RESTORE DB", "stage8-denied.db", "Stage8 faults")
    unchanged(denied, "rejected")
    assert "アクセス" in denied["error"], denied
    restored = restore(device, "RESTORE DB", name, "primary")
    assert restored["result"].startswith("復元-"), restored
    assert restored["legacyRows"] == before["legacyRows"], restored
    assert restored["oldSource"] == before["oldSource"], restored
    assert set(before["files"]).issubset(restored["files"]), restored
    reopened = device.restart()
    assert reopened["active"] == restored["active"], reopened
    assert reopened["legacyRows"] == restored["legacyRows"], reopened
    print(json.dumps({"event": "api24_restore_state", "preserved": True}), flush=True)

def api30_db_restore(device):
    assert device.api == 30
    before = device.restart()
    unchanged(cancel_picker(device, device.app("RESTORE DB")), "cancelled")
    # Use the first successful SQLite export in Download/Stage8.
    name = "stage8.db"
    external_hash = device.sha(name)
    restored = restore(device, "RESTORE DB", name)
    assert restored["result"].startswith("復元-"), restored
    assert restored["legacyRows"] == before["legacyRows"], restored
    assert restored["oldSource"] == before["oldSource"], restored
    assert set(before["files"]).issubset(restored["files"]), restored
    assert device.sha(name) == external_hash
    reopened = device.restart()
    assert reopened["active"] == restored["active"], reopened
    assert reopened["legacyRows"] == restored["legacyRows"], reopened
    print(json.dumps({"event": "api30_db_restore_pass", "externalSha256": external_hash}),
          flush=True)

def normal(device, api):
    before = device.restart()
    device.shell("mkdir", "-p", DOWNLOAD)
    unchanged(cancel_picker(device, device.app("RESTORE DB")), "cancelled")

    before_names = set(device.listing())
    unchanged(send(device, "WRITE DB"), "sent")
    first = set(device.listing()) - before_names
    assert len(first) == 1, first
    db = first.pop()
    original_hash = device.sha(db)
    unchanged(send(device, "WRITE DB"), "sent")
    copies = set(device.listing()) - before_names - {db}
    assert len(copies) == 1 and device.sha(db) == original_hash, copies
    print(json.dumps({"event": "same_name", "original": db,
                      "duplicate": copies.pop(), "sha256": original_hash}), flush=True)
    duplicate = next(name for name in device.listing() if name not in before_names and name != db)
    corrupt(device, duplicate)
    unchanged(restore(device, "RESTORE DB", duplicate), "rejected")
    restored = restore(device, "RESTORE DB", db)
    assert restored["result"].startswith("復元-"), restored
    assert restored["legacyRows"] == before["legacyRows"], restored
    renewed = device.restart()
    assert renewed["active"] == restored["active"], (renewed, restored)
    assert renewed["legacyRows"] == restored["legacyRows"], renewed

    verify_zip_restart(device, api, renewed)


def verify_zip_restart(device, api, before):
    before_names = set(device.listing())
    unchanged(send(device, "WRITE ZIP"), "sent")
    archive = set(device.listing()) - before_names
    assert len(archive) == 1, archive
    zip_name = archive.pop()
    print(json.dumps({"event": "archive_file", "name": zip_name,
                      "sha256": device.sha(zip_name)}), flush=True)
    before_copy = set(device.listing())
    unchanged(send(device, "WRITE ZIP"), "sent")
    copies = set(device.listing()) - before_copy
    assert len(copies) == 1, copies
    bad_zip = copies.pop()
    corrupt(device, bad_zip)
    unchanged(restore(device, "RESTORE ZIP", bad_zip), "rejected")
    accepted = restore(device, "RESTORE ZIP", zip_name)
    assert accepted["result"] == ("alreadyImported" if before["received"] else "imported"), accepted
    assert accepted["receivedContent"] == [accepted["zip"]], accepted
    unchanged(restore(device, "RESTORE ZIP", zip_name), "alreadyImported")

    index = device.app("SWITCH OLD")
    switched = device.event("SWITCH OLD", index)
    assert switched["result"] == "converted" and switched["active"].startswith("変換-"), switched
    index = device.app("RESTORE DB")
    device.tap({"Show roots", "Open navigation drawer"}, optional=True)
    restarted = device.restart()
    assert not [r for r in device.records()[index:] if r["event"] == "RESTORE DB"]
    assert all(restarted[key] == switched[key] for key in STATE_KEYS if key != "legacyHex")
    grant_rows = [row.strip() for row in device.grant_dump(api).splitlines()
                  if "jp.novelwork.mvp" in row or "persisted" in row]
    assert not any(re.search(r"persistedModeFlags=0x[1-9a-f]", row) for row in grant_rows), grant_rows
    print(json.dumps({"event": "interruption_restart", "active": restarted["active"],
                      "grantRows": grant_rows}, ensure_ascii=True), flush=True)


def resume_from_db(device, api):
    previous = next(row for row in reversed(device.records())
                    if row["event"] == "RESTORE DB"
                    and row["result"].startswith("復元-"))
    renewed = device.restart()
    assert renewed["active"] == previous["active"], (renewed, previous)
    assert renewed["legacyRows"] == previous["legacyRows"], renewed
    verify_zip_restart(device, api, renewed)

def faults(device):
    denied = restore(device, "RESTORE DB", "stage8-denied.db", "Stage8 faults")
    unchanged(denied, "rejected")
    assert "アクセス" in denied["error"], denied
    revoked = send(device, "WRITE DB", "Stage8 faults")
    unchanged(revoked, "rejected")
    assert "アクセス" in revoked["error"], revoked
    collision = send(device, "WRITE ZIP", "Stage8 faults")
    unchanged(collision, "rejected")
    assert "既存ファイル" in collision["error"], collision
    provider = device.adb("logcat", "-d", "-s", "Stage8FaultDocuments").decode("utf-8", errors="replace")
    assert "denied" in provider and "grant revoked after open" in provider, provider
    print(json.dumps({"event": "provider", "evidence": provider.splitlines()[-4:]},
                     ensure_ascii=True), flush=True)


def debug_smoke(device):
    before = device.restart()
    names = set(device.listing())
    unchanged(send(device, "WRITE ZIP"), "sent")
    archive = set(device.listing()) - names
    assert len(archive) == 1, archive
    name = archive.pop()
    print(json.dumps({"event": "debug_archive", "sha256": device.sha(name)}), flush=True)
    restored = restore(device, "RESTORE ZIP", name)
    assert restored["result"] == ("alreadyImported" if before["received"] else "imported"), restored
    assert restored["receivedContent"] == [before["zip"]], restored
    reopened = device.restart()
    assert reopened["active"] == before["active"] and reopened["oldSource"] == before["oldSource"]

def production(device):
    device.launch()
    device.tap({"ファイルと設定"})
    device.tap({"出力したSQLiteから復元"})
    candidates = [name for name in device.listing()
                  if name.startswith("stage8") and not name.endswith(".zip")]
    device.open_document(candidates[0])
    titles = {n.get("content-desc") for n in device.screen()}
    assert "SAF synthetic" in titles or "本文😀" in titles, titles
    before = set(device.listing())
    device.tap({"ファイルと設定"})
    device.tap({"SQLiteを書き出す"})
    device.choose_folder("Downloads")
    assert device.tap({"選択した保存先にSQLiteを書き出しました。"}, optional=True)
    created = set(device.listing()) - before
    assert len(created) == 1, created
    name = created.pop()
    assert device.adb("exec-out", "cat", DOWNLOAD + name).startswith(b"SQLite format 3\x00")
    device.launch()
    device.tap({"ファイルと設定"}, wait_only=True)
    reopened = {n.get("content-desc") for n in device.screen()}
    assert "SAF synthetic" in reopened or "本文😀" in reopened, reopened
    print(json.dumps({"event": "production_release_db", "sha256": device.sha(name),
                      "reopenedFixture": True}, ensure_ascii=True), flush=True)

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("serial")
    parser.add_argument("api", type=int)
    parser.add_argument("--adb", default="adb")
    parser.add_argument("--case", choices=["normal", "api24", "api30-db", "resume",
                                           "faults", "debug", "production"], default="normal")
    options = parser.parse_args()
    if not re.fullmatch(r"emulator-\d+", options.serial):
        parser.error("must be a dedicated synthetic emulator")
    device = Device(options.adb, options.serial)
    assert device.api == options.api
    print(json.dumps({"event": "environment", "api": options.api, "case": options.case,
                      "serial": options.serial}), flush=True)
    if options.case == "normal":
        normal(device, options.api)
    elif options.case == "api24":
        api24_restore(device)
    elif options.case == "api30-db":
        api30_db_restore(device)
    elif options.case == "resume":
        resume_from_db(device, options.api)
    elif options.case == "faults":
        device.restart()
        faults(device)
    elif options.case == "debug":
        debug_smoke(device)
    else:
        production(device)
    print(json.dumps({"event": "pass", "api": options.api, "case": options.case}), flush=True)


if __name__ == "__main__":
    main()
