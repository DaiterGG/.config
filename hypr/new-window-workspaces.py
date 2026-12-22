#!/usr/bin/env python3
import json
import os
import socket
import subprocess
import sys
import time

WORKSPACE_BLOCK_SIZE = 10
COMBINE_STATE_PATH = os.path.expanduser(
    "~/.local/state/omarchy/firefox-ghostty-combine.json"
)

# Preferred workspace slots (1-based within each monitor's block). Ghostty and
# Firefox use their slots for the first window; Dolphin always uses its slot.
PREFERRED_SLOTS = {
    "com.mitchellh.ghostty": 1,
    "ghostty": 1,
    "firefox": 2,
    "firefox-esr": 2,
    "org.kde.dolphin": 3,
    "dolphin": 3,
}
DOLPHIN_CLASSES = {"org.kde.dolphin", "dolphin"}
FULLSCREEN_CLASSES = {"com.mitchellh.ghostty", "ghostty"} | DOLPHIN_CLASSES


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


def monitor_by_workspace(workspaces):
    return {
        int(workspace["id"]): workspace.get("monitor")
        for workspace in workspaces
        if workspace.get("type") == "normal" and int(workspace.get("id", 0)) > 0
    }


def block_for_monitor(monitor_name, workspace_id, workspace_blocks):
    block = workspace_blocks.get(monitor_name)
    if block is not None:
        return block
    if workspace_id and workspace_id > 0:
        return (workspace_id - 1) // WORKSPACE_BLOCK_SIZE
    return 0


def workspace_id_for_slot(block, slot):
    return block * WORKSPACE_BLOCK_SIZE + slot


def client_class(client):
    return (client.get("class") or client.get("initial_class") or "").lower()


def client_workspace_id(client):
    return int(client.get("workspace", {}).get("id", 0))


def client_address(client):
    address = (client.get("address") or "").lower()
    if address and not address.startswith("0x"):
        address = f"0x{address}"
    return address


def monitor_geometry(monitor):
    scale = float(monitor.get("scale", 1) or 1)
    return (
        int(monitor.get("x", 0)),
        int(monitor.get("y", 0)),
        int(monitor["width"] / scale),
        int(monitor["height"] / scale),
    )


def save_dolphin_restore_snapshot(state, client, workspace_id, monitor):
    address = client_address(client)
    if address in state["windows"]:
        return

    x, y, width, height = monitor_geometry(monitor)
    state["windows"][address] = {
        "workspace": workspace_id,
        "floating": True,
        "at": [x, y],
        "size": [width, height],
    }


def load_combine_state():
    try:
        with open(COMBINE_STATE_PATH, encoding="utf-8") as state_file:
            state = json.load(state_file)
    except FileNotFoundError:
        return None

    if not isinstance(state, dict) or not isinstance(state.get("windows"), dict):
        raise ValueError(f"Invalid combine state in {COMBINE_STATE_PATH}")
    return state


def save_combine_state(state):
    os.makedirs(os.path.dirname(COMBINE_STATE_PATH), exist_ok=True)
    temporary_path = f"{COMBINE_STATE_PATH}.{os.getpid()}.tmp"
    with open(temporary_path, "w", encoding="utf-8") as state_file:
        json.dump(state, state_file)
    os.replace(temporary_path, COMBINE_STATE_PATH)


def window_monitor(client, workspace_monitors, monitors):
    monitor_id = str(client.get("monitor"))
    monitor = next(
        (item for item in monitors if str(item.get("id")) == monitor_id),
        None,
    )
    if monitor is not None:
        return monitor

    monitor_name = workspace_monitors.get(client_workspace_id(client))
    return next(
        (item for item in monitors if item.get("name") == monitor_name),
        None,
    )


def save_window_snapshot(state, client, workspace_id):
    address = client_address(client)
    if address in state["windows"]:
        return

    state["windows"][address] = {
        "workspace": workspace_id,
        "floating": client.get("floating") is True,
        "at": client.get("at", [0, 0]),
        "size": client.get("size", [0, 0]),
    }


def set_window_floating(address, floating):
    dispatch(
        f'hl.dsp.window.float({{ action = "{"on" if floating else "off"}", '
        f'window = "address:{address}" }})'
    )


