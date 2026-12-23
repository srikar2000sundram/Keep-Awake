# Keep-Awake

Stop a Windows PC from turning off its screen or going to sleep while you are reading, watching or waiting on something long.

The same idea comes in three forms. Pick **one**.

| Option | Good for | Needs |
|---|---|---|
| [PowerShell script](#option-1-powershell-script) | The quickest start | Windows PowerShell |
| [Browser extension](#option-2-browser-extension) | A one-click toggle | Edge or Chrome |
| [FastAPI service](#option-3-fastapi-service) | Controlling it over HTTP | Python 3 |

## Read this first

- **Lock your screen when you step away** (`Windows + L`). A PC that is kept awake may not lock itself.
- **On a work computer, follow your IT policy.** These tools use standard Windows and browser features. They do not get around an enforced screen lock, and you should not try to.
- **The PowerShell script also nudges the mouse.** While you are idle it glides the pointer 20 pixels and back (every 10 s by default), and stops if you touch the mouse. The move is done with `SetCursorPos`, which Windows may not count as real input. Apps such as Microsoft Teams may therefore still show you as Away. Use `stop hermione` / `start hermione` to control it separately. The extension and API only block sleep. Nothing here presses keys, plays video or controls what is on screen.
- **It does not control what is on screen.** It will not play, resume or advance videos.
- Closing the lid, choosing **Sleep** yourself or a flat battery will still put the PC to sleep.

## Project layout

```
Keep-Awake/
├── harry-potter.ps1       # PowerShell version (keep-awake + mouse nudge)
├── tests/test-harry-potter.ps1  # tests for the PowerShell version
├── keep-awake/          # Edge / Chrome extension
│   ├── manifest.json
│   └── background.js
├── keep_awake_api.py    # FastAPI version
├── requirements.txt     # Python packages for the API
└── README.md
```

## Get the code

```powershell
git clone https://github.com/srikar2000sundram/Keep-Awake.git
cd Keep-Awake
```

---

## Option 1: PowerShell script

The script has two targets: `harry` (keep-awake: blocks sleep and screen off) and `hermione` (move-mouse: nudges the pointer while idle). Each runs as its own hidden PowerShell process until you stop it.

```powershell
.\harry-potter.ps1 start              # turn on both (keep-awake + mouse nudge)
.\harry-potter.ps1 stop               # turn off both
.\harry-potter.ps1 status             # Harry: ON/OFF, Hermione: ON/OFF

.\harry-potter.ps1 start harry        # only block sleep
.\harry-potter.ps1 stop harry
.\harry-potter.ps1 start hermione        # only nudge the mouse
.\harry-potter.ps1 stop hermione
.\harry-potter.ps1 start -IntervalSeconds 60   # nudge interval in seconds (default 10)
.\harry-potter.ps1 autostart -IntervalSeconds 60   # sign-in start uses that interval too

.\harry-potter.ps1 autostart          # start both at every Windows sign-in
.\harry-potter.ps1 noautostart        # stop doing that
```

Running it with no argument is the same as `status`.

| Command | Possible output |
|---|---|
| `start` | `Harry: ON`, `Hermione: ON`, `already on` or `failed to start` (one line per target) |
| `status` | `Harry: ON/OFF`, `Hermione: ON/OFF` |
| `stop` | `Harry: OFF`, `Hermione: OFF` |

You can close the terminal after `start`; the background process keeps running. It ends when you run `stop`, sign out or restart. Process IDs are stored in `%TEMP%\harry-potter.pid` and `%TEMP%\hermione-granger.pid`.

### Tests

```powershell
.\tests\test-harry-potter.ps1
```

Checks start, stop and status for both targets together and separately, double starts, stale PID files and that the pointer really is nudged (and stops being nudged). It runs in a sandbox, so your real running keep-awake and move-mouse are not touched. Leave the mouse alone for about 10 seconds while it runs. The `powercfg` check needs an admin shell and is skipped otherwise. Autostart is not tested because it edits the registry.

### Start at sign-in

`autostart` copies the script to `%LOCALAPPDATA%\KeepAwake\` (so it still works before a synced folder such as OneDrive is ready) and adds a `KeepAwake` entry to `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`. At each sign-in Windows runs `start`, and the result is logged to `%LOCALAPPDATA%\KeepAwake\autostart.log`.

- It starts at **sign-in**, not before, so the PC can still sleep at the sign-in screen.
- `stop` ends the current run only; it comes back at the next sign-in. Use `noautostart` to remove the entry.
- Re-run `autostart` after you change the script, to refresh the local copy.
- If it does not start after a sign-in, check `autostart.log`. No new line means Windows (or security software) did not run the entry, and you can still use `start` by hand. Do not work around a company policy that blocks it.

**If PowerShell says that running scripts is disabled**, your execution policy is blocking it. On your own PC you can allow local scripts for your account:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
Unblock-File .\harry-potter.ps1   # only needed if you downloaded the file
```

On a managed PC, ask your IT team instead.

---

## Option 2: Browser extension

1. Open `edge://extensions` (Edge) or `chrome://extensions` (Chrome).
2. Turn on **Developer mode**.
3. Click **Load unpacked**.
4. Select the `keep-awake` **folder** (the one that contains `manifest.json`). You do not need to pack it.
5. Pin the extension from the puzzle-piece icon.

Click the icon to turn it on; an **ON** badge appears. Click again to turn it off. It is off again after the browser restarts, and the browser has to be running for it to work.

| Permission | Why |
|---|---|
| `power` | To ask the system to keep the display on |
| `storage` | To remember the on/off state for the browser session |

If **Load unpacked** is missing or greyed out, your organisation has probably blocked it. Use another option only if your IT policy allows it.

---

## Option 3: FastAPI service

A small local web service with on, off and status endpoints. It works on Windows only.

### Install

```powershell
python -m venv .venv
.\.venv\Scripts\python -m pip install -r requirements.txt
```

### Run

```powershell
.\.venv\Scripts\python -m uvicorn keep_awake_api:app --host 127.0.0.1 --port 8000
```

Keep this terminal open. The service starts with keep-awake **off**.

### Use

From a second terminal:

```powershell
Invoke-RestMethod -Method Put    http://127.0.0.1:8000/keep-awake   # turn on
Invoke-RestMethod                http://127.0.0.1:8000/keep-awake   # status
Invoke-RestMethod -Method Delete http://127.0.0.1:8000/keep-awake   # turn off
```

With curl:

```bash
curl -X PUT    http://127.0.0.1:8000/keep-awake
curl           http://127.0.0.1:8000/keep-awake
curl -X DELETE http://127.0.0.1:8000/keep-awake
```

| Method | Path | What it does | Response |
|---|---|---|---|
| `GET` | `/keep-awake` | Report the state | `{"keep_awake": false}` |
| `PUT` | `/keep-awake` | Turn on (safe to repeat) | `{"keep_awake": true}` |
| `DELETE` | `/keep-awake` | Turn off (safe to repeat) | `{"keep_awake": false}` |

Interactive docs are at <http://127.0.0.1:8000/docs> while the service runs (the page loads its styling from the internet).

Press `Ctrl+C` in the server terminal to stop the service, which also releases keep-awake.

### Security

- The service has **no authentication**. Keep `--host 127.0.0.1`; do not expose it to a network.
- Requests are accepted only when addressed to `127.0.0.1` or `localhost`.
- Turning it on and off uses `PUT` and `DELETE`, which other websites open in your browser cannot send to it, because the service does not enable CORS.
- Any program running on your PC can still call it.

---

## Check that it works

1. Note your normal timeout under **Settings → System → Power & battery → Screen and sleep**.
2. Turn keep-awake on.
3. Pause any video (a playing video can keep the screen on by itself).
4. Leave the keyboard and mouse alone for longer than the timeout. Stay nearby.
5. The screen should stay on. Turn keep-awake off and it should time out as usual.

For the script and the API, you can also run this in an **administrator** terminal while keep-awake is on:

```powershell
powercfg /requests
```

The PowerShell or Python process should be listed under `DISPLAY` and `SYSTEM`.

## Troubleshooting

| Problem | Try |
|---|---|
| Screen still locks | Your organisation may enforce a lock. This is expected; do not work around it. |
| Still awake after turning it off | Another option may also be on. Turn off each one you started. |
| `Failed to start` | Run `.\harry-potter.ps1 run` to see the error, then press `Ctrl+C`. |
| `No module named fastapi` | Run the install step, and start the service with the `.venv` Python. |
| Port 8000 is in use | Use another port, for example `--port 8001`, and change the URLs to match. |

## How it works

The script and the API call the Windows function `SetThreadExecutionState` with `ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED`. The request belongs to the thread that made it and is dropped when that thread ends. The extension uses the browser's `chrome.power.requestKeepAwake('display')`.

## Testing status

- PowerShell script: `start` and `status` have been run on Windows 11. `stop` has not been tested.
- Autostart: the registered `Run` command was launched by hand and started keep-awake. It has not yet been confirmed across a real restart. Earlier attempts using a scheduled task and a Startup-folder shortcut did not start at sign-in on the author's managed laptop.
- Browser extension: not yet tested.
- FastAPI service: not yet tested.
- None of the three has been confirmed over a full idle timeout.

---

**This is just an experiment.** It is a personal project for learning and trying things out, not a finished or guaranteed tool. Use it only where your IT policy allows.
