"""Local stdio MCP server. Freefall control tools require explicit opt-in."""
import sys

from Foundation import NSDistributedNotificationCenter
from mcp.server.fastmcp import FastMCP

if "--include-freefall" in sys.argv:
    from freefall.mcp import build
    server = build()
else:
    server = FastMCP("reflex")


@server.tool()
def reflex_review_selection() -> str:
    """Request human review of the frontmost Finder selection. Never opens files or returns paths."""
    NSDistributedNotificationCenter.defaultCenter().postNotificationName_object_userInfo_deliverImmediately_(
        "io.github.harsheet35.Reflex.reviewSelection", None, None, True
    )
    return ("Request posted, delivery unconfirmed. Reflex must be running with Agent previews "
            "enabled and Finder in front. Only the user can approve the selection.")


if __name__ == "__main__":
    server.run(transport="stdio")
