import subprocess, time, json, urllib.request, sys

def check_mcp():
    try:
        req = urllib.request.Request('http://127.0.0.1:29292/mcp', data=json.dumps({
            'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': 'get_simulation_state', 'arguments': {}}
        }).encode(), headers={'Content-Type': 'application/json'})
        with urllib.request.urlopen(req, timeout=2) as resp:
            data = json.load(resp)
            if 'result' in data:
                return data.get('result')
    except Exception:
        return None
    return None

def start_visible():
    # If already running and healthy, do nothing
    state = check_mcp()
    if state:
        print("BeamNG is already running and responding on port 29292:", state)
        return

    print("Cleaning up any stale instances...")
    subprocess.run(['taskkill', '/F', '/IM', 'BeamNG.drive.x64.exe'], capture_output=True)
    time.sleep(2)

    game_exe = r'C:\Users\Paul\Desktop\BeamNG.drive\Bin64\BeamNG.drive.x64.exe'
    game_dir = r'C:\Users\Paul\Desktop\BeamNG.drive'

    print("Launching BeamNG via Windows Shell (cmd start)...")
    # Using 'cmd.exe /c start "" ...' asks the Windows Shell to launch the application
    # as an interactive GUI application with its own taskbar button and top-level window.
    subprocess.run(f'cmd.exe /c start "" "{game_exe}"', cwd=game_dir, shell=True)

    print("Waiting for BeamNG to boot and bind MCP loopback port 29292...")
    connected = False
    for attempt in range(40):
        time.sleep(1.5)
        state = check_mcp()
        if state:
            connected = True
            print(f"SUCCESS: Connected to BeamNG on attempt {attempt+1} (~{int((attempt+1)*1.5)}s)!")
            print("Simulation state:", state)
            break
        print(f"Booting... attempt {attempt+1}")

    if not connected:
        print("ERROR: BeamNG did not open port 29292 within 60s.")
        sys.exit(1)

if __name__ == '__main__':
    start_visible()
