#!/usr/bin/env python3
import json
import os
import socket
import subprocess
import sys
import time

WORKSPACE_BLOCK_SIZE = 10
COMBINE_STATE_PATH = os.path.expanduser(
    "~/.local/state/omarchy/window-combine.json"
)
LEGACY_COMBINE_STATE_PATH = os.path.expanduser(
    "~/.local/state/omarchy/firefox-ghostty-combine.json"
)
COMBINE_MODES = {"firefox", "vscode"}
VSCODE_CLASSES = {
    "code",
    "code-oss",
    "codium",
    "com.microsoft.vscode",
    "com.visualstudio.code",
    "visual studio code",
    "vscodium",
}
GHOSTTY_CLASSES = {"com.mitchellh.ghostty", "ghostty"}
FIREFOX_CLASSES = {"firefox", "firefox-esr"}

# Preferred workspace slots (1-based within each monitor's block). Ghostty and
# Firefox use their slots for the first window; Dolphin and VS Code have their
# own slots outside combine mode.
PREFERRED_SLOTS = {
    "com.mitchellh.ghostty": 1,
    "ghostty": 1,
    "firefox": 2,
    "firefox-esr": 2,
    "org.kde.dolphin": 3,
    "dolphin": 3,
    **{app_class: 4 for app_class in VSCODE_CLASSES},
}
DOLPHIN_CLASSES = {"org.kde.dolphin", "dolphin"}
FULLSCREEN_CLASSES = GHOSTTY_CLASSES | DOLPHIN_CLASSES | VSCODE_CLASSES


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


def client_role(client):
    app_class = client_class(client)
    if app_class in GHOSTTY_CLASSES:
        return "ghostty"
    if app_class in FIREFOX_CLASSES:
        return "firefox"
    if app_class in DOLPHIN_CLASSES:
        return "dolphin"
    if app_class in VSCODE_CLASSES:
        return "vscode"
    return None


def role_is_combined(role, modes):
    return (
        role == "ghostty" and any(modes.values())
        or role in {"firefox", "dolphin"} and modes.get("firefox", False)
        or role == "vscode" and modes.get("vscode", False)
    )


def combined_slot(role, modes):
    if role == "ghostty" and any(modes.values()):
        return 1
    if role == "firefox" and modes.get("firefox", False):
        return 1
    if role == "vscode" and modes.get("vscode", False):
        return 1
    if role == "dolphin" and modes.get("firefox", False):
        return 2
    return None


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


def load_combine_state():
    try:
        with open(COMBINE_STATE_PATH, encoding="utf-8") as state_file:
            state = json.load(state_file)
    except FileNotFoundError:
        try:
            with open(LEGACY_COMBINE_STATE_PATH, encoding="utf-8") as state_file:
                state = json.load(state_file)
        except FileNotFoundError:
            return None

        if not isinstance(state, dict) or not isinstance(state.get("windows"), dict):
            raise ValueError(f"Invalid combine state in {LEGACY_COMBINE_STATE_PATH}")
        state["version"] = 2
        state["modes"] = {"firefox": True, "vscode": False}
        return state

    if not isinstance(state, dict) or not isinstance(state.get("windows"), dict):
        raise ValueError(f"Invalid combine state in {COMBINE_STATE_PATH}")
    modes = state.get("modes")
    if not isinstance(modes, dict) or any(
        not isinstance(modes.get(mode), bool) for mode in COMBINE_MODES
    ):
        raise ValueError(f"Invalid combine modes in {COMBINE_STATE_PATH}")
    state["version"] = 2
    return state


def save_combine_state(state):
    os.makedirs(os.path.dirname(COMBINE_STATE_PATH), exist_ok=True)
    temporary_path = f"{COMBINE_STATE_PATH}.{os.getpid()}.tmp"
    with open(temporary_path, "w", encoding="utf-8") as state_file:
        json.dump(state, state_file)
    os.replace(temporary_path, COMBINE_STATE_PATH)
    if os.path.exists(LEGACY_COMBINE_STATE_PATH):
        os.unlink(LEGACY_COMBINE_STATE_PATH)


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
        "role": client_role(client),
        "workspace": workspace_id,
        "floating": client.get("floating") is True,
        "at": client.get("at", [0, 0]),
        "size": client.get("size", [0, 0]),
    }


def restore_window_snapshot(address, snapshot):
    move_client_to_workspace(address, int(snapshot["workspace"]), follow=False)
    floating = snapshot.get("floating") is True
    set_window_floating(address, floating)
    if floating:
        x, y = snapshot.get("at", [0, 0])
        width, height = snapshot.get("size", [0, 0])
        set_window_geometry(address, int(x), int(y), int(width), int(height))