def set_window_geometry(address, x, y, width, height):
    window = f'"address:{address}"'
    dispatch(
        f"hl.dsp.window.resize({{ x = {width}, y = {height}, "
        f"relative = false, window = {window} }})"
    )
    dispatch(
        f"hl.dsp.window.move({{ x = {x}, y = {y}, "
        f"relative = false, window = {window} }})"
    )


def apply_combined_geometry(client, monitor):
    address = client_address(client)
    x, y, width, height = monitor_geometry(monitor)

    if client_class(client) in FULLSCREEN_CLASSES:
        set_window_geometry(address, x, y, width, height)
    else:
        left_gap = round(width * 0.05)
        set_window_geometry(address, x + left_gap, y, width - left_gap, height)


def enable_combine():
    clients = hyprctl_json("clients")
    workspaces = hyprctl_json("workspaces")
    monitors = hyprctl_json("monitors")
    workspace_monitors = monitor_by_workspace(workspaces)
    workspace_blocks = monitor_workspace_blocks()
    active_workspace = hyprctl_json("activeworkspace")
    state = {
        "active_workspace": int(active_workspace.get("id", 0)),
        "windows": {},
    }
    managed = []

    for client in clients:
        app_class = client_class(client)
        if app_class in DOLPHIN_CLASSES:
            continue
        slot = PREFERRED_SLOTS.get(app_class)
        if slot is None:
            continue

        monitor = window_monitor(client, workspace_monitors, monitors)
        if monitor is None:
            continue
        workspace_id = client_workspace_id(client)
        block = block_for_monitor(monitor["name"], workspace_id, workspace_blocks)
        home_workspace = workspace_id_for_slot(block, slot)
        if workspace_id != home_workspace:
            continue

        save_window_snapshot(state, client, home_workspace)
        managed.append((slot, client, monitor, workspace_id_for_slot(block, 1)))

    dolphins = []
    for client in clients:
        if client_class(client) not in DOLPHIN_CLASSES:
            continue

        monitor = window_monitor(client, workspace_monitors, monitors)
        if monitor is None:
            continue
        workspace_id = client_workspace_id(client)
        block = block_for_monitor(monitor["name"], workspace_id, workspace_blocks)
        home_workspace = workspace_id_for_slot(block, 3)
        save_dolphin_restore_snapshot(state, client, home_workspace, monitor)
        dolphins.append((client, monitor, workspace_id_for_slot(block, 2)))

    save_combine_state(state)

    for _, client, _, target in sorted(managed, key=lambda item: item[0]):
        move_client_to_workspace(client_address(client), target, follow=False)
        set_window_floating(client_address(client), True)

    for _, client, monitor, _ in sorted(managed, key=lambda item: item[0]):
        apply_combined_geometry(client, monitor)

    for client, monitor, target in dolphins:
        move_client_to_workspace(client_address(client), target, follow=False)
        set_window_floating(client_address(client), True)
        apply_combined_geometry(client, monitor)

    if managed:
        target = next(
            (target for slot, _, _, target in managed if slot == 2),
            managed[0][3],
        )
        dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')
        firefox = next(
            (client for slot, client, _, _ in managed if slot == 2),
            managed[0][1],
        )
        dispatch(f'hl.dsp.focus({{ window = "address:{client_address(firefox)}" }})')


def disable_combine(state):
    clients = {
        client_address(client): client
        for client in hyprctl_json("clients")
        if client_address(client)
    }

    for address, snapshot in state["windows"].items():
        if address not in clients:
            continue

        move_client_to_workspace(address, int(snapshot["workspace"]), follow=False)
        floating = snapshot.get("floating") is True
        set_window_floating(address, floating)
        if floating:
            x, y = snapshot.get("at", [0, 0])
            width, height = snapshot.get("size", [0, 0])
            set_window_geometry(address, int(x), int(y), int(width), int(height))

    active_workspace = int(state.get("active_workspace", 0))
    if active_workspace > 0:
        dispatch(f'hl.dsp.focus({{ workspace = "{active_workspace}" }})')
    os.unlink(COMBINE_STATE_PATH)


def toggle_combine():
    state = load_combine_state()
    if state is None:
        enable_combine()
    else:
        disable_combine(state)


