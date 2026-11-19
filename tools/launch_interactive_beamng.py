import subprocess, time, json, urllib.request, sys, ctypes, ctypes.wintypes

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

def verify_window_on_default_desktop():
    user32 = ctypes.windll.user32
    WNDENUMPROC = ctypes.WINFUNCTYPE(ctypes.wintypes.BOOL, ctypes.wintypes.HWND, ctypes.wintypes.LPARAM)
    hDesk = user32.OpenDesktopW("Default", 0, False, 0x0100)
    found = []
    if hDesk:
        def cb(hwnd, extra):
            length = user32.GetWindowTextLengthW(hwnd)
            if length > 0:
                buff = ctypes.create_unicode_buffer(length + 1)
                user32.GetWindowTextW(hwnd, buff, length + 1)
                title = buff.value
                if "beamng" in title.lower():
                    rect = ctypes.wintypes.RECT()
                    user32.GetWindowRect(hwnd, ctypes.byref(rect))
                    found.append((hwnd, title, rect.left, rect.top, rect.right, rect.bottom))
            return True
        user32.EnumDesktopWindows(hDesk, WNDENUMPROC(cb), 0)
        user32.CloseDesktop(hDesk)
    return found

def launch():
    print("1. Terminating any old BeamNG instances...")
    subprocess.run(['taskkill', '/F', '/IM', 'BeamNG.drive.x64.exe'], capture_output=True)
    time.sleep(2)

    game_exe = r'C:\Users\Paul\Desktop\BeamNG.drive\Bin64\BeamNG.drive.x64.exe'
    game_dir = r'C:\Users\Paul\Desktop\BeamNG.drive'

    print("2. Launching BeamNG directly into interactive user desktop: WinSta0\\Default...")
    si = subprocess.STARTUPINFO()
    si.lpDesktop = r"WinSta0\Default"

    proc = subprocess.Popen([game_exe], cwd=game_dir, startupinfo=si)
    print(f"Spawned BeamNG PID: {proc.pid} on WinSta0\\Default")

    print("3. Waiting for BeamNG to boot and open MCP loopback port 29292...")
    connected = False
    for attempt in range(45):
        time.sleep(1.5)
        state = check_mcp()
        if state:
            connected = True
            print(f"SUCCESS: Connected to BeamNG on attempt {attempt+1} (~{int((attempt+1)*1.5)}s)!")
            print("Simulation state:", state)
            break
        print(f"Booting... attempt {attempt+1}")

    if not connected:
        print("ERROR: BeamNG did not open port 29292 in time.")
        sys.exit(1)

    # 4. Check window on Default desktop
    time.sleep(2)
    windows = verify_window_on_default_desktop()
    print(f"Found {len(windows)} BeamNG window(s) on WinSta0\\Default:")
    for w in windows:
        print(f" - HWND: {w[0]}, Title: '{w[1]}', Bounds: ({w[2]}, {w[3]}, {w[4]}, {w[5]})")

if __name__ == '__main__':
    launch()
