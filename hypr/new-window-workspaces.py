#!/usr/bin/env python3
import json
import os
import socket
import subprocess
import sys
import time

WORKSPACE_BLOCK_SIZE = 10


def hyprctl_json(command):
    result = subprocess.run(
        ["hyprctl", "-j", command],
        check=True,
        capture_output=True,
        text=True,
    )
    return json.loads(result.stdout)


def dispatch(expression):
    subprocess.run(
        ["hyprctl", "dispatch", expression],
        check=True,
        capture_output=True,
        text=True,
    )


def monitor_workspace_blocks():
    path = os.path.expanduser("~/.local/state/omarchy/monitors/workspaces")
    try:
        with open(path, encoding="utf-8") as state:
            return {
                fields[1]: int(fields[0])
                for line in state
                if len(fields := line.rstrip("\n").split("\t")) >= 3
            }
    except FileNotFoundError:
        return {}


def handle_openwindow(data):
    address = data.split(",", 1)[0].lower()
    if not address.startswith("0x"):
        address = f"0x{address}"
    time.sleep(0.15)

    clients = hyprctl_json("clients")
    client = next(
        (item for item in clients if item.get("address", "").lower() == address),
        None,
    )
    if client is None or client.get("floating") is not False:
        return

    workspace_ids = [
        int(workspace["id"])
        for workspace in hyprctl_json("workspaces")
        if workspace.get("type") == "normal" and int(workspace.get("id", 0)) > 0
    ]
    target = max(workspace_ids, default=0) + 1

    dispatch(
        f'hl.dsp.window.move({{ workspace = "{target}", follow = true, '
        f'window = "address:{address}" }})'
    )
    dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')


def compact_workspaces():
    workspaces = [
        workspace
        for workspace in hyprctl_json("workspaces")
        if workspace.get("type") == "normal" and int(workspace.get("id", 0)) > 0
    ]
    clients = hyprctl_json("clients")
    workspace_blocks = monitor_workspace_blocks()

    workspaces_by_monitor = {}
    monitor_by_workspace = {}
    for workspace in workspaces:
        monitor = workspace.get("monitor")
        if monitor is None:
            monitor = workspace.get("monitorID")
        if monitor is None:
            continue

        workspace_id = int(workspace["id"])
        workspaces_by_monitor.setdefault(monitor, []).append(workspace)
        monitor_by_workspace[workspace_id] = monitor

    clients_by_workspace = {}
    for client in clients:
        workspace_id = int(client.get("workspace", {}).get("id", 0))
        clients_by_workspace.setdefault(workspace_id, []).append(client)

    moved_workspaces = {}
    for monitor, monitor_workspaces in workspaces_by_monitor.items():
        monitor_workspaces.sort(key=lambda workspace: int(workspace["id"]))
        block = workspace_blocks.get(monitor)
        if block is None:
            first_id = (
                (int(monitor_workspaces[0]["id"]) - 1) // WORKSPACE_BLOCK_SIZE
            ) * WORKSPACE_BLOCK_SIZE + 1
        else:
            first_id = block * WORKSPACE_BLOCK_SIZE + 1
        next_id = first_id
        occupied = [
            workspace
            for workspace in monitor_workspaces
            if first_id <= int(workspace["id"]) < first_id + WORKSPACE_BLOCK_SIZE
            and int(workspace.get("windows", 0)) > 0
        ]

        for workspace in occupied:
            source_id = int(workspace["id"])
            while (
                next_id in monitor_by_workspace
                and monitor_by_workspace[next_id] != monitor
            ):
                next_id += 1

            if source_id > next_id:
                source_clients = clients_by_workspace.get(source_id, [])
                for client in source_clients:
                    address = client.get("address", "").lower()
                    if not address.startswith("0x"):
                        raise ValueError(f"Invalid client address: {address!r}")
                    dispatch(
                        f'hl.dsp.window.move({{ workspace = "{next_id}", '
                        f'follow = false, window = "address:{address}" }})'
                    )
                if source_clients:
                    moved_workspaces[source_id] = next_id

            next_id += 1

    return moved_workspaces


def handle_closewindow():
    time.sleep(0.15)
    active = hyprctl_json("activeworkspace")
    moved_workspaces = compact_workspaces()
    active_id = int(active["id"])
    if active_id in moved_workspaces:
        dispatch(
            f'hl.dsp.focus({{ workspace = "{moved_workspaces[active_id]}" }})'
        )
        return

    active = hyprctl_json("activeworkspace")
    if int(active.get("windows", 0)) > 0:
        return

    workspaces = [
        workspace
        for workspace in hyprctl_json("workspaces")
        if workspace.get("type") == "normal"
        and int(workspace.get("id", 0)) > 0
        and int(workspace.get("windows", 0)) > 0
    ]
    if not workspaces:
        return

    active_id = int(active["id"])
    active_monitor = active.get("monitor")
    target = min(
        workspaces,
        key=lambda workspace: (
            workspace.get("monitor") != active_monitor,
            abs(int(workspace["id"]) - active_id),
            int(workspace["id"]),
        ),
    )
    dispatch(f'hl.dsp.focus({{ workspace = "{target["id"]}" }})')


def socket_path():
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    instance = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not runtime or not instance:
        raise RuntimeError("Hyprland socket environment is missing")
    return os.path.join(runtime, "hypr", instance, ".socket2.sock")


def main():
    path = socket_path()
    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
                connection.connect(path)
                stream = connection.makefile("r", encoding="utf-8")
                for line in stream:
                    event, separator, data = line.rstrip("\n").partition(">>")
                    if separator and event == "openwindow":
                        handle_openwindow(data)
                    elif separator and event == "closewindow":
                        handle_closewindow()
        except (OSError, subprocess.SubprocessError, ValueError, json.JSONDecodeError) as error:
            print(f"new-window-workspaces: {error}", file=sys.stderr, flush=True)
            time.sleep(1)


if __name__ == "__main__":
    main()