def pinned_workspace_ids(clients, workspace_blocks, workspace_monitors):
    """Workspaces holding a preferred app in its chosen slot.

    The compactor must not slide these windows out of their assigned workspace.
    """
    pinned = set()
    combining = load_combine_state() is not None
    for client in clients:
        app_class = client_class(client)
        slot = PREFERRED_SLOTS.get(app_class)
        if slot is None:
            continue
        if app_class in DOLPHIN_CLASSES and combining:
            slot = 2
        workspace_id = client_workspace_id(client)
        monitor = workspace_monitors.get(workspace_id)
        if monitor is None:
            continue
        block = block_for_monitor(monitor, workspace_id, workspace_blocks)
        if workspace_id == workspace_id_for_slot(block, slot):
            pinned.add(workspace_id)
    return pinned


def move_client_to_workspace(address, workspace_id, follow=False):
    dispatch(
        f'hl.dsp.window.move({{ workspace = "{workspace_id}", '
        f'follow = {"true" if follow else "false"}, '
        f'window = "address:{address}" }})'
    )


def bump_workspace_forward(workspace_id, block, clients_by_workspace, pinned):
    """Shift a workspace's tiled windows forward one slot, cascading if needed.

    Pinned preferred-app workspaces are treated as fixed anchors, so bumping one
    app never displaces another app that is already in its chosen workspace.
    Returns False if the shift cannot be completed inside this monitor's block.
    """
    block_start = block * WORKSPACE_BLOCK_SIZE + 1
    block_end = block * WORKSPACE_BLOCK_SIZE + WORKSPACE_BLOCK_SIZE
    if not (block_start <= workspace_id <= block_end):
        return False

    occupants = [
        client
        for client in clients_by_workspace.get(workspace_id, [])
        if client.get("floating") is not True
    ]
    if not occupants:
        return True

    next_id = workspace_id + 1
    while next_id <= block_end and next_id in pinned:
        next_id += 1
    if next_id > block_end:
        return False
    if not bump_workspace_forward(next_id, block, clients_by_workspace, pinned):
        return False

    for client in occupants:
        address = client_address(client)
        if not address:
            continue
        move_client_to_workspace(address, next_id, follow=False)
        clients_by_workspace.setdefault(next_id, []).append(client)

    clients_by_workspace[workspace_id] = [
        client
        for client in clients_by_workspace.get(workspace_id, [])
        if client.get("floating") is True
    ]
    return True


