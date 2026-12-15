from http.client import HTTPException
from time import sleep
from urllib.request import urlopen

previous = None
while True:
    try:
        with urlopen("http://api:8000/health", timeout=4) as response:
            state = "UP" if response.status == 200 else "DOWN"
    except (OSError, HTTPException):
        state = "DOWN"
    if state != previous:
        print(state)
        previous = state
    sleep(3)
