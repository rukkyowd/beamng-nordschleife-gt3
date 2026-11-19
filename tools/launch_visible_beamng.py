import subprocess, time, json, urllib.request, sys

def launch_visible():
    # Step 1: Ensure clean state
    print("Verifying clean state...")
    subprocess.run(['taskkill', '/F', '/IM', 'BeamNG.drive.x64.exe'], capture_output=True)
    time.sleep(1)

    # Step 2: Launch BeamNG visibly in Session 1
    game_exe = r'C:\Users\Paul\Desktop\BeamNG.drive\Bin64\BeamNG.drive.x64.exe'
    game_dir = r'C:\Users\Paul\Desktop\BeamNG.drive'
    
    print(f"Launching {game_exe} as interactive desktop window...")
    # Standard Popen with no DETACHED_PROCESS flag ensures full window station attachment
    proc = subprocess.Popen([game_exe], cwd=game_dir)
    print(f"Spawned BeamNG PID: {proc.pid}")

    # Step 3: Wait for HTTP loopback port 29292
    print("Waiting for BeamNG to initialize and bind port 29292...")
    connected = False
    for attempt in range(45):
        time.sleep(1.5)
        try:
            req = urllib.request.Request('http://127.0.0.1:29292/mcp', data=json.dumps({
                'jsonrpc': '2.0', 'id': 1, 'method': 'tools/call', 'params': {'name': 'get_simulation_state', 'arguments': {}}
            }).encode(), headers={'Content-Type': 'application/json'})
            with urllib.request.urlopen(req, timeout=2) as resp:
                data = json.load(resp)
                if 'result' in data:
                    connected = True
                    print(f"SUCCESS: Connected to BeamNG on attempt {attempt+1} (~{int((attempt+1)*1.5)}s)!")
                    print("Simulation state:", json.dumps(data.get('result')))
                    break
        except Exception as e:
            ret = proc.poll()
            if ret is not None:
                print(f"FAILED: Process exited prematurely with code {ret} (hex: {hex(ret & 0xffffffff)})")
                sys.exit(1)
            print(f"Booting... attempt {attempt+1}")

    if not connected:
        print("Timeout waiting for port 29292")
        sys.exit(1)

    # Step 4: Verify MainWindowHandle
    time.sleep(1)
    res = subprocess.run([
        'powershell', '-NoProfile', '-Command',
        f"(Get-Process -Id {proc.pid}).MainWindowHandle"
    ], capture_output=True, text=True)
    handle = res.stdout.strip()
    print(f"Window Handle: {handle}")
    if handle and handle != "0":
        print(f"CONFIRMED: Visible window active with handle {handle}")
    else:
        print("Window handle not yet bound or borderless canvas initializing...")

if __name__ == '__main__':
    launch_visible()
