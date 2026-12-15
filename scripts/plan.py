"""Preview upstream instant commands on a synthetic display without capture or input."""
import json
import sys

from freefall.instant import InstantError, match, plan

for command in sys.argv[1:]:
    intent = match(command, platform="macos")
    try:
        commands = plan(intent, 1440, 900) if intent else []
    except InstantError as error:
        commands = []
        print(str(error), file=sys.stderr)
    print(json.dumps({"request": command, "freefall": commands}))