def restore_combine_state(state, clients):
    clients_by_address = {
        client_address(client): client
        for client in clients
        if client_address(client)
    }
    for address, snapshot in state["windows"].items():
        if address in clients_by_address:
            restore_window_snapshot(address, snapshot)

    active_workspace = int(state.get("active_workspace", 0))
    if active_workspace > 0:
        dispatch(f'hl.dsp.focus({{ workspace = "{active_workspace}" }})')
    for path in (COMBINE_STATE_PATH, LEGACY_COMBINE_STATE_PATH):
        if os.path.exists(path):
            os.unlink(path)


def focus_combined_window(managed, modes, preferred_role=None):
    role_order = (
        [preferred_role]
        if preferred_role
        else ["vscode", "firefox", "ghostty", "dolphin"]
    )
    for role in role_order + [
        role for role in ("vscode", "firefox", "ghostty", "dolphin")
        if role not in role_order
    ]:
        if not role_is_combined(role, modes):
            continue
        client = next(
            (item for item in managed if item[0] == role),
            None,
        )
        if client is None:
            continue
        _, window, monitor, target = client
        dispatch(f'hl.dsp.focus({{ workspace = "{target}" }})')
        dispatch(
            f'hl.dsp.focus({{ window = "address:{client_address(window)}" }})'
        )
        return


def reconcile_combine_state(state, clients=None, focus_address=None, focus=True):
    if clients is None:
        clients = hyprctl_json("clients")

    modes = state["modes"]
    clients_by_address = {
        client_address(client): client
        for client in clients
        if client_address(client)
    }
    for address, snapshot in list(state["windows"].items()):
        client = clients_by_address.get(address)
        if client is None:
            del state["windows"][address]
            continue

        role = snapshot.get("role") or client_role(client)
        snapshot["role"] = role
        if not role_is_combined(role, modes):
            restore_window_snapshot(address, snapshot)
            del state["windows"][address]

    workspaces = hyprctl_json("workspaces")
    monitors = hyprctl_json("monitors")
    workspace_monitors = monitor_by_workspace(workspaces)
    workspace_blocks = monitor_workspace_blocks()
    managed = []

    for client in clients:
        role = client_role(client)
        slot = combined_slot(role, modes)
        if slot is None:
            continue

        monitor = window_monitor(client, workspace_monitors, monitors)
        if monitor is None:
            continue

        address = client_address(client)
        workspace_id = client_workspace_id(client)
        block = block_for_monitor(monitor["name"], workspace_id, workspace_blocks)
        home_slot = PREFERRED_SLOTS.get(client_class(client))
        restore_workspace = (
            workspace_id_for_slot(block, home_slot)
            if home_slot is not None
            else workspace_id
        )
        save_window_snapshot(state, client, restore_workspace)
        target = workspace_id_for_slot(block, slot)
        move_client_to_workspace(address, target, follow=False)
        set_window_floating(address, True)
        apply_combined_geometry(client, monitor, modes)
        managed.append((role, client, monitor, target))

    save_combine_state(state)

    if focus_address:
        focused = next(
            (item for item in managed if client_address(item[1]) == focus_address),
            None,
        )
        if focused is not None:
            focus_combined_window(managed, modes, focused[0])
            return
    if focus:
        focus_combined_window(managed, modes)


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


def apply_combined_geometry(client, monitor, modes=None):
    address = client_address(client)
    x, y, width, height = monitor_geometry(monitor)
    role = client_role(client)

    if role == "ghostty" and modes and modes.get("vscode", False):
        right_gap = round(width * 0.05)
        set_window_geometry(address, x, y, width - right_gap, height)
    elif role == "vscode" and modes and modes.get("vscode", False):
        left_gap = round(width * 0.05)
        set_window_geometry(address, x + left_gap, y, width - left_gap, height)
    elif role == "firefox" and modes and modes.get("vscode", False):
        left_gap = round(width * 0.05)
        right_gap = round(width * 0.05)
        set_window_geometry(
            address, x + left_gap, y, width - left_gap - right_gap, height
        )
    elif client_class(client) in FULLSCREEN_CLASSES:
        set_window_geometry(address, x, y, width, height)
    else:
        left_gap = round(width * 0.05)
        set_window_geometry(address, x + left_gap, y, width - left_gap, height)


def toggle_combine(mode):
    if mode not in COMBINE_MODES:
        raise ValueError(f"Unknown combine mode: {mode}")

    state = load_combine_state()
    if state is None:
        active_workspace = hyprctl_json("activeworkspace")
        state = {
            "version": 2,
            "modes": {name: False for name in COMBINE_MODES},
            "active_workspace": int(active_workspace.get("id", 0)),
            "windows": {},
        }

    state["modes"][mode] = not state["modes"].get(mode, False)
    if not any(state["modes"].values()):
        restore_combine_state(state, hyprctl_json("clients"))
        return

    reconcile_combine_state(state)