def handle_openwindow(data):
    address = data.split(",", 1)[0].lower()
    if not address.startswith("0x"):
        address = f"0x{address}"
    time.sleep(0.15)

    clients = hyprctl_json("clients")
    client = next(
        (item for item in clients if (item.get("address") or "").lower() == address),
        None,
    )
    if client is None:
        return

    workspaces = hyprctl_json("workspaces")
    workspace_monitors = monitor_by_workspace(workspaces)
    workspace_id = client_workspace_id(client)
    monitor_name = workspace_monitors.get(workspace_id)
    monitors = hyprctl_json("monitors")
    if not monitor_name:
        monitor = next(
            (item for item in monitors if str(item.get("id")) == str(client.get("monitor"))),
            None,
        )
        monitor_name = monitor.get("name") if monitor else None
    if not monitor_name:
        try:
            active = hyprctl_json("activeworkspace")
            monitor_name = active.get("monitor")
        except (OSError, subprocess.SubprocessError, ValueError, json.JSONDecodeError):
            monitor_name = None

    workspace_blocks = monitor_workspace_blocks()
    block = block_for_monitor(monitor_name, workspace_id, workspace_blocks)
    pinned = pinned_workspace_ids(clients, workspace_blocks, workspace_monitors)
    combine_state = load_combine_state()
    combining = combine_state is not None
    app_class = client_class(client)

    if app_class in DOLPHIN_CLASSES:
        monitor = next(
            (item for item in monitors if item.get("name") == monitor_name),
            None,
        )
        if monitor is None:
            raise RuntimeError(f"Could not find monitor {monitor_name!r}")

        home_workspace = workspace_id_for_slot(block, 3)
        target = workspace_id_for_slot(block, 2) if combining else home_workspace
        if combining:
            save_dolphin_restore_snapshot(
                combine_state, client, home_workspace, monitor
            )
            save_combine_state(combine_state)
        move_client_to_workspace(address, target, follow=True)
        set_window_floating(address, True)
        apply_combined_geometry(client, monitor)
        dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')
        dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
        return

    if client.get("floating") is not False and not (
        combining and app_class in PREFERRED_SLOTS
    ):
        return

    slot = PREFERRED_SLOTS.get(app_class)
    if slot is not None:
        others = [
            item
            for item in clients
            if (item.get("address") or "").lower() != address
            and client_class(item) == app_class
        ]
        if others and client.get("floating") is not False:
            return
        if not others:
            home_workspace = workspace_id_for_slot(block, slot)
            target = workspace_id_for_slot(block, 1) if combining else home_workspace
            if combining:
                save_window_snapshot(combine_state, client, home_workspace)
                save_combine_state(combine_state)
                move_client_to_workspace(address, target, follow=False)
                set_window_floating(address, True)
                monitor = next(
                    (item for item in monitors if item.get("name") == monitor_name),
                    None,
                )
                if monitor is None:
                    raise RuntimeError(f"Could not find monitor {monitor_name!r}")
                apply_combined_geometry(client, monitor)
                dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')
                dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
                return

            clients_by_workspace = {}
            for item in clients:
                if (item.get("address") or "").lower() == address:
                    continue
                clients_by_workspace.setdefault(client_workspace_id(item), []).append(item)

            if bump_workspace_forward(target, block, clients_by_workspace, pinned):
                move_client_to_workspace(address, target, follow=True)
                dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')
                return

    # Default behavior: place the window on a fresh workspace after the highest
    # one used on this monitor, leaving the compactor's clamping intact.
    workspace_ids = list(workspace_monitors)
    target = max(workspace_ids, default=block * WORKSPACE_BLOCK_SIZE) + 1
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
    monitor_by_workspace_id = {}
    for workspace in workspaces:
        monitor = workspace.get("monitor")
        if monitor is None:
            monitor = workspace.get("monitorID")
        if monitor is None:
            continue

        workspace_id = int(workspace["id"])
        workspaces_by_monitor.setdefault(monitor, []).append(workspace)
        monitor_by_workspace_id[workspace_id] = monitor

    clients_by_workspace = {}
    for client in clients:
        workspace_id = client_workspace_id(client)
        clients_by_workspace.setdefault(workspace_id, []).append(client)

    pinned = pinned_workspace_ids(clients, workspace_blocks, monitor_by_workspace_id)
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
            if source_id in pinned:
                next_id = source_id
            else:
                while (
                    next_id in monitor_by_workspace_id
                    and monitor_by_workspace_id[next_id] != monitor
                ) or next_id in pinned:
                    next_id += 1

            if source_id > next_id:
                source_clients = clients_by_workspace.get(source_id, [])
                for client in source_clients:
                    address = client_address(client)
                    if not address:
                        continue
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


def reconcile_dolphin_windows():
    clients = hyprctl_json("clients")
    dolphins = [
        client for client in clients if client_class(client) in DOLPHIN_CLASSES
    ]
    if not dolphins:
        return

    workspaces = hyprctl_json("workspaces")
    monitors = hyprctl_json("monitors")
    workspace_monitors = monitor_by_workspace(workspaces)
    workspace_blocks = monitor_workspace_blocks()
    combine_state = load_combine_state()
    combining = combine_state is not None

    for client in dolphins:
        monitor = window_monitor(client, workspace_monitors, monitors)
        if monitor is None:
            continue
        workspace_id = client_workspace_id(client)
        block = block_for_monitor(monitor["name"], workspace_id, workspace_blocks)
        home_workspace = workspace_id_for_slot(block, 3)
        target = workspace_id_for_slot(block, 2) if combining else home_workspace

        if combining:
            save_dolphin_restore_snapshot(
                combine_state, client, home_workspace, monitor
            )
        move_client_to_workspace(client_address(client), target, follow=False)
        set_window_floating(client_address(client), True)
        apply_combined_geometry(client, monitor)

    if combining:
        save_combine_state(combine_state)


def socket_path():
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    instance = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not runtime or not instance:
        raise RuntimeError("Hyprland socket environment is missing")
    return os.path.join(runtime, "hypr", instance, ".socket2.sock")


def main():
    if sys.argv[1:] == ["toggle-combine"]:
        toggle_combine()
        return
    if sys.argv[1:]:
        raise SystemExit("Usage: new-window-workspaces.py [toggle-combine]")

    path = socket_path()
    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
                connection.connect(path)
                reconcile_dolphin_windows()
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
