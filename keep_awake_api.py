"""Local API to stop Windows sleeping or turning the screen off.

Run:  uvicorn keep_awake_api:app --host 127.0.0.1 --port 8000
"""
import ctypes
import threading
from contextlib import asynccontextmanager

from fastapi import FastAPI, HTTPException
from fastapi.middleware.trustedhost import TrustedHostMiddleware

ES_CONTINUOUS = 0x80000000
ES_SYSTEM_REQUIRED = 0x00000001
ES_DISPLAY_REQUIRED = 0x00000002


class KeepAwake:
    """Windows ties the request to the calling thread, so one thread holds it."""

    def __init__(self):
        self._lock = threading.Lock()
        self._stop = threading.Event()
        self._thread = None

    @property
    def on(self):
        return self._thread is not None and self._thread.is_alive()

    def start(self):
        with self._lock:
            if self.on:
                return
            self._stop.clear()
            ready = threading.Event()
            result = []
            self._thread = threading.Thread(target=self._hold, args=(ready, result), daemon=True)
            self._thread.start()
            if not ready.wait(5) or not result or not result[0]:
                self._stop.set()
                raise RuntimeError("Windows rejected the keep-awake request")

    def stop(self):
        with self._lock:
            self._stop.set()
            if self._thread:
                self._thread.join()
                self._thread = None

    def _hold(self, ready, result):
        set_state = ctypes.windll.kernel32.SetThreadExecutionState
        set_state.argtypes = [ctypes.c_uint]
        set_state.restype = ctypes.c_uint
        result.append(set_state(ES_CONTINUOUS | ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED))
        ready.set()
        if result[0]:
            self._stop.wait()
            set_state(ES_CONTINUOUS)


keeper = KeepAwake()


@asynccontextmanager
async def lifespan(app):
    yield
    keeper.stop()


app = FastAPI(title="Keep Awake", lifespan=lifespan)
# Only answer requests addressed to this machine.
app.add_middleware(TrustedHostMiddleware, allowed_hosts=["127.0.0.1", "localhost"])


def state():
    return {"keep_awake": keeper.on}


@app.get("/keep-awake")
def status():
    return state()


# PUT and DELETE, so that other websites open in your browser can't trigger them.
@app.put("/keep-awake")
def turn_on():
    try:
        keeper.start()
    except RuntimeError as error:
        raise HTTPException(500, str(error))
    return state()


@app.delete("/keep-awake")
def turn_off():
    keeper.stop()
    return state()