def combine_mode_enabled(mode):
    if mode not in COMBINE_MODES:
        raise ValueError(f"Unknown combine mode: {mode}")
    state = load_combine_state()
    return state is not None and state["modes"].get(mode, False)


def pinned_workspace_ids(clients, workspace_blocks, workspace_monitors):
    """Workspaces holding a preferred app in its chosen slot.

    The compactor must not slide these windows out of their assigned workspace.
    """
    pinned = set()
    state = load_combine_state()
    modes = state["modes"] if state else {}
    for client in clients:
        role = client_role(client)
        app_class = client_class(client)
        slot = combined_slot(role, modes) if modes else None
        if slot is None:
            slot = PREFERRED_SLOTS.get(app_class)
        if slot is None:
            continue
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
    modes = combine_state["modes"] if combine_state else {}
    app_class = client_class(client)
    role = client_role(client)

    if combine_state and role_is_combined(role, modes):
        reconcile_combine_state(combine_state, clients, focus_address=address)
        return

    if app_class in DOLPHIN_CLASSES:
        monitor = next(
            (item for item in monitors if item.get("name") == monitor_name),
            None,
        )
        if monitor is None:
            raise RuntimeError(f"Could not find monitor {monitor_name!r}")

        home_workspace = workspace_id_for_slot(block, 3)
        move_client_to_workspace(address, home_workspace, follow=True)
        set_window_floating(address, True)
        apply_combined_geometry(client, monitor)
        dispatch(f'hl.dsp.focus({{ workspace = "{home_workspace}" }})')
        dispatch(f'hl.dsp.focus({{ window = "address:{address}" }})')
        return

    if client.get("floating") is not False and not role_is_combined(role, modes):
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
            target = home_workspace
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


def handle_closewindow(data=""):
    time.sleep(0.15)
    state = load_combine_state()
    if state:
        address = data.split(",", 1)[0].lower()
        if address and not address.startswith("0x"):
            address = f"0x{address}"
        if address:
            state["windows"].pop(address, None)
        live_addresses = {
            client_address(client)
            for client in hyprctl_json("clients")
            if client_address(client)
        }
        state["windows"] = {
            window_address: snapshot
            for window_address, snapshot in state["windows"].items()
            if window_address in live_addresses
        }
        save_combine_state(state)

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


def reconcile_active_combine_state():
    state = load_combine_state()
    if state and any(state["modes"].values()):
        reconcile_combine_state(state, focus=False)
        if state["modes"].get("firefox", False):
            return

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
    for client in dolphins:
        monitor = window_monitor(client, workspace_monitors, monitors)
        if monitor is None:
            continue
        workspace_id = client_workspace_id(client)
        block = block_for_monitor(monitor["name"], workspace_id, workspace_blocks)
        home_workspace = workspace_id_for_slot(block, 3)
        address = client_address(client)
        move_client_to_workspace(address, home_workspace, follow=False)
        set_window_floating(address, True)
        apply_combined_geometry(client, monitor)


def socket_path():
    runtime = os.environ.get("XDG_RUNTIME_DIR")
    instance = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not runtime or not instance:
        raise RuntimeError("Hyprland socket environment is missing")
    return os.path.join(runtime, "hypr", instance, ".socket2.sock")


def main():
    if len(sys.argv) == 2 and sys.argv[1] in {
        "toggle-firefox",
        "toggle-vscode",
    }:
        toggle_combine(sys.argv[1].removeprefix("toggle-"))
        return
    if len(sys.argv) == 3 and sys.argv[1] == "is-enabled":
        if combine_mode_enabled(sys.argv[2]):
            return
        raise SystemExit(1)
    if sys.argv[1:]:
        raise SystemExit(
            "Usage: new-window-workspaces.py "
            "[toggle-firefox|toggle-vscode|is-enabled MODE]"
        )

    path = socket_path()
    while True:
        try:
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
                connection.connect(path)
                reconcile_active_combine_state()
                stream = connection.makefile("r", encoding="utf-8")
                for line in stream:
                    event, separator, data = line.rstrip("\n").partition(">>")
                    if separator and event == "openwindow":
                        handle_openwindow(data)
                    elif separator and event == "closewindow":
                        handle_closewindow(data)
        except (OSError, subprocess.SubprocessError, ValueError, json.JSONDecodeError) as error:
            print(f"new-window-workspaces: {error}", file=sys.stderr, flush=True)
            time.sleep(1)


if __name__ == "__main__":
    main()
